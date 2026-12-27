/// Why nobody can be sent to a square that was tapped.
nonisolated enum MissedTap: Equatable, Sendable {
    /// It's the other side's turn, and this is not a person.
    case waiting
    case offField
    case fallen, colossus, wall, captured, taken
    /// A skill waits for one of the marked squares.
    case unmarked

    /// Nil when the tap could have been a move, or the match is over.
    init?(at point: Point?, on board: Board, isWaiting: Bool, isChoosingTarget: Bool) {
        guard !board.isFinished else { return nil }
        if isWaiting {
            self = .waiting
        } else if isChoosingTarget {
            self = .unmarked
        } else if let point, board.field?.contains(point) ?? true {
            if board.fallen.contains(point) {
                self = .fallen
            } else if board.colossus.contains(point) {
                self = .colossus
            } else if board.walls.contains(point) {
                self = .wall
            } else if board.land(of: .black).union(board.land(of: .red)).contains(point) {
                self = .captured
            } else if board.dot(at: point) != nil {
                self = .taken
            } else {
                return nil
            }
        } else {
            self = .offField
        }
    }
}
