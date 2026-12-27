import Foundation

/// Squares that break out of the field and fall into the abyss, with whoever stands on them.
///
/// Only a picture. The rules know nothing of it.
nonisolated struct FallingGround: Equatable, Sendable {
    /// When each square lets go.
    let times: [Point: Double]
    /// The way outwards for each, along which it tips.
    private let ways: [Point: SIMD2<Double>]
    /// Reduce Motion: they fade where they are.
    let isStill: Bool

    /// How long the ground cracks before the first square goes.
    static let warning = 0.45
    /// From one square to the next.
    static let gap = 0.04
    /// How long one falls until the abyss has swallowed it.
    static let fall = 1.25
    static let fade = 0.4

    /// The squares furthest from the middle go first.
    init(_ squares: Set<Point>, at start: Double, isStill: Bool) {
        let middle = squares.reduce(SIMD2<Double>.zero) { $0 + $1.spot } / Double(max(1, squares.count))
        func reach(_ point: Point) -> Double {
            let way = point.spot - middle
            return (way * way).sum()
        }
        let order = squares.sorted { (-reach($0), $0) < (-reach($1), $1) }
        var times: [Point: Double] = [:]
        var ways: [Point: SIMD2<Double>] = [:]
        for (index, point) in order.enumerated() {
            times[point] = start + (isStill ? 0 : Self.warning + Double(index) * Self.gap)
            let way = point.spot - middle
            let length = (way * way).sum().squareRoot()
            // The one in the middle goes any way.
            let angle = point.chance(30) * 2 * .pi
            ways[point] = length > 0.1 ? way / length : SIMD2(cos(angle), sin(angle))
        }
        self.times = times
        self.ways = ways
        self.isStill = isStill
    }

    var squares: Set<Point> { Set(times.keys) }
    var end: Double { (times.values.max() ?? 0) + (isStill ? Self.fade : Self.fall) }

    /// Whether a square has left its place.
    func hasGone(_ point: Point, at time: Double) -> Bool { times[point].map { time >= $0 } ?? false }

    /// How cracked a square is before it goes, from 0 to 1.
    func crack(at point: Point, time: Double) -> Double {
        guard let start = times[point], !isStill else { return 0 }
        return ((time - start) / Self.warning + 1).clamped(to: 0...1)
    }

    struct Place: Equatable, Sendable {
        /// Below its square.
        var depth = 0.0
        /// Moved outwards along x and z.
        var drift = SIMD2<Double>.zero
        /// Turned around x and z, in radians.
        var tumble = SIMD2<Double>.zero
        var presence = 1.0
    }

    /// Where a square is on its way down. Nil before it goes and after it is out of sight.
    func place(of point: Point, at time: Double) -> Place? {
        guard let start = times[point], let way = ways[point], time >= start else { return nil }
        let age = time - start
        if isStill {
            guard age < Self.fade else { return nil }
            return Place(presence: 1 - Easing.smooth(age / Self.fade))
        }
        guard age < Self.fall else { return nil }
        let tip = (0.45 + 0.6 * point.chance(31)) * age * age
        return Place(depth: 3.6 * age * age + 0.05 * min(1, age / 0.06), drift: way * (0.35 * age * age), tumble: SIMD2(way.y, -way.x) * tip)
    }
}
