import XCTest
@testable import iVidiMahjong

final class DrillTests: XCTestCase {
    private func freshProgress() -> AcademyProgress {
        AcademyProgress(defaults: UserDefaults(suiteName: "drill-tests-\(UUID().uuidString)")!)
    }

    func testPathDrillsAreBeforeTenpaiAndHaveARealChoice() {
        var rng = SeededGenerator(seed: 31)
        for _ in 0..<80 {
            let drill = makePathDrill(using: &rng)
            XCTAssertEqual(drill.hand.count, 14)
            XCTAssertTrue(Shanten.counts(drill.hand).allSatisfy { $0 <= 4 })
            XCTAssertTrue(drill.options.filter { drill.best.contains($0.tile) }.allSatisfy { (1...2).contains($0.shanten) })
            XCTAssertFalse(drill.best.isEmpty)
            XCTAssertLessThan(drill.best.count, drill.options.count)
            // No discard may be better than the ones marked right.
            let right = drill.options.first { drill.best.contains($0.tile) }!
            for other in drill.options where !drill.best.contains(other.tile) {
                XCTAssertTrue(other.shanten > right.shanten || (other.shanten == right.shanten && other.live < right.live), "\(drill.hand)")
            }
        }
    }

    func testYakuDrillsAgreeWithTheScoringEngine() {
        var rng = SeededGenerator(seed: 37)
        var yes = 0
        for _ in 0..<120 {
            let drill = makeYakuDrill(using: &rng)
            XCTAssertEqual(drill.hand.count + 3 * drill.melds.count, 14)
            XCTAssertTrue(drill.hand.contains(drill.winTile))
            XCTAssertTrue(checkWin(drill.hand, drill.melds).win)
            XCTAssertEqual(drill.canWin, shapeYaku(drill.hand, drill.melds, winTile: drill.winTile, winType: .ron, seatWind: drill.seatWind, roundWind: "wE") != nil)
            if drill.canWin { yes += 1 }
        }
        XCTAssertTrue((35...85).contains(yes), "\(yes) of 120")
    }

    func testSafetyDrillsRewardTheLowestRisk() {
        var rng = SeededGenerator(seed: 41)
        for _ in 0..<80 {
            let drill = makeSafetyDrill(using: &rng)
            let safest = drill.options.map(\.level).min()!
            XCTAssertEqual(drill.best, Set(drill.options.filter { $0.level == safest }.map(\.tile)))
            XCTAssertLessThan(drill.best.count, drill.options.count)
            for option in drill.options { XCTAssertEqual(option.level == 0, drill.river.contains(option.tile)) }
            XCTAssertTrue(Shanten.counts(drill.hand + drill.river).allSatisfy { $0 <= 4 })
        }
    }

    func testOpenScoreDrillsMatchTheEngine() {
        var rng = SeededGenerator(seed: 43)
        for _ in 0..<150 {
            let drill = makeScoreDrill(level: 1, using: &rng)
            XCTAssertFalse(drill.melds.isEmpty)
            XCTAssertFalse(drill.riichi)
            let result = drill.evaluation.result
            XCTAssertEqual(roundedFu(drill.fuParts), result.fu, "\(drill.hand) \(drill.melds) \(drill.fuParts)")
            let engineBest = bestYakuResult(checkWin(drill.hand, drill.melds), drill.hand, drill.evaluation.context)
            XCTAssertEqual(engineBest?.han, result.han)
            XCTAssertEqual(engineBest?.fu, result.fu)
            XCTAssertEqual(Set(drill.choices).count, 4)
            XCTAssertTrue(drill.choices.contains(drill.payment.total))
        }
    }

    /// A stored seed must always bring back the same question.
    func testQuestionsAreRebuiltFromTheirSeed() {
        for kind in DrillKind.allCases {
            for level in 0...1 {
                for seed in UInt64(0)..<6 {
                    let ref = DrillRef(kind: kind, level: level, seed: seed)
                    switch (makeQuestion(ref), makeQuestion(ref)) {
                    case (.waits(let a), .waits(let b)): XCTAssertEqual(a.hand, b.hand); XCTAssertEqual(a.choices, b.choices)
                    case (.discard(let a), .discard(let b)): XCTAssertEqual(a.hand, b.hand)
                    case (.path(let a), .path(let b)): XCTAssertEqual(a.hand, b.hand)
                    case (.yaku(let a), .yaku(let b)): XCTAssertEqual(a.hand, b.hand); XCTAssertEqual(a.winTile, b.winTile)
                    case (.safety(let a), .safety(let b)): XCTAssertEqual(a.hand, b.hand); XCTAssertEqual(a.river, b.river)
                    case (.score(let a), .score(let b)): XCTAssertEqual(a.hand, b.hand); XCTAssertEqual(a.choices, b.choices)
                    default: XCTFail("kind changed")
                    }
                }
            }
        }
        // Pinned: a generator that depended on per-launch hashing would break the daily
        // challenge and the saved mistakes.
        guard case .score(let pinned) = makeQuestion(DrillRef(kind: .score, level: 1, seed: 99)) else { return XCTFail("kind") }
        XCTAssertEqual("\(pinned.hand.joined()) \(pinned.choices)", "m4m4m4m5m6s6s7s7s7s7s8 [2000, 3900, 5200, 8000]")
        XCTAssertNotEqual(DailyChallenge.questions(for: "2026-12-16"), DailyChallenge.questions(for: "2026-12-17"))
        XCTAssertEqual(DailyChallenge.questions(for: "2026-12-16").map(\.kind), [.waits, .path, .yaku, .safety, .score])
    }

