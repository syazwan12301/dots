import Foundation

/// What the menus perform, in seconds from its beginning. `Beat` holds the same for a match.
nonisolated enum MenuBeat {
    // The title is forged once per launch. Light runs round the Vigil's ring, the letters catch
    // it from there outwards, and then the Brood opens its eyes.
    static let ringRun = Curve([0, 0, 0.12, 0.12, 0.38, 0.84, 0.48, 1])
    static let ringSpark = Curve([0, 0, 0.05, 1, 0.46, 1, 0.62, 0])
    static let ringClosed = 0.48
    static let ringFlash = Curve([0.46, 0, 0.49, 1, 0.9, 0])
    static let lettersReach = Curve([0.44, 0, 0.6, 0.3, 1.0, 1])
    static let lettersHeat = Curve([0.44, 1, 1.0, 0.8, 1.45, 0])
    static let eyesOpen = Curve([0.94, 0, 1.0, 0.25, 1.08, 1])
    static let eyesLight = Curve([0.94, 0, 1.08, 1, 1.5, 0])
    /// The words below follow, `wordGap` apart.
    static let wordsStart = 1.0
    static let wordGap = 0.05
    static let word = Curve([0, 0, 0.12, 0.7, 0.3, 1])
    static let titleLength = 1.55

    // Someone roars, and what stands in his breath trembles.
    static let tremble = Curve([0, 0, 0.05, 1, 0.2, 0.7, 0.75, 0])
    static let trembleHeat = Curve([0, 0, 0.12, 0.45, 0.9, 0])

    // Bronze gives under the finger, and is struck when it's let go.
    static let pressedSize = 0.985
    static let releaseSize = Curve([0, 0.985, 0.07, 1.012, 0.18, 1])
    static let releaseLight = Curve([0, 0.9, 0.05, 1, 0.42, 0])
    /// A slow glint crosses the main button, once in a while.
    static let glint = Curve([0, -0.2, 1.1, 1.2])
    static let glintLight = Curve([0, 0, 0.35, 1, 0.75, 1, 1.1, 0])
    static let glintPause = 7.0

    // A seal is chosen: a toothed ring closes on it, turns past its place, and locks.
    static let lockTurn = Curve([0, -78, 0.19, 7, 0.25, -1.5, 0.31, 0])
    static let lockSize = Curve([0, 1.3, 0.17, 0.97, 0.24, 1])
    static let lockShown = Curve([0, 0, 0.09, 1])
    static let lockHeat = Curve([0.13, 0, 0.18, 1, 0.55, 0])

    // A skill is stamped into its slot.
    static let stampSize = Curve([0, 1.75, 0.11, 0.92, 0.17, 1.03, 0.25, 1])
    static let stampShown = Curve([0, 0, 0.05, 1])
    static let stampFlash = Curve([0.09, 0, 0.11, 1, 0.3, 0])
    static let stampShock = Curve([0.11, 0.95, 0.18, 1.35, 0.3, 1.6])
    static let stampHit = 0.11

    // The road of the Trials burns up to where the army has come.
    static let roadBurn = Curve([0.18, 0, 0.32, 0.3, 0.78, 1])
    static let roadSpark = Curve([0.16, 0, 0.24, 1, 0.74, 1, 1.05, 0])
    // Or a lord has just fallen: his seal cracks, goes cold, and the fire moves on from him.
    static let fallHit = 0.4
    static let fallCrack = Curve([0.4, 0, 0.44, 0.55, 0.52, 0.6, 0.6, 1])
    static let fallHeat = Curve([0.4, 0, 0.42, 1, 0.65, 0.75, 1.2, 0])
    /// How much of the living seal is left.
    static let fallLife = Curve([0.42, 1, 0.85, 0])
    static let fallShake = Curve([0.39, 0, 0.42, 1, 0.65, 0])
    static let fallRoad = Curve([0.8, 0, 1.0, 0.25, 1.35, 1])
    static let fallRoadSpark = Curve([0.78, 0, 0.86, 1, 1.32, 1, 1.6, 0])
    static let fallLength = 1.65

    // Lords change on the stage in 0.30 and 0.45 s. Their words blow away and gather with them.
    static let lordLeaves = 0.3
    static let lordComes = 0.45

    // From one screen to the next. The camera glides for 0.9 s behind it.
    static let screenLeaves = 0.18
    static let screenComes = 0.34
    static let screenDelay = 0.12
}
