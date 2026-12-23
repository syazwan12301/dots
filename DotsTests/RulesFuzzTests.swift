import Foundation
import Testing
@testable import Dots

/// Random matches played on `Board` and on a second, much simpler version of the rules.
struct RulesFuzzTests {
    @Test(arguments: 0..<24 as Range<UInt64>)
    @concurrent func boardFollowsTheWrittenRules(seed: UInt64) async {
        var random = SeededRandom(seed: seed)
        let size = 5 + Int(seed % 5)
        let skills = Array(Skill.allCases.shuffled(using: &random).prefix(seed % 2 == 0 ? 9 : 4))
        let target = seed % 4 == 3 ? 4 : 1_000
        var board = Board(target: target, skills: skills)
        var rules = WrittenRules(target: target, skills: skills)
        var actions: [MatchRecord.Action] = []

        while actions.count < 90, !board.isFinished {
            var action = MatchRecord.Action.place(
                Point(column: .random(in: 0..<size, using: &random), row: .random(in: 0..<size, using: &random)))
            if Int.random(in: 0..<40, using: &random) == 0 {
                action = .missTurn
            } else if let skill = skills.randomElement(using: &random), rules.canUse(skill) {
                let targets = rules.targets(for: skill)
                if skill != .clone { #expect(board.targets(for: skill) == targets, "\(skill) after \(actions)") }
                action = .use(skill, at: targets.sorted().randomElement(using: &random))
            }
            actions.append(action)

            let before = board
            let isAllowed = board.apply(action)
            #expect(isAllowed == rules.apply(action), "\(actions)")
            if !isAllowed { #expect(board == before, "an illegal move changed something: \(actions)") }
            // One wrong step makes every later one wrong too.
            guard matches(board, rules) else {
                Issue.record("The board breaks the rules after \(actions)")
                return
            }
        }
    }

    /// Positions that chance rarely reaches, written the way a match is saved.
    @Test(arguments: [
        // A devoured dot loses its bounty.
        "4,4 bounty@4,4 - - devour@4,4",
        // A capture opens another area, and the dots that frees close a loop of their own.
        "6,1 6,5 - clone 5,2 7,0 8,4 - 4,3 8,3 - 7,2 5,0 - 7,1 - clone 9,3 9,2 - ghost@7,2 8,1",
        // Clone closes loops for both players at once. The one who used it comes first.
        "1,4 - clone - 3,3 - 1,3 3,4 clone",
        // Capturing the dots around a ghost frees it, and it is a plain dot again.
        "0,0 1,0 2,0 -1,0 -2,0 0,1 0,2 0,-1 ghost@0,0 0,-2 - 1,1 - 1,-1 - -1,1 - -1,-1",
    ])
    func rarePositionsFollowTheWrittenRules(match: String) throws {
        let saved = #"{"version":\#(MatchRecord.version),"opponent":"friend","level":"hard","target":1000,"first":"black","skills":"\#(Skill.allCases.map(\.rawValue).joined(separator: ","))","actions":"\#(match)"}"#
        let record = try JSONDecoder().decode(MatchRecord.self, from: Data(saved.utf8))
        var board = record.start
        var rules = WrittenRules(target: 1_000, skills: Skill.allCases)
        for (index, action) in record.actions.enumerated() {
            let isAllowed = board.apply(action)
            #expect(isAllowed && rules.apply(action), "action \(index)")
            #expect(matches(board, rules), "after action \(index)")
        }
    }

    private nonisolated func matches(_ board: Board, _ rules: WrittenRules) -> Bool {
        guard board.dots == rules.dots, board.walls == rules.walls, board.ghosts == rules.ghosts,
              board.bounties == rules.bounties, board.winner == rules.winner,
              board.isFinished || board.current == rules.current && board.dotsLeft == rules.dotsLeft
        else { return false }
        return [Player.black, .red].allSatisfy { player in
            let areas = board.captures.filter { $0.player == player }.map(\.region)
            return board.land(of: player) == rules.land(of: player)
                // Two areas of one player never overlap.
                && areas.reduce(0) { $0 + $1.count } == board.land(of: player).count
                && board.score(for: player) == rules.score(for: player)
                && Skill.allCases.allSatisfy {
                    board.cooldown(of: $0, for: player) == rules.movesLeft(for: $0, of: player)
                }
        }
    }

    @Test func fourTwistsBringEverythingBack() {
        var board = Board(target: 100, skills: [.twist, .wall, .bounty])
        func pass(_ count: Int) {
            for index in 0..<count { board.place(at: Point(column: 50 + 3 * board.dots.count, row: index % 2 * 9)) }
        }
        let center = Point(column: 1, row: 1)
        for (column, row) in [(0, 0), (1, 0), (2, 0), (1, 1), (0, 2)] { board.place(at: Point(column: column, row: row)) }
        board.use(.wall, at: Point(column: 2, row: 1))
        pass(1)
        board.use(.bounty, at: Point(column: 1, row: 0))
        pass(1)
        func box() -> [String] {
            center.box.map { "\(String(describing: board.dot(at: $0))) \(board.walls.contains($0)) \(board.bounties.contains($0))" }
        }
        let start = box()
        for turn in 1...4 {
            let used = board.use(.twist, at: center)
            #expect(used)
            #expect((box() == start) == (turn == 4))
            // Both players have to place ten dots before black can twist again.
            pass(20)
        }
    }

    /// Taps, skills and restarts in any order must leave a match that its record explains.
    @Test(arguments: 0..<6 as Range<UInt64>)
    func modelNeverDriftsFromItsRecord(seed: UInt64) {
        var random = SeededRandom(seed: seed)
        let model = GameModel(options: MatchOptions(
            opponent: .friend, target: 4, skills: Skill.allCases,
            turnLimit: seed % 2 == 0 ? .seconds(600) : nil))
        defer { model.stop() }
        for step in 0..<80 {
            switch Int.random(in: 0..<20, using: &random) {
            case 0: model.isPaused.toggle()
            case 1 where step % 5 == 0: model.restart()
            case 2...7:
                let skill = Skill.allCases.randomElement(using: &random) ?? .clone
                model.select(skill)
                if skill.needsTarget {
                    let targets = model.board.targets(for: skill).sorted()
                    if let target = targets.randomElement(using: &random) { model.useSelectedSkill(at: target) }
                } else {
                    model.use(skill)
                }
            default:
                model.place(at: Point(
                    column: .random(in: 0..<6, using: &random), row: .random(in: 0..<6, using: &random)))
            }
            if step % 8 == 0 || model.board.isFinished { #expect(model.record.board() == model.board) }
            #expect(!model.isPaused || model.clock?.end == nil)
            #expect(!model.board.isFinished || model.clock == nil)
            if model.board.isFinished { model.restart() }
        }
    }
}

/// The rules as `AGENTS.md` tells them, done the slow and obvious way: after every change,
/// look at the whole board again. It shares no logic with `Board`, so a mistake would have
/// to be made twice to go unseen.
private nonisolated struct WrittenRules {
    struct Area {
        let player: Player
        var region: Set<Point>
    }

    let target: Int
    let skills: [Skill]
    var current = Player.black
    var dots: [Point: Player] = [:]
    var walls: Set<Point> = []
    var ghosts: Set<Point> = []
    var bounties: Set<Point> = []
    var areas: [Area] = []
    var winner: Player?
    var dotsLeft = 1
    private var lastDots: [Player: Point] = [:]
    private var cooldowns: [Player: [Skill: Int]] = [.black: [:], .red: [:]]
    private var hasUsedSkill = false
    private var hasPlacedDot = false

    init(target: Int, skills: [Skill]) {
        self.target = target
        self.skills = skills
    }

    // MARK: Reading the board

    private static func sides(_ point: Point) -> [Point] { near(point, [(1, 0), (-1, 0), (0, 1), (0, -1)]) }
    private static func corners(_ point: Point) -> [Point] { near(point, [(1, 1), (-1, 1), (1, -1), (-1, -1)]) }
    private static func box(_ point: Point) -> [Point] { [point] + sides(point) + corners(point) }

    private static func near(_ point: Point, _ steps: [(Int, Int)]) -> [Point] {
        steps.map { Point(column: point.column + $0.0, row: point.row + $0.1) }
    }

    /// Rows count downward, so a clockwise turn takes the top to the right.
    private static func turned(_ point: Point, around center: Point) -> Point {
        Point(column: center.column - (point.row - center.row), row: center.row + (point.column - center.column))
    }

    private func isInArea(_ point: Point) -> Bool { areas.contains { $0.region.contains(point) } }

    private func isCaptured(_ point: Point) -> Bool {
        areas.contains { $0.player == dots[point]?.opponent && $0.region.contains(point) }
    }

    /// Captured dots can't be part of a loop, but for ghosts.
    private func canLoop(_ point: Point, _ player: Player) -> Bool {
        dots[point] == player && (!isCaptured(point) || ghosts.contains(point))
    }

    private func isLegal(_ point: Point) -> Bool {
        winner == nil && dots[point] == nil && !walls.contains(point) && !isInArea(point)
    }

    func land(of player: Player) -> Set<Point> {
        areas.reduce(into: []) { if $1.player == player { $0.formUnion($1.region) } }
    }

    func score(for player: Player) -> Int {
        dots.reduce(0) { sum, dot in
            guard dot.value != player, isCaptured(dot.key) else { return sum }
            return sum + (bounties.contains(dot.key) ? 3 : 1)
        }
    }

    func movesLeft(for skill: Skill, of player: Player) -> Int { cooldowns[player]?[skill] ?? 0 }

    // MARK: Loops

    /// Every pocket the player's dots close off. Loops run along all eight directions, so a
    /// pocket spreads only sideways, up and down.
    private func pockets(of player: Player) -> [Set<Point>] {
        guard let left = dots.keys.map(\.column).min(), let right = dots.keys.map(\.column).max(),
              let top = dots.keys.map(\.row).min(), let bottom = dots.keys.map(\.row).max() else { return [] }
        var unseen: Set<Point> = []
        for column in left...right {
            for row in top...bottom {
                let point = Point(column: column, row: row)
                if !canLoop(point, player) { unseen.insert(point) }
            }
        }
        var found: [Set<Point>] = []
        while let start = unseen.popFirst() {
            var pocket: Set<Point> = [start]
            var pending = [start]
            while let point = pending.popLast() {
                for next in Self.sides(point) where unseen.remove(next) != nil {
                    pocket.insert(next)
                    pending.append(next)
                }
            }
            let isOpen = pocket.contains {
                $0.column == left || $0.column == right || $0.row == top || $0.row == bottom
            }
            if !isOpen { found.append(pocket) }
        }
        return found
    }

    /// Opens and closes areas until nothing changes. The mover's loops come first.
    private mutating func settle(favoring mover: Player) {
        for _ in 0..<60 {
            // An area opens when its loop loses a dot, or when no enemy dot is left inside.
            let closed = areas.filter { area in
                area.region.contains { dots[$0] == area.player.opponent } && area.region.allSatisfy { point in
                    Self.sides(point).allSatisfy { area.region.contains($0) || canLoop($0, area.player) }
                }
            }
            let hasOpened = closed.count < areas.count
            areas = closed
            ghosts = ghosts.filter(isCaptured)
            if hasOpened { continue }

            guard let (player, pocket) = newPocket(favoring: mover) else { break }
            var region = pocket
            for area in areas where area.player == player && !area.region.isDisjoint(with: pocket) {
                region.formUnion(area.region)
            }
            areas.removeAll { $0.player == player && !$0.region.isDisjoint(with: pocket) }
            // Capturing an area frees the player's own dots held inside it.
            for index in areas.indices { areas[index].region.subtract(region) }
            areas.append(Area(player: player, region: region))
            ghosts = ghosts.filter(isCaptured)
        }
        winner = [mover, mover.opponent].first { score(for: $0) >= target }
    }

    /// A pocket with an enemy dot its owner doesn't hold yet.
    private func newPocket(favoring mover: Player) -> (Player, Set<Point>)? {
        for player in [mover, mover.opponent] {
            for pocket in pockets(of: player)
            where pocket.contains(where: { dots[$0] == player.opponent && !isCaptured($0) }) {
                return (player, pocket)
            }
        }
        return nil
    }

    // MARK: Moves

    /// Returns false if the action is illegal.
    mutating func apply(_ action: MatchRecord.Action) -> Bool {
        switch action {
        case .place(let point): return place(at: point)
        case .use(let skill, let target): return use(skill, at: target)
        case .missTurn:
            endTurn()
            return true
        }
    }

    private mutating func place(at point: Point) -> Bool {
        guard isLegal(point) else { return false }
        let player = current
        dots[point] = player
        lastDots[player] = point
        // Both dots of a Double count as one.
        if !hasPlacedDot { cooldowns[player] = cooldowns[player]?.mapValues { max(0, $0 - 1) } }
        hasPlacedDot = true
        settle(favoring: player)
        dotsLeft -= 1
        if dotsLeft == 0 { endTurn() }
        return true
    }

    private mutating func endTurn() {
        current = current.opponent
        dotsLeft = 1
        hasUsedSkill = false
        hasPlacedDot = false
    }

    func canUse(_ skill: Skill) -> Bool {
        winner == nil && !hasUsedSkill && !hasPlacedDot && skills.contains(skill)
            && movesLeft(for: skill, of: current) == 0
    }

    func targets(for skill: Skill) -> Set<Point> {
        let nearby = Set(dots.keys.flatMap(Self.box))
        let free = dots.filter { $0.value == current.opponent && !isInArea($0.key) }.keys
        let captured = dots.filter { $0.value == current && isCaptured($0.key) }.keys
        switch skill {
        case .clone, .double: return []
        case .devour: return Set(free)
        case .bounty: return Set(free).subtracting(bounties)
        case .ghost: return Set(captured).subtracting(ghosts)
        case .suicide: return Set(captured)
        case .wall: return nearby.filter(isLegal)
        case .bomb: return nearby.filter { Self.box($0).contains { dots[$0] != nil } }
        case .twist:
            return nearby.filter { center in
                let box = Self.box(center)
                return !box.contains(where: isInArea) && box.contains {
                    let end = Self.turned($0, around: center)
                    return dots[$0] != dots[end] || walls.contains($0) != walls.contains(end)
                }
            }
        }
    }

    private mutating func use(_ skill: Skill, at target: Point?) -> Bool {
        guard canUse(skill) else { return false }
        let player = current
        switch (skill, target) {
        case (.double, _):
            dotsLeft = 2
        case (.clone, _):
            guard let last = lastDots[player], canLoop(last, player) else { return false }
            let corners = Self.corners(last).filter(isLegal)
            guard !corners.isEmpty else { return false }
            for corner in corners { dots[corner] = player }
        case (_, let target?):
            guard targets(for: skill).contains(target) else { return false }
            change(target, with: skill, for: player)
        default:
            return false
        }
        cooldowns[player]?[skill] = skill.cooldown
        hasUsedSkill = true
        settle(favoring: player)
        return true
    }

    private mutating func change(_ target: Point, with skill: Skill, for player: Player) {
        switch skill {
        case .clone, .double: break
        case .devour:
            dots[target] = player
            bounties.remove(target)
        case .ghost: ghosts.insert(target)
        case .bounty: bounties.insert(target)
        case .wall: walls.insert(target)
        case .suicide: clear([target])
        case .bomb: clear(Self.box(target))
        case .twist:
            let before = self
            clear(Self.box(target))
            for start in Self.box(target) {
                let end = Self.turned(start, around: target)
                dots[end] = before.dots[start]
                if before.walls.contains(start) { walls.insert(end) }
                if before.bounties.contains(start) { bounties.insert(end) }
                for (owner, last) in before.lastDots where last == start { lastDots[owner] = end }
            }
        }
    }

    private mutating func clear(_ points: [Point]) {
        for point in points {
            dots[point] = nil
            walls.remove(point)
            ghosts.remove(point)
            bounties.remove(point)
            for (owner, last) in lastDots where last == point { lastDots[owner] = nil }
        }
    }
}
