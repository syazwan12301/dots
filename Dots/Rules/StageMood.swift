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

    init(
        sky: SIMD3<Float>, sun: SIMD3<Float>, sunDirection: SIMD3<Float>,
        sunStrength: Float = 1, fog: Float = 1, embers: Float = 0
    ) {
        self.sky = sky
        self.sun = sun
        self.sunDirection = sunDirection / (sunDirection * sunDirection).sum().squareRoot()
        self.sunStrength = sunStrength
        self.fog = fog
        self.embers = embers
    }

    /// Dusk: a warm sun, low in the upper left, under a cold sky, with ash in the air.
    static let standard = StageMood(
        sky: SIMD3(0.42, 0.52, 0.68), sun: SIMD3(1, 0.80, 0.56),
        sunDirection: SIMD3(-0.66, 0.50, -0.56), embers: 0.15)
}
