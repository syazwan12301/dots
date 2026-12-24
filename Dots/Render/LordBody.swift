import Foundation

/// A lord of the Brood as the stage shows him, alone on the field.
nonisolated struct Lord: Equatable, Sendable {
    /// The number of his Trial.
    let id: Int
    /// Once beaten he stands in the light of his own weather. Until then only his eyes and
    /// cracks show.
    let isBeaten: Bool
}

/// What a lord looks like: one of the Brood's bodies, larger, holding a pose of his own.
nonisolated struct LordBody: Equatable, Sendable {
    /// Something that stands near a lord.
    struct Companion: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case double, wall(Int) }

        let kind: Kind
        /// To the right of him, and towards the viewer.
        let place: SIMD2<Double>
        /// In degrees.
        let turn: Double
    }

    /// Stands in for a model of his own.
    let body: UnitModel
    let scale: Double
    /// In degrees. 0 looks at the viewer.
    let turn: Double
    /// The pose he holds, as a moment of a clip.
    let clip: UnitClip.Name
    let moment: Double
    /// Replaces `turn` for a model of his own, when the pose in its idle already turns him.
    var ownTurn: Double?
    /// Replaces `scale` for a model of his own that is taller than the body here.
    var ownScale: Double?
    /// How fast he breathes.
    var pace = 1.0
    /// How much closer the camera is, so that small ones aren't lost.
    var closeup = 1.0
    /// How far up his body has turned to stone, from 0 to 1.
    var stone = 0.0
    /// Marked with the gold of a bounty.
    var isGolden = false
    var companions: [Companion] = []

    /// By the number of the Trial.
    static let all: [Int: LordBody] = [
        // Ivaun the Fourfold: three more of him, burning in their own stone.
        1: LordBody(
            body: .ravener, scale: 1.05, turn: 20, clip: .idle, moment: 0.7, closeup: 1.3,
            companions: [
                Companion(kind: .double, place: SIMD2(-0.85, -1.3), turn: 8),
                Companion(kind: .double, place: SIMD2(0.9, -1.6), turn: 34),
                Companion(kind: .double, place: SIMD2(0.1, -2.8), turn: 24),
            ]),
        // Obrem the Mason stands square between his walls.
        2: LordBody(
            body: .brute, scale: 1.35, turn: 0, clip: .brace, moment: 0.4,
            companions: [
                Companion(kind: .wall(0), place: SIMD2(-1.2, -0.8), turn: 8),
                Companion(kind: .wall(1), place: SIMD2(1.2, -0.8), turn: -10),
            ]),
        // Skaiv the Unfed is all mouth.
        3: LordBody(body: .maw, scale: 1.10, turn: 18, clip: .strike, moment: 0.17, closeup: 1.3),
        // Ostrel the Appraiser looks down on you.
        4: LordBody(
            body: .ravener, scale: 1.30, turn: -28, clip: .cheer, moment: 1.8, closeup: 1.15, isGolden: true),
        // Kesht the Restless is about to jump.
        5: LordBody(body: .ravener, scale: 0.95, turn: 38, clip: .strike, moment: 0.17, pace: 1.6, closeup: 1.45),
        // Maurn the Unburdened is bent, and reaches.
        6: LordBody(body: .brute, scale: 1.10, turn: -24, clip: .strike, moment: 0.36, closeup: 1.15),
        // Cavorn the Leveller is the widest of all.
        7: LordBody(body: .maw, scale: 1.55, turn: -8, clip: .idle, moment: 2.6),
        // Veshrin of the Quarter Turn looks at you over his shoulder.
        8: LordBody(body: .brute, scale: 1.20, turn: 90, clip: .idle, moment: 0.9, ownTurn: 0, closeup: 1.1),
        // Ulvenne the Remaining is stone to the waist, and still roars.
        9: LordBody(body: .brute, scale: 1.55, turn: 12, clip: .cheer, moment: 0, ownScale: 1.33, stone: 0.45),
    ]

    /// Him and what stands near him. `presence` runs from 0, nothing but embers, to 1.
    static func units(
        of lord: Lord, at time: Double, presence: Double, isStill: Bool, catalog: UnitCatalog, roarAge: Double? = nil
    ) -> [PlacedUnit] {
        guard let body = all[lord.id] else { return [] }
        var himself = body.figure(of: lord, at: time, isStill: isStill, catalog: catalog)
        if let roarAge, let clips = catalog.clips[.lord(lord.id)] { himself.instance.pose.roar(at: roarAge, clips: clips) }
        let units = [himself] + body.companions.map { other in
            switch other.kind {
            case .double:
                var unit = body.figure(of: lord, at: time + other.turn, isStill: isStill, catalog: catalog)
                unit.instance.place = SIMD4(Float(other.place.x), 0, Float(other.place.y), radians(other.turn))
                unit.instance.state.x = 1
                unit.instance.state.y = 1
                return unit
            case .wall(let index):
                var instance = UnitInstance()
                instance.place = SIMD4(Float(other.place.x), 0, Float(other.place.y), radians(other.turn))
                instance.look.y = 0.3
                return PlacedUnit(model: .wall(index % max(1, catalog.walls)), instance: instance)
            }
        }
        return units.map { unit in
            var unit = unit
            unit.instance.state.w = Float(presence)
            return unit
        }
    }

    private func figure(of lord: Lord, at time: Double, isStill: Bool, catalog: UnitCatalog) -> PlacedUnit {
        let own = catalog.clips[.lord(lord.id)]
        let clips = own ?? catalog.clips[body] ?? .standard
        let breath = clips[.idle].row(at: isStill ? 0 : time * pace, loops: true)
        var instance = UnitInstance()
        instance.place.w = Self.radians(own == nil ? turn : ownTurn ?? turn)
        instance.pose = SIMD4(Float(breath), Float(clips[clip].row(at: moment, loops: false)), isStill ? 0 : 0.25,
            Float(own == nil ? scale : ownScale ?? scale))
        // A model of his own has his pose in its idle.
        if own != nil { instance.pose.z = 1 }
        instance.state = SIMD4(Float(stone), 0, isGolden ? 1 : 0, 1)
        instance.look = SIMD4(2, 0.1 * Float(lord.id), 0, 0)
        return PlacedUnit(model: own == nil ? body : .lord(lord.id), instance: instance)
    }

    private static func radians(_ degrees: Double) -> Float { Float(degrees * .pi / 180) }
}
