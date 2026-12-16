import Foundation
import Combine

/// Orchestrates a full local match (bots + humans on one device): chains RiichiEngine
/// hands together with dealer rotation and running points, and drives bot turns
/// automatically. SwiftUI views observe this ObservableObject and call the human*
/// methods in response to taps.
///
/// Scope simplification: plays a single East round (4 hands, one dealer turn each) — a
/// common casual "tonpuusen" format — rather than a full East+South hanchan.

private let BOT_DELAY: TimeInterval = 0.55

enum MatchEvent {
    case handStart
    case drawn(seat: Int, rinshan: Bool)
    case awaitHumanDiscard
    case awaitHumanReaction(seatIndex: Int, opts: ReactionOptions)
    case discarded(seat: Int, tile: String)
    case called(kind: String, seat: Int)
    case riichi(seat: Int)
    case kan(seat: Int)
    case handEnd(result: HandResult)
    case matchEnd
}

final class LocalMatch: ObservableObject {
    let isHuman: [Bool]
    let botLevel: BotLevel
    private let store: MatchStore?
    @Published private(set) var engine: RiichiEngine!
    @Published private(set) var points: [Int] = [25000, 25000, 25000, 25000]
    @Published private(set) var riichiSticksOnTable = 0
    /// Repeat counter: grows when the dealer stays or nobody wins, and makes the next win worth more.
    @Published private(set) var honba = 0
    /// What the hand that just ended gave or took from each seat, riichi bets included.
    private(set) var pointChanges = [0, 0, 0, 0]
    @Published private(set) var matchOver = false
    @Published private(set) var pendingHumanSeats: [Int] = []
    @Published private(set) var awaitingHumanReaction = false
    @Published var lastEvent: MatchEvent?

    private(set) var roundWind = "wE"
    private(set) var handNumber = 1
    private(set) var dealerSeat = 0

    private var pendingReactionResponses: [Int: ReactionResponse] = [:]
    private var gen = 0
    private var handSettled = false
    private var onlyStandingsLeft = false
    private var lastProgressAt = Date()
    private var watchdog: Timer?

    /// With a `store`, the match is saved after every step and cleared when it ends.
    init(isHuman: [Bool], botLevel: BotLevel = .normal, store: MatchStore? = nil) {
        self.isHuman = isHuman
        self.botLevel = botLevel
        self.store = store
        // Deliberately NOT calling startHand() here: the caller starts the first hand
        // right after construction, once it holds a reference to the match.
        startWatchdog()
    }

    /// Rebuilds a saved match. Like `init(isHuman:)` it stays idle until `resume()`.
    init(restoring save: MatchSnapshot, store: MatchStore? = nil) {
        isHuman = save.isHuman
        botLevel = save.botLevel
        self.store = store
        points = save.points
        riichiSticksOnTable = save.riichiSticksOnTable
        honba = save.honba
        roundWind = save.roundWind
        handNumber = save.handNumber
        dealerSeat = save.dealerSeat
        onlyStandingsLeft = save.finished == true
        engine = save.hand.map { RiichiEngine(restoring: $0) }
            ?? RiichiEngine(dealerSeat: save.dealerSeat, roundWind: save.roundWind, points: save.points)
        startWatchdog()
    }

