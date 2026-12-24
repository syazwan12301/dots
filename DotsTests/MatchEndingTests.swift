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
        for (index, player) in rings.enumerated() {
            let column = index * 10
            place(column, 0, by: player.opponent)
            for (x, y) in [(-1, 0), (0, -1), (1, 0), (0, 1)] { place(column + x, y, by: player) }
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

    /// A fifth of the way to the target counts as close.
    @Test func longMatchesLeaveMoreRoom() {
        let even = Array(repeating: [Player.black, .red], count: 8).flatMap(\.self)
        #expect(ending(target: 10, rings: even + [.black, .black]) == (.close, .black))
        #expect(ending(target: 10, rings: even.dropLast(2) + [.black, .black, .black]) == (.clear, .black))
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
