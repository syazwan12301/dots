import Observation

/// The time a player has left in Frenzy.
struct TurnClock: Equatable {
    /// The time left when the clock last started or stopped.
    fileprivate(set) var remaining: Duration
    /// When time runs out, or nil while the clock is stopped.
    fileprivate(set) var end: ContinuousClock.Instant?

    var timeLeft: Duration {
        guard let end else { return remaining }
        // It may be set to start in a moment.
        return min(remaining, max(.zero, ContinuousClock.now.duration(to: end)))
    }
}

/// What the last loop took, for sound, haptics and the picture.
struct Impact: Equatable {
    /// Who closed the loop.
    let player: Player
    /// Enemy fighters newly taken: turned to stone.
    let stones: Int
    /// What they are worth: more than `stones` if a bounty was among them.
    let points: Int
    /// The player's own captured fighters that this set free.
    let freed: Int
    /// Every square that newly changed hands, with a fighter on it or not.
    let region: Set<Point>
    /// The new fighter or skill target that closed the loop, or nil if it had none.
    let origin: Point?
    /// Whether it turned a deficit into the lead.
    let isComeback: Bool
    /// Whether the player now needs one more point to win.
    let isMatchPoint: Bool

    init?(by player: Player, at origin: Point?, from before: Board, to after: Board) {
        let (rival, old, new) = (player.opponent, before.score(for: player), after.score(for: player))
        guard new > old else { return nil }
        let held = after.land(of: player)
        region = held.subtracting(before.land(of: player))
        self.player = player
        self.origin = origin
        points = new - old
        stones = held.count { after.dot(at: $0) == rival && !(before.dot(at: $0) == rival && before.isCaptured($0)) }
        freed = after.freedDots(of: player, since: before)
        isComeback = old < before.score(for: rival) && new > after.score(for: rival)
        isMatchPoint = new == after.target - 1
    }
}

/// Runs one match: applies moves and plays the computer's turns.
@Observable
final class GameModel {
    /// Sent after the board has changed. A placed dot sends one of `placed`, `captured`
    /// or `won`. A skill sends `usedSkill`, then `captured`, `won` or `freed` if it did that too.
    enum Event: Equatable {
        case placed(Player)
        /// `lastImpact` holds the details.
        case captured(by: Player)
        /// This many of the player's captured dots are free again, and nobody captured any.
        case freed(Player, dots: Int)
        case usedSkill(Skill, at: Point?)
        case missedTurn(Player)
        /// `lastImpact` holds the winning capture.
        case won(Player)
        /// The board is back to the start of the player's last turn.
        case undone
    }

