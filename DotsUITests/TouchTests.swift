import XCTest

/// Plays the app with real touches, the way a finger does. The other tests call the model or look
/// at pictures, and can't tell when something in front of the board takes the touches.
final class TouchTests: XCTestCase {
    @MainActor func testTapsSendFighters() throws {
        continueAfterFailure = false
        let app = launch()
        press("Duel", in: app, until: app.buttons["Begin"])
        app.buttons["Begin"].tap()

        // Both sides face each other first. Then the board waits for its first tap.
        XCTAssert(side("Vigil", in: app).waitForExistence(timeout: 20), "The match didn't begin")
        XCTAssert(invitation(in: app).waitForExistence(timeout: 10), "The board didn't ask for a tap")
        save(app, named: "0 touch 1 before")

        tapBoard(0.5, 0.5, in: app)
        XCTAssert(side("Brood", in: app).waitForExistence(timeout: 10), "The first tap sent nobody")
        XCTAssert(invitation(in: app).waitForNonExistence(timeout: 5))

        tapBoard(0.3, 0.62, in: app)
        XCTAssert(side("Vigil", in: app).waitForExistence(timeout: 10), "The second tap sent nobody")
        save(app, named: "0 touch 2 after")

        // Dragging looks around and sends nobody. The next tap still counts.
        let middle = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
        middle.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.38)))
        XCTAssert(side("Vigil", in: app).exists, "A drag sent a fighter")
        tapBoard(0.75, 0.68, in: app)
        XCTAssert(side("Brood", in: app).waitForExistence(timeout: 10), "The tap after a drag sent nobody")
    }

    @MainActor func testTapsWorkInFirstLight() throws {
        continueAfterFailure = false
        let app = launch()
        let play = app.buttons["Play First Light"]
        press("How to play", in: app, until: play)
        play.tap()

        let words = app.staticTexts["Send your first soldier."]
        XCTAssert(words.waitForExistence(timeout: 20), "First Light didn't begin")
        tapBoard(0.5, 0.45, in: app)
        XCTAssert(words.waitForNonExistence(timeout: 10), "The first tap sent nobody")
        save(app, named: "0 touch 3 first light")
    }

    @MainActor func testTheComputerAnswersAndSkillsWork() throws {
        continueAfterFailure = false
        let app = launch()
        press("Practice", in: app, until: app.buttons["Begin"])
        app.buttons["Begin"].tap()
        XCTAssert(side("You", in: app).waitForExistence(timeout: 20), "The match didn't begin")
        XCTAssert(invitation(in: app).waitForExistence(timeout: 10), "The board didn't ask for a tap")

        tapBoard(0.5, 0.5, in: app)
        XCTAssert(invitation(in: app).waitForNonExistence(timeout: 10), "The first tap sent nobody")
        XCTAssert(side("You", in: app).waitForExistence(timeout: 20), "The computer didn't answer")

        let clone = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Clone'")).firstMatch
        XCTAssert(clone.waitForExistence(timeout: 5), "There is no seal for Clone")
        clone.tap()
        let next = app.staticTexts["Now send your fighter"]
        XCTAssert(next.waitForExistence(timeout: 10), "The seal didn't use Clone")
        save(app, named: "0 touch 4 clone")
    }

    // MARK: - Helpers

    @MainActor private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }

    /// While the title is being forged, the first tap only finishes it.
    @MainActor private func press(_ title: String, in app: XCUIApplication, until next: XCUIElement) {
        let button = app.buttons[title]
        XCTAssert(button.waitForExistence(timeout: 30), "\(title) isn't on the first screen")
        for _ in 0..<3 {
            if button.exists, button.isHittable { button.tap() }
            if next.waitForExistence(timeout: 5) { return }
        }
        XCTFail("\(title) didn't open")
    }

    @MainActor private func invitation(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Tap a square'")).firstMatch
    }

    /// The score of a side, which says whose turn it is.
    @MainActor private func side(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@ AND value CONTAINS 'to move'", name)).firstMatch
    }

    /// A touch at a place on the screen, whatever is there. The arguments are shares of its size.
    @MainActor private func tapBoard(_ x: Double, _ y: Double, in app: XCUIApplication) {
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
    }

    @MainActor private func save(_ app: XCUIApplication, named name: String) {
        let shot = app.screenshot()
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["SNAPSHOT_DIR"] else { return }
        let device = environment["SIMULATOR_DEVICE_NAME"] ?? "device"
        try? shot.pngRepresentation.write(to: URL(filePath: directory).appending(path: "\(device) \(name).png"))
    }
}
