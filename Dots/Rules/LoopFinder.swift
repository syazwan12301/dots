/// Finds the loop a player could finish soonest around a given enemy dot.
nonisolated enum LoopFinder {
    /// How far from the dot a loop may reach.
    private static let reach = 3
    private static let width = reach * 2 + 1

    /// The empty squares still missing from the shortest loop around `center`,
    /// or nil if there is no way around it nearby.
    ///
    /// A closed path goes around the center exactly when it crosses a line drawn
    /// from the center an odd number of times. So this looks for the cheapest path
    /// from a point back to itself that has crossed that line once, where the
    /// player's own dots are free and empty squares cost one move.
    ///
    /// Squares beyond the edge count as the player's own, as a loop may lean on the edge. But
    /// it can only lean on sides that meet, so each corner of the field is tried by itself.
    static func missingPoints(around center: Point, by player: Player, on board: Board) -> [Point]? {
        let cells = (0..<width * width).map { index in
            Point(
                column: center.column + index % width - reach,
                row: center.row + index / width - reach)
        }
        // nil means the player can't use this square.
        let costs: [Int?] = cells.map { cell in
            if cell == center { return nil }
            if board.isBarrier(cell, for: player) { return 0 }
            return board.isLegal(cell) ? 1 : nil
        }
        var tried: Set<[Int?]> = []
        var best: [Int]?
        for corner in Field.Sides.corners {
            var costs = costs
            if let field = board.field {
                for (index, cell) in cells.enumerated() where !field.ground.contains(cell) {
                    let sides = cell.sideNeighbors.filter(field.ground.contains).map(field.sides)
                    if !sides.isEmpty, sides.allSatisfy(corner.isSuperset) { costs[index] = 0 }
                }
            }
            guard tried.insert(costs).inserted else { continue }
            if let missing = missing(costs, fewerThan: best?.count ?? .max) { best = missing }
        }
        return best?.map { cells[$0] }
    }

    private static func missing(_ costs: [Int?], fewerThan limit: Int) -> [Int]? {
        var best: [Int]?
        for start in (reach * width + reach + 1)..<((reach + 1) * width) {
            guard let startCost = costs[start] else { continue }
            let most = best?.count ?? limit
            if let path = path(from: start, costs: costs, limit: most == .max ? .max : most - startCost) {
                let missing = Set(path).filter { costs[$0] == 1 }.sorted()
                if missing.count < most { best = missing }
            }
        }
        return best
    }

    /// Cheapest path from `start` back to itself around the center.
    /// Each cell has two states: line crossed an even or odd number of times.
    private static func path(from start: Int, costs: [Int?], limit: Int) -> [Int]? {
        let cellCount = costs.count
        var distance = Array(repeating: Int.max, count: cellCount * 2)
        var parent = Array(repeating: -1, count: cellCount * 2)
        distance[start] = 0
        var level = 0
        var current = [start]
        var next: [Int] = []

        while !current.isEmpty, level < limit {
            while let state = current.popLast() {
                guard distance[state] == level else { continue }
                if state == start + cellCount {
                    var path: [Int] = []
                    var step = state
                    while step != -1 {
                        path.append(step % cellCount)
                        step = parent[step]
                    }
                    return path
                }
                let (cell, odd) = (state % cellCount, state / cellCount)
                let (column, row) = (cell % width, cell / width)
                for newRow in max(0, row - 1)...min(width - 1, row + 1) {
                    for newColumn in max(0, column - 1)...min(width - 1, column + 1) {
                        let neighbor = newRow * width + newColumn
                        guard neighbor != cell, let cost = costs[neighbor] else { continue }
                        // The line runs right from the center, just below its row.
                        let crosses = min(row, newRow) == reach && row != newRow
                            && column + newColumn > reach * 2
                        let state2 = neighbor + (crosses ? 1 - odd : odd) * cellCount
                        guard level + cost < distance[state2] else { continue }
                        distance[state2] = level + cost
                        parent[state2] = state
                        if cost == 0 { current.append(state2) } else { next.append(state2) }
                    }
                }
            }
            (current, next) = (next, [])
            level += 1
        }
        return nil
    }
}
