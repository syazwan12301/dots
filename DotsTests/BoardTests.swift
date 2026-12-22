import Testing
@testable import Dots

/// Builds a position from text: `B` and `R` are dots, `.` is empty.
private func makeBoard(_ rows: String...) -> Board {
    var board = Board(target: 100)
    for (row, line) in rows.enumerated() {
        for (column, character) in line.enumerated() where character != "." {
            board.place(at: Point(column: column, row: row), by: character == "B" ? .black : .red)
        }
    }
    return board
}

private func at(_ column: Int, _ row: Int) -> Point { Point(column: column, row: row) }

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

private struct SeededRandom: RandomNumberGenerator {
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
