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
    var skills: [Skill] = []
}

/// Runs one match: applies moves and plays the computer's turns.
@Observable
final class GameModel {
    enum Event: Equatable {
        case placed(Player)
        case captured(by: Player)
        case usedSkill(Skill)
        case won(Player)
    }

    let options: MatchOptions
    private(set) var board: Board
    /// The skill used this turn.
    private(set) var recentSkill: Skill?
    /// The skill waiting for the player to pick a target.
    private(set) var selectedSkill: Skill?
    @ObservationIgnored var onEvent: (Event) -> Void = { _ in }
    @ObservationIgnored private var computerTurn: Task<Void, Never>?

    init(options: MatchOptions) {
        self.options = options
        board = Board(target: options.target, first: options.first, skills: options.skills)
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

    /// Starts choosing a target for a skill, or cancels when given nil.
    func select(_ skill: Skill?) {
        guard let skill else {
            selectedSkill = nil
            return
        }
        guard !isComputerTurn, skill.needsTarget, board.status(of: skill) == .ready else { return }
        selectedSkill = skill
    }

    func useSelectedSkill(at target: Point) {
        if let selectedSkill { use(selectedSkill, at: target) }
    }

    /// Uses a skill for the player whose turn it is. They still place a dot after.
    func use(_ skill: Skill, at target: Point? = nil) {
        guard !isComputerTurn else { return }
        apply(skill, at: target)
    }

    func restart() {
        stop()
        recentSkill = nil
        selectedSkill = nil
        board = Board(target: options.target, first: options.first, skills: options.skills)
        start()
    }

    func stop() {
        computerTurn?.cancel()
        computerTurn = nil
    }

    private func apply(_ point: Point) {
        let before = board
        guard board.place(at: point) else { return }
        recentSkill = nil
        selectedSkill = nil
        report(changesSince: before, otherwise: .placed(before.current))
    }

    private func apply(_ skill: Skill, at target: Point?) {
        let before = board
        guard board.use(skill, at: target) else { return }
        recentSkill = skill
        selectedSkill = nil
        onEvent(.usedSkill(skill))
        report(changesSince: before, otherwise: nil)
    }

    private func report(changesSince before: Board, otherwise event: Event?) {
        if let winner = board.winner {
            onEvent(.won(winner))
        } else if let captor = [Player.black, .red].first(where: {
            board.score(for: $0) > before.score(for: $0)
        }) {
            onEvent(.captured(by: captor))
        } else if let event {
            onEvent(event)
        }
    }

    private func playComputerTurnIfNeeded() {
        guard isComputerTurn, computerTurn == nil else { return }
        let level = options.level
        computerTurn = Task {
            defer { if !Task.isCancelled { computerTurn = nil } }
            // Short pauses so each step is easy to follow.
            try? await Task.sleep(for: .milliseconds(450))
            let skill = await search { ComputerPlayer.bestSkill(on: $0, level: level) }
            guard !Task.isCancelled else { return }
            if let skill {
                apply(skill.skill, at: skill.target)
                try? await Task.sleep(for: .milliseconds(1_100))
                guard !Task.isCancelled, !board.isFinished else { return }
            }
            let move = await search { ComputerPlayer.bestMove(on: $0, level: level) }
            guard !Task.isCancelled, let move else { return }
            apply(move)
        }
    }

    /// Thinks about the current board without holding up the screen.
    private func search<Result: Sendable>(
        _ think: @escaping @Sendable (Board) -> Result
    ) async -> Result {
        let snapshot = board
        return await Task.detached { think(snapshot) }.value
    }
}
