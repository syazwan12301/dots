/// A power a player can use on their turn, before placing a dot.
nonisolated enum Skill: String, CaseIterable, Identifiable, Sendable {
    /// Summons dots on the four corners around the player's last dot.
    case clone
    /// Turns one enemy dot into the player's own.
    case devour
    /// Lets one captured dot form loops again, though it still counts as captured.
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
    /// Removes one of the player's captured dots, so it stops scoring.
    case suicide

    var id: Self { self }

    /// How many dots the player must place before using it again.
    var cooldown: Int {
        switch self {
        case .clone: 5
        case .devour: 8
        case .ghost: 15
        case .double: 10
        case .bomb: 12
        case .wall: 7
        case .twist: 10
        case .bounty: 12
        case .suicide: 8
        }
    }

    var needsTarget: Bool { self != .clone && self != .double }

    /// Whether the target is the middle of a 3×3 box, not a single dot.
    var affectsBox: Bool { self == .bomb || self == .twist }

    enum Status: Equatable, Sendable {
        case ready
        case cooling(movesLeft: Int)
        /// Only one skill can be used each turn.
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
