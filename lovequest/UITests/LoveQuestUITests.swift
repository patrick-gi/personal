import XCTest

/// End-to-end flows. Launched with `-ui-testing` so data is in memory and nothing persists between tests.
final class LoveQuestUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func launch(skipOnboarding: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing"] + (skipOnboarding ? ["-skip-onboarding"] : [])
        app.launch()
        return app
    }

    /// Lists and forms only create rows near the screen, so swipe until the button exists and can be tapped.
    @discardableResult
    private func reveal(_ id: String, in app: XCUIApplication, maxSwipes: Int = 8) -> XCUIElement {
        let button = app.buttons[id]
        var swipes = 0
        while !(button.exists && button.isHittable) && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
        XCTAssertTrue(button.waitForExistence(timeout: 3), "\(id) not found")
        return button
    }

    func testFreshInstallOnboardingNeedsNoAccount() {
        let app = launch(skipOnboarding: false)
        XCTAssertTrue(app.buttons["startPlaying"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.secureTextFields.firstMatch.exists, "no password field")
        app.buttons["startPlaying"].tap()
        app.buttons["stageContinue"].tap()
        app.buttons["goalsContinue"].tap()
        app.buttons["finishOnboarding"].tap()
        XCTAssertTrue(app.buttons["game_reignite_spark"].waitForExistence(timeout: 5))
    }

    func testTurnGameStartNextSkipPauseExit() {
        let app = launch()
        app.buttons["game_reignite_spark"].tap()
        reveal("startGame", in: app).tap()
        app.buttons["confirmHandoff"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["promptText"].waitForExistence(timeout: 3))
        app.buttons["favoriteToggle"].tap()
        app.buttons["nextCard"].tap()
        app.buttons["confirmHandoff"].tap()
        app.buttons["skipCard"].tap()
        app.buttons["pauseSession"].tap()
        XCTAssertTrue(app.buttons["resumeSession"].waitForExistence(timeout: 3))
        app.buttons["resumeSession"].tap()
        app.buttons["exitSession"].tap()
        app.buttons["End session"].tap()
        XCTAssertTrue(app.buttons["summaryDone"].waitForExistence(timeout: 3))
        app.buttons["summaryDone"].tap()
    }

    func testPredictionAnswerHiddenUntilBothAgree() {
        let app = launch()
        reveal("game_know_your_partner", in: app).tap()
        reveal("startGame", in: app).tap()
        app.buttons["confirmHandoff"].tap()
        let entry = app.descendants(matching: .any)["privateEntry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 3))
        entry.tap()
        entry.typeText("Pancakes")
        app.buttons["submitPrivate"].tap()
        // Handoff screen: the answer must not be visible.
        XCTAssertTrue(app.buttons["confirmHandoff"].waitForExistence(timeout: 3))
        XCTAssertFalse(app.staticTexts["Pancakes"].exists)
        app.buttons["confirmHandoff"].tap()
        XCTAssertFalse(app.staticTexts["Pancakes"].exists)
        let guess = app.descendants(matching: .any)["privateEntry"]
        guess.tap()
        guess.typeText("Waffles")
        app.buttons["submitPrivate"].tap()
        reveal("agreeReveal_0", in: app).tap()
        XCTAssertFalse(app.staticTexts["Pancakes"].exists, "one confirmation is not enough")
        reveal("agreeReveal_1", in: app).tap()
        // Slow CI simulators can take several seconds to redraw after the second confirmation.
        XCTAssertTrue(app.staticTexts["Pancakes"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Waffles"].exists)
    }

    func testDateNightRouletteSpin() {
        let app = launch()
        reveal("game_date_night_roulette", in: app).tap()
        reveal("startGame", in: app).tap()
        app.buttons["spin"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["promptText"].waitForExistence(timeout: 3))
        app.buttons["spin"].tap()
        app.buttons["nextCard"].tap()
        XCTAssertTrue(app.buttons["summaryDone"].waitForExistence(timeout: 3))
    }

    func testEraseDataReturnsToOnboarding() {
        let app = launch()
        app.tabBars.buttons["Settings"].tap()
        reveal("eraseData", in: app).tap()
        app.buttons["Erase everything"].tap()
        XCTAssertTrue(app.buttons["startPlaying"].waitForExistence(timeout: 5))
    }

    func testStoreShowsRestorePurchases() {
        let app = launch()
        app.tabBars.buttons["Premium"].tap()
        XCTAssertTrue(app.navigationBars["Premium"].waitForExistence(timeout: 5))
        saveStoreScreenshot(app)
        reveal("restorePurchases", in: app)
    }

    /// Saves the Premium screen (with local StoreKit prices) for the in-app purchase review screenshot.
    /// Written to the Mac running the simulator; CI uploads it. Never fails the test.
    private func saveStoreScreenshot(_ app: XCUIApplication) {
        guard let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] else { return }
        _ = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '$'")).firstMatch
            .waitForExistence(timeout: 10)
        let folder = URL(fileURLWithPath: home).appendingPathComponent("lq-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("store.png"))
    }
}
