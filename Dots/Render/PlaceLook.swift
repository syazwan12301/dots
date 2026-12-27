/// What a place looks like below and behind its field. Its light is `Field.mood`.
nonisolated struct PlaceLook: Equatable, Sendable {
    /// Color of the fog, the cloud or the water in the abyss, in linear light.
    let fog: SIMD3<Float>
    /// How far below the floor the cloud or the water lies, in squares.
    let depth: Float
    /// How deep the slabs reach, in squares.
    let thickness: Float
    /// Color of the light from below. `StageMood.underlight` is its strength.
    let below: SIMD3<Float>
    /// Color of the smoke behind the field.
    let smoke: SIMD3<Float>
    let air: Air

    /// What falls through the air.
    enum Air: Float, Sendable { case ash = 0, snow = 1, rain = 2 }

    /// One line a place: tools/lookdev reads them too.
    static func of(_ place: Field.Place) -> PlaceLook {
        switch place {
        case .span: PlaceLook(fog: SIMD3(0.50, 0.57, 0.64), depth: 5, thickness: 2.2, below: SIMD3(0.50, 0.58, 0.66), smoke: SIMD3(0.17, 0.16, 0.16), air: .ash)
        case .lake: PlaceLook(fog: SIMD3(0.02, 0.05, 0.07), depth: 0.35, thickness: 0.5, below: SIMD3(0.30, 0.60, 0.70), smoke: SIMD3(0.075, 0.10, 0.125), air: .snow)
        case .nave: PlaceLook(fog: SIMD3(0.050, 0.075, 0.070), depth: 0.4, thickness: 1, below: SIMD3(0.40, 0.55, 0.50), smoke: SIMD3(0.10, 0.11, 0.10), air: .ash)
        case .crown: PlaceLook(fog: SIMD3(0.24, 0.28, 0.36), depth: 8, thickness: 1.5, below: SIMD3(0.45, 0.55, 0.75), smoke: SIMD3(0.12, 0.14, 0.18), air: .ash)
        case .causeway: PlaceLook(fog: SIMD3(0.20, 0.25, 0.28), depth: 1.6, thickness: 1.2, below: SIMD3(0.30, 0.40, 0.45), smoke: SIMD3(0.20, 0.15, 0.11), air: .rain)
        case .pyre: PlaceLook(fog: SIMD3(0.10, 0.055, 0.040), depth: 6, thickness: 1.4, below: SIMD3(1, 0.30, 0.07), smoke: SIMD3(0.16, 0.045, 0.018), air: .ash)
        case .hill: PlaceLook(fog: SIMD3(0.34, 0.27, 0.22), depth: 5.5, thickness: 1.5, below: SIMD3(0.60, 0.45, 0.35), smoke: SIMD3(0.22, 0.10, 0.05), air: .ash)
        }
    }
}
