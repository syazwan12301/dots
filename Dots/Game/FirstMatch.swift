/// The first match, played by hand on the real board: one ring closed, lost and won back, and
/// a last one that leans on the edge.
///
/// The Brood's moves are written, but every one is a legal move on a real `Board`, so what the
/// player sees here is what will happen in any match. Everything is laid out round the first
/// soldier, who can go to any of the middle squares. After that only squares that carry the
/// story on take one, so a slip costs nothing.
struct FirstMatch: Equatable {
    nonisolated enum Step: CaseIterable, Sendable {
        /// The player sends a soldier to one of the middle squares.
        case first
        /// Dawn: monsters step out of the mist, one by one. One stands alone at the edge.
        case standing
        /// Another is about to land beside the player's soldier.
        case arrival
        /// The player links a second soldier, corner to corner.
        case join
        /// The Brood is about to answer.
        case reply
        /// The player sends a third soldier.
        case around
        /// The player's fourth soldier closes the ring.
        case close
        /// The ground changes hands.
        case captured
        /// The Brood has used Double, and sends two monsters.
        case striking
        /// The Brood's own ring has closed round the player's.
        case lost
        /// The player picks up Devour.
        case skill
        /// The player picks a monster to turn. Any one in the ring will do.
        case target
        /// The Brood's ring is broken, and the player's holds again.
        case freed
        /// A skill doesn't end the turn, so the player goes on: three soldiers round the monster
        /// at the edge.
        case edge
        /// The Brood is about to answer that.
        case answer
        /// The ring at the edge has closed.
        case held
        case finished
    }

    /// What just happened on the board, for light, sound and touch.
    enum Event: Equatable {
        case placed(Player)
        case used(Skill)
        /// Devour can close a ring as well as a new fighter can.
        case captured(Impact, by: Skill?)
    }

    /// Where the story takes place, once the first soldier stands.
    nonisolated struct Scene: Equatable, Sendable {
        /// The square both rings are built around.
        let center: Point
        /// Where a monster stands with its back to the abyss.
        let brink: Point
    }

    static let skill = Skill.devour
    nonisolated static let field = Field.named(.span)
    /// Where the first soldier is asked to go. Any square of `scenes` will do.
    nonisolated static let suggestion = Point(column: 0, row: 0)

    /// The squares the first soldier can go to, and the scene each leads to.
    nonisolated static let scenes: [Point: Scene] = {
        var scenes: [Point: Scene] = [:]
        for center in field.squares.sorted() {
            let taken = Set([center] + center.ring + tips(around: center))
            let takenSides = sides(of: taken)
            // Any nearer to the far or the near edge, and the Brood's ring could lean on it too soon.
            guard taken.allSatisfy(isFree),
                  sides(of: Set(taken.flatMap(\.sideNeighbors))).isDisjoint(with: [.top, .bottom])
            else { continue }
            let brinks = field.squares.filter { square in
                let sides = square.sideNeighbors.filter(field.ground.contains)
                return isFree(square) && sides.count == 3 && sides.allSatisfy(isFree)
                    && taken.isDisjoint(with: sides + [square])
                    // The last ring must hold this one alone.
                    && takenSides.isDisjoint(with: field.sides(of: square))
            }
            // On the closest edge, so that the eye finds it.
            guard let brink = brinks.min(by: { ($0.distance(to: center), $0) < ($1.distance(to: center), $1) })
            else { continue }
            // The one below the first soldier is preferred: nobody then stands in front of him.
            for (order, square) in center.sideNeighbors.enumerated() where scenes[square] == nil || order == 0 {
                scenes[square] = Scene(center: center, brink: brink)
            }
        }
        return scenes
    }()

    private nonisolated static func isFree(_ point: Point) -> Bool {
        field.contains(point) && !field.fallen.contains(point)
    }

    private nonisolated static func sides(of squares: Set<Point>) -> Field.Sides {
        squares.reduce(into: []) { $0.formUnion(field.sides(of: $1)) }
    }

