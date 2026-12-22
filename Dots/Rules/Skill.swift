/// A power a player can use on their turn, before placing a dot.
nonisolated enum Skill: String, CaseIterable, Identifiable, Sendable {
    /// Summons dots on the four corners around the player's last dot.
    case clone
    /// Turns one enemy dot into the player's own.
    case devour
    /// Lets one captured dot form loops again, though it still counts as captured.
    case ghost

    var id: Self { self }

    /// How many dots the player must place before using it again.
    var cooldown: Int {
        switch self {
        case .clone: 5
        case .devour: 8
        case .ghost: 15
        }
    }

    var needsTarget: Bool { self != .clone }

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
