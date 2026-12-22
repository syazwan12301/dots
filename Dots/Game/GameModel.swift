import Observation

/// Runs one match: applies moves and plays the computer's turns.
@Observable
final class GameModel {
    enum Opponent {
        case friend, computer
    }

    let opponent: Opponent
    private(set) var board = Board()
    @ObservationIgnored private var computerTurn: Task<Void, Never>?

    init(opponent: Opponent) {
        self.opponent = opponent
    }

    var isComputerTurn: Bool {
        opponent == .computer && board.current == .red && !board.isFinished
    }

    func name(of player: Player) -> String {
        switch (opponent, player) {
        case (.friend, .black): "Black"
        case (.friend, .red): "Red"
        case (.computer, .black): "You"
        case (.computer, .red): "Computer"
        }
    }

    func place(at point: Point) {
        guard !isComputerTurn, board.place(at: point) else { return }
        if isComputerTurn { playComputerTurn() }
    }

    func restart() {
        computerTurn?.cancel()
        board = Board(columns: board.columns, rows: board.rows)
    }

    private func playComputerTurn() {
        let snapshot = board
        computerTurn = Task {
            let search = Task.detached { ComputerPlayer.bestMove(on: snapshot) }
            // A short pause so the reply is easy to follow.
            try? await Task.sleep(for: .milliseconds(400))
            let move = await search.value
            guard !Task.isCancelled, let move else { return }
            board.place(at: move)
        }
    }
}
