/// How a match was won, for the words under the winner's name.
nonisolated enum MatchEnding: Equatable, Sendable {
    /// The winner had captured nothing until the last ring closed.
    case firstRing
    /// Either side could have won with the next ring.
    case close
    case clear
    /// Nobody could be sent any more.
    case fullField(isLevel: Bool)

    /// Nil while nobody has won.
    init?(board: Board, record: MatchRecord) {
        guard let winner = board.winner else { return nil }
        if board.ending == .fullField {
            self = .fullField(isLevel: board.score(for: .black) == board.score(for: .red))
        } else if !Self.hadRing(winner, before: record) {
            self = .firstRing
        } else {
            let lead = board.score(for: winner) - board.score(for: winner.opponent)
            self = lead <= max(1, board.target / 5) ? .close : .clear
        }
    }

    /// Whether the winner held captured ground at any time before the last move. A record
    /// that doesn't fit the rules can't tell, so it doesn't claim a first ring.
    private static func hadRing(_ winner: Player, before record: MatchRecord) -> Bool {
        guard !record.actions.isEmpty, record.board() != nil else { return true }
        var board = record.start
        for action in record.actions.dropLast() {
            if board.captures.contains(where: { $0.player == winner }) { return true }
            _ = board.apply(action)
        }
        return board.captures.contains { $0.player == winner }
    }
}
