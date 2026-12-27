import Foundation

/// Where the islands of a night hang on the screen: the player's own near the foot, the next
/// ones in the middle, and the rest getting smaller towards the giant's fire.
nonisolated struct RoadChain: Equatable, Sendable {
    struct Spot: Equatable, Sendable {
        let center: CGPoint
        /// How wide a square of the field is.
        let square: Double
        /// How much is lost in the mist, from 0 to 1.
        let far: Double
    }

    /// The whole screen, with its unsafe parts.
    let size: CGSize
    /// Whether the words are beside the road instead of below it.
    let isWide: Bool
    /// The battle that comes next.
    let step: Int

    private var width: Double { size.width * (isWide ? 0.54 : 1) }
    private var middle: Double { width / 2 }
    private var fork: Double { size.height * (isWide ? 0.52 : 0.42) }

    /// How wide a square is on the islands the player chooses from. Two of seven squares have
    /// to fit beside each other.
    var square: Double { min(width * 0.054, size.height * (isWide ? 0.045 : 0.026)) }

    /// Where the giant burns.
    var fire: CGPoint { CGPoint(x: middle, y: size.height * (isWide ? 0.2 : 0.195)) }

    /// Where the player stands.
    var here: Spot {
        Spot(
            center: CGPoint(x: middle, y: size.height * (isWide ? 0.84 : 0.615)), square: square * 1.2, far: 0.05)
    }

    /// The islands to choose from.
    func open(_ index: Int, of count: Int) -> Spot {
        let side = count < 2 ? 0 : index == 0 ? -0.23 : 0.235
        return Spot(center: CGPoint(x: middle + side * width, y: fork), square: square, far: 0)
    }

    /// The place of a later battle, 1 for the one after the next.
    func ahead(_ distance: Int) -> Spot {
        let size = 1 / (1 + 0.62 * Double(distance))
        // Winds from side to side, less and less.
        let side = 0.13 * sin(Double(distance) * 1.9 + Double(step) * 0.7) * (0.5 + size)
        return Spot(
            center: CGPoint(x: middle + side * width, y: fire.y + (fork - fire.y) * size),
            square: square * 0.7 * size, far: min(0.86, 0.3 + 0.11 * Double(distance)))
    }

    /// Battles after the next one, the farthest first, so that nearer ones cover them.
    var later: [Int] { step >= NightRun.giantStep - 1 ? [] : Array((1...(NightRun.giantStep - 1 - step)).reversed()) }
}
