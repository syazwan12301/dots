import Testing
@testable import Dots

struct GameModelTests {
    @Test func reportsCapturesAndTheWin() {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 2))
        var events: [GameModel.Event] = []
        model.onEvent = { events.append($0) }
        // Black surrounds a red dot at (0, 0), then one at (10, 0).
        let moves = [
            (0, -1), (0, 0), (0, 1), (10, 0), (1, 0), (20, 20), (-1, 0), (30, 30),
            (10, -1), (40, 40), (10, 1), (50, 50), (11, 0), (60, 60), (9, 0),
        ]
        for (column, row) in moves { model.place(at: Point(column: column, row: row)) }

        #expect(events.count == moves.count)
        #expect(events[0] == .placed(.black))
        #expect(events[1] == .placed(.red))
        #expect(events[6] == .captured(by: .black))
        #expect(events.last == .won(.black))
        #expect(model.board.winner == .black)
    }

    @Test func playAgainKeepsTheOptions() {
        let options = MatchOptions(opponent: .friend, target: 7, first: .red)
        let model = GameModel(options: options)
        model.place(at: Point(column: 0, row: 0))
        #expect(model.isUnderway)
        model.restart()
        #expect(model.board == Board(target: 7, first: .red))
    }

    @Test func computerOpensWhenItGoesFirstAndReplies() async throws {
        let model = GameModel(options: MatchOptions(opponent: .computer, level: .easy, first: .red))
        model.start()
        #expect(model.isComputerTurn)
        try await waitForPlayer(model)
        #expect(model.board.dots.count == 1)

        // Ignored while the computer is thinking.
        model.place(at: Point(column: 5, row: 5))
        model.place(at: Point(column: 6, row: 6))
        #expect(model.board.dots.count == 2)
        try await waitForPlayer(model)
        #expect(model.board.dots.count == 3)
    }

    @Test func skillKeepsTheTurnAndIsReported() {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: [.clone]))
        var events: [GameModel.Event] = []
        model.onEvent = { events.append($0) }
        model.place(at: Point(column: 0, row: 0))
        model.place(at: Point(column: 9, row: 9))
        model.use(.clone)
        #expect(events.last == .usedSkill(.clone, at: nil))
        #expect(model.recentSkill == .clone)
        #expect(model.board.current == .black)
        #expect(model.board.dots.count == 6)
        model.place(at: Point(column: 0, row: 5))
        #expect(model.recentSkill == nil)
    }

    @Test func pickingATargetUsesTheSelectedSkill() {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: Skill.allCases))
        let red = Point(column: 9, row: 9)
        model.place(at: Point(column: 0, row: 0))
        model.place(at: red)

        model.select(.ghost)
        #expect(model.selectedSkill == nil, "no dot is captured yet")
        model.select(.devour)
        #expect(model.selectedSkill == .devour)
        model.useSelectedSkill(at: Point(column: 0, row: 0))
        #expect(model.selectedSkill == .devour, "a wrong target keeps the skill selected")
        model.useSelectedSkill(at: red)
        #expect(model.selectedSkill == nil)
        #expect(model.board.dot(at: red) == .black)
        #expect(model.board.current == .black)
    }

    @Test func doubleGivesTwoDotsThenTheTurnPasses() {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: [.double], redSkills: []))
        model.use(.double)
        model.place(at: Point(column: 0, row: 0))
        #expect(model.board.current == .black)
        model.place(at: Point(column: 1, row: 0))
        #expect(model.board.current == .red)
        #expect(model.board.dots.count == 2)
        model.use(.double)
        #expect(model.recentSkill == nil, "red didn't bring it")
    }

    @Test func computerFinishesALoopWithDouble() async throws {
        let model = GameModel(options: MatchOptions(
            opponent: .computer, level: .easy, target: 50, skills: [], redSkills: [.double]))
        defer { model.stop() }
        var usedDouble = false
        model.onEvent = { if case .usedSkill(.double, _) = $0 { usedDouble = true } }
        // The player never links up, so the computer can close in on each dot.
        for column in 0..<20 where !usedDouble {
            model.place(at: Point(column: column * 5, row: 0))
            try await waitForPlayer(model)
        }
        #expect(usedDouble)
        #expect(model.board.current == .black)
    }

    // MARK: - Frenzy

    @Test func runningOutOfTimePassesTheTurn() async throws {
        let model = frenzy(.friend, skills: [.devour])
        defer { model.stop() }
        var events: [GameModel.Event] = []
        model.onEvent = { event in
            events.append(event)
            // A tap just after time runs out must not play for the other player.
            if case .missedTurn = event { model.place(at: Point(column: 5, row: 5)) }
        }
        model.place(at: Point(column: 0, row: 0))
        #expect(model.clock != nil)
        model.select(.devour)
        #expect(model.selectedSkill == .devour)

        try await wait { model.board.current == .black }
        #expect(events == [.placed(.black), .missedTurn(.red)])
        #expect(model.board.dots.count == 1)
        #expect(model.selectedSkill == nil)
        #expect(model.lastTurnWasMissed)

        // Then black is on the clock.
        try await wait { model.clock != nil }
        try await wait { model.board.current == .red }
        #expect(events.last == .missedTurn(.black))
    }

    @Test func computerPlaysWhenThePlayerIsTooSlow() async throws {
        let model = frenzy(.computer)
        defer { model.stop() }
        var missed = 0
        model.onEvent = { if $0 == .missedTurn(.black) { missed += 1 } }
        model.place(at: Point(column: 0, row: 0))
        #expect(model.clock == nil, "the computer isn't on the clock")
        try await wait { model.board.dots.count >= 4 }
        #expect(missed >= 2)
    }

    @Test func clockWaitsForTheFirstDotAndStopsWhilePaused() async throws {
        let model = frenzy(.friend)
        defer { model.stop() }
        #expect(model.clock == nil)
        model.place(at: Point(column: 0, row: 0))
        model.isPaused = true
        let left = try #require(model.clock).timeLeft
        try await Task.sleep(for: .milliseconds(600))
        #expect(model.clock?.timeLeft == left)
        #expect(model.board.current == .red)
        model.isPaused = false
        try await wait { model.board.current == .black }
    }

    @Test func pausingRightAfterAMissedTurnKeepsTheClock() async throws {
        let model = frenzy(.friend)
        defer { model.stop() }
        model.onEvent = { if case .missedTurn = $0 { model.isPaused = true } }
        model.place(at: Point(column: 0, row: 0))
        try await wait { model.isPaused }
        #expect(model.clock?.timeLeft == .milliseconds(300))
        model.isPaused = false
        model.place(at: Point(column: 3, row: 3))
        #expect(model.board.dot(at: Point(column: 3, row: 3)) == .black)
    }

    @Test func skillRestartsTheClock() async throws {
        let model = GameModel(options: MatchOptions(
            opponent: .friend, skills: [.clone], turnLimit: .seconds(60)))
        defer { model.stop() }
        model.place(at: Point(column: 0, row: 0))
        model.place(at: Point(column: 9, row: 9))
        let end = try #require(model.clock?.end)
        try await Task.sleep(for: .milliseconds(20))
        model.use(.clone)
        #expect(try #require(model.clock?.end) > end)
    }

    @Test func winningStopsTheClock() {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 1, turnLimit: .seconds(60)))
        for (column, row) in [(0, -1), (0, 0), (-1, 0), (9, 9), (1, 0), (8, 8), (0, 1)] {
            model.place(at: Point(column: column, row: row))
        }
        #expect(model.board.winner == .black)
        #expect(model.clock == nil)
    }

    @Test func normalModeHasNoClock() {
        let model = GameModel(options: MatchOptions(opponent: .friend))
        model.place(at: Point(column: 0, row: 0))
        #expect(model.clock == nil)
    }

    private func frenzy(_ opponent: MatchOptions.Opponent, skills: [Skill] = []) -> GameModel {
        GameModel(options: MatchOptions(
            opponent: opponent, level: .easy, skills: skills, turnLimit: .milliseconds(300)))
    }

    private func wait(until isDone: () -> Bool) async throws {
        for _ in 0..<1_000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        try #require(isDone())
    }

    private func waitForPlayer(_ model: GameModel) async throws {
        for _ in 0..<100 where model.isComputerTurn { try await Task.sleep(for: .milliseconds(50)) }
        try #require(!model.isComputerTurn)
    }
}
