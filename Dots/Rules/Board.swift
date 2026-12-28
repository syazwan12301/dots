nonisolated enum Player: Identifiable, Sendable {
    case black, red

    var id: Self { self }

    var opponent: Player { self == .black ? .red : .black }
}

/// A square of the grid. Rows count downward.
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
/// Players take turns placing one dot on an empty square of a field. Dots connect to their
/// eight neighbors. When a closed loop of one player's dots surrounds enemy dots, those dots
/// are captured and the area is out of play. A loop may lean on the edge of the field, but its
/// area can't reach two opposite sides. The first player to reach `target` points wins. If no
/// square is left first, the higher score does.
///
/// Before placing a dot, a player may use one of their skills.
nonisolated struct Board: Equatable, Sendable {
    enum Ending: Sendable {
        /// Someone reached the target, or ringed the giant.
        case target
        /// No square was left.
        case fullField
    }

    let target: Int
    /// Nil for an endless board, which has no edge and no fallen.
    let field: Field?
    let oaths: [Player: Set<Oath>]
    /// The giant's squares, or none. Nothing moves him, and black wins by a loop round him.
    let colossus: Set<Point>
    let first: Player
    private let skills: [Player: [Skill]]
    private(set) var current: Player
    private(set) var lastMove: Point?
    private(set) var winner: Player?
    /// How the match ended, or nil while it goes on.
    private(set) var ending: Ending?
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
    /// Whether the current player has placed one dot of several.
    private(set) var placedThisTurn = false
    private var territory: [Point: Player] = [:]
    private var extent: Extent?
    private var lastDots: [Player: Point] = [:]
    private var cooldowns: [Player: [Skill: Int]] = [:]
    private var usedSkillThisTurn = false
    /// Oaths that work once a match, and have.
    private var spentOaths: [Player: Set<Oath>] = [:]

    static let bountyValue = 3
    static let fallenValue = 2

    /// How many turns less the second player's skills wait at the start. Without it, whoever
    /// moves first wins 57% of matches.
    static let secondPlayerLead = 2

    /// Red gets the same skills as black unless given its own. On a field, skills start half
    /// cooled, less a little for the second player, but for those in `ready`, or for black as
    /// `cooldowns` says.
    init(
        target: Int = 5, first: Player = .black, skills: [Skill] = [], redSkills: [Skill]? = nil,
        field: Field? = nil, oaths: [Player: Set<Oath>] = [:], cooldowns: [Skill: Int]? = nil, ready: [Player: Skill] = [:],
        opening: [Point: Player] = [:], colossus: Set<Point> = []
    ) {
        self.target = target
        self.field = field
        self.oaths = oaths
        self.colossus = colossus
        self.first = first
        self.skills = [.black: skills, .red: redSkills ?? skills]
        current = first
        if field != nil {
            for player in [Player.black, .red] {
                let usual = Dictionary(uniqueKeysWithValues: Set(self.skills(of: player)).map {
                    ($0, ready[player] == $0 ? 0 : max(0, $0.startCooldown - (player == first ? 0 : Self.secondPlayerLead)))
                })
                self.cooldowns[player] = player == .black ? cooldowns ?? usual : usual
            }
        }
        for (point, player) in opening where isLegal(point) { add(point, for: player) }
    }

    /// The stone soldiers. Nobody can stand on their squares, and a loop round one holds him.
    var fallen: Set<Point> { field?.fallen ?? [] }

    /// The middle of the giant.
    var giant: Point? { colossus.first { $0.box.allSatisfy(colossus.contains) } }

    func heldFallen(by player: Player) -> Set<Point> { fallen.filter { territory[$0] == player } }

    func hasOath(_ oath: Oath, _ player: Player) -> Bool { oaths[player]?.contains(oath) ?? false }

    /// Whether the player's first captured dot will still become a ghost.
    func isSworn(_ player: Player) -> Bool {
        hasOath(.ulvenne, player) && spentOaths[player]?.contains(.ulvenne) != true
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
            && field?.squares.contains(point) ?? true && !fallen.contains(point) && !colossus.contains(point)
    }

    /// Whether this square stops the player's enemies like one of the player's dots.
    func isBarrier(_ point: Point, for player: Player) -> Bool {
        isActive(point, for: player)
            || walls.contains(point) && territory[point] != player.opponent && hasOath(.obrem, player)
    }

    /// Whether the player gains by closing a loop round this point.
    func isPrey(_ point: Point, of player: Player) -> Bool {
        dots[point] == player.opponent || fallen.contains(point)
            || player == .black && colossus.contains(point)
    }

    /// Points for the enemy dots and the fallen the player currently holds. Those that are
    /// freed stop counting.
    func score(for player: Player) -> Int {
        let held = territory.reduce(0) { score, area in
            guard area.value == player else { return score }
            if fallen.contains(area.key) { return score + Self.fallenValue }
            guard dots[area.key] == player.opponent else { return score }
            return score + (bounties.contains(area.key) ? Self.bountyValue : 1)
        }
        guard hasOath(.greatCircle, player) else { return held }
        return held + captures.count { capture in
            capture.player == player
                && capture.region.count { dots[$0] == player.opponent || fallen.contains($0) } >= 3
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
        if canClose(at: point, for: player) {
            for neighbor in point.sideNeighbors where capture(from: neighbor, by: player) {
                captured = true
            }
        }
        if capture(from: point, by: player.opponent) { captured = true }
        if captured {
            // A ghost still holds its loop, so it has to wake before broken loops open.
            let woke = wakeSworn()
            if releaseBrokenCaptures() || woke { settle(favoring: player) }
        }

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
        if hasOath(.lastStand, current), score(for: player) >= target - 2,
           spentOaths[current, default: []].insert(.lastStand).inserted {
            dotsLeft = 2
        }
    }

    // MARK: - Skills

    func status(of skill: Skill) -> Skill.Status {
        let movesLeft = cooldown(of: skill, for: current)
        if movesLeft > 0 { return .cooling(movesLeft: movesLeft) }
        if usedSkillThisTurn || placedThisTurn { return .usedThisTurn }
        // Nobody opens a match with a skill. Only Double could, as the others need a dot.
        if field != nil, dots.isEmpty, lastMove == nil { return .noTarget }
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
        case .clone:
            hasOath(.ivaun, current) ? Array(dots.keys) : lastDots[current]?.diagonalNeighbors ?? []
        case .double: []
        case .bomb, .twist, .wall: Set(dots.keys.flatMap(\.box))
        case .devour, .ghost, .bounty, .suicide: dots.keys
        }
    }

    private func canTarget(_ point: Point, with skill: Skill) -> Bool {
        switch skill {
        case .clone:
            if hasOath(.ivaun, current) { return !corners(around: point).isEmpty }
            guard let last = lastDots[current] else { return false }
            return corners(around: last).contains(point)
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
            return field?.contains(point) ?? true && point.box.contains { dots[$0] != nil }
        case .twist:
            // Captured areas are out of play, so a box can't reach into one.
            guard point.box.allSatisfy({
                territory[$0] == nil && field?.contains($0) ?? true
                    && !fallen.contains($0) && !colossus.contains($0)
            }) else { return false }
            return point.ring.contains {
                let end = $0.turned(around: point)
                return dots[$0] != dots[end] || walls.contains($0) != walls.contains(end)
            }
        }
    }

    /// Whether the current player picks a target for the skill.
    func needsTarget(_ skill: Skill) -> Bool {
        skill.needsTarget || skill == .clone && hasOath(.ivaun, current)
    }

    /// Where Clone would summon dots around one of the current player's dots.
    private func corners(around point: Point) -> [Point] {
        isActive(point, for: current) ? point.diagonalNeighbors.filter(isLegal) : []
    }

    /// Uses a skill for the current player, who still places a dot afterwards.
    /// `target` is one of `targets(for:)`, or nil if `needsTarget` is false.
    @discardableResult
    mutating func use(_ skill: Skill, at target: Point? = nil) -> Bool {
        guard winner == nil, skills(of: current).contains(skill), status(of: skill) == .ready
        else { return false }
        let player = current
        let before = captures
        if needsTarget(skill) {
            guard let target, canTarget(target, with: skill) else { return false }
            switch skill {
            case .double: break
            case .clone: for point in corners(around: target) { add(point, for: player) }
            case .devour:
                dots[target] = player
                bounties.remove(target)
            case .ghost:
                let area = captures.first { $0.region.contains(target) }?.region ?? [target]
                ghosts.formUnion(area.filter { dots[$0] == player && isCaptured($0) })
            case .bounty:
                let marked = hasOath(.ostrel, player) ? target.box.filter { canTarget($0, with: .bounty) } : [target]
                bounties.formUnion(marked)
            case .suicide: remove([target] + target.sideNeighbors.filter { dots[$0] == player.opponent })
            case .wall: walls.insert(target)
            case .bomb:
                let isSpared = hasOath(.cavorn, player)
                remove(target.box.filter { !isSpared || dots[$0] != player || isCaptured($0) })
                walls.subtract(target.box)
            case .twist: twist(around: target)
            }
        } else if skill == .clone {
            for point in targets(for: skill) { add(point, for: player) }
        }
        cooldowns[player, default: [:]][skill] = skill.cooldown
        if skill == .twist, hasOath(.veshrin, player) { cooldowns[player]?[skill] = skill.cooldown / 2 }
        if skill == .double { dotsLeft += hasOath(.kesht, player) ? 2 : 1 }
        if skill == .suicide, hasOath(.maurn, player) { dotsLeft += 1 }
        usedSkillThisTurn = true
        // A wall only matters to loops if someone's walls count as dots.
        let changesLoops = switch skill {
        case .double, .bounty: false
        case .wall: hasOath(.obrem, player) || hasOath(.obrem, player.opponent)
        default: true
        }
        if changesLoops { settle(favoring: player) }
        if skill == .devour, hasOath(.skaiv, player),
           captures.contains(where: { $0.player == player && !before.contains($0) }) {
            cooldowns[player]?[skill] = 0
        }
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
    func links(at point: Point, for player: Player) -> [Point] {
        let ring = point.ring
        let isWall = ring.map { isBarrier($0, for: player) }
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

    /// Whether a dot placed here could close a loop. It must join two separate runs, or touch
    /// the edge.
    private func canClose(at point: Point, for player: Player) -> Bool {
        links(at: point, for: player).count >= 2 || field?.touchesEdge(point) ?? false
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
        winner = [player, player.opponent].first { hasWon($0) }
        if winner != nil {
            ending = .target
        } else if let field, !field.squares.contains(where: isLegal) {
            ending = .fullField
            let lead = score(for: .black) - score(for: .red)
            if !colossus.isEmpty {
                // The giant still stands.
                winner = .red
            } else if lead == 0 {
                // Moving second is a disadvantage, so it settles a tie.
                winner = first.opponent
            } else {
                winner = lead > 0 ? .black : .red
            }
        }
    }

    private func hasWon(_ player: Player) -> Bool {
        if player == .black, let giant = colossus.first { return territory[giant] == .black }
        return score(for: player) >= target
    }

    /// Captures the area around `start` if the player's dots enclose it and it
    /// holds an enemy dot they don't have yet.
    private mutating func capture(from start: Point, by player: Player) -> Bool {
        guard var region = enclosedRegion(from: start, by: player) else { return false }
        guard region.contains(where: { isPrey($0, of: player) && territory[$0] != player }) else { return false }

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
        if hasOath(.answeringBell, player.opponent) { cooldowns[player.opponent] = [:] }
        return true
    }

    /// Makes the first captured dot of a player sworn to it a ghost. Returns whether it did.
    private mutating func wakeSworn() -> Bool {
        var woke = false
        for player in [Player.black, .red] where isSworn(player) {
            guard let first = dots.keys.filter({ dots[$0] == player && isCaptured($0) }).min() else { continue }
            spentOaths[player, default: []].insert(.ulvenne)
            ghosts.insert(first)
            woke = true
        }
        return woke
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
                    !capture.region.contains($0) && !isBarrier($0, for: capture.player)
                        && field?.ground.contains($0) ?? true
                }
            }
            return hasGap || !capture.region.contains { isPrey($0, of: capture.player) }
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
            let points = (Array(dots.keys) + fallen + colossus).sorted()
            for captor in [player, player.opponent] {
                for point in points where isPrey(point, of: captor) && territory[point] != captor {
                    if capture(from: point, by: captor) { changed = true }
                }
            }
            if wakeSworn() { changed = true }
            if !changed { return }
        }
    }

    /// Spreads out from `start` until the player's dots or the edge stop it. Returns nil if it
    /// reaches two opposite sides or, on an endless board, gets past every dot.
    ///
    /// `extra` counts as one of the player's dots.
    private func enclosedRegion(from start: Point, by player: Player, adding extra: Point? = nil) -> Set<Point>? {
        guard start != extra, !isBarrier(start, for: player), field?.ground.contains(start) ?? extent?.contains(start) ?? false
        else { return nil }
        var region: Set<Point> = [start]
        var pending = [start]
        var sides = Field.Sides()
        while let point = pending.popLast() {
            if let field {
                sides.formUnion(field.sides(of: point))
                if sides.isAcross { return nil }
            }
            for neighbor in point.sideNeighbors {
                if let field {
                    if !field.ground.contains(neighbor) { continue }
                } else if extent?.contains(neighbor) != true {
                    return nil
                }
                if neighbor != extra, !isBarrier(neighbor, for: player), region.insert(neighbor).inserted {
                    pending.append(neighbor)
                }
            }
        }
        return region
    }

    /// Everything inside the loops the player would close with a dot here. Empty if none of
    /// them would take anything new.
    func ground(closedAt point: Point, by player: Player) -> Set<Point> {
        guard isLegal(point), canClose(at: point, for: player) else { return [] }
        var ground: Set<Point> = []
        for start in point.sideNeighbors where !ground.contains(start) {
            guard let region = enclosedRegion(from: start, by: player, adding: point),
                  region.contains(where: { isPrey($0, of: player) && territory[$0] != player })
            else { continue }
            ground.formUnion(region)
        }
        return ground
    }

    /// The dots that hold an area: those on the sides of its squares. Where it leans on the
    /// edge there are none, and `CaptureOutline.rim` says where.
    func ring(of capture: Capture) -> Set<Point> {
        Set(capture.region.flatMap(\.sideNeighbors)).subtracting(capture.region).filter { dots[$0] == capture.player }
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