    private func startWatchdog() {
        watchdog = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.watchdogTick()
        }
    }

    /// Carries on from wherever a restored match was left.
    func resume() {
        if onlyStandingsLeft { return endMatch() }
        emit(.handStart)
        tick()
    }

    func makeSnapshot() -> MatchSnapshot? {
        guard let engine, !matchOver else { return nil }
        guard engine.phase == .ended else {
            return snapshot(dealer: dealerSeat, number: handNumber, honba: honba, hand: EngineSnapshot(engine))
        }
        // Between hands only the score matters: pick up again at the next deal.
        guard handSettled else { return nil }
        guard let next = nextDeal() else {
            var save = snapshot(dealer: dealerSeat, number: handNumber, honba: 0, hand: nil)
            save.finished = true
            return save
        }
        return snapshot(dealer: next.dealer, number: next.number, honba: next.honba, hand: nil)
    }

    private func snapshot(dealer: Int, number: Int, honba: Int, hand: EngineSnapshot?) -> MatchSnapshot {
        MatchSnapshot(isHuman: isHuman, botLevel: botLevel, points: points, riichiSticksOnTable: riichiSticksOnTable, honba: honba,
                      roundWind: roundWind, handNumber: number, dealerSeat: dealer, hand: hand)
    }

    deinit { stop() }

    private func watchdogTick() {
        guard !matchOver, let g = engine else { return }
        guard Date().timeIntervalSince(lastProgressAt) >= 2.5 else { return }
        if g.phase == .ended { return }
        if currentSeatIsHuman() && (g.phase == .draw || g.phase == .discard) { return }
        if awaitingHumanReaction { return }
        gen += 1
        lastProgressAt = Date()
        if g.phase == .reaction { resolveReactionPhase() } else { tick() }
    }

    private func emit(_ event: MatchEvent) {
        lastProgressAt = Date()
        objectWillChange.send()
        lastEvent = event
        guard let store else { return }
        if let save = makeSnapshot() { store.save(save) } else { store.clear() }
    }

    /// Schedules fn after delay, tagged with the current generation — if the watchdog
    /// invalidates that generation before it fires, it's a no-op.
    private func scheduleAfter(_ delay: TimeInterval, _ fn: @escaping () -> Void) {
        let g = gen
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.gen == g else { return }
            fn()
        }
    }

    func startHand() {
        gen += 1
        handSettled = false
        pendingHumanSeats = []
        pendingReactionResponses = [:]
        awaitingHumanReaction = false
        engine = RiichiEngine(
            dealerSeat: dealerSeat,
            roundWind: roundWind,
            points: points
        )
        emit(.handStart)
        tick()
    }

    func currentSeatIsHuman() -> Bool { isHuman[engine.currentSeat] }

    /// Advances the state machine until it needs human input or the hand ends.
    private func tick() {
        let g = engine!
        if g.phase == .ended { finishHand(); return }

        if g.phase == .draw {
            let wasHuman = currentSeatIsHuman()
            let outcome = g.draw()
            if case .exhaustive = outcome { finishHand(); return }
            if case .drawn(let seat, _, let rinshan) = outcome {
                emit(.drawn(seat: seat, rinshan: rinshan))
            }

            if wasHuman {
                emit(.awaitHumanDiscard)
                return
            }
            scheduleAfter(BOT_DELAY) { [weak self] in self?.runBotTurn() }
            return
        }

        if g.phase == .reaction {
            resolveReactionPhase()
            return
        }

        if g.phase == .discard {
            // Reached right after a pon/chi call (not a draw) — the caller still owes
            // an immediate discard.
            if currentSeatIsHuman() { emit(.awaitHumanDiscard); return }
            scheduleAfter(BOT_DELAY) { [weak self] in self?.runBotTurn() }
        }
    }

    private func runBotTurn() {
        let g = engine!
        if g.canDeclareTsumo() {
            g.declareTsumo()
            finishHand()
            return
        }
        if let ankanType = chooseBotAnkan(g, g.currentSeat, botLevel) {
            g.callAnkan(g.currentSeat, ankanType)
            emit(.kan(seat: g.currentSeat))
            scheduleAfter(BOT_DELAY) { [weak self] in self?.tick() }
            return
        }
        if chooseBotRiichi(g, g.currentSeat, botLevel) {
            g.declareRiichi(g.currentSeat)
            emit(.riichi(seat: g.currentSeat))
        }
        guard let tile = chooseBotDiscard(g, botLevel) else { return }
        g.discard(tile)
        emit(.discarded(seat: g.lastDiscard!.seat, tile: tile))
        scheduleAfter(BOT_DELAY) { [weak self] in self?.tick() }
    }

    private func resolveReactionPhase() {
        let g = engine!
        let summary = g.getReactionSummary()
        var responses: [Int: ReactionResponse] = [:]
        // Multiple human seats can simultaneously have a valid reaction (e.g. double
        // ron) — all must be asked, not just one.
        var humanPending: [(seatIndex: Int, opts: ReactionOptions)] = []

        for seatIndex in summary.keys.sorted() {
            let opts = summary[seatIndex]!
            if isHuman[seatIndex] {
                let hasAny = opts.ron || opts.pon || opts.kan || !opts.chi.isEmpty
                if hasAny { humanPending.append((seatIndex, opts)); continue }
                responses[seatIndex] = .pass
                continue
            }
            responses[seatIndex] = chooseBotReaction(g, seatIndex, opts, botLevel)
        }

        if !humanPending.isEmpty {
            pendingReactionResponses = responses
            pendingHumanSeats = humanPending.map { $0.seatIndex }
            awaitingHumanReaction = true
            for h in humanPending { emit(.awaitHumanReaction(seatIndex: h.seatIndex, opts: h.opts)) }
            return
        }

        applyReactions(responses)
    }

    private func applyReactions(_ responses: [Int: ReactionResponse]) {
        let g = engine!
        let r = g.resolveReactions(responses)
        switch r {
        case .ron:
            finishHand()
        case .called(let kind, let seat):
            emit(.called(kind: kind, seat: seat))
            scheduleAfter(BOT_DELAY) { [weak self] in self?.tick() }
        case .advance:
            scheduleAfter(0.08) { [weak self] in self?.tick() }
        }
    }

    // MARK: - Human actions (called by the UI)

    func humanDiscard(_ tile: String) {
        guard engine.phase == .discard, currentSeatIsHuman(), engine.legalDiscards().contains(tile) else { return }
        let g = engine!
        g.discard(tile)
        emit(.discarded(seat: g.lastDiscard!.seat, tile: tile))
        scheduleAfter(0.08) { [weak self] in self?.tick() }
    }

    func humanDeclareTsumo() {
        guard currentSeatIsHuman(), engine.declareTsumo() != nil else { return }
        finishHand()
    }

    func humanDeclareRiichi() {
        guard currentSeatIsHuman(), engine.declareRiichi(engine.currentSeat) else { return }
        emit(.riichi(seat: engine.currentSeat))
    }

    func humanAnkan(_ type: String) {
        guard currentSeatIsHuman(), engine.callAnkan(engine.currentSeat, type) != nil else { return }
        emit(.kan(seat: engine.currentSeat))
        scheduleAfter(BOT_DELAY) { [weak self] in self?.tick() }
    }

    func humanReact(_ seatIndex: Int, _ action: ReactionResponse) {
        guard pendingHumanSeats.contains(seatIndex) else { return }
        pendingReactionResponses[seatIndex] = action
        pendingHumanSeats.removeAll { $0 == seatIndex }
        if !pendingHumanSeats.isEmpty { return } // still waiting on other human seats

        let responses = pendingReactionResponses
        pendingReactionResponses = [:]
        awaitingHumanReaction = false
        applyReactions(responses)
    }

    // MARK: - Hand / match lifecycle

    private func finishHand() {
        guard !handSettled, let result = engine?.result else { return }
        handSettled = true
        gen += 1
        applyResultToPoints(result)
        emit(.handEnd(result: result))
    }

    /// The engine's own seat.points are the live source of truth during a hand (riichi-
    /// stick deductions already happened there via declareRiichi). Apply win/loss
    /// payments onto that same array, then copy the final values back into `points`.
    private func applyResultToPoints(_ result: HandResult) {
        let g = engine!
        var seatPoints = g.seats.map { $0.points }
        riichiSticksOnTable += g.seats.filter(\.riichi).count

        switch result.kind {
        case .tsumo:
            let winnerSeat = result.tsumoSeat!
            let win = result.tsumoWin!
            let isDealerWin = winnerSeat == g.dealerSeat
            for i in 0..<4 {
                if i == winnerSeat { continue }
                let pay: Int
                if isDealerWin {
                    pay = win.payments.fromEachNonDealer ?? 0
                } else {
                    pay = i == g.dealerSeat ? (win.payments.fromDealer ?? 0) : (win.payments.fromEachNonDealer ?? 0)
                }
                seatPoints[i] -= pay + honba * 100
                seatPoints[winnerSeat] += pay + honba * 100
            }
            seatPoints[winnerSeat] += riichiSticksOnTable * 1000
            riichiSticksOnTable = 0
        case .ron:
            for w in result.ronWinners {
                seatPoints[result.ronDiscarder!] -= w.win.total
                seatPoints[w.seat] += w.win.total
            }
            // Sticks and honba go to the winner closest in turn to the discarder.
            if let first = result.ronWinners.first {
                seatPoints[result.ronDiscarder!] -= honba * 300
                seatPoints[first.seat] += honba * 300 + riichiSticksOnTable * 1000
                riichiSticksOnTable = 0
            }
        case .exhaustive:
            for (i, amount) in result.exhaustivePayments { seatPoints[i] += amount }
            // riichi sticks placed this hand (if any) carry over to the next hand's pot
        }

        for i in 0..<4 { g.seats[i].points = seatPoints[i] }
        pointChanges = zip(seatPoints, points).map { $0 - $1 }
        points = seatPoints
    }

    func advanceToNextHand() {
        guard handSettled, !matchOver else { return }
        guard let next = nextDeal() else { return endMatch() }
        dealerSeat = next.dealer
        handNumber = next.number
        honba = next.honba
        startHand()
    }

    private func endMatch() {
        // Riichi sticks nobody collected go to the winner of the match.
        if let first = points.indices.max(by: { points[$0] < points[$1] || (points[$0] == points[$1] && $0 > $1) }) {
            points[first] += riichiSticksOnTable * 1000
            riichiSticksOnTable = 0
        }
        matchOver = true
        stop()
        emit(.matchEnd)
    }

    /// The finished hand was the last one: only the standings are left.
    var isLastHand: Bool { handSettled && nextDeal() == nil }

    /// Who deals next once the current hand is settled, or nil when the match is over.
    private func nextDeal() -> (dealer: Int, number: Int, honba: Int)? {
        guard let result = engine?.result else { return nil }
        let dealerStays: Bool
        switch result.kind {
        case .tsumo: dealerStays = result.tsumoSeat == dealerSeat
        case .ron: dealerStays = result.ronWinners.contains { $0.seat == dealerSeat }
        case .exhaustive: dealerStays = result.dealerTenpai
        }
        if dealerStays { return (dealerSeat, handNumber, honba + 1) }
        return handNumber < 4 ? ((dealerSeat + 1) % 4, handNumber + 1, result.kind == .exhaustive ? honba + 1 : 0) : nil
    }

    /// Clears the watchdog timer and invalidates any pending scheduled action (via the
    /// generation counter), so the match stops auto-advancing. Call when a match ends
    /// normally or the view is dismissed early.
    func stop() {
        watchdog?.invalidate()
        watchdog = nil
        gen += 1
    }
}
