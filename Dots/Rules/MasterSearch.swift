/// Reads ahead for the strongest computer player.
///
/// Each side tries only its most promising moves, which come from the loops both
/// players could finish soonest. Depth grows until the work allowed is used up.
nonisolated struct MasterSearch {
    struct Move: Sendable {
        let cell: Int
        var value: Int
    }

    /// A win is worth this, less one for each move it takes.
    static let win = 1_000_000
    /// How many positions one decision may look at. It is a count rather than a time so
    /// that the same seed gives the same move, and the deadline is only a safety net for
    /// slow phones.
    static let budget = 6_000
    private static let widths = [20, 12, 9, 7]

    private let style: ComputerPlayer.Style
    private let deadline: ContinuousClock.Instant
    private var nodesLeft: Int
    /// How many moves ahead the last finished round looked.
    private(set) var depth = 0
    /// The player it plays for, whose style shapes the values.
    private let me: Int
    /// Squares that finish a loop too wide for a `Window`.
    private var wide: [Int] = []

    init(
        for board: SearchBoard, style: ComputerPlayer.Style,
        budget: Int = Self.budget, deadline: ContinuousClock.Instant
    ) {
        self.style = style
        self.deadline = deadline
        nodesLeft = budget
        me = board.current
        for player in 0..<2 { wide += board.wideThreats(of: player) }
    }

    private var isOver: Bool { nodesLeft <= 0 }

    /// The moves it considered with their values, best first.
    mutating func search(_ board: SearchBoard, maxDepth: Int = 12) -> [Move] {
        var moves = candidates(on: board, count: Self.widths[0], isForced: false)
        guard !moves.isEmpty else { return [] }
        while depth < maxDepth {
            var searched = moves
            var alpha = -Self.win * 2
            for index in searched.indices {
                var after = board
                after.place(at: searched[index].cell)
                // A little below the best, so that close calls get true values too.
                let value = value(
                    after, from: board.current, depth: depth, ply: 1, alpha: alpha - 30, beta: Self.win * 2)
                if isOver { break }
                searched[index].value = value
                alpha = max(alpha, value)
            }
            // An unfinished round can't be trusted.
            if isOver { break }
            moves = searched.sorted { ($0.value, $1.cell) > ($1.value, $0.cell) }
            depth += 1
            if abs(moves[0].value) > Self.win / 2 || moves.count == 1 { break }
        }
        return moves
    }

    /// What `after` is worth to `player`, who has just moved.
    private mutating func value(
        _ after: SearchBoard, from player: Int, depth: Int, ply: Int, alpha: Int, beta: Int
    ) -> Int {
        // Double gives the same player another dot.
        after.current == player
            ? search(after, depth: depth, ply: ply, alpha: alpha, beta: beta)
            : -search(after, depth: depth, ply: ply, alpha: -beta, beta: -alpha)
    }

    private mutating func search(_ board: SearchBoard, depth: Int, ply: Int, alpha: Int, beta: Int) -> Int {
        if let winner = board.winner { return winner == board.current ? Self.win - ply : ply - Self.win }
        nodesLeft -= 1
        if nodesLeft % 32 == 0, Task.isCancelled || ContinuousClock.now >= deadline { nodesLeft = 0 }
        if isOver { return 0 }

        let still = estimate(board)
        // Past the planned depth, only captures and answers to them are worth following.
        let isForced = depth <= 0
        var best = -Self.win * 2
        if isForced {
            guard depth > -4, board.prey.contains(where: { $0.distance <= 1 }) else { return still }
            best = still
            if best >= beta { return best }
        }
        var alpha = max(alpha, best)
        let width = isForced ? 4 : Self.widths[min(ply, Self.widths.count - 1)]
        let moves = candidates(on: board, count: width, isForced: isForced)
        if moves.isEmpty { return still }
        for move in moves {
            var after = board
            after.place(at: move.cell)
            let value = value(after, from: board.current, depth: depth - 1, ply: ply + 1, alpha: alpha, beta: beta)
            if isOver { return 0 }
            best = max(best, value)
            alpha = max(alpha, best)
            if alpha >= beta { break }
        }
        return best
    }

    // MARK: - Judging

    /// The worth of a position to the player about to move, in hundredths of a dot.
    func estimate(_ board: SearchBoard) -> Int {
        let (mover, rival) = (board.current, 1 - board.current)
        // The best captures each side has ready, and the best that one block can't stop.
        var ready: [(cell: Int, owner: Int, worth: Int, isSure: Bool)] = []
        var potential = [0.0, 0.0]
        for prey in board.prey {
            let hunter = 1 - prey.owner
            if prey.distance == 1 {
                prey.forEachMissing { cell in
                    if let index = ready.firstIndex(where: { $0.cell == cell && $0.owner == prey.owner }) {
                        ready[index].worth += prey.worth
                        ready[index].isSure = ready[index].isSure && prey.hasSpare
                    } else {
                        ready.append((cell, prey.owner, prey.worth, prey.hasSpare))
                    }
                }
            } else if prey.distance <= Window.limit {
                let weight = [0, 0, 20.0, 8.0, 3.0][prey.distance]
                // One player's loops are attack to them and defense to the other.
                let lean = hunter == me ? style.attack : style.defense
                let room = prey.distance > 2 ? style.territory : 1
                potential[hunter] += weight * lean * room * (1 + Double(Self.weight(prey) - 1) / 2)
            }
        }

        var gains = [0, 0]
        var second = 0
        for threat in ready {
            let hunter = 1 - threat.owner
            if hunter == rival {
                // What the rival still takes after the best single block.
                if threat.worth > gains[rival] {
                    second = max(second, threat.isSure ? threat.worth : gains[rival])
                } else {
                    second = max(second, threat.worth)
                }
            }
            gains[hunter] = max(gains[hunter], threat.worth)
        }
        if board.scores[mover] + gains[mover] >= board.targets[mover] { return Self.win / 2 - 1 }
        let left = board.targets[rival] - board.scores[rival]
        if second >= left { return 1 - Self.win / 2 }

        let answer = gains[rival] >= left ? Self.win / 4 : gains[rival] * 85
        let capture = gains[mover] == 0 ? Int.min : gains[mover] * 92 - answer
        let block = -second * 85
        let lead = (board.scores[mover] - board.scores[rival]) * 100
        // Being about to win counts for more than the points alone.
        let nerve = closeness(board, mover) - closeness(board, rival)
        return lead + nerve + max(capture, block) + Int(potential[mover] * 1.15 - potential[rival])
    }

    /// The giant's worth is out of all proportion, as it stands for the whole match.
    private static func weight(_ prey: SearchBoard.Prey) -> Int { min(prey.worth, 6) }

    private func closeness(_ board: SearchBoard, _ player: Int) -> Int {
        board.scores[player] * board.scores[player] * 60 / (board.targets[player] * board.targets[player])
    }

    // MARK: - Moves

    /// The most promising moves, best first. `isForced` leaves only captures and blocks.
    private func candidates(on board: SearchBoard, count: Int, isForced: Bool) -> [Move] {
        var moves: [Move] = []
        func add(_ cell: Int, _ value: Int) {
            guard board.isOpen(cell) else { return }
            if let index = moves.firstIndex(where: { $0.cell == cell }) {
                moves[index].value += value
            } else {
                moves.append(Move(cell: cell, value: value))
            }
        }

        for cell in wide { add(cell, 700) }
        for prey in board.prey where prey.distance <= (isForced ? 1 : Window.limit) {
            let isMine = prey.owner == board.current
            let value = switch prey.distance {
            case 1: isMine ? (prey.hasSpare ? 300 : 800) : 1_000
            case 2: isMine ? 110 : 120
            case 3: isMine ? 34 : 40
            default: isMine ? 10 : 12
            }
            prey.forEachMissing { add($0, value * Self.weight(prey)) }
            // Running out of a closing loop can work where blocking doesn't.
            if isMine, prey.distance <= 2 {
                for step in [-SearchBoard.size, -1, 1, SearchBoard.size] { add(prey.cell + step, 45) }
            }
        }
        if !isForced, let last = board.lastMove {
            for row in -1...1 {
                for column in -1...1 { add(last + row * SearchBoard.size + column, 6) }
            }
        }
        // Rows before columns, so that equal moves always come in the same order.
        moves.sort { ($0.value, $1.cell) > ($1.value, $0.cell) }
        return Array(moves.prefix(count))
    }
}

nonisolated extension SearchBoard {
    /// Squares where the player would capture right now with a loop too wide for the
    /// windows around the dots.
    fileprivate func wideThreats(of player: Int) -> [Int] {
        var known: Set<Int> = []
        for prey in prey where prey.owner != player && prey.distance == 1 {
            prey.forEachMissing { known.insert($0) }
        }
        var threats: [Int] = []
        for cell in Self.margin * Self.size..<(Self.size - Self.margin) * Self.size
        where isOpen(cell) && !known.contains(cell) && closesLoop(at: cell, for: player) {
            threats.append(cell)
        }
        return threats
    }
}
