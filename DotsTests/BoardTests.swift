import Testing
@testable import Dots

/// Builds a position from text: `B` and `R` are dots, `.` is empty.
private nonisolated func makeBoard(_ rows: String...) -> Board {
    var board = Board(target: 100)
    for (row, line) in rows.enumerated() {
        for (column, character) in line.enumerated() where character != "." {
            board.place(at: Point(column: column, row: row), by: character == "B" ? .black : .red)
        }
    }
    return board
}

private nonisolated func at(_ column: Int, _ row: Int) -> Point { Point(column: column, row: row) }

struct BoardTests {
    @Test func turnsAlternateAndPointsCannotBeReused() {
        var board = Board()
        #expect(board.current == .black)
        let first = board.place(at: at(3, 3))
        #expect(first)
        #expect(board.current == .red)
        let reused = board.place(at: at(3, 3))
        #expect(!reused)
        #expect(board.current == .red)
    }

    @Test func fourDiagonalDotsCaptureOne() {
        var board = makeBoard(
            ".....",
            "..B..",
            ".BRB.",
            ".....",
            ".....")
        #expect(board.score(for: .black) == 0)
        board.place(at: at(2, 3), by: .black)
        #expect(board.score(for: .black) == 1)
        #expect(board.isCaptured(at(2, 2)))
        let outline = CaptureOutline(board.captures[0])
        #expect(outline.lines.count == 4)
        #expect(outline.pieces.allSatisfy { $0.count == 3 })
    }

    @Test func scoreCountsEveryEnclosedDotAndClosesTheArea() {
        var board = makeBoard(
            ".BBB.",
            "BR.RB",
            ".BB..",
            ".....")
        board.place(at: at(3, 2), by: .black)
        #expect(board.score(for: .black) == 2)
        #expect(!board.isLegal(at(2, 1)))
    }

    @Test func openLoopCapturesNothing() {
        let board = makeBoard(
            "BRB",
            ".B.",
            "...")
        #expect(board.score(for: .black) == 0)
    }

    @Test func gridHasNoEdges() {
        var board = Board(target: 100)
        let center = at(-5_000, 9_000)
        board.place(at: center, by: .red)
        for point in center.sideNeighbors { board.place(at: point, by: .black) }
        #expect(board.score(for: .black) == 1)
    }

    @Test func reachingTheTargetWinsAndEndsTheMatch() {
        var board = Board(target: 2)
        for center in [at(0, 0), at(10, 10)] {
            #expect(board.winner == nil)
            board.place(at: center, by: .red)
            for point in center.sideNeighbors { board.place(at: point, by: .black) }
        }
        #expect(board.winner == .black)
        #expect(!board.isLegal(at(50, 50)))
    }

    /// The fast "can this close a loop?" check must never skip a real capture.
    @Test(arguments: 0..<20)
    func capturesMatchASlowSearch(seed: Int) {
        var random = SeededRandom(state: UInt64(seed) + 1)
        var board = Board(target: 1_000)
        for _ in 0..<90 {
            let point = at(Int.random(in: 0..<10, using: &random), Int.random(in: 0..<10, using: &random))
            board.place(at: point)
            for player in [Player.black, .red] {
                for row in 0..<10 {
                    for column in 0..<10 where board.isActive(at(column, row), for: player) {
                        #expect(canEscape(from: at(column, row), past: player.opponent, on: board))
                    }
                }
            }
        }
    }

    private func canEscape(from start: Point, past enemy: Player, on board: Board) -> Bool {
        var seen: Set<Point> = [start]
        var pending = [start]
        while let point = pending.popLast() {
            if !(0..<10).contains(point.column) || !(0..<10).contains(point.row) { return true }
            for next in point.sideNeighbors
            where !board.isActive(next, for: enemy) && seen.insert(next).inserted {
                pending.append(next)
            }
        }
        return false
    }

    /// The position in the original sketch: red needs the captured center dot to
    /// close its own loop, so red scores nothing.
    @Test func capturedDotsCannotFormALoop() {
        var board = makeBoard(
            ".....",
            "..B..",
            ".BRB.",
            "..B..",
            ".....",
            ".....")
        for point in [at(1, 3), at(3, 3), at(2, 4)] { board.place(at: point, by: .red) }
        #expect(board.score(for: .black) == 1)
        #expect(board.score(for: .red) == 0)
    }

