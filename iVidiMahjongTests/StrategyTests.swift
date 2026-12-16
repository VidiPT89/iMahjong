import XCTest
@testable import iVidiMahjong

final class StrategyTests: XCTestCase {
    private func randomTiles(_ count: Int, _ rng: inout SeededGenerator) -> [String] {
        Array(STANDARD_TYPE_IDS.flatMap { Array(repeating: $0, count: 4) }.shuffled(using: &rng).prefix(count))
    }

    func testKnownShantenNumbers() {
        XCTAssertEqual(Shanten.of(["m1", "m2", "m3", "p4", "p5", "p6", "s7", "s8", "s9", "wE", "wE", "s4", "s5", "s6"]), -1)
        XCTAssertEqual(Shanten.of(["m1", "m2", "m3", "p4", "p5", "p6", "s7", "s8", "s9", "wE", "wE", "s4", "s5"]), 0)
        XCTAssertEqual(Shanten.of(["m1", "m2", "m3", "p4", "p5", "p6", "s7", "s8", "wE", "wE", "s4", "s5", "wN"]), 1)
        // Thirteen orphans with every kind, and six pairs.
        XCTAssertEqual(Shanten.of(["m1", "m9", "p1", "p9", "s1", "s9", "wE", "wS", "wW", "wN", "dR", "dG", "dW"]), 0)
        XCTAssertEqual(Shanten.of(["m1", "m1", "m4", "m4", "p2", "p2", "p8", "p8", "s5", "s5", "wE", "wE", "dR"]), 0)
        // The worst hand there is.
        XCTAssertEqual(Shanten.of(["m1", "m4", "m7", "p2", "p5", "p8", "s3", "s6", "s9", "wE", "wS", "wW", "wN"]), 6)
        // One called group leaves ten tiles in hand.
        XCTAssertEqual(Shanten.of(["p4", "p5", "p6", "s7", "s8", "s9", "wE", "wE", "s4", "s5"], melds: 1), 0)
    }

    /// The fast shanten must agree with the reference win check in both directions.
    func testShantenAgreesWithTheWinCheck() {
        var rng = SeededGenerator(seed: 3)
        for round in 0..<150 {
            var hand = randomCompleteHand(suits: round % 3 == 0 ? ["s"] : SUIT_PREFIXES, honors: round % 2 == 0, using: &rng)
            XCTAssertEqual(Shanten.of(hand), -1, "\(hand)")
            hand.remove(at: Int.random(in: 0..<14, using: &rng))
            XCTAssertEqual(Shanten.of(hand), 0, "\(hand)")
            let slow = STANDARD_TYPE_IDS.filter { checkWin(hand + [$0], []).win }
            XCTAssertEqual(Set(winningTiles(hand)), Set(slow), "\(hand)")
        }
        for _ in 0..<60 {
            let hand = randomTiles(13, &rng)
            let slow = STANDARD_TYPE_IDS.filter { checkWin(hand + [$0], []).win }
            XCTAssertEqual(Set(winningTiles(hand)), Set(slow), "\(hand)")
        }
    }

    func testDrawingChangesShantenByAtMostOne() {
        var rng = SeededGenerator(seed: 5)
        for _ in 0..<150 {
            let tiles = randomTiles(14, &rng)
            let before = Shanten.of(Array(tiles.dropLast()))
            let after = Shanten.of(tiles)
            XCTAssertTrue(after == before || after == before - 1, "\(tiles): \(before) → \(after)")
        }
    }

    func testEfficiencyKeepsTheHandMovingBeforeTenpai() {
        // 1-shanten: the lone north wind is the only tile that does nothing.
        let hand = sortTiles(["m1", "m2", "m3", "p4", "p5", "p6", "s7", "s8", "wE", "wE", "s4", "s5", "m7", "wN"])
        let best = mostEfficient(analyseDiscards(hand))
        XCTAssertEqual(best.first?.shanten, 1)
        XCTAssertTrue(best.map(\.tile).contains("wN"))
        XCTAssertTrue(best[0].improving.contains("s3"))
    }

    // MARK: - Yaku, calls and defence

    private func view(_ hand: [String], melds: [Meld] = [], threats: [Threat] = [], discards: [String] = []) -> SeatView {
        SeatView(hand: hand, melds: melds, seatWind: "wS", roundWind: "wE", ownDiscards: discards, visible: discards,
                 dora: [], threats: threats, legal: Array(Set(hand)).sorted())
    }

