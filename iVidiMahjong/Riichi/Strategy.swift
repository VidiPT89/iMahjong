import Foundation

/// Table strategy shared by the coach and the stronger bots. Everything here works from a
/// `SeatView`, which holds only what that player could really see.

/// An opponent in riichi and the tiles that cannot deal into them.
struct Threat {
    let seat: Int
    let safe: Set<String>
}

struct SeatView {
    var hand: [String]
    var melds: [Meld]
    var seatWind: String
    var roundWind: String
    var ownDiscards: [String]
    /// Discards and melds on the table plus dora indicators, without this player's own tiles.
    var visible: [String]
    var dora: [String]
    var threats: [Threat]
    var legal: [String]
}

extension RiichiEngine {
    func view(for seatIndex: Int) -> SeatView {
        let me = seats[seatIndex]
        return SeatView(
            hand: me.hand, melds: me.melds, seatWind: me.wind, roundWind: roundWind,
            ownDiscards: me.discardHistory,
            visible: seats.flatMap { $0.discards + ($0.seatIndex == seatIndex ? [] : $0.melds.flatMap(\.tiles)) } + doraIndicators(),
            dora: doraIndicators().map { doraTypeFor($0) },
            threats: seats.filter { $0.riichi && $0.seatIndex != seatIndex }
                .map { Threat(seat: $0.seatIndex, safe: Set($0.discardHistory).union($0.passedSinceRiichi)) },
            legal: seatIndex == currentSeat ? legalDiscards() : []
        )
    }
}

// MARK: - Yaku

/// The first yaku a complete hand has from nothing but its own shape: no riichi, no dora and
/// none of the last-tile bonuses.
func shapeYaku(_ hand: [String], _ melds: [Meld], winTile: String, winType: WinType, seatWind: String, roundWind: String) -> String? {
    let check = checkWin(hand, melds)
    guard check.win else { return nil }
    let ctx = WinContext(
        concealed: melds.allSatisfy(\.concealed), openMelds: melds, winTile: winTile, winType: winType,
        seatWind: seatWind, roundWind: roundWind, riichi: false, doubleRiichi: false, ippatsu: false,
        haitei: false, houtei: false, rinshan: false, doraCount: 0, uraDoraCount: 0
    )
    return bestYakuResult(check, hand, ctx)?.yakuList.first?.name
}

enum YakuRoute: Equatable {
    case yakuhai, tanyao, flush, triplets, straight, threeColors
    /// An open hand already in tenpai, with the yaku its winning tiles give.
    case ready(String)
}

/// The yaku an open hand is realistically heading for, if any. An open hand cannot declare
/// riichi, so calling without one of these usually leads to a hand that can never win.
///
/// A route only counts when it is no longer than the hand's plain distance to tenpai: groups
/// that would have to be broken up for the yaku must not make the hand look closer.
func yakuRoute(_ hand: [String], _ melds: [Meld], seatWind: String, roundWind: String) -> YakuRoute? {
    let called = melds.flatMap(\.tiles)
    let all = hand + called
    if Set(all).contains(where: { isYakuhaiTile($0, seatWind, roundWind) && countInHand(all, $0) >= 3 }) { return .yakuhai }

    let distance = Shanten.of(hand, melds: melds.count)
    /// At most two tiles do not fit the yaku, and the hand is just as close without them.
    func reaches(_ fits: (String) -> Bool) -> Bool {
        called.allSatisfy(fits) && hand.filter { !fits($0) }.count <= 2 && Shanten.of(hand.filter(fits), melds: melds.count) <= distance
    }
    /// Three given runs, at most one tile short, with the rest of the hand keeping pace.
    func reaches(runs: [[String]]) -> Bool {
        var rest = hand
        var missing = 0
        var others = melds.map(\.tiles)
        for run in runs {
            if let i = others.firstIndex(of: run) { others.remove(at: i); continue }
            for tile in run {
                if let i = rest.firstIndex(of: tile) { rest.remove(at: i) } else { missing += 1 }
            }
        }
        return missing <= 1 && others.count <= 1 && missing + Shanten.of(rest, melds: 3 + others.count) <= distance
    }
    func run(_ suit: String, _ start: Int) -> [String] { (start...start + 2).map { "\(suit)\($0)" } }

    if reaches({ !isTerminalOrHonor($0) }) { return .tanyao }
    if SUIT_PREFIXES.contains(where: { suit in reaches { isHonor($0) || $0.hasPrefix(suit) } }) { return .flush }
    let sets = Set(hand).filter { countInHand(hand, $0) >= 2 }.count
    let triplets = Set(hand).filter { countInHand(hand, $0) >= 3 }.count + melds.count
    if !melds.contains(where: { $0.kind == .chi }), sets + melds.count >= 5, 3 - triplets <= distance { return .triplets }
    if SUIT_PREFIXES.contains(where: { suit in reaches(runs: [1, 4, 7].map { run(suit, $0) }) }) { return .straight }
    if (1...7).contains(where: { start in reaches(runs: SUIT_PREFIXES.map { run($0, start) }) }) { return .threeColors }
    return nil
}