    /// The tips of the Brood's ring, which runs two steps out.
    private nonisolated static func tips(around center: Point) -> [Point] {
        [(0, -2), (2, 0), (0, 2), (-2, 0)].map { center.moved(by: $0) }
    }

    private(set) var step = Step.first
    // The Brood captures 4 at its best here: one short of winning, so the answer matters.
    // The player's skill is ready from the start.
    private(set) var board = Board(target: 5, skills: [skill], redSkills: [.double], field: field, cooldowns: [:])
    /// Whether the player seems to be looking for the way on. The view answers with more
    /// light, not with words.
    private(set) var needsLight = false
    private(set) var scene: Scene?

    /// Whether the board is waiting for the player.
    var isPlayersMove: Bool {
        switch step {
        case .first, .join, .around, .close, .skill, .target, .edge: true
        default: false
        }
    }

    /// How long the current step lasts before `advance()`, or nil if nothing happens until
    /// the player acts. From the player's ring to their skill it is at most 6 seconds.
    var pause: Duration? {
        switch step {
        case .first, .join, .around, .close, .skill, .target, .edge, .finished: nil
        case .standing: .milliseconds(board.dots.count == 1 ? 1_000 : 300)
        case .arrival, .reply, .answer: .milliseconds(800)
        case .captured: .milliseconds(2_500)
        // The skill's name comes first.
        case .striking: .milliseconds(board.dotsLeft > 1 ? 1_100 : 400)
        case .lost: .milliseconds(1_900)
        case .freed: .milliseconds(2_200)
        case .held: .milliseconds(2_800)
        }
    }

    /// The squares to point at.
    var marks: Set<Point> {
        switch step {
        case .first:
            // One is enough, unless the player is after another.
            needsLight ? Set(Self.scenes.keys) : [Self.suggestion]
        case .join, .around, .close:
            // Every soldier of the ring touches the ones beside them, so any order works.
            Set(circle.filter { square in
                board.isLegal(square) && square.ring.contains { board.dot(at: $0) == .black }
            })
        case .target:
            // Only those who hold the player's ring. The one at the edge is for later.
            board.targets(for: Self.skill).subtracting([scene?.brink].compactMap(\.self))
        case .edge:
            Set(brinkSides.filter(board.isLegal))
        default:
            []
        }
    }

    /// From 0, before dawn, to 1, once the first monsters are all in sight.
    var daylight: Float {
        step == .first ? 0 : min(1, Float(board.dots.count - 1) / Float(standing.count))
    }

    // MARK: - The player

    /// Returns nil, and changes nothing, if a soldier can't go here now.
    mutating func place(at point: Point) -> Event? {
        let takesSoldier = switch step {
        case .first: Self.scenes[point] != nil
        case .join, .around, .close, .edge: marks.contains(point)
        default: false
        }
        guard takesSoldier else {
            askForLight()
            return nil
        }
        if step == .first { scene = Self.scenes[point] }
        return play(point, by: .black) {
            switch $0.step {
            case .first: .standing
            case .close: .captured
            case .edge: $0.marks.isEmpty ? .held : .answer
            default: .reply
            }
        }
    }

    /// Picks up the skill, or puts it back.
    mutating func toggleSkill() {
        switch step {
        case .skill: move(to: .target)
        case .target: move(to: .skill)
        default: break
        }
    }

    mutating func useSkill(at point: Point) -> Event? {
        let before = board
        guard marks.contains(point), step == .target, board.use(Self.skill, at: point) else {
            askForLight()
            return nil
        }
        move(to: .freed)
        return Impact(by: .black, at: point, from: before, to: board)
            .map { .captured($0, by: Self.skill) } ?? .used(Self.skill)
    }

    /// Call after a tap that led nowhere, or a long wait.
    mutating func askForLight() {
        if isPlayersMove { needsLight = true }
    }

    // MARK: - The Brood

