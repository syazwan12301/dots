import XCTest

/// Plays the app with real touches, the way a finger does. The other tests call the model or look
/// at pictures, and can't tell when something in front of the board takes the touches.
final class TouchTests: XCTestCase {
    /// The corners of the field, a slide, a slide off the field and a tap beside it.
    @MainActor func testEveryKindOfTouchOnTheField() throws {
        continueAfterFailure = false
        let app = launch()
        beginDuel(against: "A friend", first: "Vigil", in: app)
        save(app, named: "0 touch 1 before")

        // The outermost squares of the Broken Span, closest to the bars and the edges of the screen.
        var turn = "Vigil"
        func expectNext(_ message: String) {
            turn = turn == "Vigil" ? "Brood" : "Vigil"
            XCTAssert(side(turn, in: app).waitForExistence(timeout: 10), message)
        }
        for (row, column) in [(6, 4), (1, 2), (1, 6), (9, 1), (8, 7), (10, 2), (10, 5)] {
            middle(of: square(row, column, in: app)).tap()
            expectNext("A tap on row \(row), column \(column) sent nobody")
            XCTAssert(square(row, column, holding: "fighter", in: app).waitForExistence(timeout: 5), "The fighter went elsewhere")
        }
        XCTAssertFalse(invitation(in: app).exists)

        // A finger that slides sends the fighter to where it lifts.
        let start = middle(of: square(4, 4, in: app))
        start.press(forDuration: 0.2, thenDragTo: middle(of: square(6, 6, in: app)), withVelocity: .slow, thenHoldForDuration: 0.3)
        expectNext("A slide sent nobody")
        XCTAssert(square(6, 6, holding: "fighter", in: app).waitForExistence(timeout: 5), "The slide ended elsewhere")
        XCTAssert(square(4, 4, holding: "empty", in: app).exists, "The slide left a fighter where it began")
        save(app, named: "0 touch 2 after")

        // Off the field nobody goes, by a slide or by a tap.
        let edge = square(8, 7, in: app).frame, bottom = square(10, 5, in: app).frame
        let beside = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: edge.maxX - 4, dy: bottom.maxY - 4))
        start.press(forDuration: 0.2, thenDragTo: beside, withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssert(square(4, 4, holding: "empty", in: app).waitForExistence(timeout: 5))
        XCTAssert(side(turn, in: app).exists, "A slide off the field sent a fighter")
        beside.tap()
        XCTAssert(app.staticTexts["Off the field"].waitForExistence(timeout: 3), "A tap beside the field said nothing")
        XCTAssert(side(turn, in: app).exists, "A tap beside the field sent a fighter")

        // Closer up, a tap still finds its square.
        app.pinch(withScale: 1.6, velocity: 1.5)
        XCTAssert(side(turn, in: app).exists, "Two fingers sent a fighter")
        sleep(2)
        middle(of: square(5, 5, in: app)).tap()
        expectNext("A tap close up sent nobody")
        XCTAssert(square(5, 5, holding: "fighter", in: app).waitForExistence(timeout: 5), "Close up, the fighter went elsewhere")
        save(app, named: "0 touch 3 close")
    }

    /// Nothing may lie over the field: ten rows are the most there are.
    @MainActor func testTheTallestFieldFitsBetweenTheBars() throws {
        continueAfterFailure = false
        let app = launch()
        beginDuel(against: "A friend", first: "Vigil", on: "The Causeway", in: app)
        save(app, named: "0 touch 9 tallest field")

        let far = square(1, 3, in: app).frame, near = square(10, 3, in: app).frame
        XCTAssertGreaterThan(far.height, 0, "The far row isn't on the screen")
        for name in ["Vigil", "Brood"] {
            let score = app.descendants(matching: .any)
                .matching(NSPredicate(format: "label == %@ AND value BEGINSWITH '0'", name)).firstMatch
            XCTAssert(score.exists, "There is no score for \(name)")
            XCTAssertGreaterThanOrEqual(far.minY, score.frame.maxY, "The far row lies under the score")
        }
        for title in ["Pause", "Clone"] {
            let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
            XCTAssert(button.exists, "There is no button for \(title)")
            XCTAssertLessThanOrEqual(near.maxY, button.frame.minY, "The near row lies under \(title)")
        }

        middle(of: square(1, 1, in: app)).tap()
        XCTAssert(square(1, 1, holding: "fighter", in: app).waitForExistence(timeout: 10), "The far corner can't be tapped")
        XCTAssert(side("Brood", in: app).waitForExistence(timeout: 10))
        middle(of: square(10, 5, in: app)).tap()
        XCTAssert(square(10, 5, holding: "fighter", in: app).waitForExistence(timeout: 10), "The near corner can't be tapped")
    }

    /// From the first tap to the result and on to the next match.
    @MainActor func testAShortMatchCanBePlayedToItsEnd() throws {
        continueAfterFailure = false
        let app = launch()
        beginDuel(against: "A friend", first: "Vigil", score: "Short", in: app)

        // One of the fallen and a monster in the same ring are worth the whole match.
        let ring = [(3, 2), (4, 1), (4, 3), (5, 1), (5, 3), (6, 2)]
        let answers = [(5, 2), (8, 1), (8, 3), (8, 5), (8, 7)]
        XCTAssert(square(4, 2, holding: "fallen", in: app).waitForExistence(timeout: 5), "The Broken Span has changed")
        for (index, place) in ring.enumerated() {
            middle(of: square(place.0, place.1, in: app)).tap()
            guard index < answers.count else { break }
            XCTAssert(side("Brood", in: app).waitForExistence(timeout: 10), "The Vigil’s tap \(index + 1) sent nobody")
            middle(of: square(answers[index].0, answers[index].1, in: app)).tap()
            XCTAssert(side("Vigil", in: app).waitForExistence(timeout: 10), "The Brood’s tap \(index + 1) sent nobody")
        }
        let rematch = app.buttons["Rematch"]
        XCTAssert(rematch.waitForExistence(timeout: 15), "The match didn't end")
        sleep(1)
        save(app, named: "0 touch 4 result")
        rematch.tap()
        XCTAssert(invitation(in: app).waitForExistence(timeout: 15), "The next match didn't begin")
        middle(of: square(6, 4, in: app)).tap()
        XCTAssert(invitation(in: app).waitForNonExistence(timeout: 10), "The first tap of the next match sent nobody")
    }

    @MainActor func testTapsWorkInFirstLight() throws {
        continueAfterFailure = false
        let app = launch()
        let rules = app.buttons["How to play"], play = app.buttons["Play First Light"]
        press("Settings", in: app, until: rules)
        rules.tap()
        XCTAssert(play.waitForExistence(timeout: 5), "The rules didn't open")
        play.tap()

        let words = app.staticTexts["Send your first fighter."]
        XCTAssert(words.waitForExistence(timeout: 20), "First Light didn't begin")
        middle(of: square(6, 4, in: app)).tap()
        XCTAssert(words.waitForNonExistence(timeout: 10), "The first tap sent nobody")
        save(app, named: "0 touch 5 first light")
    }

    @MainActor func testTheComputerAnswersAndSkillsWork() throws {
        continueAfterFailure = false
        let app = launch()
        beginDuel(against: "The computer", first: "You", in: app)

        // Skills are half ready when a match begins, so Clone takes a few turns.
        let clone = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Clone'")).firstMatch
        XCTAssert(clone.waitForExistence(timeout: 5), "There is no seal for Clone")
        var places = [(6, 4), (3, 4), (8, 3), (4, 6), (9, 5), (2, 2), (7, 1), (5, 2)]
        while clone.value as? String != "Ready", !places.isEmpty {
            let (row, column) = places.removeFirst()
            // The computer may stand there by now.
            guard square(row, column, holding: "empty", in: app).exists else { continue }
            // Also right after the computer has closed a ring: every square is where it was.
            let target = square(row, column, in: app)
            let aim = "\(target.label) at \(target.frame)"
            middle(of: target).tap()
            XCTAssert(
                square(row, column, holding: "fighter", in: app).waitForExistence(timeout: 10),
                "A tap sent nobody. It was meant for \(aim). \(situation(in: app))")
            XCTAssert(side("You", in: app).waitForExistence(timeout: 20), "The computer didn't answer")
        }
        clone.tap()
        let next = app.staticTexts["Now send your fighter"]
        XCTAssert(next.waitForExistence(timeout: 10), "The seal didn't use Clone")
        save(app, named: "0 touch 6 clone")
    }

    /// From the title to the first fighter of a night.
    @MainActor func testANightCanBegin() throws {
        continueAfterFailure = false
        let app = launch()
        let begin = app.buttons["Begin"]
        press("The Night", in: app, until: begin)
        begin.tap()

        let skill = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Ready again after'")).firstMatch
        XCTAssert(skill.waitForExistence(timeout: 10), "The night offers no skill")
        skill.tap()
        let take = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Take '")).firstMatch
        XCTAssert(take.waitForExistence(timeout: 5), "The skill can't be taken")
        take.tap()

        let march = app.buttons["March"]
        XCTAssert(march.waitForExistence(timeout: 10), "There is no road")
        sleep(2)
        save(app, named: "0 touch 7 road")
        march.tap()
        XCTAssert(invitation(in: app).waitForExistence(timeout: 25), "The battle didn't begin")
        let free = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Empty, row 5'")).firstMatch
        XCTAssert(free.waitForExistence(timeout: 5))
        middle(of: free).tap()
        XCTAssert(invitation(in: app).waitForNonExistence(timeout: 10), "The first tap sent nobody")
        save(app, named: "0 touch 8 night")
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
        // The largest one has more words after its name.
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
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

    /// Opens Duel, chooses and begins. Returns when the board asks for its first tap.
    @MainActor private func beginDuel(
        against opponent: String, first: String, on field: String = "The Broken Span", score: String = "Standard",
        in app: XCUIApplication
    ) {
        let begin = app.buttons["Begin"]
        press("Duel", in: app, until: begin)
        for choice in [opponent, field, score, "Calm", first] {
            let button = app.buttons[choice]
            XCTAssert(button.waitForExistence(timeout: 5), "\(choice) can't be chosen")
            button.tap()
        }
        begin.tap()

        // Both sides face each other first. Then the board waits for its first tap.
        XCTAssert(side(first, in: app).waitForExistence(timeout: 20), "The match didn't begin")
        XCTAssert(invitation(in: app).waitForExistence(timeout: 10), "The board didn't ask for a tap")
    }

    /// A square as VoiceOver finds it, counted from the far left corner of the field.
    @MainActor private func square(
        _ row: Int, _ column: Int, holding content: String = "", in app: XCUIApplication
    ) -> XCUIElement {
        let place = "row \(row), column \(column)"
        let isThere = NSPredicate(format: "label CONTAINS %@", place)
        let holds = content.isEmpty ? NSPredicate(value: true) : NSPredicate(format: "label CONTAINS[c] %@", content)
        return app.descendants(matching: .any)
            .matching(NSCompoundPredicate(andPredicateWithSubpredicates: [isThere, holds])).firstMatch
    }

    /// What is on the screen, for the message of a test that fails.
    @MainActor private func situation(in app: XCUIApplication) -> String {
        save(app, named: "0 touch failed")
        let taken = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS 'row ' AND label CONTAINS 'column ' AND NOT label BEGINSWITH 'Empty'"))
        let scores = app.descendants(matching: .any).matching(NSPredicate(format: "label IN {'You', 'Vigil', 'Brood', 'Computer'}"))
        let squares = taken.allElementsBoundByIndex.map(\.label), words = app.staticTexts.allElementsBoundByIndex.map(\.label)
        let sides = scores.allElementsBoundByIndex.map { "\($0.label) \($0.value ?? "")" }
        return "Scores: \(sides). Words: \(words). Squares: \(squares)"
    }

    /// For a touch at this place on the screen, whatever is in front there.
    @MainActor private func middle(of element: XCUIElement) -> XCUICoordinate {
        let frame = element.frame
        return element.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: frame.width / 2, dy: frame.height / 2))
    }

    @MainActor private func save(_ app: XCUIApplication, named name: String) {
        let shot = app.screenshot()
        let environment = ProcessInfo.processInfo.environment
        guard let directory = environment["SNAPSHOT_DIR"] else { return }
        let device = environment["SIMULATOR_DEVICE_NAME"] ?? "device"
        try? shot.pngRepresentation.write(to: URL(filePath: directory).appending(path: "\(device) \(name).png"))
    }
}