    @Test func emptyLoopStaysOpenUntilAnEnemyDotEnters() {
        var board = makeBoard(
            ".....",
            "..B..",
            ".B.B.",
            "..B..",
            ".....")
        #expect(board.captures.isEmpty)
        #expect(board.isLegal(at(2, 2)))
        board.place(at: at(2, 2), by: .red)
        #expect(board.score(for: .black) == 1)
    }

    @Test func dotPlayedInsideALoopSurvivesIfItCapturesTheLoop() {
        var board = makeBoard(
            "......",
            "..BR..",
            ".B.BR.",
            "..BR..",
            "......")
        board.place(at: at(2, 2), by: .red)
        #expect(board.score(for: .red) == 1)
        #expect(board.score(for: .black) == 0)
    }

    @Test func capturingTheCaptorFreesPrisoners() {
        var board = makeBoard(
            ".....",
            "..B..",
            ".BRB.",
            "..B..",
            ".....")
        #expect(board.score(for: .black) == 1)
        let loop = [
            at(2, 0), at(1, 1), at(3, 1), at(0, 2), at(4, 2), at(1, 3), at(3, 3), at(2, 4),
        ]
        for point in loop { board.place(at: point, by: .red) }
        #expect(board.score(for: .red) == 4)
        #expect(board.score(for: .black) == 0)
        #expect(!board.isCaptured(at(2, 2)))
        #expect(board.captures.count == 1)
    }
}

private nonisolated struct SeededRandom: RandomNumberGenerator {
    var state: UInt64

    mutating func next() -> UInt64 {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return state ^ (state >> 29)
    }
}

struct LoopFinderTests {
    @Test func findsWhatIsMissing() throws {
        let board = makeBoard(
            ".....",
            "..B..",
            ".BR..",
            ".....",
            ".....")
        let missing = try #require(LoopFinder.missingPoints(around: at(2, 2), by: .black, on: board))
        #expect(Set(missing) == [at(3, 2), at(2, 3)])
    }

    @Test func goesAroundConnectedDots() throws {
        let board = makeBoard(
            ".....",
            "..B..",
            ".BRB.",
            ".BR..",
            ".....")
        let missing = try #require(LoopFinder.missingPoints(around: at(2, 2), by: .black, on: board))
        #expect(Set(missing) == [at(3, 3), at(2, 4)])
    }
}

struct ComputerPlayerTests {
    @Test func takesACapture() {
        var board = makeBoard(
            "......",
            "..R...",
            ".RBR..",
            "......",
            "......",
            "......")
        board.place(at: at(5, 5), by: .black)
        #expect(ComputerPlayer.bestMove(on: board) == at(2, 3))
    }

