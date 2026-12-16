import XCTest

/// Walks the main screens in a real app process: a smoke test for navigation, and with
/// STORE_SHOTS=1 (TEST_RUNNER_STORE_SHOTS=1 via xcodebuild) it also keeps one screenshot
/// per screen as an attachment for the App Store listing.
final class NavigationUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testMainScreensInEnglish() { walkMainScreens(lang: "en") }
    func testMainScreensInPortuguese() { walkMainScreens(lang: "pt") }

    /// A match saved while a call is on offer must accept the answer after coming back.
    func testPendingCallCanBeAnsweredAfterResuming() {
        for _ in 1...3 {
            let app = XCUIApplication()
            app.launchArguments = ["-ividimahjong-lang", "en", "-ividimahjong-coach", "YES", "-ividimahjong-debug-screen", "saved-call"]
            app.launch()
            let resume = app.buttons["continueRiichi"]
            XCTAssertTrue(resume.waitForExistence(timeout: 10))
            resume.press()
            let pass = app.buttons["Pass"]
            XCTAssertTrue(pass.waitForExistence(timeout: 5))
            // Near the edge: the whole button has to answer, not just its text.
            pass.pressEdge()
            sleep(1)
            XCTAssertFalse(pass.exists)
            app.terminate()
        }
    }

    /// Near the edge: the whole Riichi button has to answer, not just its text.
    func testTableActionsAnswerNearTheirEdge() {
        let app = XCUIApplication()
        app.launchArguments = ["-ividimahjong-lang", "en", "-ividimahjong-debug-reset", "YES", "-ividimahjong-debug-screen", "actions"]
        app.launch()
        let riichi = app.buttons["Riichi"]
        XCTAssertTrue(riichi.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Tsumo"].exists && app.buttons["Kan"].exists)
        riichi.pressEdge()
        sleep(1)
        XCTAssertFalse(riichi.exists)
    }

    /// The last hand shows what it paid and leads to the final standings.
    func testLastHandLeadsToTheStandings() {
        let app = XCUIApplication()
        app.launchArguments = ["-ividimahjong-lang", "en", "-ividimahjong-debug-reset", "YES", "-ividimahjong-debug-screen", "result"]
        app.launch()
        let standings = app.buttons["See Standings"]
        XCTAssertTrue(standings.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Honba 1: +300"].exists)
        snapshot("15-result", "en")
        standings.press()
        let menu = app.buttons["Back to Menu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        snapshot("16-standings", "en")
        menu.press()
        XCTAssertTrue(app.buttons["startMatch"].waitForExistence(timeout: 5))
    }

    #if os(iOS)
    /// Every control needs a spoken name and a usable touch area on every screen.
    @available(iOS 17.0, *)
    func testAccessibilityAudit() throws {
        continueAfterFailure = true
        for screen in ["", "academy", "lesson3", "waits", "discard", "path", "yaku", "safety", "score", "daily", "setup", "coach", "result", "actions", "levels", "howto", "solitaire"] {
            let app = XCUIApplication()
            app.launchArguments = ["-ividimahjong-lang", "pt", "-ividimahjong-coach", "YES", "-ividimahjong-debug-reset", "YES"]
                + (screen.isEmpty ? [] : ["-ividimahjong-debug-screen", screen])
            app.launch()
            sleep(2)
            try app.performAccessibilityAudit(for: [.sufficientElementDescription, .hitRegion, .trait, .elementDetection]) { issue in
                // Small tiles and progress bars are only read, never pressed.
                let pressable = issue.element.map { [.button, .link, .switch].contains($0.elementType) } ?? false
                if issue.auditType == .hitRegion && !pressable { return true }
                print("AUDIT [\(screen)] \(issue.compactDescription) \(issue.element?.label ?? "")")
                return false
            }
            app.terminate()
        }
    }

    /// The hand and the coach must stay on screen when the phone is on its side.
    func testRiichiTableInLandscape() {
        let app = XCUIApplication()
        app.launchArguments = ["-ividimahjong-lang", "pt", "-ividimahjong-coach", "YES", "-ividimahjong-debug-reset", "YES", "-ividimahjong-debug-screen", "coach"]
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        app.launch()
        let hand = app.buttons.matching(identifier: "handTile")
        XCTAssertTrue(hand.firstMatch.waitForExistence(timeout: 10))
        playSomeRiichiTurns(app, en: false)
        XCTAssertTrue(hand.element(boundBy: 0).isHittable)
        XCTAssertTrue(hand.element(boundBy: hand.count - 1).isHittable)
        snapshot("14-landscape", "pt")
    }
    #endif

    private func walkMainScreens(lang: String) {
        let en = lang == "en"
        let app = XCUIApplication()
        app.launchArguments = ["-ividimahjong-lang", lang, "-ividimahjong-difficulty", "medium", "-ividimahjong-coach", "YES", "-ividimahjong-debug-reset", "YES"]
        app.launch()

        XCTAssertTrue(app.buttons["academy"].waitForExistence(timeout: 10))
        snapshot("1-menu", lang)

        // The five questions of the day, right or wrong, end in a result.
        app.buttons["daily"].press()
        for question in 1...5 {
            answerCurrentQuestion(app)
            if question == 2 { snapshot("9-path", lang) }
            if question == 3 { snapshot("10-yaku", lang) }
            if question == 4 { snapshot("11-safety", lang) }
            reach(app.buttons["next-question"], in: app).press()
        }
        XCTAssertTrue(app.staticTexts["daily-result"].waitForExistence(timeout: 5))
        snapshot("12-daily", lang)
        app.buttons["back"].press()

        let waitsDrill = app.buttons["drill-waits"]
        XCTAssertTrue(app.buttons["lesson-tiles"].waitForExistence(timeout: 5))
        snapshot("2-academy", lang)

        reach(app.buttons["lesson-waits"], in: app).press()
        sleep(1)
        snapshot("3-lesson", lang)
        app.buttons["back"].press()

        reach(waitsDrill, in: app).press()
        let choices = app.buttons.matching(identifier: "wait-choice")
        XCTAssertTrue(choices.firstMatch.waitForExistence(timeout: 5))
        choices.element(boundBy: 0).press()
        choices.element(boundBy: 2).press()
        reach(app.buttons["check"], in: app).press()
        sleep(1)
        snapshot("4-waits", lang)
        app.buttons["back"].press()

        reach(app.buttons["drill-discard"], in: app).press()
        let tiles = app.buttons.matching(identifier: "drill-tile")
        XCTAssertTrue(tiles.firstMatch.waitForExistence(timeout: 5))
        tiles.element(boundBy: tiles.count - 1).press()
        sleep(1)
        snapshot("5-discard", lang)
        app.buttons["back"].press()

        reach(app.buttons["drill-score"], in: app).press()
        let answers = app.buttons.matching(identifier: "score-choice")
        XCTAssertTrue(answers.firstMatch.waitForExistence(timeout: 5))
        answers.element(boundBy: 1).press()
        sleep(1)
        snapshot("6-score", lang)
        app.buttons["back"].press()
        XCTAssertTrue(app.buttons["lesson-tiles"].waitForExistence(timeout: 5))
        app.buttons["back"].press()

        XCTAssertTrue(app.buttons["riichiTable"].waitForExistence(timeout: 5))
        sleep(1) // let the screen transition settle before tapping
        app.buttons["riichiTable"].press()
        let start = app.buttons["startMatch"]
        XCTAssertTrue(start.waitForExistence(timeout: 5))
        start.press()
        playSomeRiichiTurns(app, en: en)
        snapshot("7-coached-table", lang)
        // Leaving keeps the match: the same hand is there when coming back.
        leaveTable(app, en: en)
        let resume = app.buttons["continueMatch"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        snapshot("13-setup", lang)
        resume.press()
        XCTAssertTrue(app.buttons.matching(identifier: "handTile").firstMatch.waitForExistence(timeout: 5))
        app.terminate()
        app.launchArguments.removeLast(2)
        app.launch()
        let fromMenu = app.buttons["continueRiichi"]
        XCTAssertTrue(fromMenu.waitForExistence(timeout: 5), "the match survives closing the app")
        fromMenu.press()
        XCTAssertTrue(app.buttons.matching(identifier: "handTile").firstMatch.waitForExistence(timeout: 5))
        leaveTable(app, en: en)
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        app.buttons[en ? "Back" : "Voltar"].press()

        XCTAssertTrue(app.buttons["solitaire"].waitForExistence(timeout: 5))
        sleep(1)
        reach(app.buttons["solitaire"], in: app).press()
        let hint = app.buttons[en ? "Hint" : "Dica"]
        XCTAssertTrue(hint.waitForExistence(timeout: 20))
        sleep(2) // let the deal animation finish
        snapshot("8-solitaire", lang)
        app.buttons["back"].press()
    }

    /// Answers whichever kind of question is on screen.
    private func answerCurrentQuestion(_ app: XCUIApplication) {
        let waits = app.buttons.matching(identifier: "wait-choice"), tiles = app.buttons.matching(identifier: "drill-tile")
        let yaku = app.buttons["yaku-yes"], score = app.buttons.matching(identifier: "score-choice")
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if waits.firstMatch.exists {
                waits.firstMatch.press()
                reach(app.buttons["check"], in: app).press()
                return
            }
            if yaku.exists { return reach(yaku, in: app).press() }
            if score.firstMatch.exists { return reach(score.firstMatch, in: app).press() }
            if tiles.firstMatch.exists { return tiles.firstMatch.press() }
            usleep(200_000)
        }
        XCTFail("no question on screen")
    }

    /// Scrolls down until the element can be pressed.
    private func reach(_ element: XCUIElement, in app: XCUIApplication) -> XCUIElement {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<8 where !element.isHittable {
            #if os(macOS)
            app.scrollViews.firstMatch.scroll(byDeltaX: 0, deltaY: -250)
            #else
            app.swipeUp()
            #endif
        }
        return element
    }

    /// Discards the right-most tile for a few turns (passing on any call offer) so the
    /// table shows rivers rather than an empty opening position.
    private func playSomeRiichiTurns(_ app: XCUIApplication, en: Bool, turns: Int = 7) {
        let yourTurn = app.staticTexts[en ? "Your turn — tap a tile to discard." : "A tua vez — toca numa ficha para descartar."]
        let pass = app.buttons[en ? "Pass" : "Passar"]
        let nextHand = app.buttons[en ? "Next Hand" : "Próxima Mão"]
        for _ in 0..<turns {
            if pass.exists { pass.press() }
            if nextHand.exists { nextHand.press() }
            guard yourTurn.waitForExistence(timeout: 8) else { continue }
            let hand = app.buttons.matching(identifier: "handTile")
            hand.element(boundBy: hand.count - 1).press()
        }
        _ = yourTurn.waitForExistence(timeout: 8)
        if pass.exists { pass.press() }
    }

    /// The deal is random: a call on offer or a finished hand can cover the back button, so
    /// answer those first.
    private func leaveTable(_ app: XCUIApplication, en: Bool) {
        let back = app.buttons["back"], resume = app.buttons["continueMatch"]
        let covers = [app.buttons[en ? "Pass" : "Passar"], app.buttons[en ? "Next Hand" : "Próxima Mão"]]
        for _ in 0..<15 where !resume.exists {
            if let cover = covers.first(where: \.exists) { cover.press() } else if back.isHittable { back.press() }
            _ = resume.waitForExistence(timeout: 2)
        }
    }

    private func snapshot(_ name: String, _ lang: String) {
        guard ProcessInfo.processInfo.environment["STORE_SHOTS"] == "1" else { return }
        #if os(macOS)
        let attachment = XCTAttachment(screenshot: XCUIApplication().windows.firstMatch.screenshot())
        #else
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        #endif
        attachment.name = "\(lang)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private extension XCUIElement {
    func pressEdge() {
        let edge = coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.5))
        #if os(macOS)
        edge.click()
        #else
        edge.tap()
        #endif
    }

    /// tap() on iOS, click() on the Mac.
    func press() {
        #if os(macOS)
        click()
        #else
        tap()
        #endif
    }
}
