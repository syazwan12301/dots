/// Picks moves for the computer by looking at its move and the best reply.
nonisolated enum ComputerPlayer {
    static func bestMove(on board: Board) -> Point? {
        let me = board.current
        let legal = board.legalMoves
        let placed = board.points.filter { board.dot(at: $0) != nil }
        guard !placed.isEmpty else {
            return Point(column: board.columns / 2, row: board.rows / 2)
        }

        // Only moves close to existing dots matter.
        let nearby = legal.filter { move in
            placed.contains {
                abs($0.column - move.column) <= 2 && abs($0.row - move.row) <= 2
            }
        }

        var best: (moves: [Point], value: Int) = ([], .min)
        for move in nearby.isEmpty ? legal : nearby {
            let value = evaluate(move, on: board, for: me)
            if value > best.value {
                best = ([move], value)
            } else if value == best.value {
                best.moves.append(move)
            }
        }
        return best.moves.randomElement()
    }

    private static func evaluate(_ move: Point, on board: Board, for me: Player) -> Int {
        var after = board
        after.place(at: move, by: me)
        let lead = lead(on: after, for: me)
        let worstLoss = bestGain(on: after, for: me.opponent)
        let nextThreat = bestGain(on: after, for: me)
        return (lead - worstLoss) * 100 + nextThreat * 25 + shape(of: move, on: board, for: me)
    }

    private static func lead(on board: Board, for player: Player) -> Int {
        board.score(for: player) - board.score(for: player.opponent)
    }

    /// The most the player could gain by moving next.
    private static func bestGain(on board: Board, for player: Player) -> Int {
        let start = lead(on: board, for: player)
        var best = 0
        for move in board.legalMoves {
            // Closing a loop takes at least two connected dots.
            let links = move.allNeighbors.count { isActive($0, on: board, for: player) }
            guard links >= 2 else { continue }
            var after = board
            after.place(at: move, by: player)
            best = max(best, lead(on: after, for: player) - start)
        }
        return best
    }

    /// Prefers hemming in enemy dots, giving own dots room, and linking up.
    private static func shape(of move: Point, on board: Board, for me: Player) -> Int {
        var value = 0
        for neighbor in move.sideNeighbors {
            if isActive(neighbor, on: board, for: me.opponent) {
                value += 4 + 4 * sides(of: neighbor, heldBy: me, on: board)
            } else if isActive(neighbor, on: board, for: me) {
                value += 5 * sides(of: neighbor, heldBy: me.opponent, on: board)
            } else if !board.contains(neighbor) {
                value -= 4
            }
        }
        value += 3 * move.diagonalNeighbors.count { isActive($0, on: board, for: me) }
        return value
    }

    private static func sides(of point: Point, heldBy player: Player, on board: Board) -> Int {
        point.sideNeighbors.count { isActive($0, on: board, for: player) }
    }

    private static func isActive(_ point: Point, on board: Board, for player: Player) -> Bool {
        board.dot(at: point) == player && !board.isCaptured(point)
    }
}
