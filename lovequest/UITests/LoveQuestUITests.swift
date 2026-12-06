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
        app.buttons["startGame"].tap()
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
        app.swipeUp()
        app.buttons["game_know_your_partner"].tap()
        app.buttons["startGame"].tap()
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
        app.buttons["agreeReveal_0"].tap()
        XCTAssertFalse(app.staticTexts["Pancakes"].exists, "one confirmation is not enough")
        app.buttons["agreeReveal_1"].tap()
        XCTAssertTrue(app.staticTexts["Pancakes"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Waffles"].exists)
    }

    func testDateNightRouletteSpin() {
        let app = launch()
        app.swipeUp()
        app.buttons["game_date_night_roulette"].tap()
        app.buttons["startGame"].tap()
        app.buttons["spin"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["promptText"].waitForExistence(timeout: 3))
        app.buttons["spin"].tap()
        app.buttons["nextCard"].tap()
        XCTAssertTrue(app.buttons["summaryDone"].waitForExistence(timeout: 3))
    }

    func testEraseDataReturnsToOnboarding() {
        let app = launch()
        app.tabBars.buttons["Settings"].tap()
        app.swipeUp()
        app.buttons["eraseData"].tap()
        app.buttons["Erase everything"].tap()
        XCTAssertTrue(app.buttons["startPlaying"].waitForExistence(timeout: 5))
    }

    func testStoreShowsRestorePurchases() {
        let app = launch()
        app.tabBars.buttons["Premium"].tap()
        XCTAssertTrue(app.buttons["restorePurchases"].waitForExistence(timeout: 5))
    }
}
