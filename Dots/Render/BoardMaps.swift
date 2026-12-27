/// The pictures the shader reads the board from: 128×128 texels that repeat, so a square's
/// texel is its column and row modulo 128.
nonisolated struct BoardMaps: Sendable {
    typealias Texel = SIMD4<Float16>

    static let side = 128

    private(set) var cellA = [Texel](repeating: .zero, count: side * side)
    private(set) var cellB = [Texel](repeating: .zero, count: side * side)
    private(set) var ground = [Texel](repeating: .zero, count: side * side)
    private(set) var links = [Texel](repeating: .zero, count: side * side)
    /// Edges and signs. x says which of the eight neighbors are missing.
    private(set) var marks = [Texel](repeating: .zero, count: side * side)
    /// Counts changes. Each row remembers the count when it last changed, so every
    /// reader can tell which rows are new to it.
    private(set) var revision = 1
    private(set) var cellRows = [Int](repeating: 1, count: side)
    private(set) var groundRows = [Int](repeating: 1, count: side)
    private(set) var linkRows = [Int](repeating: 1, count: side)
    private(set) var markRows = [Int](repeating: 1, count: side)
    /// Whether there is nothing where nobody has drawn a square.
    var hasEdge = false {
        didSet { if hasEdge != oldValue { clear() } }
    }

    /// What the shader calls a missing square.
    static let void: Float = 4

    /// The texel for a point, or nil if it is too far away to be in the maps.
    func index(of point: Point) -> Int? {
        let half = Self.side / 2
        guard (-half..<half).contains(point.column), (-half..<half).contains(point.row) else { return nil }
        // Works for negative numbers too.
        return (point.row & (Self.side - 1)) * Self.side + (point.column & (Self.side - 1))
    }

    mutating func set(cellA a: SIMD4<Float>, cellB b: SIMD4<Float>, at point: Point) {
        guard let index = index(of: point) else { return }
        let (a, b) = (Texel(a), Texel(b))
        guard cellA[index] != a || cellB[index] != b else { return }
        cellA[index] = a
        cellB[index] = b
        revision += 1
        cellRows[index / Self.side] = revision
    }

    mutating func set(ground value: SIMD4<Float>, at point: Point) { set(value, at: point, in: \.ground, \.groundRows) }
    mutating func set(links value: SIMD4<Float>, at point: Point) { set(value, at: point, in: \.links, \.linkRows) }
    mutating func set(marks value: SIMD4<Float>, at point: Point) { set(value, at: point, in: \.marks, \.markRows) }

    private mutating func set(
        _ value: SIMD4<Float>, at point: Point, in map: WritableKeyPath<BoardMaps, [Texel]>,
        _ rows: WritableKeyPath<BoardMaps, [Int]>
    ) {
        guard let index = index(of: point) else { return }
        let value = Texel(value)
        guard self[keyPath: map][index] != value else { return }
        self[keyPath: map][index] = value
        revision += 1
        self[keyPath: rows][index / Self.side] = revision
    }

    /// Empties the maps. Everything has to be drawn again.
    mutating func clear() {
        let empty = [Texel](repeating: .zero, count: cellA.count)
        cellA = hasEdge ? [Texel](repeating: Texel(SIMD4(Self.void, 0, 0, 0)), count: cellA.count) : empty
        cellB = empty
        ground = empty
        links = empty
        marks = empty
        revision += 1
        cellRows = [Int](repeating: revision, count: Self.side)
        groundRows = cellRows
        linkRows = cellRows
        markRows = cellRows
    }
}
