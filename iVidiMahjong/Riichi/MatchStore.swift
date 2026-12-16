import Foundation

/// A hand in progress, exactly as the engine holds it.
struct EngineSnapshot: Codable {
    struct Discard: Codable { let seat: Int; let tile: String }

    let liveWall: [String]
    let deadWall: [String]
    let dealerSeat: Int
    let roundWind: String
    let doraRevealedCount: Int
    let kanCount: Int
    let seats: [RiichiSeat]
    let currentSeat: Int
    let phase: EnginePhase
    let lastDiscard: Discard?
    let turnDrawnTile: String?
    let isRinshanDraw: Bool
    let anyCall: Bool
    let replacementDrawCount: Int

    init(_ engine: RiichiEngine) {
        liveWall = engine.liveWall
        deadWall = engine.deadWall
        dealerSeat = engine.dealerSeat
        roundWind = engine.roundWind
        doraRevealedCount = engine.doraRevealedCount
        kanCount = engine.kanCount
        seats = engine.seats
        currentSeat = engine.currentSeat
        phase = engine.phase
        lastDiscard = engine.lastDiscard.map { Discard(seat: $0.seat, tile: $0.tile) }
        turnDrawnTile = engine.turnDrawnTile
        isRinshanDraw = engine.isRinshanDraw
        anyCall = engine.anyCall
        replacementDrawCount = engine.replacementDrawCount
    }

    /// A damaged save must never reach the engine: every tile is accounted for, every hand
    /// has the right size and every index is in range.
    var isValid: Bool {
        guard seats.count == 4, seats.enumerated().allSatisfy({ $0 == $1.seatIndex }),
              Set(seats.map(\.wind)) == ["wE", "wS", "wW", "wN"], ["wE", "wS", "wW", "wN"].contains(roundWind),
              (0..<4).contains(dealerSeat), (0..<4).contains(currentSeat), phase != .ended,
              deadWall.count == 14, (0...4).contains(kanCount), doraRevealedCount == kanCount + 1,
              (0...kanCount).contains(replacementDrawCount) else { return false }

        let onTable = seats.flatMap { $0.hand + $0.discards + $0.melds.flatMap(\.tiles) }
        let all = liveWall + deadWall + onTable
        guard all.count == 136, all.allSatisfy({ Shanten.indexOf[$0] != nil }),
              Shanten.counts(all).allSatisfy({ $0 == 4 }) else { return false }

        for seat in seats {
            let holdsExtra = phase == .discard && seat.seatIndex == currentSeat
            guard seat.melds.count <= 4, seat.hand.count + 3 * seat.melds.count == (holdsExtra ? 14 : 13),
                  seat.melds.allSatisfy({ $0.tiles.count == ($0.kind == .kan ? 4 : 3) }),
                  seat.discardHistory.allSatisfy({ Shanten.indexOf[$0] != nil }),
                  abs(seat.points) < 1_000_000 else { return false }
        }
        if phase == .discard, let turnDrawnTile, !seats[currentSeat].hand.contains(turnDrawnTile) { return false }
        if phase == .reaction {
            guard let lastDiscard, (0..<4).contains(lastDiscard.seat), lastDiscard.seat == currentSeat,
                  seats[lastDiscard.seat].discards.last == lastDiscard.tile else { return false }
        }
        return true
    }
}

/// A whole match: the score plus the hand being played, or nil between hands.
struct MatchSnapshot: Codable {
    let isHuman: [Bool]
    let botLevel: BotLevel
    let points: [Int]
    let riichiSticksOnTable: Int
    let honba: Int
    let roundWind: String
    let handNumber: Int
    let dealerSeat: Int
    let hand: EngineSnapshot?
    /// Every hand has been played and only the final standings are left to show.
    var finished: Bool? = nil

    var isValid: Bool {
        isHuman.count == 4 && points.count == 4 && points.allSatisfy { abs($0) < 1_000_000 }
            && (0...1000).contains(riichiSticksOnTable) && (0...1000).contains(honba) && (1...4).contains(handNumber)
            && (0..<4).contains(dealerSeat) && ["wE", "wS", "wW", "wN"].contains(roundWind)
            && (hand.map { $0.isValid && $0.dealerSeat == dealerSeat } ?? true)
    }
}

/// Keeps the Riichi match in progress on this device, so leaving the table or closing the
/// app never loses it.
struct MatchStore {
    static let standard = MatchStore(defaults: .standard)
    let defaults: UserDefaults
    private let key = "ividimahjong-riichi-match"

    init(defaults: UserDefaults) { self.defaults = defaults }

    func save(_ snapshot: MatchSnapshot) {
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: key)
    }

    func load() -> MatchSnapshot? {
        guard let data = defaults.data(forKey: key),
              let snapshot = try? JSONDecoder().decode(MatchSnapshot.self, from: data), snapshot.isValid else { return nil }
        return snapshot
    }

    func clear() { defaults.removeObject(forKey: key) }
}
