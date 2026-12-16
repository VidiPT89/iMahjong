import Foundation

enum DrillKind: String, CaseIterable, Codable {
    case waits, discard, path, yaku, safety, score

    /// Drills with a second, harder level.
    var hasLevels: Bool { self == .waits || self == .score }
}

/// Everything needed to rebuild a question: the generators are deterministic, so a missed
/// question or the challenge of the day is stored as a seed.
struct DrillRef: Codable, Hashable {
    let kind: DrillKind
    let level: Int
    let seed: UInt64

    static func random(_ kind: DrillKind, level: Int) -> DrillRef {
        DrillRef(kind: kind, level: kind.hasLevels ? min(max(level, 0), 1) : 0, seed: .random(in: .min ... .max))
    }
}

enum DrillQuestion {
    case waits(WaitDrill)
    case discard(DiscardDrill)
    case path(PathDrill)
    case yaku(YakuDrill)
    case safety(SafetyDrill)
    case score(ScoreDrill)
}

func makeQuestion(_ ref: DrillRef) -> DrillQuestion {
    var rng = SeededGenerator(seed: ref.seed)
    switch ref.kind {
    case .waits: return .waits(makeWaitDrill(level: ref.level, using: &rng))
    case .discard: return .discard(makeDiscardDrill(using: &rng))
    case .path: return .path(makePathDrill(using: &rng))
    case .yaku: return .yaku(makeYakuDrill(using: &rng))
    case .safety: return .safety(makeSafetyDrill(using: &rng))
    case .score: return .score(makeScoreDrill(level: ref.level, using: &rng))
    }
}

// MARK: - The way to tenpai

/// A hand still one or two steps from tenpai: which discard keeps the most useful draws?
struct PathDrill {
    let hand: [String]
    let options: [DiscardAdvice]
    let best: Set<String>
    /// Distance to tenpai after the best discard.
    let shanten: Int
}

func makePathDrill<G: RandomNumberGenerator>(using rng: inout G) -> PathDrill {
    while true {
        var hand = randomCompleteHand(suits: SUIT_PREFIXES, honors: Bool.random(using: &rng), using: &rng)
        for _ in 0..<Int.random(in: 2...3, using: &rng) {
            hand.remove(at: Int.random(in: 0..<hand.count, using: &rng))
        }
        while hand.count < 14 {
            let extra = STANDARD_TYPE_IDS.randomElement(using: &rng)!
            if countInHand(hand, extra) < 4 { hand.append(extra) }
        }
        hand = sortTiles(hand)
        let options = analyseDiscards(hand)
        let best = mostEfficient(options)
        guard let first = best.first, (1...2).contains(first.shanten), best.count <= 3 else { continue }
        return PathDrill(hand: hand, options: options, best: Set(best.map(\.tile)), shanten: first.shanten)
    }
}

// MARK: - Can this hand win?

/// A complete hand, won by Ron without riichi: does it have a yaku?
struct YakuDrill {
    let hand: [String]
    let melds: [Meld]
    let winTile: String
    let seatWind: String
    let yaku: [YakuEntry]
    var canWin: Bool { !yaku.isEmpty }
}

func makeYakuDrill<G: RandomNumberGenerator>(using rng: inout G) -> YakuDrill {
    // Decide the answer first, so both answers come up equally often.
    let wantsYaku = Bool.random(using: &rng)
    while true {
        let complete = randomCompleteHand(suits: SUIT_PREFIXES, honors: Bool.random(using: &rng), using: &rng)
        let (hand, melds) = openGroups(of: complete, count: Int.random(in: 0...2, using: &rng), using: &rng)
        let winTile = hand.randomElement(using: &rng)!
        let seatWind = HONOR_IDS[0..<4].randomElement(using: &rng)!
        let ctx = WinContext(
            concealed: melds.isEmpty, openMelds: melds, winTile: winTile, winType: .ron, seatWind: seatWind, roundWind: "wE",
            riichi: false, doubleRiichi: false, ippatsu: false, haitei: false, houtei: false, rinshan: false, doraCount: 0, uraDoraCount: 0
        )
        let yaku = bestEvaluation(hand, ctx)?.result.yakuList ?? []
        guard yaku.isEmpty != wantsYaku else { continue }
        return YakuDrill(hand: hand, melds: melds, winTile: winTile, seatWind: seatWind, yaku: yaku)
    }
}

// MARK: - Defence

/// An opponent is in riichi: which tile of this hand is the safest to discard?
struct SafetyDrill {
    let river: [String]
    let hand: [String]
    /// Every distinct tile of the hand, safest first.
    let options: [SafeDiscard]
    let best: Set<String>
}

func makeSafetyDrill<G: RandomNumberGenerator>(using rng: inout G) -> SafetyDrill {
    let wall = STANDARD_TYPE_IDS.flatMap { Array(repeating: $0, count: 4) }
    // Half the time nothing is completely safe and suji has to do the work.
    let wantsSafeTile = Bool.random(using: &rng)
    while true {
        let tiles = wall.shuffled(using: &rng)
        let river = Array(tiles.prefix(Int.random(in: 6...10, using: &rng)))
        let hand = sortTiles(Array(tiles.suffix(14)))
        guard !checkWin(hand, []).win else { continue }
        let view = SeatView(hand: hand, melds: [], seatWind: "wS", roundWind: "wE", ownDiscards: [], visible: river,
                            dora: [], threats: [Threat(seat: 1, safe: Set(river))], legal: Array(Set(hand)))
        let options = safestDiscards(view)
        guard let safest = options.first, (safest.level == 0) == wantsSafeTile, safest.level <= 4 else { continue }
        let best = options.filter { $0.level == safest.level }
        guard best.count <= 3 else { continue }
        return SafetyDrill(river: river, hand: hand, options: options, best: Set(best.map(\.tile)))
    }
}

// MARK: - Challenge of the day

enum DailyChallenge {
    /// Calendar day on this device, always in the Gregorian calendar.
    static func day(_ date: Date = Date(), timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    static func dayBefore(_ day: String) -> String? {
        let parts = day.split(separator: "-").compactMap { Int($0) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard parts.count == 3,
              let date = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])),
              let previous = calendar.date(byAdding: .day, value: -1, to: date) else { return nil }
        return self.day(previous, timeZone: calendar.timeZone)
    }

    /// The same five questions for everyone on the same day.
    static func questions(for day: String) -> [DrillRef] {
        // FNV-1a: unlike Hasher, it gives the same value on every launch.
        let hash = day.utf8.reduce(UInt64(0xcbf2_9ce4_8422_2325)) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01b3 }
        var rng = SeededGenerator(seed: hash)
        let kinds: [DrillKind] = [.waits, .path, .yaku, .safety, .score]
        return kinds.map { DrillRef(kind: $0, level: $0.hasLevels ? Int.random(in: 0...1, using: &rng) : 0, seed: rng.next()) }
    }
}
