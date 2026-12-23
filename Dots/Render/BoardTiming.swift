/// When things happen on the board, in seconds. Sound and haptics read the same numbers,
/// so what is heard and felt lands with what is seen.
nonisolated enum BoardTiming {
    /// From the tap until the fighter's weight hits the ground, 0.3 s into the arrive clip.
    static let fall = 0.3
    /// From the start of the strike clip until the blow lands.
    static let blow = 0.3
    /// Between the four fighters that Clone summons.
    static let summonGap = 0.09
    /// How long a wall rises.
    static let rise = 0.34
    /// How long a box turns.
    static let twist = 0.45

    /// When the captured fighters turn to stone one by one, and when the floor gives way, counted
    /// from the move. The one that closes the ring lands first.
    static func capture(stones: Int) -> (dims: [Double], hit: Double) {
        let first = fall + 0.11
        let count = min(max(stones, 1), 6)
        let dims = (0..<count).map { first + Double($0) * 0.06 }
        return (dims, first + Double(count) * 0.06 + 0.12)
    }
}
