import Testing
@testable import Dots

/// Builds a position from text: `B` and `R` are dots, `.` is empty.
private func makeBoard(_ rows: String...) -> Board {
    var board = Board(columns: rows[0].count, rows: rows.count)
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
        let outside = board.place(at: at(-1, 0))
        #expect(!reused && !outside)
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

    @Test func boardEdgeIsNotAWall() {
        let board = makeBoard(
            "BRB",
            ".B.",
            "...")
        #expect(board.score(for: .black) == 0)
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

    @Test func blocksACapture() {
        var board = makeBoard(
            "......",
            "..B...",
            ".BR...",
            "......",
            "......",
            "......")
        board.place(at: at(3, 2), by: .black)
        var after = board
        after.place(at: ComputerPlayer.bestMove(on: board)!)
        after.place(at: at(2, 3), by: .black)
        #expect(after.score(for: .black) == 0)
    }

    /// Separate, concurrent cases so the games run in parallel.
    @Test(arguments: 0..<10)
    @concurrent func beatsRandomPlay(game: Int) async throws {
        var board = Board()
        while !board.isFinished {
            let move = board.current == .red
                ? ComputerPlayer.bestMove(on: board) : board.legalMoves.randomElement()
            let placed = board.place(at: try #require(move))
            try #require(placed)
        }
        #expect(board.leader == .red)
    }
}