    func testOpenTenpaiCountsOnlyTilesThatCanWin() throws {
        // Open 789m: 3s would complete a hand with no yaku at all, so this is no real tenpai.
        let chi = Meld(kind: .chi, tiles: ["m7", "m8", "m9"], concealed: false)
        let pick = try XCTUnwrap(recommendDiscard(view(["m2", "m3", "m4", "p4", "p5", "p6", "wW", "wW", "s4", "s5", "dR"], melds: [chi])))
        XCTAssertGreaterThan(pick.advice.shanten, 0)
        // The same shape with a red dragon triplet called wins on 3s and 6s.
        let pon = Meld(kind: .pon, tiles: ["dR", "dR", "dR"], concealed: false)
        let good = try XCTUnwrap(recommendDiscard(view(["m2", "m3", "m4", "p4", "p5", "p6", "wW", "wW", "s4", "s5", "wN"], melds: [pon])))
        XCTAssertEqual(good.tile, "wN")
        XCTAssertEqual(good.advice.improving, ["s3", "s6"])
        XCTAssertEqual(good.advice.live, 8)
    }

    func testCoachFlagsFuritenBeforeTheDiscard() throws {
        let hand = ["m1", "m2", "m3", "p4", "p5", "p6", "s7", "s8", "s9", "wE", "wE", "s4", "s5", "wN"]
        XCTAssertTrue(try XCTUnwrap(recommendDiscard(view(hand, discards: ["s3"]))).furiten)
        XCTAssertFalse(try XCTUnwrap(recommendDiscard(view(hand, discards: ["s1"]))).furiten)
    }

    func testFarHandFoldsAgainstRiichi() throws {
        let hand = ["m1", "m4", "m7", "p2", "p5", "p8", "s3", "s6", "s9", "wE", "wS", "wW", "wN", "m5"]
        let threat = Threat(seat: 2, safe: ["m5"])
        let pick = try XCTUnwrap(recommendDiscard(view(hand, threats: [threat])))
        XCTAssertEqual(pick.tile, "m5")
        XCTAssertEqual(pick.fold?.reason, .alreadyPassed)
        XCTAssertNil(try XCTUnwrap(recommendDiscard(view(hand, threats: [threat]), defend: false)).fold)
    }

    func testDangerOrder() {
        let threat = Threat(seat: 1, safe: ["p4", "m1", "m7"])
        func level(_ tile: String, seen: [String] = []) -> Int { danger(of: tile, against: threat, seen: seen).level }
        XCTAssertEqual(level("p4"), 0)
        XCTAssertEqual(danger(of: "p1", against: threat, seen: []).reason, .suji)
        XCTAssertEqual(danger(of: "m4", against: threat, seen: []).reason, .suji)
        XCTAssertEqual(danger(of: "p7", against: threat, seen: []).reason, .suji)
        XCTAssertLessThan(level("p1"), level("p9"))
        XCTAssertLessThan(level("p9"), level("s5"))
        XCTAssertLessThan(level("wN", seen: ["wN", "wN", "wN"]), level("wN", seen: ["wN"]))
    }

    func testCallsNeedAYaku() {
        // Value dragon pair: calling it brings a yaku and a step.
        let dragons = ["dR", "dR", "m2", "m3", "m4", "p4", "p5", "s7", "s8", "wW", "wW", "m9", "p1"]
        let pon = adviseCall(view(dragons), tile: "dR", options: ReactionOptions(pon: true))
        XCTAssertEqual(pon.response, .pon)
        XCTAssertEqual(pon.route, .yakuhai)
        XCTAssertTrue(pon.recommended)
        // A chi with terminals and mixed suits leads nowhere.
        let mixed = ["m7", "m8", "p1", "p2", "p3", "s7", "s8", "s9", "wW", "wW", "m1", "p9", "s1"]
        XCTAssertFalse(adviseCall(view(mixed), tile: "m9", options: ReactionOptions(chi: [["m7", "m8"]])).recommended)
    }

    func testCallThatReachesACertainYakuIsRecommended() {
        let straight = ["m1", "m2", "m3", "m4", "m5", "m6", "m7", "m8", "p5", "p5", "p2", "p3", "s9"]
        let chi = adviseCall(view(straight), tile: "m9", options: ReactionOptions(chi: [["m7", "m8"]]))
        XCTAssertEqual(chi.after, 0)
        XCTAssertEqual(chi.route, .ready("Ittsu"))
        XCTAssertTrue(chi.recommended)
        let colors = ["m1", "m2", "m3", "p1", "p2", "p3", "s1", "s2", "p7", "p8", "wN", "wN", "m9"]
        let sanshoku = adviseCall(view(colors), tile: "s3", options: ReactionOptions(chi: [["s1", "s2"]]))
        XCTAssertEqual(sanshoku.route, .ready("Sanshoku Doujun"))
        XCTAssertTrue(sanshoku.recommended)
    }

