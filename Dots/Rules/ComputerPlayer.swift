/// Picks moves for the computer by looking at its move and the best reply.
nonisolated enum ComputerPlayer {
    enum Level: String, CaseIterable, Sendable {
        /// Takes captures it sees, but doesn't watch for yours.
        case easy
        /// Also blocks captures and plans loops several moves ahead.
        case hard
    }

    static func bestMove(on board: Board, level: Level = .hard) -> Point? {
        guard !board.isFinished else { return nil }
        guard !board.dots.isEmpty else { return Point(column: 0, row: 0) }

        // With two dots to place, finish a loop that needs both.
        if board.dotsLeft > 1, let pair = bestPair(on: board) { return pair.points.first }

        // Only moves close to existing dots matter.
        var nearby: Set<Point> = []
        for dot in board.dots.keys {
            for row in -2...2 {
                for column in -2...2 {
                    nearby.insert(Point(column: dot.column + column, row: dot.row + row))
                }
            }
        }

        let plans = level == .hard ? planValues(on: board) : [:]
        var best: (moves: [Point], value: Int) = ([], .min)
        for move in nearby where board.isLegal(move) {
            let value = evaluate(move, on: board, level: level) + plans[move, default: 0]
            if value > best.value {
                best = ([move], value)
            } else if value == best.value {
                best.moves.append(move)
            }
        }
        return best.moves.randomElement()
    }

    /// A skill worth using before the next move, if any.
    static func bestSkill(on board: Board, level: Level = .hard) -> (skill: Skill, target: Point?)? {
        let me = board.current
        let lead = lead(on: board, for: me)
        let threat = level == .hard ? bestReply(on: board, for: me.opponent).gain : 0
        let chance = bestReply(on: board, for: me).gain
        var best: (skill: Skill, target: Point?, value: Int)?

        for skill in board.skills(of: me) where board.status(of: skill) == .ready {
            if skill == .double {
                guard let pair = bestPair(on: board) else { continue }
                if pair.wins { return (skill, nil) }
                let value = (pair.gain - chance) * 100
                if value >= 50, value > best?.value ?? 0 { best = (skill, nil, value) }
                continue
            }

            // A wall is only for stopping a capture.
            if skill == .wall, threat == 0 { continue }

            var targets = board.targets(for: skill)
            // There are many places to try, so only look around the last move.
            if skill.affectsBox || skill == .wall, let last = board.lastMove {
                targets = targets.filter {
                    abs($0.column - last.column) <= 4 && abs($0.row - last.row) <= 4
                }
            }
            for target in skill.needsTarget ? targets.map(Optional.some) : [nil] {
                var after = board
                after.use(skill, at: target)
                if after.winner == me { return (skill, target) }
                if after.winner != nil { continue }

                var value = (self.lead(on: after, for: me) - lead) * 100
                if level == .hard {
                    if threat > 0 {
                        value += (threat - bestReply(on: after, for: me.opponent).gain) * 60
                    }
                    if skill == .clone, targets.count >= 3 { value += 50 }
                }
                if skill == .bounty, let target {
                    // Best right before a capture, or when one is close.
                    value += (bestReply(on: after, for: me).gain - chance) * 80
                    if level == .hard,
                       LoopFinder.missingPoints(around: target, by: me, on: board)?.count == 2 {
                        value += 55
                    }
                }
                if skill == .bomb, let target {
                    let dots = target.box.compactMap(board.dot)
                    value += (dots.count { $0 != me } - dots.count { $0 == me }) * 5
                }
                if value >= 50, value > best?.value ?? 0 { best = (skill, target, value) }
            }
        }
        return best.map { ($0.skill, $0.target) }
    }

    /// The two dots that together capture the most, when one isn't enough.
    private static func bestPair(on board: Board) -> (points: [Point], gain: Int, wins: Bool)? {
        let me = board.current
        let start = lead(on: board, for: me)
        var best: (points: [Point], gain: Int, wins: Bool)?
        for (dot, owner) in board.dots where owner != me && !board.isCaptured(dot) {
            guard let points = LoopFinder.missingPoints(around: dot, by: me, on: board),
                  points.count == 2 else { continue }
            var after = board
            for point in points { after.place(at: point, by: me) }
            if after.winner == me { return (points, 20, true) }
            let gain = lead(on: after, for: me) - start
            if gain > best?.gain ?? 0 { best = (points, gain, false) }
        }
        return best
    }

    private static func evaluate(_ move: Point, on board: Board, level: Level) -> Int {
        let me = board.current
        var after = board
        after.place(at: move, by: me)
        if after.winner == me { return 1_000_000 }

        let lead = lead(on: after, for: me)
        let shape = shape(of: move, on: board, for: me)
        if level == .easy { return lead * 100 + shape + Int.random(in: 0...12) }

        let reply = bestReply(on: after, for: me.opponent)
        if reply.wins { return -1_000_000 + shape }
        let nextThreat = bestReply(on: after, for: me).gain
        return (lead - reply.gain) * 100 + nextThreat * 25 + shape
    }

    /// Scores intersections that would extend the computer's shortest loops or
    /// break the opponent's. The closer a loop is to done, the more it matters.
    private static func planValues(on board: Board) -> [Point: Int] {
        var values: [Point: Int] = [:]
        for (dot, owner) in board.dots where !board.isCaptured(dot) {
            guard let missing = LoopFinder.missingPoints(around: dot, by: owner.opponent, on: board)
            else { continue }
            let value = switch missing.count {
            case ...2: 60
            case 3: 25
            case 4: 8
            default: 0
            }
            for point in missing where value > 0 { values[point, default: 0] += value }
        }
        return values
    }

    private static func lead(on board: Board, for player: Player) -> Int {
        board.score(for: player) - board.score(for: player.opponent)
    }

    /// The most the player could gain by moving next, and whether that wins.
    private static func bestReply(on board: Board, for player: Player) -> (gain: Int, wins: Bool) {
        let start = lead(on: board, for: player)
        let groups = groups(on: board, for: player)
        let moves = Set(groups.keys.flatMap(\.ring))
        var best = 0
        for move in moves where board.isLegal(move) {
            // Only joining a group to itself closes a loop.
            let joined = board.links(at: move, for: player).compactMap { groups[$0] }
            guard Set(joined).count < joined.count else { continue }
            var after = board
            after.place(at: move, by: player)
            if after.winner == player { return (20, true) }
            best = max(best, lead(on: after, for: player) - start)
        }
        return (best, false)
    }

    /// Numbers each connected group of the player's dots.
    private static func groups(on board: Board, for player: Player) -> [Point: Int] {
        var groups: [Point: Int] = [:]
        var next = 0
        for start in board.dots.keys where board.isActive(start, for: player) && groups[start] == nil {
            groups[start] = next
            var pending = [start]
            while let point = pending.popLast() {
                for neighbor in point.ring
                where groups[neighbor] == nil && board.isActive(neighbor, for: player) {
                    groups[neighbor] = next
                    pending.append(neighbor)
                }
            }
            next += 1
        }
        return groups
    }

    /// Prefers hemming in enemy dots, giving own dots room, and linking up.
    private static func shape(of move: Point, on board: Board, for me: Player) -> Int {
        var value = 0
        for neighbor in move.sideNeighbors {
            if board.isActive(neighbor, for: me.opponent) {
                value += 4 + 4 * sides(of: neighbor, heldBy: me, on: board)
            } else if board.isActive(neighbor, for: me) {
                value += 5 * sides(of: neighbor, heldBy: me.opponent, on: board)
            }
        }
        value += 3 * move.diagonalNeighbors.count { board.isActive($0, for: me) }
        return value
    }

    private static func sides(of point: Point, heldBy player: Player, on board: Board) -> Int {
        point.sideNeighbors.count { board.isActive($0, for: player) }
    }
}
