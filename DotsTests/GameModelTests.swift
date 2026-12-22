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
        #expect(events.last == .usedSkill(.clone))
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

    private func waitForPlayer(_ model: GameModel) async throws {
        for _ in 0..<100 where model.isComputerTurn { try await Task.sleep(for: .milliseconds(50)) }
        try #require(!model.isComputerTurn)
    }
}
