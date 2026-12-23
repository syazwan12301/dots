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
    /// Red's own skills, or nil to share black's.
    var redSkills: [Skill]?
    /// How long a player has to move, or nil to play without a clock.
    var turnLimit: Duration?

    static let frenzyLimit = Duration.seconds(2)
}

/// The time a player has left in Frenzy.
struct TurnClock: Equatable {
    /// The time left when the clock last started or stopped.
    fileprivate(set) var remaining: Duration
    /// When time runs out, or nil while the clock is stopped.
    fileprivate(set) var end: ContinuousClock.Instant?

    var timeLeft: Duration {
        guard let end else { return remaining }
        return max(.zero, ContinuousClock.now.duration(to: end))
    }
}

/// Runs one match: applies moves and plays the computer's turns.
@Observable
final class GameModel {
    enum Event: Equatable {
        case placed(Player)
        case captured(by: Player)
        case usedSkill(Skill, at: Point?)
        case missedTurn(Player)
        case won(Player)
    }

    let options: MatchOptions
    private(set) var board: Board
    /// The skill used this turn.
    private(set) var recentSkill: Skill?
    /// The skill waiting for the player to pick a target.
    private(set) var selectedSkill: Skill?
    /// Runs only on a person's turn in Frenzy, once the first dot is down.
    private(set) var clock: TurnClock?
    /// Whether the last turn ended because time ran out.
    private(set) var lastTurnWasMissed = false
    /// Stops the clock, for example while a menu covers the board.
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            if isPaused { stopClock() } else { runClock() }
        }
    }
    @ObservationIgnored var onEvent: (Event) -> Void = { _ in }
    @ObservationIgnored private var computerTurn: Task<Void, Never>?
    @ObservationIgnored private var countdown: Task<Void, Never>?
    /// True for a moment after a missed turn, so that a late tap doesn't
    /// play for the other player.
    @ObservationIgnored private var isHandingOver = false

    init(options: MatchOptions) {
        self.options = options
        board = Self.newBoard(options)
    }

    private static func newBoard(_ options: MatchOptions) -> Board {
        Board(
            target: options.target, first: options.first,
            skills: options.skills, redSkills: options.redSkills)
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
        guard !isComputerTurn, !isHandingOver else { return }
        apply(point)
        playComputerTurnIfNeeded()
    }

    /// Starts choosing a target for a skill, or cancels when given nil.
    func select(_ skill: Skill?) {
        guard let skill else {
            selectedSkill = nil
            return
        }
        guard !isComputerTurn, !isHandingOver, skill.needsTarget, board.status(of: skill) == .ready else { return }
        selectedSkill = skill
    }

    func useSelectedSkill(at target: Point) {
        if let selectedSkill { use(selectedSkill, at: target) }
    }

    /// Uses a skill for the player whose turn it is. They still place a dot after.
    func use(_ skill: Skill, at target: Point? = nil) {
        guard !isComputerTurn, !isHandingOver else { return }
        apply(skill, at: target)
    }

    func restart() {
        stop()
        recentSkill = nil
        selectedSkill = nil
        lastTurnWasMissed = false
        board = Self.newBoard(options)
        start()
    }

    func stop() {
        computerTurn?.cancel()
        computerTurn = nil
        countdown?.cancel()
        clock = nil
        isHandingOver = false
    }

    // MARK: - Frenzy

    private func resetClock() {
        countdown?.cancel()
        clock = nil
        guard let limit = options.turnLimit, isUnderway, !isComputerTurn else { return }
        clock = TurnClock(remaining: limit)
        if !isPaused { runClock() }
    }

    private func runClock() {
        guard let remaining = clock?.remaining else { return }
        let end = ContinuousClock.now + remaining
        clock?.end = end
        countdown = Task {
            try? await Task.sleep(until: end, clock: .continuous)
            if !Task.isCancelled { missTurn() }
        }
    }

    private func stopClock() {
        countdown?.cancel()
        if isHandingOver {
            isHandingOver = false
            resetClock()
        } else if let timeLeft = clock?.timeLeft {
            clock?.remaining = timeLeft
            clock?.end = nil
        }
    }

    private func missTurn() {
        let player = board.current
        board.pass()
        clock = nil
        recentSkill = nil
        selectedSkill = nil
        lastTurnWasMissed = true
        isHandingOver = !isComputerTurn
        onEvent(.missedTurn(player))
        if isHandingOver {
            countdown = Task {
                try? await Task.sleep(for: .milliseconds(400))
                guard !Task.isCancelled else { return }
                isHandingOver = false
                resetClock()
            }
        } else {
            playComputerTurnIfNeeded()
        }
    }

    // MARK: - Moves

    private func apply(_ point: Point) {
        let before = board
        guard board.place(at: point) else { return }
        recentSkill = nil
        selectedSkill = nil
        lastTurnWasMissed = false
        resetClock()
        report(changesSince: before, otherwise: .placed(before.current))
    }

    private func apply(_ skill: Skill, at target: Point?) {
        let before = board
        guard board.use(skill, at: target) else { return }
        recentSkill = skill
        selectedSkill = nil
        lastTurnWasMissed = false
        // A skill earns fresh time to place the dot.
        resetClock()
        onEvent(.usedSkill(skill, at: target))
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
        let isFrenzy = options.turnLimit != nil
        computerTurn = Task {
            defer { if !Task.isCancelled { computerTurn = nil } }
            // Short pauses so each step is easy to follow.
            try? await Task.sleep(for: .milliseconds(isFrenzy ? 300 : 450))
            let skill = await search { ComputerPlayer.bestSkill(on: $0, level: level) }
            guard !Task.isCancelled else { return }
            if let skill {
                apply(skill.skill, at: skill.target)
                try? await Task.sleep(for: .milliseconds(isFrenzy ? 800 : 1_100))
                guard !Task.isCancelled, !board.isFinished else { return }
            }
            // Double gives it a second dot.
            while isComputerTurn {
                let move = await search { ComputerPlayer.bestMove(on: $0, level: level) }
                guard !Task.isCancelled, let move else { return }
                apply(move)
                guard isComputerTurn else { return }
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
            }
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
