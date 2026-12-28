import Foundation
import Testing
@testable import Dots

/// Random matches played on `Board` and on a second, much simpler version of the rules.
struct RulesFuzzTests {
    @Test(arguments: 0..<21 as Range<UInt64>)
    @concurrent func boardFollowsTheWrittenRules(seed: UInt64) async {
        var random = SeededRandom(seed: seed)
        let options = Self.options(seed: seed, using: &random)
        let ground = Field.named(options.field).squares.sorted()
        var board = options.board
        var rules = WrittenRules(options)
        var actions: [MatchRecord.Action] = []

        while actions.count < 60, !board.isFinished {
            // The best of a few squares by how many fighters are near makes for more rings.
            let squares = (0..<3).compactMap { _ in ground.randomElement(using: &random) }
            guard let square = squares.max(by: { rules.neighbors(of: $0) < rules.neighbors(of: $1) }) else { return }
            var action = MatchRecord.Action.place(square)
            if Int.random(in: 0..<40, using: &random) == 0 {
                action = .missTurn
            } else if let skill = board.skills(of: board.current).randomElement(using: &random), rules.canUse(skill) {
                let targets = rules.targets(for: skill)
                if skill != .clone || board.needsTarget(skill) {
                    #expect(board.targets(for: skill) == targets, "\(skill) after \(actions)")
                }
                action = .use(skill, at: board.needsTarget(skill) ? targets.sorted().randomElement(using: &random) : nil)
            }
            actions.append(action)

            let before = board
            let isAllowed = board.apply(action)
            #expect(isAllowed == rules.apply(action), "\(actions)")
            if !isAllowed { #expect(board == before, "an illegal move changed something: \(actions)") }
            // One wrong step makes every later one wrong too.
            guard matches(board, rules) else {
                Issue.record("The board breaks the rules on \(options.field) after \(actions)")
                return
            }
            if isAllowed, actions.count % 3 == 0, case .place(let point) = action {
                guard agrees(before, after: point, with: board) else {
                    Issue.record("SearchBoard differs on \(options.field) after \(actions)")
                    return
                }
            }
        }
    }

    /// Every field in turn, with all skills or three, and oaths in half of the matches.
    private nonisolated static func options(seed: UInt64, using random: inout SeededRandom) -> MatchOptions {
        var options = MatchOptions(target: seed % 4 == 3 ? 5 : 1_000, first: seed % 2 == 0 ? .black : .red)
        options.field = Field.Place.allCases[Int(seed % 7)]
        options.skills = Array(Skill.allCases.shuffled(using: &random).prefix(seed % 3 == 0 ? 9 : 3))
        options.redSkills = Array(Skill.allCases.shuffled(using: &random).prefix(3))
        if seed % 4 < 2 { options.oaths = Set(Oath.allCases.shuffled(using: &random).prefix(6)) }
        if options.field == .hill, seed % 2 == 0 { options.encounter = .giant }
        return options
    }

    /// Whether every match ends, and with a winner, however carelessly it is played.
    @Test(arguments: Field.Place.allCases)
    @concurrent func everyMatchEnds(place: Field.Place) async {
        for target in MatchOptions.targets + [1_000] {
            var random = SeededRandom(seed: UInt64(target))
            var board = MatchOptions(target: target, field: place).board
            let ground = Field.named(place).squares.sorted().shuffled(using: &random)
            while let square = ground.first(where: board.isLegal) { board.place(at: square) }
            #expect(board.winner != nil && board.ending != nil)
            if board.ending == .fullField, board.score(for: .black) == board.score(for: .red) {
                #expect(board.winner == .red, "whoever moved second wins a tie")
            }
        }
    }

    /// Whoever Ulvenne's oath wakes still holds his ring, so it must not open first. It shows
    /// when both sides have sworn it, as when its lord meets a player who knows it.
    @Test func aSwornGhostKeepsHisRingClosed() {
        var options = MatchOptions(target: 1_000, field: .lake)
        options.oaths = [.ulvenne]
        options.redOaths = [.ulvenne]
        var board = options.board
        var rules = WrittenRules(options)
        for (column, row) in [(2, 1), (3, 1), (3, 2), (2, 0), (3, 0), (3, -1)] {
            let action = MatchRecord.Action.place(Point(column: column, row: row))
            #expect(board.apply(action) && rules.apply(action))
            #expect(matches(board, rules))
        }
    }

    private nonisolated func matches(_ board: Board, _ rules: WrittenRules) -> Bool {
        guard board.dots == rules.dots, board.walls == rules.walls, board.ghosts == rules.ghosts,
              board.bounties == rules.bounties, board.winner == rules.winner, board.ending == rules.ending,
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

    /// Whether the computer's own board makes the same of a move.
    private nonisolated func agrees(_ before: Board, after point: Point, with board: Board) -> Bool {
        guard var compact = SearchBoard(before), let cell = compact.cell(point) else { return false }
        compact.place(at: cell)
        return compact.scores == [board.score(for: .black), board.score(for: .red)]
            && compact.winner == board.winner.map { $0 == .black ? 0 : 1 }
            && (board.isFinished || (board.field?.squares ?? []).allSatisfy { square in
                compact.cell(square).map(compact.isOpen) == board.isLegal(square)
            })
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
            pass(2 * Skill.twist.cooldown)
        }
    }

    /// Taps, skills, second thoughts and restarts in any order must leave a match that its
    /// record explains.
    @Test(arguments: 0..<7 as Range<UInt64>)
    func modelNeverDriftsFromItsRecord(seed: UInt64) {
        var random = SeededRandom(seed: seed)
        let field = Field.Place.allCases[Int(seed)]
        let ground = Field.named(field).squares.sorted()
        let model = GameModel(options: MatchOptions(
            opponent: .friend, target: 7, skills: Skill.allCases,
            turnLimit: seed % 2 == 0 ? .seconds(600) : nil, field: field, oaths: [.maurn, .kesht, .lastStand]))
        defer { model.stop() }
        for step in 0..<80 {
            switch Int.random(in: 0..<20, using: &random) {
            case 0: model.isPaused.toggle()
            case 1 where step % 5 == 0: model.restart()
            case 2...7:
                let (before, actions) = (model.board, model.record.actions)
                let skill = Skill.allCases.randomElement(using: &random) ?? .clone
                model.select(skill)
                if model.board.needsTarget(skill) {
                    let targets = model.board.targets(for: skill).sorted()
                    if let target = targets.randomElement(using: &random) { model.useSelectedSkill(at: target) }
                } else {
                    model.use(skill)
                }
                let isBackWanted = model.board != before && Bool.random(using: &random)
                if isBackWanted, !before.placedThisTurn, !model.board.isFinished {
                    #expect(model.canUndo == (model.clock == nil && model.options.turnLimit == nil))
                    if model.canUndo {
                        model.undo()
                        #expect(model.board == before && model.record.actions == actions && model.record.undos == 0)
                    }
                }
            default:
                if let square = ground.randomElement(using: &random) { model.place(at: square) }
            }
            if step % 8 == 0 || model.board.isFinished { #expect(model.record.board() == model.board) }
            #expect(!model.isPaused || model.clock?.end == nil)
            #expect(!model.board.isFinished || model.clock == nil)
            if model.board.isFinished { model.restart() }
        }
    }
}

/// The rules as they are told, done the slow and obvious way: after every change, look at the
/// whole field again. It shares no logic with `Board`, so a mistake would have to be made
/// twice to go unseen.
private nonisolated struct WrittenRules {
    struct Area: Equatable {
        let player: Player
        var region: Set<Point>
    }

    let target: Int
    let first: Player
    let field: Field
    /// The giant's squares.
    let giant: Set<Point>
    let skills: [Player: [Skill]]
    let oaths: [Player: Set<Oath>]
    var current: Player
    var dots: [Point: Player] = [:]
    var walls: Set<Point> = []
    var ghosts: Set<Point> = []
    var bounties: Set<Point> = []
    var areas: [Area] = []
    var winner: Player?
    var ending: Board.Ending?
    var dotsLeft = 1
    private var lastDots: [Player: Point] = [:]
    private var cooldowns: [Player: [Skill: Int]] = [.black: [:], .red: [:]]
    private var hasUsedSkill = false
    private var hasPlacedDot = false
    /// Whether anyone has moved yet. Before that, nobody can use a skill.
    private var hasBegun = false
    private var spentOaths: [Player: Set<Oath>] = [.black: [], .red: []]
    /// Who has closed a ring since the skill was used.
    private var closers: Set<Player> = []

    init(_ options: MatchOptions) {
        target = options.target
        first = options.first
        current = options.first
        field = Field.named(options.field)
        giant = options.encounter == .giant ? field.summit : []
        skills = [.black: options.skills, .red: options.redSkills ?? options.skills]
        oaths = [.black: options.oaths, .red: options.redOaths]
        // Skills begin half cooled, and those of the second player two turns further along.
        for (player, skills) in skills {
            for skill in skills { cooldowns[player]?[skill] = max(0, skill.cooldown / 2 - (player == first ? 0 : 2)) }
        }
    }

    // MARK: Reading the field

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

    func neighbors(of point: Point) -> Int { isLegal(point) ? Self.box(point).count { dots[$0] != nil } : -1 }

    private func has(_ oath: Oath, _ player: Player) -> Bool { oaths[player]?.contains(oath) ?? false }
    private func isSpent(_ oath: Oath, _ player: Player) -> Bool { spentOaths[player]?.contains(oath) ?? false }

    /// Nobody can stand on stone or on the giant, and no skill turns them.
    private func isTaken(_ point: Point) -> Bool { field.fallen.contains(point) || giant.contains(point) }

    private func isInArea(_ point: Point) -> Bool { areas.contains { $0.region.contains(point) } }

    private func holds(_ point: Point, _ player: Player) -> Bool {
        areas.contains { $0.player == player && $0.region.contains(point) }
    }

    private func isCaptured(_ point: Point) -> Bool { dots[point].map { holds(point, $0.opponent) } ?? false }

    /// Captured dots can't be part of a loop, but for ghosts.
    private func canLoop(_ point: Point, _ player: Player) -> Bool {
        dots[point] == player && (!isCaptured(point) || ghosts.contains(point))
    }

    /// Whether the player's enemies can't get past here. With Obrem's oath walls count too.
    private func stops(_ point: Point, _ player: Player) -> Bool {
        canLoop(point, player) || walls.contains(point) && has(.obrem, player) && !holds(point, player.opponent)
    }

    /// Whether a ring of the player's round this point gains something.
    private func isPrize(_ point: Point, _ player: Player) -> Bool {
        dots[point] == player.opponent || field.fallen.contains(point) || player == .black && giant.contains(point)
    }

    private func isLegal(_ point: Point) -> Bool {
        winner == nil && field.squares.contains(point) && !isTaken(point)
            && dots[point] == nil && !walls.contains(point) && !isInArea(point)
    }

    func land(of player: Player) -> Set<Point> {
        areas.reduce(into: []) { if $1.player == player { $0.formUnion($1.region) } }
    }

    func score(for player: Player) -> Int {
        areas.filter { $0.player == player }.reduce(0) { sum, area in
            let fallen = area.region.intersection(field.fallen).count
            let prisoners = area.region.filter { dots[$0] == player.opponent }
            let isGreat = has(.greatCircle, player) && fallen + prisoners.count >= 3
            return sum + 2 * fallen + prisoners.count + 2 * prisoners.intersection(bounties).count + (isGreat ? 1 : 0)
        }
    }

    func movesLeft(for skill: Skill, of player: Player) -> Int { cooldowns[player]?[skill] ?? 0 }

    // MARK: Rings

    /// Every pocket the player's dots close off. Loops run along all eight directions, so a
    /// pocket spreads only sideways, up and down. The rim closes one too, unless the pocket
    /// reaches two opposite sides.
    private func pockets(of player: Player) -> [Set<Point>] {
        var unseen = field.squares.union(field.pits).filter { !stops($0, player) }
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
            let touched = pocket.map(field.sides(of:))
            func reaches(_ side: Field.Sides) -> Bool { touched.contains { $0.contains(side) } }
            if !(reaches(.left) && reaches(.right) || reaches(.top) && reaches(.bottom)) { found.append(pocket) }
        }
        return found
    }

    /// Opens every area whose loop has lost a dot, or that holds no prize any more. Returns
    /// whether there were any.
    private mutating func openBroken() -> Bool {
        let ground = field.squares.union(field.pits)
        let closed = areas.filter { area in
            area.region.contains { isPrize($0, area.player) } && area.region.allSatisfy { point in
                Self.sides(point).allSatisfy {
                    !ground.contains($0) || area.region.contains($0) || stops($0, area.player)
                }
            }
        }
        defer {
            areas = closed
            ghosts = ghosts.filter(isCaptured)
        }
        return closed.count < areas.count
    }

    /// Closes everything the player can, and returns whether there was anything.
    private mutating func close(for player: Player) -> Bool {
        var hasClosed = false
        while let pocket = pockets(of: player).first(where: { pocket in
            pocket.contains { isPrize($0, player) && !holds($0, player) }
        }) {
            let own = areas.filter { $0.player == player && !$0.region.isDisjoint(with: pocket) }
            let region = own.reduce(pocket) { $0.union($1.region) }
            // Capturing an area frees the player's own dots held inside it.
            areas.removeAll { !$0.region.isDisjoint(with: region) }
            areas.append(Area(player: player, region: region))
            ghosts = ghosts.filter(isCaptured)
            closers.insert(player)
            if has(.answeringBell, player.opponent) { cooldowns[player.opponent] = [:] }
            hasClosed = true
        }
        return hasClosed
    }

    /// Opens and closes areas until nothing changes. The mover's loops come first.
    private mutating func settle(favoring mover: Player) {
        for _ in 0..<60 {
            var hasChanged = close(for: mover)
            if close(for: mover.opponent) { hasChanged = true }
            // At once, before a ring can open because of him.
            for player in [Player.black, .red] where has(.ulvenne, player) && !isSpent(.ulvenne, player) {
                guard let prisoner = dots.keys.filter({ dots[$0] == player && isCaptured($0) }).min() else { continue }
                spentOaths[player]?.insert(.ulvenne)
                ghosts.insert(prisoner)
                hasChanged = true
            }
            if openBroken() { hasChanged = true }
            if !hasChanged { break }
        }
        decide(favoring: mover)
    }

    private mutating func decide(favoring mover: Player) {
        let hasWon = [
            Player.black: giant.isEmpty ? score(for: .black) >= target : giant.isSubset(of: land(of: .black)),
            .red: score(for: .red) >= target,
        ]
        if let player = [mover, mover.opponent].first(where: { hasWon[$0] == true }) {
            (winner, ending) = (player, .target)
        } else if !field.squares.contains(where: isLegal) {
            let lead = score(for: .black) - score(for: .red)
            ending = .fullField
            winner = !giant.isEmpty ? .red : lead == 0 ? first.opponent : lead > 0 ? .black : .red
        }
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
        hasBegun = true
        // All the dots of one turn count as one.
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
        if has(.lastStand, current), !isSpent(.lastStand, current), score(for: current.opponent) >= target - 2 {
            spentOaths[current]?.insert(.lastStand)
            dotsLeft = 2
        }
    }

    func canUse(_ skill: Skill) -> Bool {
        winner == nil && hasBegun && !hasUsedSkill && !hasPlacedDot && skills[current]?.contains(skill) == true
            && movesLeft(for: skill, of: current) == 0
    }

    /// For Clone, the fighters it can work around.
    func targets(for skill: Skill) -> Set<Point> {
        let nearby = Set(dots.keys.flatMap(Self.box)).intersection(field.squares)
        let free = dots.filter { $0.value == current.opponent && !isInArea($0.key) }.keys
        let captured = dots.filter { $0.value == current && isCaptured($0.key) }.keys
        switch skill {
        case .double: return []
        case .clone:
            let own = has(.ivaun, current) ? Set(dots.keys) : Set([lastDots[current]].compactMap(\.self))
            return own.filter { canLoop($0, current) && Self.corners($0).contains(where: isLegal) }
        case .devour: return Set(free)
        case .bounty: return Set(free).subtracting(bounties)
        case .ghost: return Set(captured).subtracting(ghosts)
        case .suicide: return Set(captured)
        case .wall: return nearby.filter(isLegal)
        case .bomb: return nearby.filter { Self.box($0).contains { dots[$0] != nil } }
        case .twist:
            return nearby.filter { center in
                let box = Self.box(center)
                return box.allSatisfy { field.squares.contains($0) && !isTaken($0) && !isInArea($0) } && box.contains {
                    let end = Self.turned($0, around: center)
                    return dots[$0] != dots[end] || walls.contains($0) != walls.contains(end)
                }
            }
        }
    }

    private mutating func use(_ skill: Skill, at target: Point?) -> Bool {
        guard canUse(skill) else { return false }
        let player = current
        if skill == .double {
            dotsLeft += has(.kesht, player) ? 2 : 1
        } else {
            let place = skill == .clone && !has(.ivaun, player) ? lastDots[player] : target
            guard let place, targets(for: skill).contains(place) else { return false }
            change(place, with: skill, for: player)
        }
        cooldowns[player]?[skill] = skill.cooldown
        if skill == .twist, has(.veshrin, player) { cooldowns[player]?[skill] = skill.cooldown / 2 }
        hasUsedSkill = true
        closers = []
        // What a skill breaks opens before anything closes again.
        _ = openBroken()
        settle(favoring: player)
        if skill == .devour, has(.skaiv, player), closers.contains(player) { cooldowns[player]?[skill] = 0 }
        return true
    }

    private mutating func change(_ target: Point, with skill: Skill, for player: Player) {
        switch skill {
        case .double: break
        case .clone: for corner in Self.corners(target).filter(isLegal) { dots[corner] = player }
        case .devour:
            dots[target] = player
            bounties.remove(target)
        case .ghost:
            // Every prisoner in that ring wakes.
            for area in areas where area.player != player && area.region.contains(target) {
                ghosts.formUnion(area.region.filter { dots[$0] == player })
            }
        case .bounty:
            bounties.formUnion(has(.ostrel, player) ? targets(for: .bounty).intersection(Self.box(target)) : [target])
        case .wall: walls.insert(target)
        case .suicide:
            clear([target] + Self.sides(target).filter { dots[$0] == player.opponent })
            if has(.maurn, player) { dotsLeft += 1 }
        case .bomb:
            clear(Self.box(target).filter { !has(.cavorn, player) || dots[$0] != player || isCaptured($0) })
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