// MARK: - Danger

enum SafetyReason: Equatable { case alreadyPassed, deadHonor, honor, suji, edge, live }

/// How risky a discard is against one riichi: 0 cannot lose, 9 is a live middle tile.
func danger(of tile: String, against threat: Threat, seen: [String]) -> (level: Int, reason: SafetyReason) {
    if threat.safe.contains(tile) { return (0, .alreadyPassed) }
    guard let rank = rankOf(tile) else {
        switch countInHand(seen, tile) {
        case 4...: return (1, .deadHonor)
        case 3: return (2, .deadHonor)
        // No run can use an honor, so only a pair or a single-tile wait can win on it.
        case 2: return (4, .honor)
        default: return (6, .honor)
        }
    }
    let suit = tile.prefix(1)
    // A two-sided wait on this tile also waits three ranks away; if those tiles are safe,
    // only the narrower waits can still hit it.
    let partners = [rank - 3, rank + 3].filter { (1...9).contains($0) }
    let covered = partners.filter { threat.safe.contains("\(suit)\($0)") }.count
    if covered == partners.count { return (rank == 1 || rank == 9 ? 2 : 4, .suji) }
    if rank == 1 || rank == 9 { return (5, .edge) }
    if covered > 0 { return (7, .live) }
    return (rank == 2 || rank == 8 ? 7 : (rank == 3 || rank == 7 ? 8 : 9), .live)
}

struct SafeDiscard: Equatable {
    let tile: String
    let level: Int
    let reason: SafetyReason
}

/// The legal discards from safest to riskiest, judged by the most dangerous opponent.
func safestDiscards(_ view: SeatView) -> [SafeDiscard] {
    let seen = view.hand + view.visible + view.melds.flatMap(\.tiles)
    return sortTiles(view.legal).map { tile -> SafeDiscard in
        let worst = view.threats.map { danger(of: tile, against: $0, seen: seen) }.max { $0.level < $1.level } ?? (0, .alreadyPassed)
        return SafeDiscard(tile: tile, level: worst.level, reason: worst.reason)
    }.sorted { $0.level < $1.level }
}

// MARK: - Choosing a discard

struct Recommendation {
    let tile: String
    /// Where the hand stands after this discard. For an open tenpai, `live` counts only the
    /// tiles that really win.
    let advice: DiscardAdvice
    /// Set when the advice is to give up on the hand and discard something safe.
    let fold: SafeDiscard?
    /// The tenpai cannot win by Ron because one of its waits was already discarded.
    let furiten: Bool
}

