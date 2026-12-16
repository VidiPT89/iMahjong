import XCTest
@testable import iVidiMahjong

/// Rules of the Riichi table beyond the shape of a hand: limit hands, furiten, turn order
/// and honba.
final class TableRulesTests: XCTestCase {
    private func yaku(_ hand: [String], melds: [Meld] = [], win: String, type: WinType = .ron, wind: String = "wS", firstDraw: Bool = false) -> YakuResult? {
        var ctx = WinContext(
            concealed: melds.allSatisfy(\.concealed), openMelds: melds, winTile: win, winType: type, seatWind: wind, roundWind: "wE",
            riichi: false, doubleRiichi: false, ippatsu: false, haitei: false, houtei: false, rinshan: false, doraCount: 0, uraDoraCount: 0
        )
        ctx.firstDraw = firstDraw
        return bestYakuResult(checkWin(hand, melds), hand, ctx)
    }

    func testFourWinds() {
        let little = ["wE", "wE", "wE", "wS", "wS", "wS", "wW", "wW", "wW", "wN", "wN", "m1", "m2", "m3"]
        XCTAssertEqual(yaku(little, win: "m3")?.yakuList.map(\.name), ["Shousuushii"])
        let north = Meld(kind: .pon, tiles: ["wN", "wN", "wN"], concealed: false)
        let big = ["wE", "wE", "wE", "wS", "wS", "wS", "wW", "wW", "wW", "m5", "m5"]
        XCTAssertEqual(yaku(big, melds: [north], win: "m5")?.yakuList.map(\.name), ["Daisuushii"])
        let three = ["wE", "wE", "wE", "wS", "wS", "wS", "wW", "wW", "wW", "m5", "m5", "m1", "m2", "m3"]
        XCTAssertEqual(yaku(three, win: "m3")?.yakuman, false)
    }

    func testNineGates() {
        let gates = ["p1", "p1", "p1", "p2", "p3", "p4", "p5", "p6", "p7", "p8", "p9", "p9", "p9"]
        for rank in 1...9 {
            XCTAssertEqual(yaku(gates + ["p\(rank)"], win: "p\(rank)")?.yakuList.map(\.name), ["Chuuren Poutou"], "p\(rank)")
        }
        let plain = ["p1", "p1", "p2", "p3", "p4", "p4", "p5", "p6", "p7", "p8", "p9", "p9", "p9", "p9"]
        XCTAssertNotEqual(yaku(plain, win: "p9")?.yakuman, true)
    }

    func testWinningOnTheFirstDraw() {
        let hand = ["m2", "m3", "m4", "p2", "p3", "p4", "p7", "p8", "p9", "s2", "s3", "s4", "s5", "s5"]
        XCTAssertEqual(yaku(hand, win: "s5", type: .tsumo, wind: "wE", firstDraw: true)?.yakuList.map(\.name), ["Tenhou"])
        XCTAssertEqual(yaku(hand, win: "s5", type: .tsumo, firstDraw: true)?.yakuList.map(\.name), ["Chiihou"])

        let game = RiichiEngine()
        game.seats[0].hand = hand
        game.turnDrawnTile = "s5"
        game.phase = .discard
        XCTAssertEqual(game.declareTsumo()?.tsumoWin?.total, 48000)
        let later = RiichiEngine()
        later.seats[0].hand = hand
        later.seats[0].discardHistory = ["wN"]
        later.turnDrawnTile = "s5"
        later.phase = .discard
        XCTAssertEqual(later.declareTsumo()?.tsumoWin?.yakuman, false)
    }

    func testEveryYakuHasAnExplanation() {
        for name in ["Shousuushii", "Daisuushii", "Chuuren Poutou", "Tenhou", "Chiihou"] { XCTAssertNotNil(YAKU_EXPLANATIONS[name], name) }
    }

    func testLimitNames() {
        XCTAssertNil(limitName(han: 3, fu: 60))
        XCTAssertEqual(limitName(han: 3, fu: 70), "Mangan")
        XCTAssertEqual(limitName(han: 5, fu: 30), "Mangan")
        XCTAssertEqual(limitName(han: 7, fu: 30), "Haneman")
        XCTAssertEqual(limitName(han: 13, fu: 30), "Yakuman")
    }

