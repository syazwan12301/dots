/// A power a player can use on their turn, before placing a dot.
nonisolated enum Skill: String, CaseIterable, Identifiable, Sendable {
    /// Summons dots on the four corners around the player's last dot.
    case clone
    /// Turns one enemy dot into the player's own.
    case devour
    /// Lets the player's captured dots in one area form loops again, though they still count
    /// as captured.
    case ghost
    /// Lets the player place two dots this turn.
    case double
    /// Clears a 3×3 box: every dot, whoever owns it, and every wall.
    case bomb
    /// Closes an empty point to both players for the rest of the match.
    case wall
    /// Turns the dots and walls around a point a quarter turn clockwise.
    case twist
    /// Makes one free enemy dot worth three points once captured.
    case bounty
    /// Removes one of the player's captured dots, and the enemy dots on its four sides.
    case suicide

    var id: Self { self }

    /// How many dots the player must place before using it again.
    var cooldown: Int {
        switch self {
        case .clone: 9
        case .devour: 13
        case .ghost: 8
        case .double: 7
        case .bomb: 14
        case .wall: 5
        case .twist: 12
        case .bounty: 6
        case .suicide: 8
        }
    }

    /// What is left of the cooldown when a match on a field begins.
    var startCooldown: Int { cooldown / 2 }

    var needsTarget: Bool { self != .clone && self != .double }

    /// Whether the target is the middle of a 3×3 box, not a single dot.
    var affectsBox: Bool { self == .bomb || self == .twist }

    enum Status: Equatable, Sendable {
        case ready
        case cooling(movesLeft: Int)
        /// Only one skill can be used each turn, before the first dot.
        case usedThisTurn
        case noTarget
    }
}

/// The skills brought into a match, in slot order. Saved as text.
nonisolated struct Loadout: RawRepresentable, Equatable, Sendable {
    static let slotCount = 3
    static let standard = Loadout(skills: [.clone, .devour, .ghost])

    /// Different skills picked by chance.
    static func random(count: Int = slotCount) -> Loadout {
        Loadout(skills: Array(Skill.allCases.shuffled().prefix(count)))
    }

    private(set) var skills: [Skill]

    init(skills: [Skill]) {
        self.skills = []
        for skill in skills { equip(skill) }
    }

    init(rawValue: String) {
        self.init(skills: rawValue.split(separator: ",").compactMap { Skill(rawValue: String($0)) })
    }

    var rawValue: String { skills.map(\.rawValue).joined(separator: ",") }

    var isFull: Bool { skills.count >= Self.slotCount }

    mutating func equip(_ skill: Skill) {
        if !isFull, !skills.contains(skill) { skills.append(skill) }
    }

    mutating func remove(_ skill: Skill) {
        skills.removeAll { $0 == skill }
    }
}
