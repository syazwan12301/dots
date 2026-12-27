import Testing
@testable import Dots

struct MatchEndingTests {
    /// The ending of a match in which these sides close rings round one enemy each, in order.
    /// Whoever isn't at work misses the turn.
    private func ending(target: Int, rings: [Player]) -> (ending: MatchEnding?, winner: Player?) {
        var record = MatchRecord(options: MatchOptions(target: target))
        var board = record.start
        func act(_ action: MatchRecord.Action) {
            if board.apply(action) { record.actions.append(action) }
        }
        func place(_ column: Int, _ row: Int, by player: Player) {
            if board.current != player { act(.missTurn) }
            act(.place(Point(column: column, row: row)))
        }
        // Clear of the edge, the fallen and each other.
        for (middle, player) in zip([(0, -3), (0, 0), (0, 3), (2, -1)], rings) {
            let (column, row) = middle
            place(column, row, by: player.opponent)
            for (x, y) in [(-1, 0), (0, -1), (1, 0), (0, 1)] { place(column + x, row + y, by: player) }
        }
        return (MatchEnding(board: board, record: record), board.winner)
    }

    @Test func nobodyHasWonYet() {
        #expect(ending(target: 2, rings: [.black]) == (nil, nil))
    }

    @Test(arguments: [Player.black, .red])
    func oneRingIsEnough(winner: Player) {
        #expect(ending(target: 1, rings: [winner]) == (.firstRing, winner))
    }

    @Test(arguments: [Player.black, .red])
    func oneBehindIsClose(winner: Player) {
        #expect(ending(target: 2, rings: [winner, winner.opponent, winner]) == (.close, winner))
    }

    @Test func farBehindIsClear() {
        #expect(ending(target: 3, rings: [.black, .red, .black, .black]) == (.clear, .black))
    }

    @Test(arguments: Field.Place.allCases)
    func aFullFieldIsItsOwnEnding(place: Field.Place) {
        var record = MatchRecord(options: MatchOptions(target: 1_000, field: place))
        var board = record.start
        while !board.isFinished, let point = Field.named(place).squares.filter(board.isLegal).min() {
            let action = MatchRecord.Action.place(point)
            guard board.apply(action) else { break }
            record.actions.append(action)
        }
        let isLevel = board.score(for: .black) == board.score(for: .red)
        #expect(MatchEnding(board: board, record: record) == .fullField(isLevel: isLevel))
    }

    /// A match saved under other rules can't tell, so nothing is made up.
    @Test func aRecordThatDoesNotFitClaimsNoFirstRing() {
        var board = Board(target: 1)
        board.place(at: Point(column: 0, row: 0), by: .red)
        for (x, y) in [(-1, 0), (0, -1), (1, 0), (0, 1)] { board.place(at: Point(column: x, row: y), by: .black) }
        #expect(board.winner == .black)
        #expect(MatchEnding(board: board, record: MatchRecord(options: MatchOptions(target: 1))) == .close)
    }
}