    func testFinishedTerminalGroupsAreNotTanyao() {
        let hand = ["m1", "m2", "m3", "p7", "p8", "p9", "s5", "s5", "m6", "m7", "s3", "p4", "s7"]
        XCTAssertFalse(adviseCall(view(hand), tile: "s5", options: ReactionOptions(pon: true)).recommended)
        // Loose terminals are simply thrown away, so tanyao still stands.
        let loose = ["m2", "m3", "m4", "p6", "p7", "p8", "s5", "s5", "m6", "m7", "s3", "wN", "p1"]
        let pon = adviseCall(view(loose), tile: "s5", options: ReactionOptions(pon: true))
        XCTAssertEqual(pon.route, .tanyao)
    }

    func testRoutesBeforeTenpai() {
        let chi = Meld(kind: .chi, tiles: ["m1", "m2", "m3"], concealed: false)
        XCTAssertEqual(yakuRoute(["m4", "m5", "m6", "m7", "m8", "p2", "p5", "s1", "s9", "wN"], [chi], seatWind: "wE", roundWind: "wE"), .straight)
        XCTAssertEqual(yakuRoute(["p1", "p2", "p3", "s1", "s2", "p8", "p5", "s6", "s9", "wN"], [chi], seatWind: "wE", roundWind: "wE"), .threeColors)
    }

    // MARK: - Engine rules

    func testRiichiStickReturnsWhenTheDeclarationTileDealsIn() {
        let game = RiichiEngine()
        game.seats[0].hand = ["m1", "m2", "m3", "p1", "p2", "p3", "s1", "s2", "s3", "wE", "wE", "wE", "dR", "m4"]
        game.seats[1].hand = ["m2", "m3", "p1", "p2", "p3", "s1", "s2", "s3", "dG", "dG", "dG", "wN", "wN"]
        game.turnDrawnTile = "m4"
        game.phase = .discard
        XCTAssertTrue(game.declareRiichi(0))
        game.discard("m4")
        guard case .ron = game.resolveReactions([1: .ron]) else { return XCTFail("expected ron") }
        XCTAssertEqual(game.seats[0].points, 25000)
        XCTAssertFalse(game.seats[0].riichi)
    }

    func testTilesThatPassARiichiBecomeSafe() {
        let game = RiichiEngine()
        game.seats[2].riichi = true
        _ = game.draw()
        let tile = game.seats[0].hand.first { candidate in !checkWin(game.seats[2].hand + [candidate], []).win }!
        game.discard(tile)
        _ = game.resolveReactions([:])
        XCTAssertTrue(game.view(for: 0).threats.first { $0.seat == 2 }!.safe.contains(tile))
    }

    // MARK: - Bots

    /// Plays one hand with a level per seat; returns the finished engine.
    static func playHand(dealer: Int, levels: [BotLevel], wall: DealtWall? = nil, onStep: (RiichiEngine) -> Void = { _ in }) -> RiichiEngine {
        let game = RiichiEngine(dealerSeat: dealer, wall: wall)
        var steps = 0
        while game.phase != .ended, steps < 2000 {
            steps += 1
            onStep(game)
            let seat = game.currentSeat
            switch game.phase {
            case .ended: break
            case .draw: _ = game.draw()
            case .discard:
                if game.canDeclareTsumo() { game.declareTsumo(); continue }
                if let kan = chooseBotAnkan(game, seat, levels[seat]) { game.callAnkan(seat, kan); continue }
                if chooseBotRiichi(game, seat, levels[seat]) { game.declareRiichi(seat) }
                game.discard(chooseBotDiscard(game, levels[seat])!)
            case .reaction:
                var responses: [Int: ReactionResponse] = [:]
                for (i, options) in game.getReactionSummary() { responses[i] = chooseBotReaction(game, i, options, levels[i]) }
                _ = game.resolveReactions(responses)
            }
        }
        return game
    }

    func testBotsFinishHandsAndStrongerOnesWinMore() {
        var wins = [0, 0], dealIns = [0, 0]
        var rng = SeededGenerator(seed: 2026)
        for hand in 0..<160 {
            let game = Self.playHand(dealer: hand % 4, levels: [.easy, .hard, .easy, .hard], wall: dealWall(using: &rng))
            XCTAssertEqual(game.phase, .ended)
            let winners = game.result?.tsumoSeat.map { [$0] } ?? game.result?.ronWinners.map(\.seat) ?? []
            for seat in winners { wins[seat % 2] += 1 }
            if let loser = game.result?.ronDiscarder { dealIns[loser % 2] += 1 }
        }
        XCTAssertLessThan(dealIns[1], dealIns[0], "easy \(dealIns[0]), hard \(dealIns[1])")
        XCTAssertGreaterThan(wins[1], wins[0], "easy \(wins[0]), hard \(wins[1])")
    }