    let options: MatchOptions
    private(set) var board: Board
    /// Every action that led to the board, for saving the match and replaying it.
    private(set) var record: MatchRecord
    /// The skill used this turn.
    private(set) var recentSkill: Skill?
    /// The skill waiting for the player to pick a target.
    private(set) var selectedSkill: Skill?
    /// Runs only on a person's turn in Frenzy, once the first dot is down.
    private(set) var clock: TurnClock?
    /// Whether the last turn ended because time ran out.
    private(set) var lastTurnWasMissed = false
    /// The latest capture, until the next dot or skill.
    private(set) var lastImpact: Impact?
    /// True for a moment after a capture, while the board shows it. The computer and the
    /// Frenzy clock wait for it, but a person may already move.
    private(set) var isHolding = false
    /// True once a saved Frenzy match is opened, until `resume()`: nobody should lose time
    /// to a match they haven't seen yet.
    private(set) var isWaitingToResume = false
    /// Stops the clock and the computer, for example while a menu covers the board.
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            if isPaused {
                stopClock()
                computerTurn?.cancel()
                computerTurn = nil
            } else {
                runClock()
                if hasStarted { playComputerTurnIfNeeded() }
            }
        }
    }
    @ObservationIgnored var onEvent: (Event) -> Void = { _ in }
    @ObservationIgnored private var computerTurn: Task<Void, Never>?
    @ObservationIgnored private var countdown: Task<Void, Never>?
    @ObservationIgnored private var hasStarted = false
    /// When the camera has come down to the board. Until then a person may already move,
    /// but the computer and the clock wait.
    @ObservationIgnored private var opening: ContinuousClock.Instant?
    @ObservationIgnored private var hold: Task<Void, Never>?
    /// The board at the start of each of the player's turns.
    private var history: [Turn] = []
    /// True for a moment after a missed turn, so that a late tap doesn't
    /// play for the other player.
    @ObservationIgnored private var isHandingOver = false

    private struct Turn {
        let board: Board
        /// How many actions had led to it.
        let actionCount: Int
    }

    init(options: MatchOptions) {
        let record = MatchRecord(options: options)
        self.options = options
        self.record = record
        board = record.start
    }

    /// Goes on with a saved match, or returns nil if the record breaks the rules.
    init?(record: MatchRecord) {
        guard let replay = MatchReplay(record) else { return nil }
        options = record.options
        self.record = record
        board = replay.start
        for (index, step) in replay.enumerated() {
            if startsTurn(step.before) { history.append(Turn(board: step.before, actionCount: index)) }
            if case .use(let skill, _) = step.action { recentSkill = skill } else { recentSkill = nil }
            lastTurnWasMissed = step.action == .missTurn
            board = step.board
        }
        isWaitingToResume = isFrenzy && hasFirstDot && !board.isFinished
    }

    var isComputerTurn: Bool {
        options.opponent == .computer && board.current == .red && !board.isFinished
    }

    /// How long the board shows a capture before play goes on.
    var captureBeat: Duration { .milliseconds(isFrenzy ? 700 : 1_500) }

    private var isFrenzy: Bool { options.turnLimit != nil }

    /// Whether one more point wins the match for the player.
    func isMatchPoint(for player: Player) -> Bool {
        !board.isFinished && board.score(for: player) == board.target - 1
    }

    /// Whether the player has just won the Trial they are playing.
    var hasBeatenTrial: Bool { options.trial != nil && board.winner == .black }

    /// Whether anyone has placed a dot yet. A bomb can empty the board later on, so the
    /// dots alone don't tell.
    private var hasFirstDot: Bool {
        record.actions.contains { if case .place = $0 { true } else { false } }
    }

    var isUnderway: Bool { !board.dots.isEmpty && !board.isFinished }

    func name(of player: Player) -> String {
        switch (options.opponent, player) {
        case (.friend, .black): "Vigil"
        case (.friend, .red): "Brood"
        case (.computer, .black): "You"
        case (.computer, .red): options.trial?.keeper ?? "Computer"
        }
    }

    /// Lets the computer play if the match opens on its turn. The camera needs `time` to
    /// come down to the board.
    func start(after time: Duration = .zero) {
        hasStarted = true
        opening = time > .zero ? .now + time : nil
        playComputerTurnIfNeeded()
    }

    /// Goes on with a saved Frenzy match. The turn gets its full time again.
    func resume() {
        guard isWaitingToResume else { return }
        isWaitingToResume = false
        resetClock()
        playComputerTurnIfNeeded()
    }

    /// Whether a person may act now.
    private var takesInput: Bool { !isComputerTurn && !isHandingOver && !isWaitingToResume }

    func place(at point: Point) {
        guard takesInput else { return }
        apply(point)
        playComputerTurnIfNeeded()
    }

    /// Starts choosing a target for a skill, or cancels when given nil.
    func select(_ skill: Skill?) {
        guard let skill else {
            selectedSkill = nil
            return
        }
        guard takesInput, skill.needsTarget, board.status(of: skill) == .ready else { return }
        selectedSkill = skill
    }

    func useSelectedSkill(at target: Point) {
        if let selectedSkill { use(selectedSkill, at: target) }
    }

    /// Uses a skill for the player whose turn it is. They still place a dot after.
    func use(_ skill: Skill, at target: Point? = nil) {
        guard takesInput else { return }
        apply(skill, at: target)
    }

    /// Only Practice allows this: a Trial has stakes, and in a Duel it isn't one
    /// person's to take back.
    var canUndo: Bool {
        options.opponent == .computer && options.trial == nil && !isFrenzy
            && !history.isEmpty && !board.isFinished
    }

    /// Goes back to the start of the player's last turn, with any skill they used in it.
    func undo() {
        guard canUndo, let last = history.popLast() else { return }
        callOff()
        recentSkill = nil
        selectedSkill = nil
        lastImpact = nil
        board = last.board
        record.actions.removeSubrange(last.actionCount...)
        onEvent(.undone)
    }

    func restart() {
        stop()
        history = []
        lastImpact = nil
        recentSkill = nil
        selectedSkill = nil
        lastTurnWasMissed = false
        isWaitingToResume = false
        record = MatchRecord(options: options)
        board = record.start
        start()
    }

    /// Ends all activity until `start()`.
    func stop() {
        hasStarted = false
        callOff()
    }

    /// Drops whatever was about to happen: the computer's move, the clock and the hold.
    private func callOff() {
        computerTurn?.cancel()
        computerTurn = nil
        countdown?.cancel()
        clock = nil
        isHandingOver = false
        hold?.cancel()
        isHolding = false
    }

    /// Lets a capture sink in before the computer or the clock goes on.
    private func holdBeat() {
        hold?.cancel()
        isHolding = true
        hold = Task {
            try? await Task.sleep(for: captureBeat)
            guard !Task.isCancelled else { return }
            isHolding = false
            if !isPaused { runClock() }
        }
    }

    // MARK: - Frenzy

    private func resetClock() {
        countdown?.cancel()
        clock = nil
        guard let limit = options.turnLimit, hasFirstDot, !board.isFinished, !isComputerTurn, !isWaitingToResume else { return }
        clock = TurnClock(remaining: limit)
        if !isPaused { runClock() }
    }

    private func runClock() {
        guard !isHolding, clock?.end == nil, let remaining = clock?.remaining else { return }
        let end = max(.now, opening ?? .now) + remaining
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
        record.actions.append(.missTurn)
        clock = nil
        recentSkill = nil
        selectedSkill = nil
        lastImpact = nil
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
        remember(before)
        record.actions.append(.place(point))
        recentSkill = nil
        finish(from: before, at: point, sending: nil, otherwise: .placed(before.current))
    }

    private func apply(_ skill: Skill, at target: Point?) {
        let before = board
        guard board.use(skill, at: target) else { return }
        remember(before)
        record.actions.append(.use(skill, at: target))
        recentSkill = skill
        let freed = [before.current, before.current.opponent].lazy
            .map { (player: $0, dots: self.board.freedDots(of: $0, since: before)) }
            .first { $0.dots > 0 }
            .map { Event.freed($0.player, dots: $0.dots) }
        finish(from: before, at: target, sending: .usedSkill(skill, at: target), otherwise: freed)
    }

    /// Keeps the board for `undo`. Call it before the action is recorded.
    private func remember(_ before: Board) {
        if startsTurn(before) { history.append(Turn(board: before, actionCount: record.actions.count)) }
    }

    /// Whether the board is one a person is about to start their turn on.
    private func startsTurn(_ board: Board) -> Bool {
        let isComputer = options.opponent == .computer && board.current == .red
        return !isComputer && !board.placedThisTurn && recentSkill == nil
    }

    /// Brings everything up to date with the board, then sends `first` if there is one,
    /// and after it the capture or the win, or `event` if there was neither.
    private func finish(from before: Board, at origin: Point?, sending first: Event?, otherwise event: Event?) {
        selectedSkill = nil
        lastTurnWasMissed = false
        lastImpact = [Player.black, .red].lazy
            .compactMap { Impact(by: $0, at: origin, from: before, to: self.board) }.first
        hold?.cancel()
        isHolding = false
        if lastImpact != nil, !board.isFinished { holdBeat() }
        // A skill earns fresh time to place the dot.
        resetClock()

        // A handler may change the model, so these are read beforehand.
        let (winner, impact) = (board.winner, lastImpact)
        if let first { onEvent(first) }
        if let winner {
            onEvent(.won(winner))
        } else if let impact {
            onEvent(.captured(by: impact.player))
        } else if let event {
            onEvent(event)
        }
    }

    // MARK: - Computer

    private func playComputerTurnIfNeeded() {
        guard isComputerTurn, !isPaused, !isWaitingToResume, computerTurn == nil else { return }
        let level = options.level
        let style = options.style
        computerTurn = Task {
            defer { if !Task.isCancelled { computerTurn = nil } }
            // It thinks while the last capture is held, but moves only after.
            let skill = await search { ComputerPlayer.bestSkill(on: $0, level: level, style: style) }
            guard !Task.isCancelled else { return }
            if let skill {
                guard await pause(for: .milliseconds(isFrenzy ? 300 : 700)) else { return }
                apply(skill.skill, at: skill.target)
                // Long enough to see what the skill did.
                guard await pause(for: .milliseconds(isFrenzy ? 600 : 1_100)), !board.isFinished else { return }
            }
            // Double gives it a second dot.
            var isFirst = true
            while isComputerTurn {
                let start = ContinuousClock.now
                let choice = await search { ComputerPlayer.choose(on: $0, level: level, style: style) }
                guard !Task.isCancelled, let choice else { return }
                let delay = isFirst && skill == nil ? considering(choice, style: style) : .milliseconds(400)
                guard await pause(for: delay, since: start) else { return }
                apply(choice.point)
                isFirst = false
            }
        }
    }

    /// An obvious answer comes quickly, and a close call takes a while.
    private func considering(_ choice: ComputerPlayer.Choice, style: ComputerPlayer.Style) -> Duration {
        if isFrenzy { return .milliseconds(300) }
        return .milliseconds(Int((450 + 1_000 * choice.doubt) * style.patience.squareRoot()))
    }

    /// Waits until the board is done showing a capture and this much time has passed.
    /// Returns false if the turn was called off.
    private func pause(for duration: Duration, since start: ContinuousClock.Instant = .now) async -> Bool {
        if isHolding {
            await hold?.value
            guard !Task.isCancelled else { return false }
            // The hold was for watching, so the next step still needs a moment.
            try? await Task.sleep(for: min(duration, .milliseconds(350)))
        }
        try? await Task.sleep(until: max(start + duration, opening ?? start), clock: .continuous)
        return !Task.isCancelled
    }

    /// Thinks about the current board without holding up the screen.
    private func search<Result: Sendable>(
        _ think: @escaping @Sendable (Board) -> Result
    ) async -> Result {
        let snapshot = board
        let task = Task.detached { think(snapshot) }
        return await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
    }
}
