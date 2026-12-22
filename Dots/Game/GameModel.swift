import Observation

/// What the players agreed on before the match.
struct MatchOptions: Equatable {
    enum Opponent: String, Identifiable {
        case friend, computer

        var id: Self { self }
    }

    var opponent = Opponent.friend
    var level = ComputerPlayer.Level.hard
    var target = 5
    var first = Player.black
}

/// Runs one match: applies moves and plays the computer's turns.
@Observable
final class GameModel {
    enum Event: Equatable {
        case placed(Player)
        case captured(by: Player)
        case won(Player)
    }

    let options: MatchOptions
    private(set) var board: Board
    @ObservationIgnored var onEvent: (Event) -> Void = { _ in }
    @ObservationIgnored private var computerTurn: Task<Void, Never>?

    init(options: MatchOptions) {
        self.options = options
        board = Board(target: options.target, first: options.first)
    }

    var isComputerTurn: Bool {
        options.opponent == .computer && board.current == .red && !board.isFinished
    }

    var isUnderway: Bool { !board.dots.isEmpty && !board.isFinished }

    func name(of player: Player) -> String {
        switch (options.opponent, player) {
        case (.friend, .black): "Black"
        case (.friend, .red): "Red"
        case (.computer, .black): "You"
        case (.computer, .red): "Computer"
        }
    }

    /// Lets the computer open the match if it goes first.
    func start() {
        if board.dots.isEmpty { playComputerTurnIfNeeded() }
    }

    func place(at point: Point) {
        guard !isComputerTurn else { return }
        apply(point)
        playComputerTurnIfNeeded()
    }

    func restart() {
        stop()
        board = Board(target: options.target, first: options.first)
        start()
    }

    func stop() {
        computerTurn?.cancel()
        computerTurn = nil
    }

    private func apply(_ point: Point) {
        let before = board
        guard board.place(at: point) else { return }
        if let winner = board.winner {
            onEvent(.won(winner))
        } else if let captor = [Player.black, .red].first(where: {
            board.score(for: $0) > before.score(for: $0)
        }) {
            onEvent(.captured(by: captor))
        } else {
            onEvent(.placed(before.current))
        }
    }

    private func playComputerTurnIfNeeded() {
        guard isComputerTurn, computerTurn == nil else { return }
        let snapshot = board
        let level = options.level
        computerTurn = Task {
            let search = Task.detached { ComputerPlayer.bestMove(on: snapshot, level: level) }
            // A short pause so the reply is easy to follow.
            try? await Task.sleep(for: .milliseconds(450))
            let move = await search.value
            guard !Task.isCancelled else { return }
            computerTurn = nil
            if let move { apply(move) }
        }
    }
}
