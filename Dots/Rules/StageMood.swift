/// The light and air over the field. Colors are linear, and 1 is the usual strength of
/// the light and the fog.
nonisolated struct StageMood: Equatable, Sendable {
    /// Tint of the weak light from above.
    let sky: SIMD3<Float>
    /// Tint of the key light.
    let sun: SIMD3<Float>
    /// Points from the ground to the key light, one unit long. x runs right along the
    /// columns, y up, and z down the rows.
    let sunDirection: SIMD3<Float>
    let sunStrength: Float
    let fog: Float
    /// Sparks and ash in the air, from 0 to 1.
    let embers: Float
    /// What the squares are made of.
    let surface: Surface
    /// What lies far below the edge.
    let abyss: Abyss
    /// Light from the abyss on everything above it, from 0 to 1.
    let underlight: Float

    enum Surface: String, Sendable { case stone, ice, wet }
    enum Abyss: String, Sendable { case fog, water, cloud, ember, sea }

    init(
        sky: SIMD3<Float>, sun: SIMD3<Float>, sunDirection: SIMD3<Float>,
        sunStrength: Float = 1, fog: Float = 1, embers: Float = 0,
        surface: Surface = .stone, abyss: Abyss = .fog, underlight: Float = 0
    ) {
        self.sky = sky
        self.sun = sun
        self.sunDirection = sunDirection / (sunDirection * sunDirection).sum().squareRoot()
        self.sunStrength = sunStrength
        self.fog = fog
        self.embers = embers
        self.surface = surface
        self.abyss = abyss
        self.underlight = underlight
    }

    /// This light and air over another place's ground.
    func over(_ place: StageMood) -> StageMood {
        StageMood(
            sky: sky, sun: sun, sunDirection: sunDirection, sunStrength: sunStrength, fog: fog, embers: embers,
            surface: place.surface, abyss: place.abyss, underlight: place.underlight)
    }

    /// Dusk: a warm sun, low in the upper left, under a cold sky, with ash in the air.
    static let standard = StageMood(
        sky: SIMD3(0.42, 0.52, 0.68), sun: SIMD3(1, 0.80, 0.56),
        sunDirection: SIMD3(-0.66, 0.50, -0.56), embers: 0.15)
}

nonisolated extension Field {
    var mood: StageMood { Self.mood(of: id) }

    private static func mood(of place: Place) -> StageMood {
        switch place {
        // Cold dawn over a sea of fog.
        case .span: StageMood(
            sky: SIMD3(0.46, 0.57, 0.72), sun: SIMD3(1, 0.86, 0.70),
            sunDirection: SIMD3(-0.72, 0.42, -0.52), sunStrength: 0.95, fog: 1.2,
            surface: .stone, abyss: .fog, underlight: 0.10)
        // A high moon, and snow in the air.
        case .lake: StageMood(
            sky: SIMD3(0.36, 0.48, 0.66), sun: SIMD3(0.72, 0.84, 1),
            sunDirection: SIMD3(-0.44, 0.76, -0.48), sunStrength: 0.8, fog: 0.8,
            surface: .ice, abyss: .water, underlight: 0.05)
        // One shaft of light from a broken roof.
        case .nave: StageMood(
            sky: SIMD3(0.40, 0.50, 0.54), sun: SIMD3(1, 0.93, 0.80),
            sunDirection: SIMD3(-0.34, 0.88, -0.30), sunStrength: 1.1, fog: 1.1,
            surface: .stone, abyss: .water, underlight: 0.20)
        // Above a storm.
        case .crown: StageMood(
            sky: SIMD3(0.44, 0.50, 0.60), sun: SIMD3(0.86, 0.88, 0.94),
            sunDirection: SIMD3(-0.62, 0.58, -0.52), sunStrength: 0.75, fog: 1.3,
            surface: .stone, abyss: .cloud, underlight: 0.25)
        // Rain, and the sun under the clouds.
        case .causeway: StageMood(
            sky: SIMD3(0.42, 0.50, 0.58), sun: SIMD3(1, 0.78, 0.56),
            sunDirection: SIMD3(-0.84, 0.28, -0.46), sunStrength: 0.9, fog: 1.1,
            surface: .wet, abyss: .sea, underlight: 0)
        // A black sky, lit from below.
        case .pyre: StageMood(
            sky: SIMD3(0.24, 0.24, 0.28), sun: SIMD3(1, 0.72, 0.50),
            sunDirection: SIMD3(-0.58, 0.56, -0.58), sunStrength: 0.7, fog: 0.9, embers: 0.7,
            surface: .stone, abyss: .ember, underlight: 0.8)
        // The last light.
        case .hill: StageMood(
            sky: SIMD3(0.38, 0.42, 0.52), sun: SIMD3(1, 0.70, 0.46),
            sunDirection: SIMD3(-0.52, 0.32, -0.79), sunStrength: 0.85, fog: 1.4, embers: 0.3,
            surface: .stone, abyss: .fog, underlight: 0.05)
        }
    }
}
