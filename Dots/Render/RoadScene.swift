import Foundation

/// One battlefield of a night, as the map shows it.
nonisolated struct RoadIsland: Identifiable, Equatable, Sendable {
    enum State: Equatable, Sendable {
        /// Fought, and won or lost.
        case passed, lost
        /// Where the player stands.
        case here
        /// Where the player can march now.
        case open
        case ahead
    }

    let id: Int
    let field: Field.Place
    /// The battle of the night, from 0. Each one lies further back.
    let step: Int
    /// -1 on the left and 1 on the right where the road forks, else 0.
    let lane: Int
    let state: State
    /// The lord who waits there: the number of his Trial.
    let trial: Int?
    let isGiant: Bool
}

/// The road of a night: small islands in a chain over the abyss, with whoever stands on them.
nonisolated struct RoadScene: Equatable, Sendable {
    var islands: [RoadIsland]
    /// The one chosen to march to.
    var focus: Int?

    /// How long the camera takes from the map down to the field of an island.
    static let diveTime = 0.7
    /// The size of an island beside the field it stands for.
    static let scale = 0.3
    /// Whoever stands there is larger than life, or he would be lost.
    private static let figureScale = 0.62
    private static let stride = 4.4
    private static let lane = 1.75

    /// The middle of an island on the map's floor.
    static func spot(of island: RoadIsland) -> SIMD2<Double> {
        // Never quite in a line.
        let sway = island.lane == 0 && island.state != .open ? 0.5 * sin(Double(island.step) * 2.1) : 0
        return SIMD2(Double(island.lane) * lane + sway, -Double(island.step) * stride)
    }

    func island(_ id: Int?) -> RoadIsland? { islands.first { $0.id == id } }

    /// The corners of an island, and the head of whoever stands on it.
    static func outline(of island: RoadIsland, in sight: Sight) -> [SIMD2<Double>] {
        let box = FieldBox(Field.named(island.field).ground)
        let middle = spot(of: island)
        let (low, high) = (middle + box.low * scale, middle + box.high * scale)
        return [
            sight.screen(low), sight.screen(high), sight.screen(SIMD2(low.x, high.y)), sight.screen(SIMD2(high.x, low.y)),
            sight.screen(middle, height: 0.8),
        ]
    }

    /// The lord who ends this watch, while other battles come before his.
    private var nextLord: RoadIsland? {
        islands.filter { $0.state == .ahead && $0.trial != nil }.min { $0.step < $1.step }
    }

    /// What has to be seen of the map: every way that is open, the player before it, and the lord
    /// behind it, from the ground to his head.
    func outline(in sight: Sight) -> [SIMD2<Double>] {
        var places = islands.filter { $0.state == .open }.flatMap { Self.outline(of: $0, in: sight) }
        if let here = islands.first(where: { $0.state == .here }) {
            places.append(sight.screen(Self.spot(of: here) + SIMD2(0, 0.25)))
        }
        if let nextLord { places += [0, 0.8].map { sight.screen(Self.spot(of: nextLord), height: $0) } }
        return places
    }

    /// The lords who show, as far as they have models of their own.
    var lords: Set<Int> { Set(islands.compactMap { $0.state == .lost ? nil : $0.trial }) }

    /// What the smoke leaves clear, as its middle and half its size: the way from the player to
    /// the lord who ends this watch. Whatever comes after him stays hidden.
    var clearing: SIMD4<Float> {
        let here = islands.filter { $0.state == .here || $0.state == .open }.map(\.step)
        let first = here.min() ?? 0
        let last = nextLord?.step ?? here.max() ?? 0
        let (near, far) = (-Double(first) * Self.stride, -Double(max(first, last)) * Self.stride)
        return SIMD4(0, Float((near + far) / 2), 3.5, Float((near - far) / 2) + 1.6)
    }

    // MARK: - What stands there

    /// Everything on the map. `sunk` runs from 0 to 1 while the camera dives, and the figures
    /// give way to the match.
    func units(at time: Double, sunk: Double, isStill: Bool, catalog: UnitCatalog) -> [PlacedUnit] {
        var units: [PlacedUnit] = []
        let sorted = islands.sorted { ($0.step, $0.lane) < ($1.step, $1.lane) }
        for island in sorted {
            units += ground(of: island, catalog: catalog)
            units += figures(on: island, at: time, isStill: isStill, catalog: catalog).map { unit in
                var unit = unit
                unit.instance.state.w *= Float(1 - Easing.smooth(sunk * 1.6))
                return unit
            }
            for next in sorted where next.step == island.step + 1 {
                units += stones(from: island, to: next, catalog: catalog)
            }
        }
        return units
    }

    /// A slab for each square of the field.
    private func ground(of island: RoadIsland, catalog: UnitCatalog) -> [PlacedUnit] {
        guard catalog.slabs > 0 else { return [] }
        let middle = Self.spot(of: island)
        // Each place has stone of its own. The most light lies where the player stands and
        // where he is about to go.
        let stone = Float((Field.Place.allCases.firstIndex(of: island.field) ?? 0) + 1)
        let light: Float = switch island.state {
        case .here: 1
        case .open: island.id == focus ? 1 : 0.4
        default: 0
        }
        return Field.named(island.field).squares.sorted().map { point in
            let spot = middle + point.spot * Self.scale
            var slab = PlacedUnit.slab(at: spot, height: 0, scale: Self.scale, square: point, kinds: catalog.slabs)
            slab.instance.look.z = stone
            slab.instance.look.w = light
            return slab
        }
    }

    /// Single stones lead from one island to the next. The way to the chosen one has risen.
    private func stones(from island: RoadIsland, to next: RoadIsland, catalog: UnitCatalog) -> [PlacedUnit] {
        guard catalog.slabs > 0 else { return [] }
        let isWay = next.id == focus || next.state == .passed || next.state == .lost || next.state == .here
        let start = Self.spot(of: island) - SIMD2(0, 1.75)
        let end = Self.spot(of: next) + SIMD2(0, 1.75)
        return (1...4).map { index in
            let share = Double(index) / 5
            let point = Point(column: next.step * 8 + index, row: next.lane)
            let sway = SIMD2(0.12 * (point.chance(40) - 0.5), 0)
            return PlacedUnit.slab(
                at: start + (end - start) * share + sway, height: isWay ? -0.02 : -0.45, scale: 0.24, square: point, kinds: catalog.slabs)
        }
    }

    private func figures(on island: RoadIsland, at time: Double, isStill: Bool, catalog: UnitCatalog) -> [PlacedUnit] {
        let spot = Self.spot(of: island)
        var units: [PlacedUnit] = []

        func stand(_ model: UnitModel, away: SIMD2<Double> = .zero, turn: Double, scale: Double = 1, side: Float) -> PlacedUnit {
            var instance = UnitInstance()
            let breath = (catalog.clips[model] ?? .standard)[.idle].row(at: isStill ? 0 : time + spot.x, loops: true)
            let place = spot + away * Self.scale
            instance.place = SIMD4(Float(place.x), 0, Float(place.y), Float(turn * .pi / 180))
            instance.pose = SIMD4(Float(breath), Float(breath), 1, Float(Self.figureScale * scale))
            instance.look = SIMD4(side, 0.4, 0, 0)
            return PlacedUnit(model: model, instance: instance)
        }
        func banner(at away: SIMD2<Double>) -> PlacedUnit {
            var instance = UnitInstance()
            let place = spot + away * Self.scale
            instance.place = SIMD4(Float(place.x), 0, Float(place.y), 0.3)
            instance.pose.w = 0.22
            return PlacedUnit(model: .ruin(.standard), instance: instance)
        }

        switch island.state {
        case .here:
            units.append(stand(.veteran, turn: 158, side: 1))
        case .open where island.id == focus:
            // A promise of himself waits where he is going to march.
            var ghost = stand(.veteran, away: SIMD2(0, 2.6), turn: 180, side: 1)
            ghost.instance.state.w = 0.5
            units.append(ghost)
        case .passed:
            units.append(banner(at: SIMD2(island.trial == nil ? 0 : 1.6, -0.5)))
        case .open, .ahead, .lost:
            break
        }
        if island.isGiant {
            units.append(stand(.giant, away: SIMD2(0, -1), turn: 0, scale: 5, side: 2))
        } else if let trial = island.trial, island.state != .lost {
            // Beaten lords stand there in stone. Those to come are only shapes and eyes.
            units += LordBody.units(
                of: Lord(id: trial, isBeaten: island.state == .passed), at: time, presence: 1, isStill: isStill || island.state == .passed,
                catalog: catalog
            ).prefix(1).map { unit in
                var unit = unit
                unit.instance.place += SIMD4(Float(spot.x), 0, Float(spot.y), 0)
                unit.instance.pose.w *= Float(Self.figureScale)
                if island.state == .passed { unit.instance.state.x = 1 }
                return unit
            }
        }
        return units
    }
}
