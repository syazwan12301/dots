import Foundation

/// What stands beyond the far edge of each field, and what fills its pits. Nothing stands on
/// the near side, where it would be in the way of eyes and fingers.
nonisolated enum SetPieces {
    private struct Spot {
        let ruin: UnitModel.Ruin
        /// On the floor, and the height below it.
        let x, z, y: Double
        /// In degrees.
        var turn = 0.0
        var scale = 1.0
    }

    /// A few squares that broke off and hang in the abyss.
    private struct Islet {
        let x, z, y: Double
        let turn: Double
        /// Where its squares lie around the middle.
        let squares: [SIMD2<Double>]
    }

    static func units(of field: Field, catalog: UnitCatalog) -> [PlacedUnit] {
        var units: [PlacedUnit] = []
        for spot in spots(of: field) where catalog.ruins.contains(spot.ruin) {
            var instance = UnitInstance()
            instance.place = SIMD4(Float(spot.x), Float(spot.y), Float(spot.z), Float(spot.turn * .pi / 180))
            instance.pose.w = Float(spot.scale)
            instance.look.y = 0.3
            units.append(PlacedUnit(model: .ruin(spot.ruin), instance: instance))
            // Still water shows what stands in it once more, upside down.
            if field.id == .nave, spot.ruin == .columns {
                let water = PlaceLook.of(field.id).depth
                instance.place.y = -2 * water - instance.place.y
                instance.place.w += .pi
                instance.pose.w *= -1
                units.append(PlacedUnit(model: .ruin(spot.ruin), instance: instance))
            }
        }
        guard catalog.slabs > 0 else { return units }
        for (number, islet) in islets(of: field.id).enumerated() {
            let turn = islet.turn * .pi / 180
            for (index, square) in islet.squares.enumerated() {
                let spot = SIMD2(
                    islet.x + square.x * cos(turn) + square.y * sin(turn), islet.z + square.y * cos(turn) - square.x * sin(turn))
                units.append(PlacedUnit.slab(
                    at: spot, height: islet.y - 0.02 * Double(index % 3), turn: turn, square: Point(column: 20 + 8 * number + index, row: 20),
                    kinds: catalog.slabs))
            }
        }
        return units
    }

    private static func spots(of field: Field) -> [Spot] {
        switch field.id {
        case .span: [
            Spot(ruin: .pier, x: -1.9, z: -7.4, y: -1.75, turn: 4), Spot(ruin: .standard, x: -2.7, z: -7.6, y: -1.4, turn: 20, scale: 0.42),
            Spot(ruin: .pier, x: 1.9, z: -9.8, y: -1.6, turn: -6), Spot(ruin: .gate, x: 1.9, z: -10, y: -1.2, turn: -6, scale: 0.55),
        ]
        case .lake: [
            Spot(ruin: .tree, x: -3.4, z: -6.6, y: -0.35, turn: 30, scale: 0.6), Spot(ruin: .tree, x: 2.6, z: -7.8, y: -0.35, turn: 200, scale: 0.8),
        ]
        case .nave:
            field.pits.sorted().enumerated().map { index, pit in
                Spot(ruin: .stump, x: pit.spot.x, z: pit.spot.y, y: 0, turn: [0, 130, 220, 60][index % 4])
            } + [Spot(ruin: .columns, x: -1.6, z: -7.4, y: -1.4), Spot(ruin: .columns, x: 2.6, z: -8, y: -1.6, turn: 180)]
        case .crown: field.pits.map { Spot(ruin: .stair, x: $0.spot.x, z: $0.spot.y, y: 0.1) }
        case .causeway: [
            Spot(ruin: .post, x: -3.3, z: -6.4, y: -1.3, scale: 0.8), Spot(ruin: .post, x: 3.2, z: -7.2, y: -1.4, turn: 90, scale: 0.8),
        ]
        case .pyre: [
            Spot(ruin: .post, x: -3.6, z: -5.6, y: -0.5, scale: 0.8), Spot(ruin: .post, x: 2.4, z: -7, y: -1, turn: 70, scale: 0.8),
        ]
        case .hill: [
            Spot(ruin: .standard, x: -3.4, z: -6.2, y: -0.7, turn: 15, scale: 0.4), Spot(ruin: .standard, x: 3.2, z: -7, y: -1, turn: -25, scale: 0.4),
        ]
        }
    }

    private static func islets(of place: Field.Place) -> [Islet] {
        let three = [SIMD2(-0.5, -0.5), SIMD2(0.5, -0.5), SIMD2(-0.5, 0.5)]
        switch place {
        case .span: return [
            Islet(x: -1.9, z: -7.4, y: -1.4, turn: 4, squares: [
                SIMD2(-1, -0.5), SIMD2(0, -0.5), SIMD2(1, -0.5), SIMD2(-1, 0.5), SIMD2(0, 0.5), SIMD2(1, 0.5),
            ]),
            Islet(x: 1.9, z: -9.8, y: -1.25, turn: -6, squares: [
                SIMD2(-1, -0.5), SIMD2(0, -0.5), SIMD2(1, -0.5), SIMD2(-1, 0.5), SIMD2(0, 0.5),
            ]),
        ]
        case .pyre: return [
            Islet(x: -3.05, z: -5.15, y: -0.5, turn: 8, squares: three), Islet(x: 2.8, z: -6.45, y: -1, turn: -10, squares: three),
        ]
        case .hill: return [
            Islet(x: -3.2, z: -6.2, y: -0.7, turn: 14, squares: three), Islet(x: 3.2, z: -7, y: -1, turn: -18, squares: three),
        ]
        case .causeway: return [
            Islet(x: -3.3, z: -6.4, y: -1.3, turn: -12, squares: three), Islet(x: 3.2, z: -7.2, y: -1.4, turn: 16, squares: three),
        ]
        case .lake, .nave, .crown: return []
        }
    }
}

nonisolated extension PlacedUnit {
    /// One square of ground on its own. `square` picks its pattern and its shape.
    static func slab(
        at spot: SIMD2<Double>, height: Double, scale: Double = 1, turn: Double = 0, square: Point, kinds: Int
    ) -> PlacedUnit {
        var instance = UnitInstance()
        instance.place = SIMD4(Float(spot.x), Float(height), Float(spot.y), Float(turn))
        instance.pose = SIMD4(0, 0, 1, Float(scale))
        instance.state = SIMD4(Float(square.column), 0, Float(square.row), 1)
        instance.look = SIMD4(4, Float(square.chance(33)), 0, 0)
        return PlacedUnit(model: .slab(min(Int(square.chance(34) * Double(kinds)), kinds - 1)), instance: instance)
    }
}
