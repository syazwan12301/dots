import Testing
@testable import Dots

private nonisolated func at(_ column: Int, _ row: Int) -> Point { Point(column: column, row: row) }

/// Builds a position from text: `B` and `R` are stones, `.` is empty.
private nonisolated func makeBoard(_ rows: String..., skills: [Skill] = [], target: Int = 5) -> Board {
    var board = Board(target: target, skills: skills)
    for (row, line) in rows.enumerated() {
        for (column, character) in line.enumerated() where character != "." {
            board.place(at: at(column, row), by: character == "B" ? .black : .red)
        }
    }
    return board
}

private nonisolated let solo = BoardNames(black: "You", red: "Computer", viewer: .black)

struct BoardAccessibilityTests {
    // MARK: - One crossing

    @Test func positionsCountFromTheCenterThenFromTheLastMove() {
        var board = Board()
        #expect(BoardSpeech(board: board).label(for: at(0, 0)) == "Empty, center")
        #expect(BoardSpeech(board: board).label(for: at(-2, 1)) == "Empty, 2 left, 1 down")
        board.place(at: at(3, 3))
        let speech = BoardSpeech(board: board)
        #expect(speech.label(for: at(3, 3)) == "Onyx stone, last move")
        #expect(speech.label(for: at(5, 2)) == "Empty, 2 right, 1 up")
        #expect(speech.label(for: at(3, 7)) == "Empty, 4 down")
    }

    @Test func stonesAreNamedForTheListener() {
        let board = makeBoard("BR")
        #expect(BoardSpeech(board: board, names: solo).label(for: at(0, 0)) == "Your stone, 1 left")
        #expect(BoardSpeech(board: board, names: solo).label(for: at(1, 0)) == "Computer stone, last move")
        #expect(BoardSpeech(board: board).label(for: at(0, 0)) == "Onyx stone, 1 left")
    }

    @Test func capturedGhostBountyAndGroundAreNamed() {
        var board = makeBoard(
            ".BBB",
            "BR.B",
            ".BBB", skills: [.ghost])
        #expect(board.score(for: .black) == 1)
        let speech = BoardSpeech(board: board)
        #expect(speech.label(for: at(1, 1)).hasPrefix("Ember captured stone"))
        #expect(speech.label(for: at(2, 1)).hasPrefix("Ground held by Onyx"))
        #expect(speech.refusal(at: at(2, 1)) == "Captured ground is out of play")

        if board.current == .black { board.pass() }
        board.use(.ghost, at: at(1, 1))
        #expect(BoardSpeech(board: board).label(for: at(1, 1)).hasPrefix("Ember captured ghost stone"))
    }

    @Test func wallsAndBountiesAreNamed() {
        var board = makeBoard("BR", skills: [.wall, .bounty])
        #expect(board.current == .black)
        board.use(.bounty, at: at(1, 0))
        #expect(BoardSpeech(board: board).label(for: at(1, 0)) == "Ember bounty stone, last move")
        board.place(at: at(0, 1))
        board.use(.wall, at: at(1, 1))
        let speech = BoardSpeech(board: board)
        #expect(speech.label(for: at(1, 1)) == "Wall, 1 right")
        #expect(speech.refusal(at: at(1, 1)) == "A wall closes this crossing")
    }

    // MARK: - Threats

    @Test func emptyCrossingsSayWhatTheyCapture() {
        let board = makeBoard(
            ".B.",
            "BR.",
            ".B.")
        let speech = BoardSpeech(board: board, names: solo)
        #expect(speech.value(for: at(2, 1)) == "You can capture 1 stone here")
        #expect(speech.value(for: at(5, 5)) == nil)
        #expect(speech.value(for: at(1, 1)) == "You need 1 more to surround it, 1 right from it")
        #expect(speech.closings() == [.init(captor: .black, point: at(2, 1), stones: 1, points: 1)])
    }

    @Test func bountiesCountInAThreat() {
        var board = makeBoard(
            ".B.",
            "BR.",
            ".B.", skills: [.bounty])
        if board.current == .red { board.pass() }
        board.use(.bounty, at: at(1, 1))
        #expect(BoardSpeech(board: board).value(for: at(2, 1)) == "Onyx can capture 1 stone for 3 points here")
    }