    func testMissedQuestionsComeBackUntilRight() {
        let progress = freshProgress()
        let first = DrillRef(kind: .path, level: 0, seed: 1), second = DrillRef(kind: .score, level: 1, seed: 2)
        progress.record(first, correct: false)
        progress.record(second, correct: false)
        progress.record(first, correct: false)
        progress.record(DrillRef(kind: .waits, level: 0, seed: 3), correct: true)
        XCTAssertEqual(progress.review, [second, first])
        progress.recordReview(second, correct: false)
        XCTAssertEqual(progress.review, [first, second])
        progress.recordReview(first, correct: true)
        XCTAssertEqual(progress.review, [second])
        XCTAssertEqual(progress.stats(.path).answered, 2)
        for seed in UInt64(10)..<60 { progress.record(DrillRef(kind: .yaku, level: 0, seed: seed), correct: false) }
        XCTAssertEqual(progress.review.count, AcademyProgress.reviewLimit)
        XCTAssertEqual(progress.review.last?.seed, 59)
    }

    func testDailyStreakGrowsOnConsecutiveDaysOnly() {
        let progress = freshProgress()
        func finish(_ day: String) {
            for ref in DailyChallenge.questions(for: day) { progress.recordDaily(ref, correct: true, day: day) }
        }
        XCTAssertEqual(progress.dailyStreak("2026-12-30"), 0)
        finish("2026-12-30")
        finish("2026-12-31")
        XCTAssertEqual(progress.dailyStreak("2026-12-31"), 2)
        XCTAssertEqual(progress.dailyStreak("2027-01-01"), 2, "still alive until the day ends")
        progress.recordDaily(DailyChallenge.questions(for: "2027-01-01")[0], correct: false, day: "2027-01-01")
        XCTAssertEqual(progress.dailyResults("2027-01-01"), [false])
        XCTAssertEqual(progress.dailyStreak("2027-01-01"), 2)
        XCTAssertEqual(progress.dailyStreak("2027-01-02"), 0)
        finish("2027-01-05")
        XCTAssertEqual(progress.dailyStreak("2027-01-05"), 1)
        let before = progress.dailyResults("2027-01-05")
        progress.recordDaily(DailyChallenge.questions(for: "2027-01-05")[0], correct: false, day: "2027-01-05")
        XCTAssertEqual(progress.dailyResults("2027-01-05"), before, "a finished day cannot change")
    }

    func testDayArithmetic() {
        XCTAssertEqual(DailyChallenge.dayBefore("2026-01-01"), "2025-12-31")
        XCTAssertEqual(DailyChallenge.dayBefore("2028-03-01"), "2028-02-29")
        XCTAssertNil(DailyChallenge.dayBefore("nonsense"))
        XCTAssertEqual(DailyChallenge.day(Date(timeIntervalSince1970: 0), timeZone: TimeZone(identifier: "UTC")!), "1970-01-01")
    }

    /// The new lessons, checked against the same code the coach uses.
    func testStrategyLessonsMatchTheEngine() throws {
        let path = try XCTUnwrap(ACADEMY_LESSONS.first { $0.id == "path" }).examples[0].tiles
        let best = mostEfficient(analyseDiscards(path))
        XCTAssertEqual(best.first?.shanten, 1)
        XCTAssertTrue(best.contains { $0.tile == "wN" })
        XCTAssertTrue(Set(["p6", "p9", "s3", "s6"]).isSubset(of: best[0].improving), "\(best)")
        let riichi = Threat(safe: ["m5"])
        let quiz = try XCTUnwrap(ACADEMY_LESSONS.first { $0.id == "defence" }).quiz
        let levels = quiz.options.map { danger(of: $0.tiles[0], against: riichi, seen: []).level }
        XCTAssertEqual(levels.firstIndex(of: levels.min()!), quiz.answer)
        XCTAssertEqual(danger(of: "m2", against: riichi, seen: []).reason, .suji)
    }

    func testGoingBackADayKeepsTheStreak() {
        let progress = AcademyProgress(defaults: UserDefaults(suiteName: "daily-west-\(UUID().uuidString)")!)
        func finish(_ day: String) {
            for ref in DailyChallenge.questions(for: day) { progress.recordDaily(ref, correct: true, day: day) }
        }
        ["2026-12-14", "2026-12-15", "2026-12-16"].forEach(finish)
        finish("2026-12-15")
        XCTAssertEqual(progress.dailyResults("2026-12-15").count, 5)
        XCTAssertEqual(progress.dailyStreak("2026-12-15"), 3)
        XCTAssertEqual(progress.dailyResults("2026-12-16").count, 5)
        XCTAssertEqual(progress.dailyStreak("2026-12-16"), 3)
        finish("2026-12-17")
        XCTAssertEqual(progress.dailyStreak("2026-12-17"), 4)
    }
}

extension FuPart {
    var fu: Int {
        switch self {
        case .base(let fu), .pinfu(let fu): return fu
        case .sevenPairs: return 25
        case .closedRon: return 10
        case .tsumo: return 2
        case .triplet(_, _, let fu), .valuePair(_, let fu), .wait(_, let fu): return fu
        }
    }
}

/// Rounds raw fu the way the scoring table does (up to the next 10, minimum 30) — except
/// for the fixed-fu shapes (pinfu, seven pairs).
func roundedFu(_ parts: [FuPart]) -> Int {
    if parts.count == 1, let only = parts.first {
        switch only {
        case .pinfu(let fu): return fu
        case .sevenPairs: return 25
        default: break
        }
    }
    let raw = parts.reduce(0) { $0 + $1.fu }
    return max(30, Int(ceil(Double(raw) / 10)) * 10)
}