    /// The hand is complete but has no yaku: no Ron, and the next winning tile is lost too.
    func testLettingAWinningTileGoWithoutYakuIsFuriten() {
        let game = RiichiEngine()
        game.seats[1].hand = ["m2", "m3", "p1", "p2", "p3", "s1", "s2", "s3", "wN", "wN"]
        game.seats[1].melds = [Meld(kind: .chi, tiles: ["s7", "s8", "s9"], concealed: false)]
        game.lastDiscard = (0, "m4")
        game.phase = .reaction
        XCTAssertFalse(game.canRon(1))
        _ = game.resolveReactions([:])
        XCTAssertTrue(game.seats[1].furitenUntilNextDraw)
    }

    private let dragonWait = ["m1", "m2", "m3", "p1", "p2", "p3", "s1", "s2", "s3", "dG", "dG", "dG", "dR"]

    func testDoubleRonPaysSticksAndHonbaToTheNextInTurn() throws {
        let save = MatchSnapshot(isHuman: [true, true, true, true], botLevel: .normal, points: [25000, 25000, 25000, 24000],
                                 riichiSticksOnTable: 1, honba: 2, roundWind: "wE", handNumber: 1, dealerSeat: 0, hand: nil)
        let match = LocalMatch(restoring: save)
        defer { match.stop() }
        match.startHand()
        let game = match.engine!
        for seat in [0, 3] { game.seats[seat].hand = dragonWait }
        game.seats[1].hand = ["wN", "wN", "m5", "m5", "p5", "p5", "s5", "s5", "m7", "m7", "p7", "p7", "s7"]
        game.seats[2].hand = ["m9", "m8", "m6", "p9", "p8", "p6", "s9", "s8", "s6", "wW", "wW", "wS", "wS", "dR"]
        game.currentSeat = 2
        game.turnDrawnTile = "dR"
        game.phase = .discard
        game.discard("dR")
        guard case .ron = game.resolveReactions([0: .ron, 3: .ron]) else { return XCTFail("expected ron") }
        XCTAssertEqual(game.result?.ronWinners.map(\.seat), [3, 0])
        match.resume()
        let totals = game.result!.ronWinners.map(\.win.total)
        XCTAssertEqual(match.pointChanges[3], totals[0] + 600 + 1000)
        XCTAssertEqual(match.pointChanges[0], totals[1])
        XCTAssertEqual(match.pointChanges[2], -totals[0] - totals[1] - 600)
        XCTAssertEqual(match.points.reduce(0, +), 100000)
        match.advanceToNextHand()
        XCTAssertEqual(match.honba, 3, "the dealer won too, so they stay")
        XCTAssertEqual(match.dealerSeat, 0)
    }

    func testHonbaOnTsumoAndResetWhenTheDealLeaves() throws {
        let store = MatchStore(defaults: UserDefaults(suiteName: "rules-tests-\(UUID().uuidString)")!)
        let save = MatchSnapshot(isHuman: [true, true, true, true], botLevel: .normal, points: [25000, 25000, 25000, 25000],
                                 riichiSticksOnTable: 0, honba: 1, roundWind: "wE", handNumber: 4, dealerSeat: 3, hand: nil)
        let match = LocalMatch(restoring: save, store: store)
        defer { match.stop() }
        match.startHand()
        XCTAssertEqual(store.load()?.honba, 1)
        let game = match.engine!
        game.seats[3].hand = dragonWait + ["dR"]
        game.seats[3].discardHistory = ["wN"]
        game.turnDrawnTile = "dR"
        game.phase = .discard
        match.humanDeclareTsumo()
        let each = try XCTUnwrap(game.result?.tsumoWin?.payments.fromEachNonDealer)
        XCTAssertEqual(match.pointChanges, [-each - 100, -each - 100, -each - 100, 3 * each + 300])
        XCTAssertEqual(store.load()?.honba, 2)
        XCTAssertFalse(match.isLastHand)
        match.advanceToNextHand()
        match.engine.seats[0].hand = dragonWait + ["dR"]
        match.engine.currentSeat = 0
        match.engine.turnDrawnTile = "dR"
        match.engine.phase = .discard
        match.humanDeclareTsumo()
        XCTAssertTrue(match.isLastHand)
    }
}