    @Test func theInsideOfAnEnemyLoopIsATrap() {
        var board = makeBoard(
            ".R.",
            "R.R",
            ".R.")
        if board.current == .red { board.pass() }
        #expect(BoardSpeech(board: board, names: solo).value(for: at(1, 1)) == "A stone here would be captured")
    }

    @Test func everyClosingReallyCaptures() {
        let board = makeBoard(
            "..BB..R",
            ".BRRB.R",
            "..B..R.",
            "RR.RRB.",
            "RBB.R..",
            ".RR....", target: 100)
        let closings = BoardSpeech(board: board).closings()
        #expect(!closings.isEmpty)
        for closing in closings {
            var after = board
            after.place(at: closing.point, by: closing.captor)
            #expect(after.score(for: closing.captor) == board.score(for: closing.captor) + closing.points)
        }
        // And none is missing.
        for row in -2...8 {
            for column in -2...9 where board.isLegal(at(column, row)) {
                for captor in [Player.black, .red] {
                    var after = board
                    after.place(at: at(column, row), by: captor)
                    let gains = after.score(for: captor) > board.score(for: captor)
                    #expect(gains == closings.contains { $0.point == at(column, row) && $0.captor == captor })
                }
            }
        }
    }

    // MARK: - Surroundings and summaries

