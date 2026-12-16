import Foundation

/// Distance to tenpai ("shanten"): -1 is a complete hand, 0 is tenpai, 1 is one tile away
/// from tenpai, and so on. The coach, the bots and the drills all share this number.
///
/// Each suit is solved on its own and cached, so ranking every discard of a hand is cheap
/// enough to run while the table redraws.
enum Shanten {
    /// m1…m9, p1…p9, s1…s9, then the seven honors.
    static let tileIds: [String] = SUIT_PREFIXES.flatMap { suit in (1...9).map { "\(suit)\($0)" } } + HONOR_IDS
    static let indexOf: [String: Int] = Dictionary(uniqueKeysWithValues: tileIds.enumerated().map { ($1, $0) })
    private static let orphans = tileIds.indices.filter { isTerminalOrHonor(tileIds[$0]) }

    static func counts(_ tiles: [String]) -> [Int] {
        var result = [Int](repeating: 0, count: 34)
        for tile in tiles { if let i = indexOf[tile] { result[i] += 1 } }
        return result
    }

    static func of(_ hand: [String], melds: Int = 0) -> Int { of(counts: counts(hand), melds: melds) }

    static func of(counts: [Int], melds: Int) -> Int {
        var best = standard(counts, melds)
        if melds == 0 { best = min(best, sevenPairs(counts), thirteenOrphans(counts)) }
        return best
    }

    private static func sevenPairs(_ counts: [Int]) -> Int {
        let pairs = counts.filter { $0 >= 2 }.count
        let kinds = counts.filter { $0 > 0 }.count
        return 6 - min(pairs, 7) + max(0, 7 - kinds)
    }

    private static func thirteenOrphans(_ counts: [Int]) -> Int {
        let kinds = orphans.filter { counts[$0] > 0 }.count
        return 13 - kinds - (orphans.contains { counts[$0] >= 2 } ? 1 : 0)
    }

    // MARK: - Standard hands

    /// For every (has pair, complete groups) a suit can give, the most partial groups left
    /// alongside. Index is pair * 5 + groups; -1 means impossible.
    private typealias Profile = [Int]
    private static var cache: [Int: Profile] = [:]
    private static let lock = NSLock()

    private static func standard(_ counts: [Int], _ melds: Int) -> Int {
        var total = profile(counts[0..<9], honors: false)
        total = merge(total, profile(counts[9..<18], honors: false))
        total = merge(total, profile(counts[18..<27], honors: false))
        total = merge(total, profile(counts[27..<34], honors: true))
        var best = 8
        for pair in 0...1 {
            for groups in 0...max(0, 4 - melds) where total[pair * 5 + groups] >= 0 {
                let partials = min(total[pair * 5 + groups], 4 - melds - groups)
                best = min(best, 8 - 2 * (groups + melds) - partials - pair)
            }
        }
        return best
    }

    private static func merge(_ a: Profile, _ b: Profile) -> Profile {
        var out = Profile(repeating: -1, count: 10)
        for pa in 0...1 {
            for pb in 0...(1 - pa) {
                for ga in 0...4 where a[pa * 5 + ga] >= 0 {
                    for gb in 0...(4 - ga) where b[pb * 5 + gb] >= 0 {
                        let i = (pa + pb) * 5 + ga + gb
                        out[i] = max(out[i], a[pa * 5 + ga] + b[pb * 5 + gb])
                    }
                }
            }
        }
        return out
    }

    private static func profile(_ slice: ArraySlice<Int>, honors: Bool) -> Profile {
        var counts = Array(slice)
        let key = counts.reduce(honors ? 1 : 0) { $0 * 5 + $1 } * 2 + (honors ? 1 : 0)
        lock.lock()
        defer { lock.unlock() }
        if let hit = cache[key] { return hit }
        var out = Profile(repeating: -1, count: 10)

        func walk(_ i: Int, _ pair: Int, _ groups: Int, _ partials: Int) {
            guard i < counts.count else {
                out[pair * 5 + groups] = max(out[pair * 5 + groups], partials)
                return
            }
            guard counts[i] > 0 else { return walk(i + 1, pair, groups, partials) }
            func take(_ offsets: [Int], _ next: () -> Void) {
                for o in offsets { counts[i + o] -= 1 }
                next()
                for o in offsets { counts[i + o] += 1 }
            }
            let last = counts.count - 1
            if groups + partials < 4 {
                if counts[i] >= 3 { take([0, 0, 0]) { walk(i, pair, groups + 1, partials) } }
                if counts[i] >= 2 { take([0, 0]) { walk(i, pair, groups, partials + 1) } }
                if !honors {
                    let second = i + 1 <= last && counts[i + 1] > 0
                    let third = i + 2 <= last && counts[i + 2] > 0
                    if second && third { take([0, 1, 2]) { walk(i, pair, groups + 1, partials) } }
                    if second { take([0, 1]) { walk(i, pair, groups, partials + 1) } }
                    if third { take([0, 2]) { walk(i, pair, groups, partials + 1) } }
                }
            }
            if pair == 0 && counts[i] >= 2 { take([0, 0]) { walk(i, 1, groups, partials) } }
            // Leave the remaining copies of this tile out of every group.
            let rest = counts[i]
            counts[i] = 0
            walk(i + 1, pair, groups, partials)
            counts[i] = rest
        }
        walk(0, 0, 0, 0)
        cache[key] = out
        return out
    }
}

/// Tile types that bring a 13-tile hand (minus 3 per meld) one step closer to winning.
func improvingTiles(_ hand: [String], _ melds: [Meld] = []) -> [String] {
    var counts = Shanten.counts(hand)
    let owned = Shanten.counts(hand + melds.flatMap(\.tiles))
    let now = Shanten.of(counts: counts, melds: melds.count)
    return Shanten.tileIds.indices.filter { i in
        guard owned[i] < 4 else { return false }
        counts[i] += 1
        defer { counts[i] -= 1 }
        return Shanten.of(counts: counts, melds: melds.count) < now
    }.map { Shanten.tileIds[$0] }
}

/// One discard from a hand that has just drawn, and where it leaves that hand.
struct DiscardAdvice: Equatable {
    let tile: String
    /// Distance to tenpai after the discard. A shape whose useful tiles are all gone counts
    /// as one step further away.
    let shanten: Int
    let improving: [String]
    /// Copies of `improving` that this player has not seen yet.
    let live: Int
}

func analyseDiscards(_ hand: [String], _ melds: [Meld] = [], visible: [String] = []) -> [DiscardAdvice] {
    let seen = hand + visible + melds.flatMap(\.tiles)
    return sortTiles(Array(Set(hand))).map { tile in
        var rest = hand
        rest.remove(at: rest.firstIndex(of: tile)!)
        let tiles = improvingTiles(rest, melds)
        let live = acceptance(tiles, visible: seen)
        let shanten = Shanten.of(rest, melds: melds.count)
        return DiscardAdvice(tile: tile, shanten: live == 0 ? shanten + 1 : shanten, improving: tiles, live: live)
    }
}

/// The discards that get closest to tenpai and, among those, keep the most useful tiles.
func mostEfficient(_ options: [DiscardAdvice]) -> [DiscardAdvice] {
    guard let closest = options.map(\.shanten).min() else { return [] }
    let near = options.filter { $0.shanten == closest }
    let live = near.map(\.live).max() ?? 0
    return near.filter { $0.live == live }
}