func recommendDiscard(_ view: SeatView, defend: Bool = true) -> Recommendation? {
    let open = view.melds.contains { !$0.concealed }
    let seen = view.hand + view.visible + view.melds.flatMap(\.tiles)

    struct Candidate { let advice: DiscardAdvice; let furiten: Bool; let score: Int; let keep: Int }
    let candidates: [Candidate] = analyseDiscards(view.hand, view.melds, visible: view.visible)
        .filter { view.legal.contains($0.tile) }
        .map { option in
            var rest = view.hand
            rest.remove(at: rest.firstIndex(of: option.tile)!)
            var advice = option
            var furiten = false
            if option.shanten == 0 {
                furiten = option.improving.contains { $0 == option.tile || view.ownDiscards.contains($0) }
                if open {
                    let winning = option.improving.filter { wait in
                        [WinType.ron, .tsumo].contains {
                            shapeYaku(rest + [wait], view.melds, winTile: wait, winType: $0, seatWind: view.seatWind, roundWind: view.roundWind) != nil
                        }
                    }
                    let live = acceptance(winning, visible: seen)
                    advice = DiscardAdvice(tile: option.tile, shanten: live == 0 ? 1 : 0, improving: winning, live: live)
                }
            } else if open, yakuRoute(rest, view.melds, seatWind: view.seatWind, roundWind: view.roundWind) == nil {
                advice = DiscardAdvice(tile: option.tile, shanten: option.shanten + 1, improving: option.improving, live: option.live)
            }
            return Candidate(advice: advice, furiten: furiten, score: furiten ? advice.live / 3 : advice.live,
                             keep: keepValue(option.tile, view))
        }
    guard let best = candidates.min(by: { a, b in
        if a.advice.shanten != b.advice.shanten { return a.advice.shanten < b.advice.shanten }
        if a.score != b.score { return a.score > b.score }
        return a.keep < b.keep
    }) else { return nil }

    if defend, !view.threats.isEmpty, best.advice.shanten >= 1, let safest = safestDiscards(view).first {
        let risk = view.threats.map { danger(of: best.advice.tile, against: $0, seen: seen).level }.max() ?? 0
        // One step from tenpai is worth a moderate risk; further away never is.
        if best.advice.shanten >= 2 || risk >= 7, safest.level < risk,
           let after = candidates.first(where: { $0.advice.tile == safest.tile }) {
            return Recommendation(tile: safest.tile, advice: after.advice, fold: safest, furiten: after.furiten)
        }
    }
    return Recommendation(tile: best.advice.tile, advice: best.advice, fold: nil, furiten: best.furiten)
}

/// Breaks ties between equally efficient discards: let go of guest winds first, then
/// terminals, and hold on to dora and value honors.
private func keepValue(_ tile: String, _ view: SeatView) -> Int {
    var value = 10 * view.dora.filter { $0 == tile }.count
    if isHonor(tile) {
        value += isYakuhaiTile(tile, view.seatWind, view.roundWind) ? 2 : 0
    } else {
        value += isTerminal(tile) ? 1 : 3
    }
    return value
}

// MARK: - Calls

struct CallAdvice: Equatable {
    let response: ReactionResponse
    let before: Int
    let after: Int
    let route: YakuRoute?
    /// Worth calling: the hand gets closer and still has a yaku to win with.
    var recommended: Bool { response != .pass && after < before && route != nil }
}

/// The best chi or pon on offer. Open kans are never suggested: they reveal a new dora for
/// everyone and do not bring the hand any closer.
func adviseCall(_ view: SeatView, tile: String, options: ReactionOptions) -> CallAdvice {
    let before = Shanten.of(view.hand, melds: view.melds.count)
    var calls: [(ReactionResponse, MeldKind, [String])] = options.chi.map { (.chi($0[0], $0[1]), .chi, $0) }
    if options.pon { calls.append((.pon, .pon, [tile, tile])) }

    var best = CallAdvice(response: .pass, before: before, after: before, route: nil)
    for (response, kind, used) in calls {
        var after = view
        // The claimed tile moves from the river into the meld.
        if let i = after.visible.firstIndex(of: tile) { after.visible.remove(at: i) }
        for t in used { if let i = after.hand.firstIndex(of: t) { after.hand.remove(at: i) } }
        after.melds.append(Meld(kind: kind, tiles: sortTiles(used + [tile]), concealed: false))
        after.legal = Array(Set(after.hand))
        guard let next = recommendDiscard(after, defend: false) else { continue }
        var rest = after.hand
        rest.remove(at: rest.firstIndex(of: next.tile)!)
        var route = yakuRoute(rest, after.melds, seatWind: view.seatWind, roundWind: view.roundWind)
        if next.advice.shanten == 0 {
            // In tenpai the yaku is a fact, not a plan: name the one the winning tiles give.
            route = next.advice.improving.lazy.compactMap { wait in
                shapeYaku(rest + [wait], after.melds, winTile: wait, winType: .ron, seatWind: view.seatWind, roundWind: view.roundWind)
            }.first.map(YakuRoute.ready) ?? route
        }
        let advice = CallAdvice(response: response, before: before, after: next.advice.shanten, route: route)
        if best.response == .pass || (advice.recommended ? 0 : 1, advice.after) < (best.recommended ? 0 : 1, best.after) {
            best = advice
        }
    }
    return best
}