    /// It once kept threatening to win instead of winning.
    @Test(arguments: ComputerPlayer.Level.allCases)
    func finishesTheMatchWhenItCan(level: ComputerPlayer.Level) throws {
        var board = Board(target: 1)
        for point in [at(2, 2), at(12, 2), at(20, 20)] { board.place(at: point, by: .black) }
        for point in [at(12, 1), at(11, 2), at(2, 1), at(1, 2), at(3, 2)] {
            board.place(at: point, by: .red)
        }
        board.place(at: at(30, 30), by: .black)
        board.place(at: try #require(ComputerPlayer.bestMove(on: board, level: level)))
        #expect(board.winner == .red)
    }

    @Test func blocksACapture() throws {
        var board = makeBoard(
            "......",
            "..B...",
            ".BR...",
            "......",
            "......",
            "......")
        board.place(at: at(3, 2), by: .black)
        var after = board
        after.place(at: try #require(ComputerPlayer.bestMove(on: board)))
        after.place(at: at(2, 3), by: .black)
        #expect(after.score(for: .black) == 0)
    }

    @Test func opensAnEmptyBoard() {
        #expect(ComputerPlayer.bestMove(on: Board()) != nil)
    }

    @Test(arguments: ComputerPlayer.Level.allCases)
    func usesASkillThatCaptures(level: ComputerPlayer.Level) throws {
        // Black's last dot already encloses red, except for one red wall dot.
        var board = Board(target: 100, skills: [.devour])
        for point in [at(2, 2), at(2, 3), at(9, 9)] { board.place(at: point, by: .red) }
        for point in [at(2, 1), at(1, 2), at(3, 2)] { board.place(at: point, by: .black) }
        board.place(at: at(20, 20), by: .red)
        let choice = try #require(ComputerPlayer.bestSkill(on: board, level: level))
        #expect(choice.skill == .devour)
        #expect(choice.target == at(2, 3))
    }

    /// Separate, concurrent cases so the matches run in parallel.
    @Test(arguments: 0..<10)
    @concurrent func hardBeatsEasy(match: Int) async throws {
        var board = Board(target: 5, first: match.isMultiple(of: 2) ? .black : .red)
        var moves = 0
        while !board.isFinished, moves < 120 {
            let level: ComputerPlayer.Level = board.current == .red ? .hard : .easy
            let placed = board.place(at: try #require(ComputerPlayer.bestMove(on: board, level: level)))
            try #require(placed)
            moves += 1
        }
        #expect(board.winner == .red, "after \(moves) moves")
    }
}

struct SkillTests {
    private func board(_ rows: String..., skills: [Skill] = Skill.allCases, turn: Player = .red) -> Board {
        var board = Board(target: 100, skills: skills)
        for player in [Player.black, .red] {
            for (row, line) in rows.enumerated() {
                for (column, character) in line.enumerated()
                where character == (player == .black ? "B" : "R") {
                    board.place(at: at(column, row), by: player)
                }
            }
        }
        // A far-off dot from the other player sets whose turn it is.
        board.place(at: at(90, 90), by: turn.opponent)
        return board
    }

    @Test func cloneSummonsAnXAroundTheLastDot() {
        var board = Board(target: 100, skills: [.clone])
        #expect(board.status(of: .clone) == .noTarget)
        board.place(at: at(0, 0))
        board.place(at: at(1, 1))
        let used1 = board.use(.clone)
        #expect(used1)
        // The corner red already holds is left alone.
        #expect(board.dot(at: at(1, 1)) == .red)
        for corner in [at(-1, -1), at(1, -1), at(-1, 1)] { #expect(board.dot(at: corner) == .black) }
        #expect(board.current == .black, "a skill doesn't use up the turn")
    }

    @Test func cloneCanCompleteALoop() {
        var board = board(
            "......",
            "..B...",
            ".BRB..",
            "......",
            "......",
            turn: .black)
        board.place(at: at(3, 4), by: .black)
        board.place(at: at(50, 50), by: .red)
        let used2 = board.use(.clone)
        #expect(used2)
        #expect(board.score(for: .black) == 1)
    }

    @Test func devourTakesADotAndOpensItsLoop() {
        var board = board(
            ".....",
            "..B..",
            ".BRB.",
            "..B..",
            ".....")
        #expect(board.score(for: .black) == 1)
        let used3 = board.use(.devour, at: at(2, 1))
        #expect(used3)
        #expect(board.dot(at: at(2, 1)) == .red)
        #expect(board.score(for: .black) == 0)
        #expect(!board.isCaptured(at(2, 2)))
        #expect(board.captures.isEmpty)
    }

    @Test func devourCannotTakeCapturedOrOwnDots() {
        var board = board(
            ".....",
            "..B..",
            ".BRB.",
            "..B..",
            ".....",
            turn: .black)
        let refused4 = board.use(.devour, at: at(2, 2))
        #expect(!refused4)
        let refused5 = board.use(.devour, at: at(2, 1))
        #expect(!refused5)
        let refused6 = board.use(.devour, at: at(0, 0))
        #expect(!refused6)
        #expect(board.targets(for: .devour) == [at(90, 90)])
    }

    /// The position in the original sketch, where red was one dot short.
    @Test func ghostFinishesTheLoopInTheSketch() {
        var board = board(
            ".....",
            "..B..",
            ".BRB.",
            ".RBR.",
            "..R..",
            ".....")
        #expect(board.score(for: .black) == 1)
        #expect(board.score(for: .red) == 0)
        let used7 = board.use(.ghost, at: at(2, 2))
        #expect(used7)
        #expect(board.score(for: .red) == 1)
        // Black's loop lost its bottom dot, so the center is free again.
        #expect(board.score(for: .black) == 0)
        #expect(board.ghosts.isEmpty)
        #expect(board.isActive(at(2, 2), for: .red))
    }

    @Test func ghostStillCountsAsCaptured() {
        var board = board(
            ".....",
            "..B..",
            ".BRB.",
            "..B..",
            ".....")
        let used8 = board.use(.ghost, at: at(2, 2))
        #expect(used8)
        #expect(board.score(for: .black) == 1)
        #expect(board.isActive(at(2, 2), for: .red))
        #expect(!board.targets(for: .ghost).contains(at(2, 2)))
    }

    @Test(arguments: Skill.allCases)
    func cooldownCountsTheOwnersMoves(skill: Skill) {
        var board = board(
            ".....",
            "..B..",
            ".BRB.",
            "..B..",
            "....R")
        let target = skill.needsTarget ? board.targets(for: skill).first : nil
        let used9 = board.use(skill, at: target)
        #expect(used9)
        for left in stride(from: skill.cooldown, to: 0, by: -1) {
            #expect(board.status(of: skill) == .cooling(movesLeft: left))
            board.place(at: at(200 + left * 5, 0))
            board.place(at: at(200 + left * 5, 100))
        }
        #expect(board.cooldown(of: skill, for: .red) == 0)
        #expect(board.cooldown(of: skill, for: .black) == 0)
    }

    @Test func passingGivesTheTurnAwayWithoutCoolingDown() {
        var board = board("B.R", skills: [.devour])
        let used = board.use(.devour, at: at(0, 0))
        #expect(used)
        let dots = board.dots
        board.pass()
        #expect(board.current == .black)
        #expect(board.dots == dots)
        #expect(board.status(of: .devour) == .ready, "black hasn't used a skill")
        #expect(board.cooldown(of: .devour, for: .red) == 8)
    }

    @Test func oneSkillPerTurnAndOnlyEquippedOnes() {
        var both = board("B.R", skills: [.clone, .devour])
        let used10 = both.use(.devour, at: at(0, 0))
        #expect(used10)
        #expect(both.status(of: .clone) == .usedThisTurn)
        let refused11 = both.use(.clone)
        #expect(!refused11)
        let refused12 = both.use(.ghost)
        #expect(!refused12)
        var none = board("B.R", skills: [])
        let refused13 = none.use(.devour, at: at(0, 0))
        #expect(!refused13)
    }

    /// Random moves and skills must never leave a closed loop unscored, or a
    /// capture without a closed loop around it.
    @Test(arguments: 0..<30)
    @concurrent func boardStaysConsistent(seed: Int) async {
        var random = SeededRandom(state: UInt64(seed) + 77)
        var board = Board(target: 1_000, skills: Skill.allCases)
        for _ in 0..<110 {
            if let skill = Skill.allCases.randomElement(using: &random), board.status(of: skill) == .ready {
                let targets = board.targets(for: skill).sorted { ($0.row, $0.column) < ($1.row, $1.column) }
                board.use(skill, at: targets.randomElement(using: &random))
                check(board)
            }
            board.place(at: at(Int.random(in: 0..<9, using: &random), Int.random(in: 0..<9, using: &random)))
            check(board)
        }
    }

    private nonisolated func check(_ board: Board) {
        for (point, owner) in board.dots {
            let isClosedIn = !canEscape(from: point, past: owner.opponent, on: board)
            if isClosedIn { #expect(board.isCaptured(point) || !board.isActive(point, for: owner) || ownsArea(point, owner, board)) }
        }
        for capture in board.captures {
            for point in capture.region {
                for next in point.sideNeighbors where !capture.region.contains(next) {
                    #expect(board.isActive(next, for: capture.player))
                }
            }
        }
        let held = board.dots.keys.count { board.isCaptured($0) }
        #expect(held == board.score(for: .black) + board.score(for: .red))
        #expect(board.ghosts.allSatisfy(board.isCaptured))
    }

    /// With ghosts, loops can cross. Then the later capture wins the area.
    private nonisolated func ownsArea(_ point: Point, _ owner: Player, _ board: Board) -> Bool {
        board.captures.contains { $0.player == owner && $0.region.contains(point) }
    }

    private nonisolated func canEscape(from start: Point, past enemy: Player, on board: Board) -> Bool {
        var seen: Set<Point> = [start]
        var pending = [start]
        while let point = pending.popLast() {
            if board.bounds?.contains(point) != true { return true }
            for next in point.sideNeighbors
            where !board.isActive(next, for: enemy) && seen.insert(next).inserted {
                pending.append(next)
            }
        }
        return false
    }
}

struct LoadoutTests {
    @Test func savesAndRestores() {
        #expect(Loadout(rawValue: Loadout.standard.rawValue) == .standard)
        #expect(Loadout(rawValue: "").skills.isEmpty)
        #expect(Loadout(rawValue: "ghost,ghost,unknown,clone").skills == [.ghost, .clone])
    }

    @Test func equipsAndRemoves() {
        var loadout = Loadout(skills: [.devour])
        loadout.equip(.clone)
        loadout.equip(.clone)
        #expect(loadout.skills == [.devour, .clone])
        loadout.remove(.devour)
        #expect(loadout.skills == [.clone])
    }
}
