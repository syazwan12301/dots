nonisolated enum Player: Sendable {
    case black, red

    var opponent: Player { self == .black ? .red : .black }
}

/// A grid intersection. Row 0 is the top row.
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
/// Players take turns placing one dot on an empty intersection. Dots connect to
/// their eight neighbors. When a closed loop of one player's dots surrounds enemy
/// dots, those dots are captured and the area is out of play. The edge of the
/// board never counts as part of a loop.
nonisolated struct Board: Equatable, Sendable {
    let columns: Int
    let rows: Int
    private(set) var current: Player = .black
    private(set) var lastMove: Point?
    private(set) var captures: [Capture] = []
    private var dots: [Player?]
    private var territory: [Player?]

    init(columns: Int = 8, rows: Int = 11) {
        self.columns = columns
        self.rows = rows
        dots = Array(repeating: nil, count: columns * rows)
        territory = Array(repeating: nil, count: columns * rows)
    }

    var points: [Point] {
        (0..<rows).flatMap { row in
            (0..<columns).map { Point(column: $0, row: row) }
        }
    }

    var legalMoves: [Point] { points.filter(isLegal) }

    var isFinished: Bool { !points.contains(where: isLegal) }

    /// The player in the lead, or nil if the score is level.
    var leader: Player? {
        let black = score(for: .black)
        let red = score(for: .red)
        if black == red { return nil }
        return black > red ? .black : .red
    }

    func contains(_ point: Point) -> Bool {
        (0..<columns).contains(point.column) && (0..<rows).contains(point.row)
    }

    func dot(at point: Point) -> Player? {
        contains(point) ? dots[index(point)] : nil
    }

    func isCaptured(_ point: Point) -> Bool {
        guard let owner = dot(at: point) else { return false }
        return territory[index(point)] == owner.opponent
    }

    func isLegal(_ point: Point) -> Bool {
        contains(point) && dots[index(point)] == nil && territory[index(point)] == nil
    }

    /// Enemy dots the player currently holds. Dots that are freed stop counting.
    func score(for player: Player) -> Int {
        dots.indices.count { dots[$0] == player.opponent && territory[$0] == player }
    }

    /// Places a dot for the current player. Returns false if the move is illegal.
    @discardableResult
    mutating func place(at point: Point) -> Bool {
        place(at: point, by: current)
    }

    @discardableResult
    mutating func place(at point: Point, by player: Player) -> Bool {
        guard isLegal(point) else { return false }
        dots[index(point)] = player
        lastMove = point

        // The mover captures first, so a dot played inside an enemy loop
        // survives if it breaks that loop.
        for neighbor in point.sideNeighbors where contains(neighbor) {
            capture(from: neighbor, by: player)
        }
        capture(from: point, by: player.opponent)

        current = player.opponent
        return true
    }

    // MARK: - Capturing

    private func index(_ point: Point) -> Int {
        point.row * columns + point.column
    }

    /// Whether the player has a dot here that can form part of a loop.
    private func isWall(_ point: Point, for player: Player) -> Bool {
        dots[index(point)] == player && territory[index(point)] != player.opponent
    }

    private mutating func capture(from start: Point, by player: Player) {
        guard let region = enclosedRegion(from: start, by: player) else { return }
        let hasNewPrisoner = region.contains {
            dots[index($0)] == player.opponent && territory[index($0)] != player
        }
        guard hasNewPrisoner else { return }

        for point in region { territory[index(point)] = player }
        captures.removeAll { !$0.region.isDisjoint(with: region) }
        captures.append(Capture(player: player, region: region))
    }

    /// Spreads out from `start` until the player's dots stop it.
    /// Returns nil if it reaches the edge of the board.
    private func enclosedRegion(from start: Point, by player: Player) -> Set<Point>? {
        guard !isWall(start, for: player) else { return nil }
        var region: Set<Point> = [start]
        var pending = [start]
        while let point = pending.popLast() {
            for neighbor in point.sideNeighbors {
                guard contains(neighbor) else { return nil }
                if !isWall(neighbor, for: player), region.insert(neighbor).inserted {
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

    var allNeighbors: [Point] { sideNeighbors + diagonalNeighbors }
}
