import XCTest

#if targetEnvironment(macCatalyst)
/// Captures the Mac window for App Store screenshots. Runs only in the Mac build (CI job "Mac version").
/// Each shot is kept as a test attachment and written to /tmp/lq-mac-shots; Tools/marketing/frame_mac_screenshots.py
/// then places them on 1280x800 App Store canvases with a caption.
final class MacScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    private func launch(skipOnboarding: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-ui-testing", "-mac-screenshot"] + (skipOnboarding ? ["-skip-onboarding"] : [])
        app.launch()
        sleep(2)
        return app
    }

    private func shot(_ name: String, _ app: XCUIApplication) {
        // Park the pointer on the title bar: a hovered tile gets the pointer highlight, which looks blurred in a still.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.01)).hover()
        sleep(1)
        let image = app.windows.firstMatch.screenshot()
        let attachment = XCTAttachment(screenshot: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        let folder = URL(fileURLWithPath: "/tmp/lq-mac-shots")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? image.pngRepresentation.write(to: folder.appendingPathComponent("\(name).png"))
    }

    private func tab(_ name: String, _ app: XCUIApplication) {
        // On Mac the tab bar is a segmented control in the window toolbar; its items show up under different types.
        let candidates = [app.tabBars.buttons[name], app.radioButtons[name], app.segmentedControls.buttons[name],
                          app.toolbars.buttons[name], app.buttons[name],
                          app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", name)).firstMatch]
        for element in candidates where element.exists && element.isHittable {
            element.tap()
            sleep(1)
            return
        }
        XCTFail("tab \(name) not found")
    }

    /// Mac windows can't be swiped, so scroll the main scroll view until the element can be clicked.
    private func scrollTo(_ element: XCUIElement, _ app: XCUIApplication, maxScrolls: Int = 10) {
        var tries = 0
        while !(element.exists && element.isHittable) && tries < maxScrolls {
            let scroller = app.scrollViews.firstMatch
            if scroller.exists { scroller.scroll(byDeltaX: 0, deltaY: -250) } else { app.windows.firstMatch.scroll(byDeltaX: 0, deltaY: -250) }
            tries += 1
        }
    }

    @discardableResult
    private func tapWhenThere(_ element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        guard element.waitForExistence(timeout: timeout) else { return false }
        element.tap()
        return true
    }

    func test1Onboarding() {
        let app = launch(skipOnboarding: false)
        tapWhenThere(app.buttons["startPlaying"])
        shot("01-onboarding", app)
    }

    func test2Library() {
        let app = launch()
        _ = app.buttons["game_reignite_spark"].waitForExistence(timeout: 5)
        sleep(4)  // let every library card finish its appear animation
        shot("02-library", app)
    }

    func test3Card() {
        let app = launch()
        tapWhenThere(app.buttons["game_reignite_spark"])
        let start = app.buttons["startGame"]
        _ = start.waitForExistence(timeout: 5)
        scrollTo(start, app)
        tapWhenThere(start)
        tapWhenThere(app.buttons["confirmHandoff"])
        _ = app.descendants(matching: .any)["promptText"].waitForExistence(timeout: 5)
        shot("03-card", app)
    }

    func test4Roulette() {
        let app = launch()
        let game = app.buttons["game_date_night_roulette"]
        _ = game.waitForExistence(timeout: 5)
        scrollTo(game, app)
        tapWhenThere(game)
        let start = app.buttons["startGame"]
        _ = start.waitForExistence(timeout: 5)
        scrollTo(start, app)
        tapWhenThere(start)
        tapWhenThere(app.buttons["spin"])
        sleep(3)
        shot("04-date-night", app)
    }

    func test5Journey() {
        let app = launch()
        tab("Journey", app)
        shot("05-journey", app)
    }

    func test6Premium() {
        let app = launch()
        tab("Premium", app)
        _ = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS '$'")).firstMatch
            .waitForExistence(timeout: 10)
        shot("06-premium", app)
    }
}
#endif
