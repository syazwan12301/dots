/// A battlefield: a few squares over an abyss.
///
/// Its middle is near (0, 0). A ring may lean on the edge, as long as it doesn't reach two
/// opposite sides.
nonisolated struct Field: Identifiable, Equatable, Hashable, Sendable {
    enum Place: String, CaseIterable, Codable, Identifiable, Sendable {
        case span, lake, nave, crown, causeway, pyre, hill

        var id: Self { self }
    }

    /// The sides of a field that a square lies on.
    struct Sides: OptionSet, Hashable, Sendable {
        let rawValue: UInt8

        static let left = Sides(rawValue: 1)
        static let right = Sides(rawValue: 2)
        static let top = Sides(rawValue: 4)
        static let bottom = Sides(rawValue: 8)

        /// Whether an area on these sides reaches across the field, so that no ring can hold it.
        var isAcross: Bool { isSuperset(of: [.left, .right]) || isSuperset(of: [.top, .bottom]) }

        /// The pairs of sides that meet, which are the most a loop can lean on.
        static let corners: [Sides] = [[.left, .top], [.right, .top], [.left, .bottom], [.right, .bottom]]
    }

    let id: Place
    /// Where fighters can stand. The fallen stand on squares of the field too.
    let squares: Set<Point>
    /// Gaps with field all around them. A ring goes round one, like a wall.
    let pits: Set<Point>
    /// Where the fallen stand at the start.
    let fallen: Set<Point>
    /// The squares and the pits: everything a ring can close round.
    let ground: Set<Point>
    /// For each corner of the field, the squares beyond the edge that a loop may use, as if they
    /// held the player's own dots: a loop leans on two sides that meet at most.
    let leans: [Set<Point>]
    private let rim: [Point: Sides]
    private let edge: Set<Point>

    func contains(_ point: Point) -> Bool { squares.contains(point) }

    /// The sides this square lies on. Empty inside the field. Where a corner is broken off,
    /// a square belongs to the side it is closest to, so that a short row at the top still
    /// counts as the top alone.
    func sides(of point: Point) -> Sides { rim[point] ?? [] }

    /// Whether a fighter here could be the end of a ring on the edge. Where a corner is broken
    /// off, one that only meets it at a corner can too.
    func touchesEdge(_ point: Point) -> Bool { edge.contains(point) }

    static func named(_ place: Place) -> Field { fields[place] ?? Field(id: place, plan: plan(of: place)) }

    static let all = Place.allCases.map(named)

    /// Where the giant climbs up: the middle three squares of the three farthest rows.
    var summit: Set<Point> {
        guard let top = squares.map(\.row).min() else { return [] }
        let middle = Point(column: 0, row: top + 1)
        return Set(middle.box).intersection(squares)
    }

    private static let fields = Dictionary(
        uniqueKeysWithValues: Place.allCases.map { ($0, Field(id: $0, plan: plan(of: $0))) })

    /// `.` is a square, `o` a pit, `f` one of the fallen, and a space lies beyond the edge.
    init(id: Place, plan: [String]) {
        self.id = id
        let top = -(plan.count / 2)
        let left = -((plan.map(\.count).max() ?? 1) / 2)
        var (squares, pits, fallen) = (Set<Point>(), Set<Point>(), Set<Point>())
        for (y, line) in plan.enumerated() {
            for (x, mark) in line.enumerated() {
                let point = Point(column: left + x, row: top + y)
                switch mark {
                case ".": squares.insert(point)
                case "f":
                    squares.insert(point)
                    fallen.insert(point)
                case "o": pits.insert(point)
                default: break
                }
            }
        }
        (self.squares, self.pits, self.fallen) = (squares, pits, fallen)

        let ground = squares.union(pits)
        self.ground = ground
        edge = ground.filter { !$0.ring.allSatisfy(ground.contains) }
        let (columns, rows) = (ground.map(\.column), ground.map(\.row))
        let (first, last) = (columns.min() ?? 0, columns.max() ?? 0)
        let (highest, lowest) = (rows.min() ?? 0, rows.max() ?? 0)
        var rim: [Point: Sides] = [:]
        for point in ground where !point.sideNeighbors.allSatisfy(ground.contains) {
            let steps: [(Sides, Int)] = [
                (.left, point.column - first), (.right, last - point.column),
                (.top, point.row - highest), (.bottom, lowest - point.row),
            ]
            let nearest = steps.map(\.1).min()
            var sides = steps.reduce(into: Sides()) { if $1.1 == nearest { $0.insert($1.0) } }
            // On the hill a broken corner is only top or bottom. If it were left or right too, two
            // monsters beside the giant would be enough to make a ring round him impossible.
            if id == .hill, !sides.isDisjoint(with: [.top, .bottom]) { sides.subtract([.left, .right]) }
            rim[point] = sides
        }
        self.rim = rim

        let beyond = Set(ground.flatMap(\.sideNeighbors)).subtracting(ground)
        leans = Sides.corners.map { corner in
            func isOnCorner(_ point: Point) -> Bool { corner.isSuperset(of: rim[point] ?? []) }
            let near = beyond.filter { $0.sideNeighbors.contains { ground.contains($0) && isOnCorner($0) } }
            // Inside a loop, a square on another side has to be stopped by a square beyond it
            // that isn't here. If it has none, the loop can't use the ones it does have.
            return near.filter { point in
                point.sideNeighbors.allSatisfy { square in
                    !ground.contains(square) || isOnCorner(square)
                        || square.sideNeighbors.contains { beyond.contains($0) && !near.contains($0) }
                }
            }
        }
    }

    private static func plan(of place: Place) -> [String] {
        switch place {
        case .span: [" ..... ", ".......", ".......", ".f.....", ".......", ".......", ".....f.", ".......", "...... ", " ....  "]
        case .lake: [" ..... ", ".......", ".f.....", ".......", "...o...", ".......", ".....f.", ".......", " ..... "]
        case .nave: [".......", ".......", ".o.f.o.", ".......", ".......", ".......", ".o.f.o.", ".......", "......."]
        case .crown: ["  ...  ", " ..... ", ".f.....", "...o...", ".......", ".....f.", " ..... ", "  ...  "]
        case .causeway: [".....", ".....", ".....", ".f...", ".....", ".....", "...f.", ".....", ".....", "....."]
        case .pyre: ["  .... ", ".......", ".....f.", ".......", ".......", ".......", ".f.....", ".......", " ....  "]
        case .hill: ["  ...  ", " ..... ", ".......", ".......", ".......", ".......", ".......", ".f...f.", " ..... ", "  ...  "]
        }
    }
}