    // MARK: - Saving

    func testEveryStepOfAHandSurvivesASave() throws {
        for hand in 0..<6 {
            _ = Self.playHand(dealer: hand % 4, levels: [.easy, .normal, .hard, .easy]) { game in
                let save = EngineSnapshot(game)
                XCTAssertTrue(save.isValid, "\(game.phase)")
                guard let data = try? JSONEncoder().encode(save),
                      let back = try? JSONDecoder().decode(EngineSnapshot.self, from: data) else { return XCTFail("codable") }
                let copy = RiichiEngine(restoring: back)
                XCTAssertEqual(copy.seats.map(\.hand), game.seats.map(\.hand))
                XCTAssertEqual(copy.legalDiscards(), game.legalDiscards())
                XCTAssertEqual(copy.doraIndicators(), game.doraIndicators())
                XCTAssertEqual(copy.liveWall.map(\.id), game.liveWall.map(\.id))
            }
        }
    }

    func testMatchIsSavedRestoredAndRejectedWhenDamaged() throws {
        let defaults = UserDefaults(suiteName: "match-tests-\(UUID().uuidString)")!
        let store = MatchStore(defaults: defaults)
        let match = LocalMatch(isHuman: [true, true, true, true], botLevel: .hard, store: store)
        match.startHand()
        match.humanDiscard(match.engine.legalDiscards()[0])
        match.stop()

        let save = try XCTUnwrap(store.load())
        XCTAssertEqual(save.botLevel, .hard)
        let restored = LocalMatch(restoring: save, store: store)
        defer { restored.stop() }
        XCTAssertEqual(restored.engine.seats.map(\.hand), match.engine.seats.map(\.hand))
        XCTAssertEqual(restored.engine.phase, .reaction)
        restored.resume()
        XCTAssertNotNil(store.load())

        restored.engine.seats[0].hand.removeLast()
        XCTAssertFalse(EngineSnapshot(restored.engine).isValid)
        defaults.set(Data("nonsense".utf8), forKey: "ividimahjong-riichi-match")
        XCTAssertNil(store.load())
        store.clear()
        XCTAssertNil(store.load())
    }

    func testFinishedHandResumesAtTheNextDeal() throws {
        let store = MatchStore(defaults: UserDefaults(suiteName: "match-tests-\(UUID().uuidString)")!)
        let match = LocalMatch(isHuman: [true, true, true, true], store: store)
        defer { match.stop() }
        match.startHand()
        let game = match.engine!
        game.currentSeat = 1
        game.seats[1].hand = ["m1", "m2", "m3", "p1", "p2", "p3", "s1", "s2", "s3", "dG", "dG", "dG", "dR", "dR"]
        game.turnDrawnTile = "dR"
        game.phase = .discard
        match.humanDeclareTsumo()
        let save = try XCTUnwrap(store.load())
        XCTAssertNil(save.hand)
        XCTAssertEqual(save.handNumber, 2)
        XCTAssertEqual(save.dealerSeat, 1)
        XCTAssertEqual(save.points.reduce(0, +), 100000)
        let restored = LocalMatch(restoring: save)
        defer { restored.stop() }
        restored.resume()
        XCTAssertEqual(restored.points, match.points)
        XCTAssertEqual(restored.engine.dealerSeat, 1)
    }

    func testStandingsSurviveClosingAfterTheLastHand() throws {
        let store = MatchStore(defaults: UserDefaults(suiteName: "match-tests-\(UUID().uuidString)")!)
        let last = MatchSnapshot(isHuman: [true, true, true, true], botLevel: .normal, points: [24000, 25000, 26000, 24000],
                                 riichiSticksOnTable: 1, roundWind: "wE", handNumber: 4, dealerSeat: 3, hand: nil)
        let match = LocalMatch(restoring: last, store: store)
        defer { match.stop() }
        match.startHand()
        let game = match.engine!
        game.currentSeat = 1
        game.seats[1].hand = ["m1", "m2", "m3", "p1", "p2", "p3", "s1", "s2", "s3", "dG", "dG", "dG", "dR", "dR"]
        game.turnDrawnTile = "dR"
        game.phase = .discard
        match.humanDeclareTsumo()
        let save = try XCTUnwrap(store.load())
        XCTAssertEqual(save.finished, true)
        let restored = LocalMatch(restoring: save, store: store)
        restored.resume()
        XCTAssertTrue(restored.matchOver)
        XCTAssertEqual(restored.points.reduce(0, +), 100000)
        guard case .matchEnd = restored.lastEvent else { return XCTFail("expected the standings") }
        XCTAssertNil(store.load())
    }
}
