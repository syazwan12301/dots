import Testing
@testable import Dots

struct GameModelTests {
    @Test func reportsCapturesAndTheWin() {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 2))
        var events: [GameModel.Event] = []
        model.onEvent = { events.append($0) }
        // Black surrounds a red dot at (0, 0), then one at (0, -3).
        let moves = [
            (0, -1), (0, 0), (0, 1), (0, -3), (1, 0), (3, 2), (-1, 0), (-3, 2),
            (0, -4), (3, -4), (0, -2), (-3, -4), (1, -3), (1, 4), (-1, -3),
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
        #expect(model.board == options.board)
    }

    @Test func computerOpensWhenItGoesFirstAndReplies() async throws {
        let model = GameModel(options: MatchOptions(opponent: .computer, level: .easy, first: .red))
        model.start()
        #expect(model.isComputerTurn)
        try await waitForPlayer(model)
        #expect(model.board.dots.count == 1)

        // Ignored while the computer is thinking.
        model.place(at: Point(column: 3, row: 2))
        model.place(at: Point(column: -3, row: 2))
        #expect(model.board.dots.count == 2)
        try await waitForPlayer(model)
        #expect(model.board.dots.count == 3)
    }

    @Test func skillKeepsTheTurnAndIsReported() {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: [.clone], cooldowns: [:]))
        var events: [GameModel.Event] = []
        model.onEvent = { events.append($0) }
        model.place(at: Point(column: 0, row: 0))
        model.place(at: Point(column: 3, row: 2))
        model.use(.clone)
        #expect(events.last == .usedSkill(.clone, at: nil))
        #expect(model.recentSkill == .clone)
        #expect(model.board.current == .black)
        #expect(model.board.dots.count == 6)
        model.place(at: Point(column: 0, row: 3))
        #expect(model.recentSkill == nil)
    }

    @Test func pickingATargetUsesTheSelectedSkill() {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: Skill.allCases, cooldowns: [:]))
        let red = Point(column: 3, row: 2)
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
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: [.double], redSkills: [], cooldowns: [:]))
        play([(3, 2), (-3, 2)], on: model)
        model.use(.double)
        model.place(at: Point(column: 0, row: 0))
        #expect(model.board.current == .black)
        model.place(at: Point(column: 1, row: 0))
        #expect(model.board.current == .red)
        #expect(model.board.dots.count == 4)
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
        while !usedDouble, let point = model.board.field?.squares.filter(model.board.isLegal).min() {
            model.place(at: point)
            try await waitForPlayer(model)
        }
        #expect(usedDouble)
        #expect(model.board.current == .black)
    }

    // MARK: - Captures

    @Test func impactTellsWhatALoopTook() throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 4, skills: [.bounty], cooldowns: [:]))
        defer { model.stop() }
        var events: [GameModel.Event] = []
        model.onEvent = { events.append($0) }
        // Red takes one first, then black closes a loop round three points' worth.
        play([(1, -4), (-1, 1), (3, 2), (0, -3), (1, -3), (2, -3)], on: model)
        // (1, -4) and (1, -3) are black; red needs the ring round both.
        play([(-1, 0), (0, -4), (-2, 1), (2, -4), (0, 1), (1, -5), (-3, 3), (1, -2)], on: model)
        let first = try #require(model.lastImpact)
        #expect(events.last == .captured(by: .red))
        #expect(first.player == .red)
        #expect(first.stones == 2 && first.points == 2 && first.freed == 0)
        #expect(first.region == [Point(column: 1, row: -4), Point(column: 1, row: -3)])
        #expect(first.origin == Point(column: 1, row: -2))
        #expect(!first.isComeback && !first.isMatchPoint)
        #expect(model.isHolding)

        model.use(.bounty, at: Point(column: -1, row: 1))
        #expect(model.lastImpact == nil, "a skill that takes nothing clears it")
        model.place(at: Point(column: -1, row: 2))
        let second = try #require(model.lastImpact)
        #expect(second.stones == 1 && second.points == 3)
        #expect(second.isComeback && second.isMatchPoint)
        #expect(model.isMatchPoint(for: .black) && !model.isMatchPoint(for: .red))
    }

    @Test func reportsDotsSetFree() {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 9, first: .red, skills: [.devour], cooldowns: [:]))
        defer { model.stop() }
        var events: [GameModel.Event] = []
        model.onEvent = { events.append($0) }
        play([(0, -1), (0, 0), (-1, 0), (3, -4), (1, 0), (3, 2), (0, 1)], on: model)
        #expect(events.last == .captured(by: .red))
        let target = Point(column: 0, row: 1)
        model.use(.devour, at: target)
        #expect(events.suffix(2) == [.usedSkill(.devour, at: target), .freed(.black, dots: 1)])
        #expect(!model.isHolding)
    }

    @Test func tellsWhatHappensToTheFallen() throws {
        // On the Broken Span one of the fallen stands at (-2, -2).
        var options = MatchOptions(opponent: .friend, target: 9, first: .red, skills: [.devour], cooldowns: [:])
        options.field = .span
        let model = GameModel(options: options)
        defer { model.stop() }
        let fallen = Point(column: -2, row: -2)
        #expect(model.board.fallen.contains(fallen))
        play([(-3, -2), (2, 2), (-2, -3), (0, 2), (-2, -1), (3, 0), (-1, -2)], on: model)
        let impact = try #require(model.lastImpact)
        #expect(impact.player == .red && impact.fallen == [fallen])
        #expect(impact.points == 2 && impact.stones == 0)
        #expect(model.lostFallen.isEmpty)
        model.use(.devour, at: Point(column: -1, row: -2))
        #expect(model.lostFallen == [fallen])
        model.place(at: Point(column: 0, row: -4))
        #expect(model.lostFallen.isEmpty)
    }

    @Test func computerWaitsWhileACaptureIsShown() async throws {
        // Black is one dot from closing a loop, whatever the computer would have played.
        var record = MatchRecord(options: MatchOptions(opponent: .computer, level: .easy, target: 9))
        record.actions = [(0, -1), (0, 0), (-1, 0), (3, -4), (1, 0), (3, 2)].map {
            .place(Point(column: $0.0, row: $0.1))
        }
        let model = try #require(GameModel(record: record))
        defer { model.stop() }
        model.start()
        model.place(at: Point(column: 0, row: 1))
        #expect(model.isHolding)
        let count = model.board.dots.count
        let start = ContinuousClock.now
        try await waitForPlayer(model)
        #expect(ContinuousClock.now - start >= model.captureBeat)
        #expect(!model.isHolding)
        #expect(model.board.dots.count == count + 1)
    }

    @Test func clockStartsAfterACaptureIsShown() async throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 9, turnLimit: .seconds(60)))
        defer { model.stop() }
        play([(0, -1), (0, 0), (-1, 0), (3, -4), (1, 0), (3, 2), (0, 1)], on: model)
        #expect(model.isHolding)
        #expect(model.clock?.timeLeft == .seconds(60))
        #expect(model.clock?.end == nil)
        try await wait { !model.isHolding }
        #expect(model.clock?.end != nil)
    }

    @Test func computerWaitsWhilePaused() async throws {
        let model = GameModel(options: MatchOptions(opponent: .computer, level: .easy, first: .red))
        defer { model.stop() }
        model.isPaused = true
        model.start()
        try await Task.sleep(for: .milliseconds(900))
        #expect(model.board.dots.isEmpty)
        model.isPaused = false
        try await waitForPlayer(model)
        model.place(at: Point(column: 3, row: 2))
        model.isPaused = true
        try await Task.sleep(for: .milliseconds(1_600))
        #expect(model.board.dots.count == 2)
        model.isPaused = false
        try await waitForPlayer(model)
        #expect(model.board.dots.count == 3)
    }

    @Test func unpausingAfterStopStartsNothing() async throws {
        let model = GameModel(options: MatchOptions(opponent: .computer, level: .easy))
        model.start()
        model.place(at: Point(column: 0, row: 0))
        model.isPaused = true
        model.stop()
        model.isPaused = false
        try await Task.sleep(for: .milliseconds(1_600))
        #expect(model.board.dots.count == 1)
    }

    /// Undo calls off the computer's move, but the match goes on.
    @Test func theComputerStillResumesAfterUndo() async throws {
        let model = GameModel(options: MatchOptions(opponent: .computer, level: .easy))
        defer { model.stop() }
        model.start()
        model.place(at: Point(column: 0, row: 0))
        model.undo()
        model.place(at: Point(column: 1, row: 0))
        model.isPaused = true
        model.isPaused = false
        try await waitForPlayer(model)
        #expect(model.board.dots.count == 2)
    }

    // MARK: - Undo

    @Test func undoTakesBackATurnAndTheAnswer() async throws {
        let model = GameModel(options: MatchOptions(opponent: .computer, level: .easy, skills: [.clone], redSkills: [], cooldowns: [:]))
        defer { model.stop() }
        #expect(!model.canUndo)
        model.place(at: Point(column: 0, row: 0))
        try await waitForPlayer(model)
        let before = model.board
        model.use(.clone)
        model.place(at: Point(column: 3, row: 2))
        // Also while the computer is thinking.
        #expect(model.isComputerTurn && model.canUndo)
        var events: [GameModel.Event] = []
        model.onEvent = { events.append($0) }
        model.undo()
        #expect(events == [.undone])
        #expect(model.board == before, "the skill comes back too")
        #expect(model.board.status(of: .clone) == .ready)
        #expect(model.recentSkill == nil)
        try await Task.sleep(for: .milliseconds(1_600))
        #expect(model.board == before, "the computer's answer was called off")

        model.place(at: Point(column: 3, row: 2))
        try await waitForPlayer(model)
        model.undo()
        model.undo()
        #expect(model.board.dots.isEmpty)
        #expect(!model.canUndo)
    }

    /// Until the fighter is sent, a skill costs nothing to take back, in every kind of match.
    @Test func aSkillCanBeTakenBack() throws {
        let trial = try #require(Trial.all.first)
        var night = MatchOptions(opponent: .computer, skills: [.clone], cooldowns: [:])
        night.night = true
        var lord = MatchOptions(trial: trial, skills: [.clone])
        lord.cooldowns = [:]
        for options in [MatchOptions(opponent: .friend, skills: [.clone], cooldowns: [:]), lord, night] {
            var record = MatchRecord(options: options)
            record.actions = [(0, 0), (3, 2)].map { .place(Point(column: $0.0, row: $0.1)) }
            let model = try #require(GameModel(record: record))
            #expect(model.offersUndo)
            let before = model.board
            for _ in 0..<2 {
                model.use(.clone)
                #expect(model.board != before && model.canUndo)
                model.undo()
                #expect(model.board == before)
                #expect(model.record == record)
            }
        }
        let frenzy = GameModel(options: MatchOptions(
            opponent: .friend, skills: [.double], turnLimit: .seconds(60), cooldowns: [:]))
        play([(0, 0), (3, 2)], on: frenzy)
        frenzy.use(.double)
        #expect(frenzy.recentSkill == .double)
        frenzy.stop()
        #expect(!frenzy.offersUndo && !frenzy.canUndo)
    }

    @Test func theNightAllowsOneUndoABattle() throws {
        var options = MatchOptions(opponent: .computer)
        options.night = true
        var record = MatchRecord(options: options)
        record.actions = [(0, 0), (1, 0), (0, 1), (1, 1)].map { .place(Point(column: $0.0, row: $0.1)) }
        let model = try #require(GameModel(record: record))
        #expect(model.canUndo)
        model.undo()
        #expect(model.record.undos == 1 && model.record.actions.count == 2)
        #expect(!model.canUndo && model.offersUndo)
        // Nor after coming back to it later.
        let resumed = try #require(GameModel(record: model.record))
        #expect(!resumed.canUndo)
    }

    @Test func undoIsForPracticeOnly() async throws {
        let trial = try #require(Trial.all.first)
        for options in [
            MatchOptions(opponent: .friend), MatchOptions(trial: trial, skills: []),
            MatchOptions(opponent: .computer, turnLimit: .seconds(60)),
        ] {
            let model = GameModel(options: options)
            defer { model.stop() }
            model.place(at: Point(column: 0, row: 0))
            #expect(!model.canUndo)
            model.undo()
            #expect(model.board.dots.count == 1)
        }
    }

    private func play(_ moves: [(Int, Int)], on model: GameModel) {
        for (column, row) in moves { model.place(at: Point(column: column, row: row)) }
    }

    // MARK: - Frenzy

    @Test func runningOutOfTimePassesTheTurn() async throws {
        let model = frenzy(.friend, first: .red, skills: [.devour])
        defer { model.stop() }
        var events: [GameModel.Event] = []
        model.onEvent = { event in
            events.append(event)
            // A tap just after time runs out must not play for the other player.
            if case .missedTurn = event { model.place(at: Point(column: 3, row: 2)) }
        }
        model.place(at: Point(column: 0, row: 0))
        #expect(model.clock != nil)
        model.select(.devour)
        #expect(model.selectedSkill == .devour)

        try await wait { model.board.current == .red }
        #expect(events == [.placed(.red), .missedTurn(.black)])
        #expect(model.board.dots.count == 1)
        #expect(model.selectedSkill == nil)
        #expect(model.lastTurnWasMissed)

        // Then red is on the clock.
        try await wait { model.clock != nil }
        try await wait { model.board.current == .black }
        #expect(events.last == .missedTurn(.red))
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
        model.place(at: Point(column: 3, row: 2))
        #expect(model.board.dot(at: Point(column: 3, row: 2)) == .black)
    }

    @Test func skillRestartsTheClock() async throws {
        let model = GameModel(options: MatchOptions(
            opponent: .friend, skills: [.clone], turnLimit: .seconds(60), cooldowns: [:]))
        defer { model.stop() }
        model.place(at: Point(column: 0, row: 0))
        model.place(at: Point(column: 3, row: 2))
        let end = try #require(model.clock?.end)
        try await Task.sleep(for: .milliseconds(20))
        model.use(.clone)
        #expect(try #require(model.clock?.end) > end)
    }

    /// The camera is still on its way to the board when the first fighter lands.
    @Test func frenzyLosesNoTimeToTheOpening() throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, turnLimit: .seconds(2)))
        defer { model.stop() }
        let start = ContinuousClock.now
        model.start(after: .seconds(1.6))
        model.place(at: Point(column: 0, row: 0))
        #expect(model.board.dots.count == 1)
        let clock = try #require(model.clock)
        #expect(clock.timeLeft == .seconds(2))
        #expect(try #require(clock.end) >= start + .seconds(3.6))
    }

    @Test func bombingTheWholeBoardKeepsTheClock() throws {
        let model = GameModel(options: MatchOptions(opponent: .friend, skills: [.bomb], turnLimit: .seconds(60), cooldowns: [:]))
        defer { model.stop() }
        // Black's turn again once red has answered, with both dots in one box.
        play([(0, 0), (1, 0)], on: model)
        model.use(.bomb, at: Point(column: 0, row: 0))
        #expect(model.board.dots.isEmpty)
        #expect(model.clock != nil)

        let resumed = try #require(GameModel(record: model.record))
        #expect(resumed.isWaitingToResume)
        resumed.resume()
        #expect(resumed.clock != nil)
        resumed.stop()
    }

    @Test func winningStopsTheClock() {
        let model = GameModel(options: MatchOptions(opponent: .friend, target: 1, turnLimit: .seconds(60)))
        for (column, row) in [(0, -1), (0, 0), (-1, 0), (3, -4), (1, 0), (3, 2), (0, 1)] {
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

    private func frenzy(_ opponent: MatchOptions.Opponent, first: Player = .black, skills: [Skill] = []) -> GameModel {
        GameModel(options: MatchOptions(
            opponent: opponent, level: .easy, first: first, skills: skills, turnLimit: .milliseconds(300), cooldowns: [:]))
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
