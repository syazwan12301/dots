import Foundation

/// Nobody should see more than three flashes in a second. What flashes is worked out once, when the
/// effects are read; which flashes have to stay dim is decided as they come together in a match.
nonisolated struct FlashLimit: Sendable {
    /// Who keeps its light when there are too many flashes, first to last.
    enum Rank: Int, Sendable {
        /// Never dimmed.
        case ring
        case other
        /// Comes with every move, so it gives way first.
        case landing
    }

    /// A moment at which an effect flashes.
    struct Flash: Sendable {
        /// Seconds from the effect's start.
        var time: Double
        /// How much light it throws: brightness times area.
        var amount: Double
    }

    static let most = 3
    /// What strikes within this time is seen as one flash.
    static let together = 0.06
    /// What is left of a flash too many: of its layers, and of its lights.
    static let share = 0.35
    static let lightShare = 0.3
    /// The power from which a light counts as a flash.
    static let power = 4.0

    /// The width in squares and the brightness, 1 for white, from which a layer counts.
    private static let width = 0.8
    /// The width from which it counts in an effect that has nothing larger. Two or three of these
    /// at once are a flash as well.
    private static let smallWidth = 0.35
    private static let brightness: Float = 1

    /// The flashes of the last second that were seen in full.
    private var shown: [Double] = []

    /// Call with every flash as it passes.
    mutating func show(at time: Double) {
        if !shown.contains(where: { abs($0 - time) <= Self.together }) { shown.append(time) }
    }

    mutating func forget(before time: Double) { shown.removeAll { $0 < time } }

    /// Which of the flashes still to come may be seen in full. Among equals the largest may, so that a
    /// bomb rather loses its build-up than its blow.
    func allowed(_ flashes: [(flash: Flash, rank: Rank)]) -> [Bool] {
        var times = shown.sorted()
        var allowed = [Bool](repeating: false, count: flashes.count)
        let order = flashes.indices.sorted {
            let (a, b) = (flashes[$0], flashes[$1])
            return (a.rank.rawValue, -a.flash.amount, a.flash.time, $0) < (b.rank.rawValue, -b.flash.amount, b.flash.time, $1)
        }
        for index in order {
            let (time, rank) = (flashes[index].flash.time, flashes[index].rank)
            if times.contains(where: { abs($0 - time) <= Self.together }) {
                allowed[index] = true
                continue
            }
            var all = times
            all.insert(time, at: all.firstIndex { $0 > time } ?? all.count)
            // Any second with this one in it.
            let isTooMuch = zip(all, all.dropFirst(Self.most)).contains { $1 - $0 < 1 && $0 <= time && time <= $1 }
            guard rank == .ring || !isTooMuch else { continue }
            times = all
            allowed[index] = true
        }
        return allowed
    }

    // MARK: - What flashes

    /// Whether something large lights up quickly and goes out again. `brightest` follows the layer's
    /// life in even steps.
    static func flash(of layer: EffectFile.Layer, brightest: [Float], isSmall: Bool = false) -> Flash? {
        let width = isSmall ? smallWidth : width
        guard layer.blend == .add, !layer.loop, layer.shape != .soul, layer.count <= 8, layer.spread <= 0.25,
              brightest.count > 1 else { return nil }
        let step = layer.life.least / Double(brightest.count - 1)
        let sizes = brightest.indices.map {
            layer.size.most * layer.grow.value(at: Double($0) / Double(brightest.count - 1))
        }
        let light = zip(brightest, sizes).map { $1 >= width ? $0 : 0 }
        guard let start = light.firstIndex(where: { $0 >= brightness }) else { return nil }
        let dark = light[..<start].lastIndex { $0 < brightness / 2 } ?? 0
        let end = light[start...].firstIndex { $0 < brightness / 2 } ?? light.count - 1
        guard Double(start - dark) * step <= 0.2, Double(end - start) * step <= 0.5 else { return nil }
        let amount = zip(light, sizes).map { Double($0) * $1 * $1 }.max() ?? 0
        return Flash(time: layer.start + Double(start) * step, amount: amount)
    }

    static func flash(of light: EffectFile.Light) -> Flash? {
        guard !light.loop, let share = (0..<32).map({ Double($0) / 31 }).first(where: { light.power.value(at: $0) >= power })
        else { return nil }
        return Flash(time: light.start + share * light.life, amount: 1)
    }
}