    /// Moves the story on once `pause` is over, or sooner if the player taps.
    mutating func advance() -> Event? {
        switch step {
        case .standing:
            guard let next = standing.first(where: board.isLegal) else { return nil }
            return play(next, by: .red) { $0.standing.contains(where: $0.board.isLegal) ? .standing : .arrival }
        case .arrival:
            guard let scene else { return nil }
            return play(scene.center, by: .red) { _ in .join }
        case .reply:
            guard let next = replies.first(where: board.isLegal) else { return nil }
            return play(next, by: .red) { $0.circle.count(where: $0.board.isLegal) == 1 ? .close : .around }
        case .captured:
            guard board.use(.double) else { return nil }
            move(to: .striking)
            return .used(.double)
        case .striking:
            guard let next = strikes.first(where: board.isLegal) else { return nil }
            return play(next, by: .red) { $0.board.current == .red ? .striking : .lost }
        case .lost:
            move(to: .skill)
        case .freed:
            move(to: .edge)
        case .answer:
            guard let next = help else { return nil }
            return play(next, by: .red) { _ in .edge }
        case .held:
            move(to: .finished)
        case .first, .join, .around, .close, .skill, .target, .edge, .finished:
            break
        }
        return nil
    }

    // MARK: - The position

    /// The four squares beside the center, which make the smallest ring there is inside the
    /// field. The player's first soldier stands in one of them.
    private var circle: [Point] { scene?.center.sideNeighbors ?? [] }

    private var standing: [Point] { scene.map { Self.tips(around: $0.center) + [$0.brink] } ?? [] }

    /// Two corners stay open until the player has closed their ring. With one more filled,
    /// the monster in the middle would help capture the player's soldiers one by one.
    private var replies: [Point] { squares([(-1, -1), (1, 1)]) }

    private var strikes: [Point] { squares([(1, -1), (-1, 1)]) }

    /// The three squares that hold the monster at the edge. The abyss does the rest.
    private var brinkSides: [Point] { scene?.brink.sideNeighbors.filter(Self.field.ground.contains) ?? [] }

    /// The Brood comes to the aid of the one at the edge, as close as it can get without
    /// changing what is held or spoiling what the player is about to do.
    private var help: Point? {
        guard let scene else { return nil }
        return Self.field.squares.subtracting(brinkSides)
            .sorted { ($0.distance(to: scene.brink), $0) < ($1.distance(to: scene.brink), $1) }
            .first { square in
                var after = board
                return after.place(at: square, by: .red) && after.captures == board.captures
                    && Self.canHold(scene.brink, on: after, with: brinkSides.filter(after.isLegal))
            }
    }

    /// Whether the player catches the monster at the edge, and nobody else, in whatever order
    /// they send the last soldiers.
    private static func canHold(_ brink: Point, on board: Board, with squares: [Point]) -> Bool {
        guard !squares.isEmpty else {
            return board.captures.contains(Capture(player: .black, region: [brink])) && board.score(for: .red) == 0
        }
        return squares.allSatisfy { square in
            var after = board
            return after.place(at: square, by: .black)
                && canHold(brink, on: after, with: squares.filter { $0 != square })
        }
    }

    private func squares(_ offsets: [(Int, Int)]) -> [Point] {
        guard let scene else { return [] }
        return offsets.map(scene.center.moved)
    }

    private mutating func move(to next: Step) {
        step = next
        needsLight = false
    }

    private mutating func play(
        _ point: Point, by player: Player, then next: (FirstMatch) -> Step
    ) -> Event? {
        let before = board
        guard board.place(at: point, by: player) else { return nil }
        move(to: next(self))
        return Impact(by: player, at: point, from: before, to: board)
            .map { .captured($0, by: nil) } ?? .placed(player)
    }
}

private nonisolated extension Point {
    func moved(by offset: (Int, Int)) -> Point { Point(column: column + offset.0, row: row + offset.1) }

    /// The square of the distance.
    func distance(to other: Point) -> Int {
        let (x, y) = (column - other.column, row - other.row)
        return x * x + y * y
    }
}
