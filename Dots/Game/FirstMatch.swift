/// The first match, played by hand on the real board: one ring closed, lost and won back.
///
/// The Brood's moves are written, but every one is a legal move on a real `Board`, so what the
/// player sees here is what will happen in any match. The player can send the first and
/// last soldiers anywhere. In between, only squares that carry the story on take one,
/// so a slip costs nothing.
struct FirstMatch: Equatable {
    nonisolated enum Step: CaseIterable, Sendable {
        /// The player sends a soldier anywhere. Everything else is laid out around it.
        case first
        /// Dawn: four monsters step out of the mist, one by one.
        case standing
        /// A fifth is about to land beside the player's soldier.
        case arrival
        /// The player links a second soldier, corner to corner.
        case join
        /// The Brood is about to answer.
        case reply
        /// The player sends a third soldier.
        case around
        /// The player's fourth soldier closes the ring.
        case close
        /// Nothing is said while the ground changes hands.
        case captured
        case yours
        /// The Brood has used Double, and sends two monsters.
        case striking
        /// The Brood's own ring has closed round the player's.
        case lost
        case theirs
        /// The player picks up Devour.
        case skill
        /// The player picks a monster to turn. Any one in the ring will do.
        case target
        /// The Brood's ring is broken, and the player's holds again.
        case freed
        case yoursAgain
        /// A skill doesn't end the turn, so the player sends one more soldier, anywhere.
        case last
        case settled
        case finished
    }

    /// What just happened on the board, for light, sound and touch.
    enum Event: Equatable {
        case placed(Player)
        case used(Skill)
        /// Devour can close a ring as well as a new fighter can.
        case captured(Impact, by: Skill?)
    }

    static let skill = Skill.devour

    private(set) var step = Step.first
    // The Brood captures 4 at its best here, so nobody can win before the story ends.
    private(set) var board = Board(target: 9, skills: [skill], redSkills: [.double])
    /// Whether the player seems to be looking for the way on. The view answers with more
    /// light, not with words.
    private(set) var needsLight = false
    /// The square both rings are built around.
    private(set) var center: Point?

    /// Whether the board is waiting for the player.
    var isPlayersMove: Bool {
        switch step {
        case .first, .join, .around, .close, .skill, .target, .last: true
        default: false
        }
    }

    /// How long the current step lasts before `advance()`, or nil if nothing happens until
    /// the player acts.
    var pause: Duration? {
        switch step {
        case .first, .join, .around, .close, .skill, .target, .last, .finished: nil
        case .standing: .milliseconds(board.dots.count == 1 ? 1_200 : 300)
        case .arrival: .milliseconds(1_000)
        case .reply: .milliseconds(900)
        case .captured, .lost, .freed: .milliseconds(2_400)
        case .yours, .theirs: .milliseconds(2_400)
        case .striking: .milliseconds(board.dotsLeft > 1 ? 1_500 : 600)
        case .yoursAgain: .milliseconds(1_800)
        case .settled: .milliseconds(1_400)
        }
    }

    /// The squares to point at.
    var marks: Set<Point> {
        switch step {
        case .first:
            [Point(column: 0, row: 0)]
        case .join, .around, .close:
            // Every soldier of the ring touches the ones beside them, so any order works.
            Set(circle.filter { square in
                board.isLegal(square) && square.ring.contains { board.dot(at: $0) == .black }
            })
        case .target:
            board.targets(for: Self.skill)
        default:
            []
        }
    }

    /// The pairs of the player's soldiers that are linked, until the board draws the closed
    /// ring itself.
    var links: [Link] {
        switch step {
        case .join, .reply, .around, .close, .captured: break
        default: return []
        }
        let soldiers = circle.filter { board.dot(at: $0) == .black }
        return soldiers.indices.flatMap { index in
            soldiers[..<index].filter(soldiers[index].ring.contains).map { Link(from: $0, to: soldiers[index]) }
        }
    }

    struct Link: Equatable {
        let from: Point
        let to: Point
    }

    /// From 0, before dawn, to 1, once the first monsters are all in sight.
    var daylight: Float {
        step == .first ? 0 : min(1, Float(board.dots.count - 1) / Float(standing.count))
    }

    // MARK: - The player

    /// Returns nil, and changes nothing, if a soldier can't go here now.
    mutating func place(at point: Point) -> Event? {
        let takesSoldier = switch step {
        case .first, .last: board.isLegal(point)
        case .join, .around, .close: marks.contains(point)
        default: false
        }
        guard takesSoldier else {
            askForLight()
            return nil
        }
        if step == .first {
            center = Point(column: point.column, row: point.row + 1)
        }
        return play(point, by: .black) {
            switch $0.step {
            case .first: .standing
            case .close: .captured
            case .last: .settled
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
        guard step == .target, board.use(Self.skill, at: point) else {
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

    /// Moves the story on once `pause` is over.
    mutating func advance() -> Event? {
        switch step {
        case .standing:
            guard let next = standing.first(where: board.isLegal) else {
                move(to: .arrival)
                return nil
            }
            return play(next, by: .red) { $0.standing.contains(where: $0.board.isLegal) ? .standing : .arrival }
        case .arrival:
            guard let center else { return nil }
            return play(center, by: .red) { _ in .join }
        case .reply:
            guard let next = replies.first(where: board.isLegal) else { return nil }
            return play(next, by: .red) { $0.circle.count(where: $0.board.isLegal) == 1 ? .close : .around }
        case .captured:
            move(to: .yours)
        case .yours:
            guard board.use(.double) else { return nil }
            move(to: .striking)
            return .used(.double)
        case .striking:
            guard let next = strikes.first(where: board.isLegal) else { return nil }
            return play(next, by: .red) { $0.board.current == .red ? .striking : .lost }
        case .lost:
            move(to: .theirs)
        case .theirs:
            move(to: .skill)
        case .freed:
            move(to: .yoursAgain)
        case .yoursAgain:
            move(to: .last)
        case .settled:
            move(to: .finished)
        case .first, .join, .around, .close, .skill, .target, .last, .finished:
            break
        }
        return nil
    }

    // MARK: - The position

    /// The four squares beside the center, which make the smallest ring there is. The
    /// player's first soldier stands in the one above.
    private var circle: [Point] { center?.sideNeighbors ?? [] }

    /// The Brood's ring runs two steps out. Its tips are there from the start.
    private var standing: [Point] { squares([(0, -2), (2, 0), (0, 2), (-2, 0)]) }

    /// Two corners stay open until the player has closed their ring. With one more filled,
    /// the monster in the middle would help capture the player's soldiers one by one.
    private var replies: [Point] { squares([(-1, -1), (1, 1)]) }

    private var strikes: [Point] { squares([(1, -1), (-1, 1)]) }

    private func squares(_ offsets: [(Int, Int)]) -> [Point] {
        guard let center else { return [] }
        return offsets.map { Point(column: center.column + $0.0, row: center.row + $0.1) }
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
