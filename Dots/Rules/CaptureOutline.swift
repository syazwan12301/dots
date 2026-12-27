/// The shapes needed to draw a capture: filled pieces and the loop around them.
nonisolated struct CaptureOutline: Equatable, Sendable {
    struct Line: Hashable, Sendable {
        let start: Point
        let end: Point
    }

    /// One square's length of the field's edge that a loop leans on.
    struct Rim: Hashable, Sendable {
        /// The square inside, and which of its sides is the edge.
        let square: Point
        let side: Field.Sides
    }

    private(set) var pieces: [[Point]] = []
    private(set) var lines: Set<Line> = []
    /// Where the loop follows the edge. There, pieces and lines go on to the middle of the
    /// next square, beyond the edge: cut them off where the ground ends.
    private(set) var rim: Set<Rim> = []

    /// Works on four neighboring points at a time, the corners of one tile. The tiles lie
    /// between the middles of the board's squares. A corner outside the region that sits next
    /// to a corner inside it must be one of the dots forming the loop.
    init(_ capture: Capture) { self.init(capture, on: nil) }

    init(_ capture: Capture, on field: Field?) {
        var region = capture.region
        if let field {
            // The area reaches as far as the edge, which lies halfway to the next square.
            for point in capture.region {
                let sides: [Field.Sides] = [.top, .bottom, .left, .right]
                for (neighbor, side) in zip(point.sideNeighbors, sides) where !field.ground.contains(neighbor) {
                    region.insert(neighbor)
                    rim.insert(Rim(square: point, side: side))
                }
            }
        }
        let origins = Set(capture.region.flatMap { point in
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
                if field.isGround(previous) || field.isGround(next) { add(previous, next) }
            } else {
                pieces.append(corners)
                for i in corners.indices {
                    let (a, b) = (corners[i], corners[(i + 1) % 4])
                    if !region.contains(a), !region.contains(b), field.isGround(a) || field.isGround(b) { add(a, b) }
                }
            }
        }
    }

    private mutating func add(_ a: Point, _ b: Point) {
        lines.insert(Line(start: min(a, b), end: max(a, b)))
    }
}

nonisolated extension Field? {
    /// Everything is ground on an endless board.
    fileprivate func isGround(_ point: Point) -> Bool { self?.ground.contains(point) ?? true }
}
