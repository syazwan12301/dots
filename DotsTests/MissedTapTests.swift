import Testing
@testable import Dots

struct MissedTapTests {
    private func reason(at point: Point?, on board: Board, isWaiting: Bool = false) -> MissedTap? {
        MissedTap(at: point, on: board, isWaiting: isWaiting, isChoosingTarget: false)
    }

    @Test func everySquareThatCantBeAMoveHasAReason() {
        for field in Field.all {
            var board = Board(target: 5, field: field)
            guard let first = field.squares.filter(board.isLegal).min() else { continue }
            board.place(at: first)
            #expect(reason(at: first, on: board) == .taken)
            for point in field.squares.union(field.pits) {
                #expect((reason(at: point, on: board) == nil) == board.isLegal(point))
            }
            for point in field.fallen { #expect(reason(at: point, on: board) == .fallen) }
            for point in field.pits { #expect(reason(at: point, on: board) == .offField) }
            #expect(reason(at: nil, on: board) == .offField)
            #expect(reason(at: Point(column: 40, row: 0), on: board) == .offField)
        }
    }

    @Test func capturedGroundIsNamedEvenWhereItIsEmpty() {
        var board = Board(target: 5)
        // A wide ring round one monster and two empty squares.
        for move in [(1, 0), (1, 1), (2, 0), (9, 0), (3, 0), (9, 1), (0, 1), (9, 2), (4, 1), (9, 3),
                     (1, 2), (9, 4), (2, 2), (9, 5), (3, 2)] {
            board.place(at: Point(column: move.0, row: move.1))
        }
        #expect(board.score(for: .black) == 1)
        #expect(reason(at: Point(column: 1, row: 1), on: board) == .captured)
        #expect(reason(at: Point(column: 2, row: 1), on: board) == .captured)
    }

    @Test func theOthersTurnComesFirst() {
        #expect(reason(at: Point(column: 0, row: 0), on: Board(target: 5), isWaiting: true) == .waiting)
    }

    /// Everything a result needs for the next battle is there 1.2 s after the ring closes.
    @Test(arguments: 1...12)
    func theButtonsComeInTime(stones: Int) {
        let times = BoardTiming.capture(stones: stones, isPlaced: true)
        #expect(times.hit + ResultBeat.pause + ResultBeat.buttons - BoardTiming.fall <= 1.3)
        #expect(ResultBeat.quietPause + ResultBeat.buttons <= 1.2)
    }

    /// The lord's skill is ready, but a tap on its seal must not use it for him.
    @MainActor @Test(arguments: Trial.all)
    func aSealDoesNothingOnTheOthersTurn(trial: Trial) {
        var options = MatchOptions(trial: trial, skills: Skill.allCases)
        options.first = .red
        let model = GameModel(options: options)
        #expect(model.isComputerTurn)
        for skill in Skill.allCases {
            model.select(skill)
            model.use(skill, at: Point(column: 0, row: 0))
            model.use(skill)
        }
        #expect(model.selectedSkill == nil)
        #expect(model.recentSkill == nil)
        #expect(model.record.actions.isEmpty)
    }
}
