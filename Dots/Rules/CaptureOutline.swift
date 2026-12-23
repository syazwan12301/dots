/// The shapes needed to draw a capture: filled pieces and the loop around them.
nonisolated struct CaptureOutline: Equatable, Sendable {
    struct Line: Hashable, Sendable {
        let start: Point
        let end: Point
    }

    private(set) var pieces: [[Point]] = []
    private(set) var lines: Set<Line> = []

    /// Works on four neighboring points at a time, the corners of one tile. The tiles lie
    /// between the middles of the board's squares. A corner outside the region that sits next
    /// to a corner inside it must be one of the dots forming the loop.
    init(_ capture: Capture) {
        let region = capture.region
        let origins = Set(region.flatMap { point in
            [(-1, -1), (0, -1), (-1, 0), (0, 0)].map {
                Point(column: point.column + $0.0, row: point.row + $0.1)
            }
        })

        for origin in origins {
            let (x, y) = (origin.column, origin.row)
            let corners = [
                Point(column: x, row: y), Point(column: x + 1, row: y),
                Point(column: x + 1, row: y + 1), Point(column: x, row: y + 1),
            ]
            let inside = corners.indices.filter { region.contains(corners[$0]) }

            if inside.count == 1 {
                // The loop cuts diagonally across this tile.
                let previous = corners[(inside[0] + 3) % 4]
                let next = corners[(inside[0] + 1) % 4]
                pieces.append([previous, corners[inside[0]], next])
                add(previous, next)
            } else {
                pieces.append(corners)
                for i in corners.indices {
                    let (a, b) = (corners[i], corners[(i + 1) % 4])
                    if !region.contains(a), !region.contains(b) { add(a, b) }
                }
            }
        }
    }

    private mutating func add(_ a: Point, _ b: Point) {
        lines.insert(Line(start: min(a, b), end: max(a, b)))
    }
}
