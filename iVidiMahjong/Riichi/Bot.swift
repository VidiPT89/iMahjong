import Foundation

/// Bot decisions at the Riichi table. Every function is pure (game state in, decision out)
/// and a bot only uses what its seat can see.

enum BotLevel: String, CaseIterable, Codable {
    /// Keeps tiles that look useful, never counts and never defends.
    case easy
    /// Plays every hand as efficiently as possible, but ignores the other players.
    case normal
    /// Plays like the coach: efficient, and folds against a riichi when its hand is far.
    case hard
}

/// Rough "how useful is this tile to keep" score: pairs/proto-sequences score high,
/// isolated honors/terminals score low. The easy bots discard the lowest.
func tileUsefulness(_ hand: [String], _ tile: String) -> Int {
    let rank = rankOf(tile)
    var score = 0
    let sameCount = hand.filter { $0 == tile }.count
    score += (sameCount - 1) * 4 // pairs/triplets already forming

    if let rank {
        let prefix = String(tile.first!)
        for d in [-2, -1, 1, 2] {
            let r = rank + d
            if r < 1 || r > 9 { continue }
            if hand.contains("\(prefix)\(r)") { score += abs(d) == 1 ? 3 : 1 }
        }
    } else {
        // honors are only useful in pairs/triplets, already counted above
        score -= 1
    }

    if isTerminalOrHonor(tile) && sameCount == 1 { score -= 1 }
    return score
}

func chooseBotDiscard(_ game: RiichiEngine, _ level: BotLevel) -> String? {
    let legal = game.legalDiscards()
    let hand = game.activeSeat().hand
    guard legal.count > 1 else { return legal.first }
    if level != .easy, let pick = recommendDiscard(game.view(for: game.currentSeat), defend: level == .hard) {
        return pick.tile
    }
    return legal.min { tileUsefulness(hand, $0) < tileUsefulness(hand, $1) }
}

/// Decides a bot's reaction to a discard given the engine-provided options.
func chooseBotReaction(_ game: RiichiEngine, _ seatIndex: Int, _ options: ReactionOptions, _ level: BotLevel) -> ReactionResponse {
    if options.ron { return .ron }
    guard options.pon || !options.chi.isEmpty, let tile = game.lastDiscard?.tile else { return .pass }
    let view = game.view(for: seatIndex)

    if level == .easy {
        if options.pon && isYakuhaiTile(tile, view.seatWind, view.roundWind) { return .pon }
        // Already open — keep leaning into an open hand.
        if let pair = options.chi.first, !view.melds.isEmpty { return .chi(pair[0], pair[1]) }
        return .pass
    }

    let advice = adviseCall(view, tile: tile, options: options)
    guard advice.recommended else { return .pass }
    // Opening the hand gives up safe tiles; against a riichi only do it to reach tenpai.
    if level == .hard && !view.threats.isEmpty && advice.after > 0 { return .pass }
    return advice.response
}

func chooseBotRiichi(_ game: RiichiEngine, _ seatIndex: Int, _ level: BotLevel) -> Bool {
    guard game.canDeclareRiichi(seatIndex) else { return false }
    if level == .easy { return true }
    var view = game.view(for: seatIndex)
    view.legal = game.riichiDiscards(seatIndex)
    return (recommendDiscard(view, defend: false)?.advice.live ?? 0) > 0
}

/// A concealed kan is only worth it when it does not push the hand further from winning.
func chooseBotAnkan(_ game: RiichiEngine, _ seatIndex: Int, _ level: BotLevel) -> String? {
    let seat = game.seat(seatIndex)
    return game.canAnkan(seatIndex).first { tile in
        if level == .easy { return true }
        if level == .hard && !game.view(for: seatIndex).threats.isEmpty { return false }
        return Shanten.of(seat.hand.filter { $0 != tile }, melds: seat.melds.count + 1)
            <= Shanten.of(seat.hand, melds: seat.melds.count)
    }
}
