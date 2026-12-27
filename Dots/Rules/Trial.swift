/// One of the nine solo matches, each against a Keeper: a lord of the Brood who has
/// mastered one skill.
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
    let field: Field.Place
    let target: Int
    let first: Player
    var turnLimit: Duration? = nil
    let style: ComputerPlayer.Style
    let mood: StageMood

    /// The oath the Keeper fights with: the one that bends his own skill.
    var oath: Oath? { Oath.allCases.first { $0.skill == skill } }

    /// In playing order. The Keepers get harder, and each match asks for something new.
    static let all: [Trial] = [
        // Rings close sooner than they seem to. The usual dusk.
        Trial(
            id: 1, keeper: "Ivaun", epithet: "the Fourfold",
            line: "I sent one. Count again.",
            skill: .clone, keeperSkills: [.clone],
            level: .easy, field: .span, target: 3, first: .black,
            style: .balanced, mood: .standard),
        // Ground can be denied, so leave yourself two ways round. A dry, pale noon.
        Trial(
            id: 2, keeper: "Obrem", epithet: "the Mason",
            line: "Walk round it. Everyone does.",
            skill: .wall, keeperSkills: [.wall],
            level: .hard, field: .nave, target: 4, first: .black,
            style: .patient,
            mood: StageMood(
                sky: SIMD3(0.52, 0.54, 0.58), sun: SIMD3(1, 0.90, 0.76),
                sunDirection: SIMD3(-0.52, 0.68, -0.50), sunStrength: 1.1, fog: 0.7, embers: 0.04)),
        // No ring is safer than its weakest link. A red sun, almost down.
        Trial(
            id: 3, keeper: "Skaiv", epithet: "the Unfed",
            line: "That one was yours. I liked him.",
            skill: .devour, keeperSkills: [.devour],
            level: .hard, field: .lake, target: 4, first: .black,
            style: .aggressive,
            mood: StageMood(
                sky: SIMD3(0.40, 0.44, 0.52), sun: SIMD3(1, 0.66, 0.40),
                sunDirection: SIMD3(-0.78, 0.38, -0.48), sunStrength: 0.95, fog: 1.2, embers: 0.18)),
        // Fighters aren't all worth the same: guard the marked one. A gold break in the cloud.
        Trial(
            id: 4, keeper: "Ostrel", epithet: "the Appraiser",
            line: "Every one of yours has a price. I set it.",
            skill: .bounty, keeperSkills: [.bounty, .devour],
            level: .hard, field: .crown, target: 6, first: .black,
            style: .aggressive,
            mood: StageMood(
                sky: SIMD3(0.46, 0.50, 0.56), sun: SIMD3(1, 0.82, 0.48),
                sunDirection: SIMD3(-0.60, 0.56, -0.56), sunStrength: 1.2, fog: 0.6, embers: 0.05)),
        // Judge a position at a glance, and watch for two gaps, not one. Embers on a hard wind.
        Trial(
            id: 5, keeper: "Kesht", epithet: "the Restless",
            line: "You were thinking. I was moving.",
            skill: .double, keeperSkills: [.double, .clone],
            level: .hard, field: .span, target: 4, first: .black, turnLimit: .seconds(2),
            style: .aggressive,
            mood: StageMood(
                sky: SIMD3(0.44, 0.56, 0.70), sun: SIMD3(1, 0.86, 0.70),
                sunDirection: SIMD3(-0.82, 0.34, -0.46), sunStrength: 1.05, fog: 0.8, embers: 0.5)),
        // A prisoner isn't a point until the match is over. Grey drizzle, hardly any sun.
        Trial(
            id: 6, keeper: "Maurn", epithet: "the Unburdened",
            line: "You can't hold what I've let go of.",
            skill: .suicide, keeperSkills: [.suicide, .devour],
            level: .hard, field: .causeway, target: 5, first: .red,
            style: .balanced,
            mood: StageMood(
                sky: SIMD3(0.50, 0.57, 0.62), sun: SIMD3(0.92, 0.88, 0.80),
                sunDirection: SIMD3(-0.46, 0.74, -0.50), sunStrength: 0.7, fog: 1.6, embers: 0)),
        // Don't stake everything on one corner of the field. The sky burns, and ash falls.
        Trial(
            id: 7, keeper: "Cavorn", epithet: "the Leveller",
            line: "It was a fine line. I remember it.",
            skill: .bomb, keeperSkills: [.bomb, .devour],
            level: .master, field: .pyre, target: 5, first: .black,
            style: .aggressive,
            mood: StageMood(
                sky: SIMD3(0.44, 0.40, 0.40), sun: SIMD3(1, 0.58, 0.34),
                sunDirection: SIMD3(-0.70, 0.42, -0.58), sunStrength: 1, fog: 1.3, embers: 0.9)),
        // Look again after every turn: even the sun stands on the other side.
        Trial(
            id: 8, keeper: "Veshrin", epithet: "of the Quarter Turn",
            line: "You were right. From where you stood.",
            skill: .twist, keeperSkills: [.twist, .devour, .clone],
            level: .master, field: .nave, target: 6, first: .black,
            style: .territorial,
            mood: StageMood(
                sky: SIMD3(0.44, 0.54, 0.56), sun: SIMD3(1, 0.84, 0.64),
                sunDirection: SIMD3(0.66, 0.48, -0.58), sunStrength: 0.95, fog: 1, embers: 0.12)),
        // Nothing captured is ever quite out of play. The last light, behind the field.
        Trial(
            id: 9, keeper: "Ulvenne", epithet: "the Remaining",
            line: "Turn them to stone. They still hear me.",
            skill: .ghost, keeperSkills: [.ghost, .devour, .clone],
            level: .master, field: .hill, target: 7, first: .red,
            style: .balanced,
            mood: StageMood(
                sky: SIMD3(0.34, 0.43, 0.56), sun: SIMD3(0.94, 0.86, 0.74),
                sunDirection: SIMD3(-0.40, 0.30, -0.86), sunStrength: 0.7, fog: 1.6, embers: 0.02)),
    ]
}