    @Test func surroundingsAreGrouped() {
        let board = makeBoard(
            ".B...",
            "B...R",
            "..R..")
        #expect(
            BoardSpeech(board: board, names: solo).surroundings(of: at(1, 1))
                == "Your stones up and left. Computer stone down right. Further out, Computer stone 3 right.")
        #expect(BoardSpeech(board: Board()).surroundings(of: at(0, 0)) == "Nothing next to it.")
    }

    @Test func theBoardIsSummed() {
        #expect(
            BoardSpeech(board: Board()).boardSummary(closings: [])
                == "The board is empty. Onyx 0, Ember 0, first to 5. Onyx's turn.")
        let speech = BoardSpeech(
            board: makeBoard(
                ".B.",
                "BR.",
                ".B."), names: solo)
        #expect(
            speech.boardSummary(closings: speech.closings())
                == "You 0, Computer 0, first to 5. 4 stones across 2 columns and 3 rows. "
                + "You can capture at 1 right, 1 up from the last move. Computer's turn.")
    }

    // MARK: - Changes

    @Test func movesAreAnnounced() {
        let empty = Board()
        var one = empty
        one.place(at: at(0, 0))
        var two = one
        two.place(at: at(2, -1))
        #expect(change(empty, one, solo) == "Placed.")
        #expect(change(one, two, solo) == "Computer placed at 2 right, 1 up from the last move.")
        #expect(change(empty, one) == "Onyx placed at the center. Ember's turn.")
        #expect(change(one, one) == nil)
    }

    @Test func capturesAndWinsAreAnnounced() {
        let before = makeBoard(
            ".B.",
            "BR.",
            ".B.", target: 2)
        var after = before
        after.pass()
        let turn = after
        after.place(at: at(2, 1))
        #expect(change(turn, after, solo) == "Placed. You captured 1 stone. You 1, Computer 0.")

        var quick = makeBoard(
            ".B.",
            "BR.",
            ".B.", target: 1)
        quick.pass()
        var won = quick
        won.place(at: at(2, 1))
        #expect(change(quick, won, solo) == "Placed. You captured 1 stone. You win, 1 to 0.")
    }

    @Test func aMissedTurnIsAnnounced() {
        let before = makeBoard("B")
        var after = before
        after.pass()
        #expect(change(before, after, solo) == "Time ran out. Your turn.")
    }

    @Test func undoneAndResumedMatchesAreAnnounced() {
        let before = makeBoard("B")
        var after = before
        after.place(at: at(3, 0))
        #expect(change(after, before) == "Move taken back. Ember's turn.")
        #expect(change(Board(), after, solo) == "You 0, Computer 0, first to 5. "
            + "2 stones across 4 columns and 1 row. Your turn.")
    }

    @Test(arguments: Skill.allCases)
    func everySkillIsAnnounced(skill: Skill) {
        var board = makeBoard(
            ".RRR.",
            "RB..R",
            ".RRR.",
            ".....",
            "BR...", skills: [skill], target: 100)
        if board.current == .red { board.pass() }
        let before = board
        #expect(board.status(of: skill) == .ready)
        let target = board.targets(for: skill).sorted { ($0.row, $0.column) < ($1.row, $1.column) }.first
        let used = board.use(skill, at: skill.needsTarget ? target : nil)
        #expect(used)
        let text = change(before, board, solo) ?? ""
        #expect(text.hasPrefix("You used \(skill.spokenName), "), "\(text)")
        #expect(text.contains("Now place your stone"), "\(text)")
    }

    @Test func selectingASkillSaysHowManyPlacesItHas() {
        let board = makeBoard("BR.R", skills: [.devour])
        var turn = board
        if turn.current == .red { turn.pass() }
        let idle = BoardSpeech(board: turn, names: solo)
        let choosing = BoardSpeech(board: turn, names: solo, selectedSkill: .devour)
        #expect(choosing.announcement(from: idle) == "Devour, 2 places to use it.")
        #expect(idle.announcement(from: choosing) == nil)
        #expect(choosing.value(for: at(1, 0)) == "Devour can be used here")
        #expect(choosing.refusal(at: at(2, 0)) == "Devour can't be used here")
        #expect(choosing.hint(for: at(1, 0)) == "Uses Devour here")
        #expect(idle.usableSkills(at: at(1, 0)) == [.devour])
        #expect(idle.usableSkills(at: at(0, 0)).isEmpty)
    }

    @Test func waitingAndTakenCrossingsAreRefused() {
        let board = makeBoard("B")
        let waiting = BoardSpeech(board: board, names: solo, acceptsMoves: false)
        #expect(waiting.refusal(at: at(3, 3)) == "Computer is still playing")
        #expect(waiting.hint(for: at(3, 3)) == nil)
        let ready = BoardSpeech(board: board)
        #expect(ready.refusal(at: at(0, 0)) == "There is already a stone here")
        #expect(ready.hint(for: at(3, 3)) == "Places Ember's stone")
    }

    // MARK: - Finding a way around

    @Test func rotorsStepThroughOneKindInReadingOrder() {
        let board = makeBoard(
            "B.R",
            ".B.")
        let speech = BoardSpeech(board: board, names: solo)
        let mine = speech.points(of: .ownStones, closings: [])
        #expect(mine == [at(0, 0), at(1, 1)])
        #expect(speech.points(of: .enemyStones, closings: []) == [at(2, 0)])
        #expect(BoardSpeech.next(in: mine, after: at(0, 0), forward: true) == at(1, 1))
        #expect(BoardSpeech.next(in: mine, after: at(1, 1), forward: true) == nil)
        #expect(BoardSpeech.next(in: mine, after: at(2, 0), forward: false) == at(0, 0))
    }

    @Test func theWindowIsBoundedAndHoldsTheMiddle() {
        let all = BoardSpeech.window(columns: 0...8, rows: 0...18, around: at(4, 9))
        #expect(all.count == 9 * 19)
        for middle in [at(0, 0), at(50, 50), at(99, 199)] {
            let some = BoardSpeech.window(columns: 0...99, rows: 0...199, around: middle)
            #expect(some.count <= 300)
            #expect(some.count > 200)
            #expect(some.contains(middle))
        }
        let thin = BoardSpeech.window(columns: 0...3, rows: 0...999, around: at(2, 500))
        #expect(thin.count == 300)
    }

    @Test func switchControlGetsAFewUsefulStops() {
        let board = makeBoard(
            ".B.",
            "BR.",
            ".B.")
        let speech = BoardSpeech(board: board)
        #expect(speech.keyPoints(around: at(9, 9), closings: speech.closings()) == [at(9, 9), at(2, 1), at(1, 2)])
        #expect(speech.keyPoints(around: at(1, 2), closings: speech.closings(), limit: 1) == [at(1, 2)])
    }

    @Test func directionsMoveOneStep() {
        #expect(at(5, 5).moved(.up) == at(5, 4))
        #expect(at(5, 5).moved(.downLeft, by: 3) == at(2, 8))
    }

    private func change(_ old: Board, _ new: Board, _ names: BoardNames = BoardNames()) -> String? {
        BoardSpeech(board: new, names: names).announcement(from: BoardSpeech(board: old, names: names))
    }
}
