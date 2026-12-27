import Foundation

/// How the end of a match is shown: the last ring and its prisoners in the light, from
/// the side where they show best.
nonisolated struct WinningShot: Equatable, Sendable {
    /// The winners around the last capture.
    let ring: Set<Point>
    let prisoners: Set<Point>
    /// Everyone else so close that they would stand in the way, walls too.
    let crowd: Set<Point>
    /// The box around the ring.
    let bounds: Board.Extent
    /// The middle of what it holds, and how far away its furthest fighter is.
    let middle: SIMD2<Double>
    let reach: Double
    /// Turn of the camera around the ring.
    let yaw: Double

    /// The angles to choose from, all the way round.
    private static let angles = 16
    /// How far behind a fighter the camera, at 62° from straight down, still sees the
    /// ground covered by it.
    private static let cover = 2.0

    /// Nil unless someone has won with a ring.
    init?(board: Board, canTurn: Bool) {
        guard let winner = board.winner, let capture = board.captures.last(where: { $0.player == winner }) else { return nil }
        // Beyond the edge the lines go on to where nobody stands.
        let ring = Set(CaptureOutline(capture, on: board.field).lines.flatMap { [$0.start, $0.end] })
            .filter { board.dot(at: $0) == winner }
        guard let first = ring.first else { return nil }
        let middle = capture.region.reduce(SIMD2<Double>.zero) { $0 + $1.spot } / Double(max(1, capture.region.count))
        self.ring = ring
        self.middle = middle
        bounds = ring.reduce(Board.Extent(columns: first.column...first.column, rows: first.row...first.row)) { $0.including($1) }
        reach = ring.map { (($0.spot - middle) * ($0.spot - middle)).sum().squareRoot() }.max() ?? 1
        prisoners = capture.region.filter { board.dot(at: $0) == winner.opponent }
        let stars = ring.union(prisoners)
        crowd = board.walls.union(board.dots.keys).subtracting(stars).filter { point in
            ring.contains { abs($0.column - point.column) <= 3 && abs($0.row - point.row) <= 3 }
        }
        guard canTurn else {
            yaw = 0
            return
        }
        let step = 2 * Double.pi / Double(Self.angles)
        let prisoners = prisoners

        /// How well the winners' faces and the prisoners show. Between equals, the angle with
        /// the shorter way there wins.
        func score(_ yaw: Double) -> Double {
            let view = SIMD2(sin(yaw), cos(yaw))
            let faces = ring.reduce(0) { sum, point in
                // They look at their prisoners.
                let way = middle - point.spot
                let length = max(0.001, (way * way).sum().squareRoot())
                return sum + Self.visibility(of: point, from: yaw, past: stars) * max(0.2, (way * view).sum() / length)
            }
            let captives = prisoners.reduce(0) { $0 + Self.visibility(of: $1, from: yaw, past: stars) }
            return faces / Double(ring.count) + captives / Double(max(1, prisoners.count)) - 0.2 * abs(yaw) / .pi
        }
        // Sums over a set differ in their last digits from one time to the next, so that angles
        // as good as each other need a fixed winner.
        yaw = (0..<Self.angles).map { (Double($0) * step).remainder(dividingBy: 2 * .pi) }
            .map { (yaw: $0, score: (score($0) * 1e6).rounded()) }
            .max { ($0.score, $0.yaw) < ($1.score, $1.yaw) }?.yaw ?? 0
    }

    /// 1 with nothing in front, and 0 right behind someone else.
    static func visibility(of point: Point, from yaw: Double, past others: Set<Point>) -> Double {
        let way = SIMD2(sin(yaw), cos(yaw))
        var shown = 1.0
        for row in -2...2 {
            for column in -2...2 where row != 0 || column != 0 {
                let other = Point(column: point.column + column, row: point.row + row)
                guard others.contains(other) else { continue }
                let offset = other.spot - point.spot
                let along = (offset * way).sum()
                let aside = abs(offset.x * way.y - offset.y * way.x)
                guard along > 0 else { continue }
                shown *= 1 - max(0, 1 - along / cover) * max(0, 1 - aside / 0.6)
            }
        }
        return shown
    }
}
