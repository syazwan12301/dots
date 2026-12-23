/// One of the nine solo matches, each against a Keeper who has mastered one skill.
nonisolated struct Trial: Identifiable, Equatable, Sendable {
    /// Its place in the order, from 1 to 9.
    let id: Int
    let keeper: String
    let epithet: String
    /// What the Keeper says before the match.
    let line: String
    /// The Keeper's signature skill.
    let skill: Skill
    /// Everything the Keeper brings, signature first.
    let keeperSkills: [Skill]
    let level: ComputerPlayer.Level
    let target: Int
    let first: Player
    var turnLimit: Duration? = nil
    let style: ComputerPlayer.Style
    let mood: StageMood

    /// In playing order. The Keepers get harder, and each match asks for something new.
    static let all: [Trial] = [
        // Loops close sooner than they seem to.
        Trial(
            id: 1, keeper: "Ivaun", epithet: "the Fourfold",
            line: "I set one down. Count again.",
            skill: .clone, keeperSkills: [.clone],
            level: .easy, target: 3, first: .black,
            style: .balanced, mood: .standard),
        // Space can be denied, so leave yourself two ways round.
        Trial(
            id: 2, keeper: "Dorrem", epithet: "the Mason",
            line: "Walk round it. Everyone does.",
            skill: .wall, keeperSkills: [.wall],
            level: .easy, target: 4, first: .black,
            style: .patient,
            mood: StageMood(
                sky: SIMD3(0.52, 0.54, 0.58), sun: SIMD3(1, 0.90, 0.76),
                sunDirection: SIMD3(-0.52, 0.68, -0.50), sunStrength: 1.1, fog: 0.7, embers: 0.04)),
        // No single stone can be trusted to hold a loop.
        Trial(
            id: 3, keeper: "Skaiv", epithet: "the Unfed",
            line: "That one was yours. I liked it.",
            skill: .devour, keeperSkills: [.devour],
            level: .hard, target: 4, first: .black,
            style: .aggressive,
            mood: StageMood(
                sky: SIMD3(0.40, 0.44, 0.52), sun: SIMD3(1, 0.66, 0.40),
                sunDirection: SIMD3(-0.78, 0.38, -0.48), sunStrength: 0.95, fog: 1.2, embers: 0.18)),
        // Stones aren't equal: guard the marked one.
        Trial(
            id: 4, keeper: "Ostrel", epithet: "the Appraiser",
            line: "Everything you own has a price. I set it.",
            skill: .bounty, keeperSkills: [.bounty, .wall],
            level: .hard, target: 6, first: .black,
            style: .aggressive,
            mood: StageMood(
                sky: SIMD3(0.46, 0.50, 0.56), sun: SIMD3(1, 0.82, 0.48),
                sunDirection: SIMD3(-0.60, 0.56, -0.56), sunStrength: 1.2, fog: 0.6, embers: 0.05)),
        // Judge a position at a glance, and watch for two gaps, not one.
        Trial(
            id: 5, keeper: "Kesht", epithet: "the Restless",
            line: "You were thinking. I was moving.",
            skill: .double, keeperSkills: [.double, .clone],
            level: .hard, target: 4, first: .black, turnLimit: .seconds(2),
            style: .aggressive,
            mood: StageMood(
                sky: SIMD3(0.44, 0.56, 0.70), sun: SIMD3(1, 0.86, 0.70),
                sunDirection: SIMD3(-0.82, 0.34, -0.46), sunStrength: 1.05, fog: 0.8, embers: 0.40)),
        // A prisoner isn't a point until the match is over.
        Trial(
            id: 6, keeper: "Maurn", epithet: "the Unburdened",
            line: "You can't hold what I've let go of.",
            skill: .suicide, keeperSkills: [.suicide, .wall, .devour],
            level: .hard, target: 5, first: .red,
            style: .patient,
            mood: StageMood(
                sky: SIMD3(0.50, 0.57, 0.62), sun: SIMD3(0.92, 0.88, 0.80),
                sunDirection: SIMD3(-0.46, 0.74, -0.50), sunStrength: 0.65, fog: 1.7, embers: 0)),
        // Don't stake everything on one corner of the board.
        Trial(
            id: 7, keeper: "Cavorn", epithet: "the Leveller",
            line: "It was a fine position. I remember it.",
            skill: .bomb, keeperSkills: [.bomb, .devour, .double],
            level: .master, target: 5, first: .black,
            style: .aggressive,
            mood: StageMood(
                sky: SIMD3(0.44, 0.40, 0.40), sun: SIMD3(1, 0.58, 0.34),
                sunDirection: SIMD3(-0.70, 0.42, -0.58), sunStrength: 1, fog: 1.3, embers: 0.85)),
        // The light comes from the other side, as a hint: look again after every turn.
        Trial(
            id: 8, keeper: "Wethrin", epithet: "of the Quarter Turn",
            line: "You were right. From where you sat.",
            skill: .twist, keeperSkills: [.twist, .bounty, .wall],
            level: .master, target: 6, first: .black,
            style: .territorial,
            mood: StageMood(
                sky: SIMD3(0.44, 0.54, 0.56), sun: SIMD3(1, 0.84, 0.64),
                sunDirection: SIMD3(0.66, 0.48, -0.58), sunStrength: 0.95, fog: 1, embers: 0.12)),
        // Nothing captured is ever quite out of play.
        Trial(
            id: 9, keeper: "Ulvenne", epithet: "the Remaining",
            line: "You'll win stones from me. They'll stay mine.",
            skill: .ghost, keeperSkills: [.ghost, .double, .bounty],
            level: .master, target: 7, first: .red,
            style: .territorial,
            mood: StageMood(
                sky: SIMD3(0.34, 0.43, 0.56), sun: SIMD3(0.94, 0.86, 0.74),
                sunDirection: SIMD3(-0.40, 0.30, -0.86), sunStrength: 0.7, fog: 1.6, embers: 0.02)),
    ]
}
