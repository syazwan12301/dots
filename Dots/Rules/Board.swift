nonisolated enum Player: Identifiable, Sendable {
    case black, red

    var id: Self { self }

    var opponent: Player { self == .black ? .red : .black }
}

/// A grid intersection. Rows count downward.
nonisolated struct Point: Hashable, Comparable, Sendable {
    var column: Int
    var row: Int

    /// Reading order: along each row, from the top one down.
    static func < (a: Point, b: Point) -> Bool { (a.row, a.column) < (b.row, b.column) }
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
///
/// Before placing a dot, a player may use one of their skills.
nonisolated struct Board: Equatable, Sendable {
    let target: Int
    private let skills: [Player: [Skill]]
    private(set) var current: Player
    private(set) var lastMove: Point?
    private(set) var winner: Player?
    private(set) var captures: [Capture] = []
    private(set) var dots: [Point: Player] = [:]
    /// Captured dots that can still form loops.
    private(set) var ghosts: Set<Point> = []
    /// Dots worth `bountyValue` points to whoever captures them.
    private(set) var bounties: Set<Point> = []
    /// Empty points nobody can use.
    private(set) var walls: Set<Point> = []
    /// Dots the current player still has to place this turn.
    private(set) var dotsLeft = 1
    /// Whether the current player has placed the first of two dots.
    private(set) var placedThisTurn = false
    private var territory: [Point: Player] = [:]
    private var extent: Extent?
    private var lastDots: [Player: Point] = [:]
    private var cooldowns: [Player: [Skill: Int]] = [:]
    private var usedSkillThisTurn = false

    static let bountyValue = 3

    /// Red gets the same skills as black unless given its own.
    init(target: Int = 5, first: Player = .black, skills: [Skill] = [], redSkills: [Skill]? = nil) {
        self.target = target
        self.skills = [.black: skills, .red: redSkills ?? skills]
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

    func skills(of player: Player) -> [Skill] { skills[player] ?? [] }

    var isFinished: Bool { winner != nil }

    func dot(at point: Point) -> Player? { dots[point] }

    func isCaptured(_ point: Point) -> Bool {
        guard let owner = dots[point] else { return false }
        return territory[point] == owner.opponent
    }

    /// Whether the player has a dot here that can form part of a loop.
    func isActive(_ point: Point, for player: Player) -> Bool {
        dots[point] == player && (territory[point] != player.opponent || ghosts.contains(point))
    }

    func isLegal(_ point: Point) -> Bool {
        winner == nil && dots[point] == nil && territory[point] == nil && !walls.contains(point)
    }

    /// Points for the enemy dots the player currently holds. Dots that are freed
    /// stop counting.
    func score(for player: Player) -> Int {
        territory.reduce(0) { score, area in
            guard area.value == player, dots[area.key] == player.opponent else { return score }
            return score + (bounties.contains(area.key) ? Self.bountyValue : 1)
        }
    }

    /// Every point inside the areas the player holds.
    func land(of player: Player) -> Set<Point> {
        captures.reduce(into: []) { if $1.player == player { $0.formUnion($1.region) } }
    }

    /// How many of the player's dots were captured before and are free now.
    func freedDots(of player: Player, since before: Board) -> Int {
        before.land(of: player.opponent).count {
            before.dots[$0] == player && dots[$0] == player && !isCaptured($0)
        }
    }

    /// Places a dot for the current player. Returns false if the move is illegal.
    @discardableResult
    mutating func place(at point: Point) -> Bool {
        place(at: point, by: current)
    }

    @discardableResult
    mutating func place(at point: Point, by player: Player) -> Bool {
        guard isLegal(point) else { return false }
        add(point, for: player)
        lastMove = point
        lastDots[player] = point
        if !placedThisTurn {
            cooldowns[player] = cooldowns[player]?.mapValues { max(0, $0 - 1) }
        }

        // The mover captures first, so a dot played inside an enemy loop
        // survives if it breaks that loop.
        var captured = false
        if links(at: point, for: player).count >= 2 {
            for neighbor in point.sideNeighbors where capture(from: neighbor, by: player) {
                captured = true
            }
        }
        if capture(from: point, by: player.opponent) { captured = true }
        if captured, releaseBrokenCaptures() { settle(favoring: player) }

        updateWinner(favoring: player)
        if dotsLeft > 1, player == current, winner == nil {
            dotsLeft -= 1
            placedThisTurn = true
        } else {
            endTurn(of: player)
        }
        return true
    }

    /// Gives up the current player's turn. Cooldowns don't move on.
    mutating func pass() {
        guard winner == nil else { return }
        endTurn(of: current)
    }

    private mutating func endTurn(of player: Player) {
        usedSkillThisTurn = false
        placedThisTurn = false
        dotsLeft = 1
        current = player.opponent
    }

    // MARK: - Skills

    func status(of skill: Skill) -> Skill.Status {
        let movesLeft = cooldown(of: skill, for: current)
        if movesLeft > 0 { return .cooling(movesLeft: movesLeft) }
        if usedSkillThisTurn { return .usedThisTurn }
        if skill == .double { return .ready }
        let hasTarget = candidates(for: skill).contains { canTarget($0, with: skill) }
        return hasTarget ? .ready : .noTarget
    }

    func cooldown(of skill: Skill, for player: Player) -> Int {
        cooldowns[player]?[skill] ?? 0
    }

    /// The points the current player's skill can affect. For a skill that affects
    /// a box, these are the middles of the boxes.
    func targets(for skill: Skill) -> Set<Point> {
        Set(candidates(for: skill).filter { canTarget($0, with: skill) })
    }

    private func candidates(for skill: Skill) -> any Collection<Point> {
        switch skill {
        case .clone: lastDots[current]?.diagonalNeighbors ?? []
        case .double: []
        case .bomb, .twist, .wall: Set(dots.keys.flatMap(\.box))
        case .devour, .ghost, .bounty, .suicide: dots.keys
        }
    }

    private func canTarget(_ point: Point, with skill: Skill) -> Bool {
        switch skill {
        case .clone:
            guard let last = lastDots[current], isActive(last, for: current) else { return false }
            return isLegal(point)
        case .double:
            return false
        case .devour:
            return dots[point] == current.opponent && territory[point] == nil
        case .bounty:
            return dots[point] == current.opponent && territory[point] == nil && !bounties.contains(point)
        case .ghost:
            return dots[point] == current && isCaptured(point) && !ghosts.contains(point)
        case .suicide:
            return dots[point] == current && isCaptured(point)
        case .wall:
            return isLegal(point)
        case .bomb:
            return point.box.contains { dots[$0] != nil }
        case .twist:
            // Captured areas are out of play, so a box can't reach into one.
            guard point.box.allSatisfy({ territory[$0] == nil }) else { return false }
            return point.ring.contains {
                let end = $0.turned(around: point)
                return dots[$0] != dots[end] || walls.contains($0) != walls.contains(end)
            }
        }
    }

    /// Uses a skill for the current player, who still places a dot afterwards.
    /// `target` is one of `targets(for:)`, or nil for a skill that needs none.
    @discardableResult
    mutating func use(_ skill: Skill, at target: Point? = nil) -> Bool {
        guard winner == nil, skills(of: current).contains(skill), status(of: skill) == .ready
        else { return false }
        let player = current
        if skill.needsTarget {
            guard let target, canTarget(target, with: skill) else { return false }
            switch skill {
            case .clone, .double: break
            case .devour:
                dots[target] = player
                bounties.remove(target)
            case .ghost: ghosts.insert(target)
            case .bounty: bounties.insert(target)
            case .suicide: remove([target])
            case .wall: walls.insert(target)
            case .bomb:
                remove(target.box)
                walls.subtract(target.box)
            case .twist: twist(around: target)
            }
        } else if skill == .double {
            dotsLeft = 2
        } else {
            for point in targets(for: skill) { add(point, for: player) }
        }
        cooldowns[player, default: [:]][skill] = skill.cooldown
        usedSkillThisTurn = true
        // These don't add, remove or move any dots.
        if ![.double, .bounty, .wall].contains(skill) { settle(favoring: player) }
        updateWinner(favoring: player)
        return true
    }

    private mutating func remove(_ points: [Point]) {
        for point in points {
            dots[point] = nil
            ghosts.remove(point)
            bounties.remove(point)
            for (player, last) in lastDots where last == point { lastDots[player] = nil }
        }
        updateExtent()
    }

    private mutating func twist(around center: Point) {
        let before = self
        for point in center.ring {
            let end = point.turned(around: center)
            dots[end] = before.dots[point]
            if before.walls.contains(point) { walls.insert(end) } else { walls.remove(end) }
            if before.bounties.contains(point) { bounties.insert(end) } else { bounties.remove(end) }
            if before.lastMove == point { lastMove = end }
            for (player, last) in before.lastDots where last == point { lastDots[player] = end }
        }
        updateExtent()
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

    private mutating func add(_ point: Point, for player: Player) {
        dots[point] = player
        extent = extent?.including(point)
            ?? Extent(columns: point.column...point.column, rows: point.row...point.row)
    }

    private mutating func updateExtent() {
        extent = nil
        for point in dots.keys {
            extent = extent?.including(point)
                ?? Extent(columns: point.column...point.column, rows: point.row...point.row)
        }
    }

    private mutating func updateWinner(favoring player: Player) {
        winner = [player, player.opponent].first { score(for: $0) >= target }
    }

    /// Captures the area around `start` if the player's dots enclose it and it
    /// holds an enemy dot they don't have yet.
    private mutating func capture(from start: Point, by player: Player) -> Bool {
        guard var region = enclosedRegion(from: start, by: player) else { return false }
        let hasNewPrisoner = region.contains {
            dots[$0] == player.opponent && territory[$0] != player
        }
        guard hasNewPrisoner else { return false }

        let overlapping = captures.filter { !$0.region.isDisjoint(with: region) }
        captures.removeAll { overlapping.contains($0) }
        for old in overlapping {
            if old.player == player {
                region.formUnion(old.region)
            } else {
                release(old, except: region)
            }
        }
        for point in region {
            territory[point] = player
            if dots[point] == player { ghosts.remove(point) }
        }
        captures.append(Capture(player: player, region: region))
        return true
    }

    private mutating func release(_ capture: Capture, except kept: Set<Point> = []) {
        for point in capture.region where !kept.contains(point) && territory[point] == capture.player {
            territory[point] = nil
            ghosts.remove(point)
        }
    }

    /// Opens areas whose loop has lost a dot, or that hold no enemy dots anymore.
    /// Returns whether there were any.
    private mutating func releaseBrokenCaptures() -> Bool {
        let broken = captures.filter { capture in
            let hasGap = capture.region.contains { point in
                point.sideNeighbors.contains {
                    !capture.region.contains($0) && !isActive($0, for: capture.player)
                }
            }
            return hasGap || !capture.region.contains { dots[$0] == capture.player.opponent }
        }
        captures.removeAll { broken.contains($0) }
        for capture in broken { release(capture) }
        return !broken.isEmpty
    }

    /// Rechecks the whole board after a change that can break or complete loops
    /// anywhere. One change can lead to another, so it repeats a few times.
    private mutating func settle(favoring player: Player) {
        for _ in 0..<8 {
            _ = releaseBrokenCaptures()
            var changed = false
            // In a fixed order, so that the same moves always lead to an equal board.
            let points = dots.keys.sorted()
            for captor in [player, player.opponent] {
                for point in points where dots[point] == captor.opponent && territory[point] != captor {
                    if capture(from: point, by: captor) { changed = true }
                }
            }
            if !changed { return }
        }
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
    /// The 3×3 box around this point, including the point.
    var box: [Point] { ring + [self] }

    /// Where this point ends up after a quarter turn clockwise.
    func turned(around center: Point) -> Point {
        Point(
            column: center.column - (row - center.row),
            row: center.row + (column - center.column))
    }
}
