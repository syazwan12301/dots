nonisolated enum Player: Sendable {
    case black, red

    var opponent: Player { self == .black ? .red : .black }
}

/// A grid intersection. Rows count downward.
nonisolated struct Point: Hashable, Sendable {
    var column: Int
    var row: Int
}

/// An area one player has closed off, with at least one enemy dot inside.
nonisolated struct Capture: Equatable, Sendable {
    let player: Player
    let region: Set<Point>
}

/// The complete game state and rules.
///
/// Players take turns placing one dot on an empty intersection of an endless grid.
/// Dots connect to their eight neighbors. When a closed loop of one player's dots
/// surrounds enemy dots, those dots are captured and the area is out of play.
/// The first player to hold `target` enemy dots wins.
nonisolated struct Board: Equatable, Sendable {
    let target: Int
    private(set) var current: Player
    private(set) var lastMove: Point?
    private(set) var winner: Player?
    private(set) var captures: [Capture] = []
    private(set) var dots: [Point: Player] = [:]
    private var territory: [Point: Player] = [:]
    private var extent: Extent?

    init(target: Int = 5, first: Player = .black) {
        self.target = target
        current = first
    }

    /// The smallest rectangle holding every dot, or nil on an empty board.
    struct Extent: Equatable, Sendable {
        var columns: ClosedRange<Int>
        var rows: ClosedRange<Int>

        func contains(_ point: Point) -> Bool {
            columns.contains(point.column) && rows.contains(point.row)
        }

        func including(_ point: Point) -> Extent {
            Extent(
                columns: min(columns.lowerBound, point.column)...max(columns.upperBound, point.column),
                rows: min(rows.lowerBound, point.row)...max(rows.upperBound, point.row)
            )
        }
    }

    var bounds: Extent? { extent }

    var isFinished: Bool { winner != nil }

    func dot(at point: Point) -> Player? { dots[point] }

    func isCaptured(_ point: Point) -> Bool {
        guard let owner = dots[point] else { return false }
        return territory[point] == owner.opponent
    }

    /// Whether the player has a dot here that can form part of a loop.
    func isActive(_ point: Point, for player: Player) -> Bool {
        dots[point] == player && territory[point] != player.opponent
    }

    func isLegal(_ point: Point) -> Bool {
        winner == nil && dots[point] == nil && territory[point] == nil
    }

    /// Enemy dots the player currently holds. Dots that are freed stop counting.
    func score(for player: Player) -> Int {
        territory.count { point, owner in owner == player && dots[point] == player.opponent }
    }

    /// Places a dot for the current player. Returns false if the move is illegal.
    @discardableResult
    mutating func place(at point: Point) -> Bool {
        place(at: point, by: current)
    }

    @discardableResult
    mutating func place(at point: Point, by player: Player) -> Bool {
        guard isLegal(point) else { return false }
        dots[point] = player
        lastMove = point
        extent = extent?.including(point)
            ?? Extent(columns: point.column...point.column, rows: point.row...point.row)

        // The mover captures first, so a dot played inside an enemy loop
        // survives if it breaks that loop.
        if links(at: point, for: player).count >= 2 {
            for neighbor in point.sideNeighbors { capture(from: neighbor, by: player) }
        }
        capture(from: point, by: player.opponent)

        winner = [player, player.opponent].first { score(for: $0) >= target }
        current = player.opponent
        return true
    }

    /// The player's separate runs of dots around a point, one dot from each.
    ///
    /// A dot placed here can only close a loop by joining two different runs.
    func links(at point: Point, for player: Player) -> [Point] {
        let ring = point.ring
        let isWall = ring.map { isActive($0, for: player) }
        // Two neighbors on the ring touch if they are adjacent, or if only an
        // empty corner lies between them.
        func breaks(before i: Int) -> Bool {
            let previous = (i + 7) % 8
            if isWall[previous] { return false }
            let isSide = i % 2 == 0
            return !(isSide && isWall[(i + 6) % 8])
        }
        let starts = ring.indices.filter { isWall[$0] && breaks(before: $0) }
        return starts.map { ring[$0] }
    }

    // MARK: - Capturing

    private mutating func capture(from start: Point, by player: Player) {
        guard let region = enclosedRegion(from: start, by: player) else { return }
        let hasNewPrisoner = region.contains {
            dots[$0] == player.opponent && territory[$0] != player
        }
        guard hasNewPrisoner else { return }

        for point in region { territory[point] = player }
        captures.removeAll { !$0.region.isDisjoint(with: region) }
        captures.append(Capture(player: player, region: region))
    }

    /// Spreads out from `start` until the player's dots stop it.
    /// Returns nil if it gets past every dot on the board.
    private func enclosedRegion(from start: Point, by player: Player) -> Set<Point>? {
        guard let extent, extent.contains(start), !isActive(start, for: player) else { return nil }
        var region: Set<Point> = [start]
        var pending = [start]
        while let point = pending.popLast() {
            for neighbor in point.sideNeighbors {
                guard extent.contains(neighbor) else { return nil }
                if !isActive(neighbor, for: player), region.insert(neighbor).inserted {
                    pending.append(neighbor)
                }
            }
        }
        return region
    }
}

nonisolated extension Point {
    /// Up, down, left and right.
    var sideNeighbors: [Point] {
        [
            Point(column: column, row: row - 1),
            Point(column: column, row: row + 1),
            Point(column: column - 1, row: row),
            Point(column: column + 1, row: row),
        ]
    }

    var diagonalNeighbors: [Point] {
        [
            Point(column: column - 1, row: row - 1),
            Point(column: column + 1, row: row - 1),
            Point(column: column - 1, row: row + 1),
            Point(column: column + 1, row: row + 1),
        ]
    }

    /// All eight neighbors in clockwise order, starting from the one above.
    /// Even positions are sides and odd positions are corners.
    var ring: [Point] {
        [(0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1)].map {
            Point(column: column + $0.0, row: row + $0.1)
        }
    }
}
