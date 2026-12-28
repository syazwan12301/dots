/// When things happen on the board, in seconds. Sound and haptics read the same numbers,
/// so what is heard and felt lands with what is seen.
nonisolated enum BoardTiming {
    /// From the tap until the fighter's weight hits the ground, 0.3 s into the arrive clip.
    static let fall = 0.3
    /// From the start of the strike clip until the blow lands.
    static let blow = 0.3
    /// The same for the other one, `strike2`.
    static let secondBlow = 0.4
    /// From the use of a skill until its blow: when the board visibly changes, and when it is
    /// loudest. The rules don't wait for it. Everything the skill sets off counts from there.
    static let cast = 0.4
    /// Between the four fighters that Clone summons.
    static let summonGap = 0.09
    /// How long a wall rises.
    static let rise = 0.34
    /// How long a box turns, fast at first.
    static let twist = 0.35

    /// How long the camera may be away at a ring. The computer answers a capture after 1.85 s at the
    /// earliest (`GameModel.captureBeat` and a moment), and by then every square is back in its place.
    static let visit = 1.8

    /// When the captured fighters turn to stone one by one, and when the floor gives way, counted
    /// from the move, or from the tap on the skill that closes the ring. The one that closes the
    /// ring lands first.
    static func capture(stones: Int, isPlaced: Bool = true) -> (dims: [Double], hit: Double) {
        let first = (isPlaced ? 0 : cast) + fall + 0.11
        let count = min(max(stones, 1), 6)
        let dims = (0..<count).map { first + Double($0) * 0.06 }
        return (dims, first + Double(count) * 0.06 + 0.12)
    }
}
