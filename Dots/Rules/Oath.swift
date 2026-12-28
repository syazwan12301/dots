/// A bend in the rules that one side has sworn to.
nonisolated enum Oath: String, CaseIterable, Codable, Identifiable, Sendable {
    /// Clone works around any of the player's free fighters.
    case ivaun
    /// Walls count as the player's fighters in a ring.
    case obrem
    /// Devour is ready again if it closes a ring.
    case skaiv
    /// Bounty also marks every enemy touching its target.
    case ostrel
    /// Double sends three fighters.
    case kesht
    /// After Suicide, the player sends one more fighter this turn.
    case maurn
    /// Bomb spares the player's free fighters.
    case cavorn
    /// Twist is ready again in half the time.
    case veshrin
    /// The player's first fighter captured in a battle is a Ghost at once.
    case ulvenne
    /// A ring that takes three or more scores one extra while it holds.
    case greatCircle
    /// When the enemy closes a ring, all the player's skills are ready.
    case answeringBell
    /// Once a battle, when the enemy is two points or fewer from winning, the player sends two fighters.
    case lastStand
    /// All the player's skills are ready when a lord's battle begins.
    case lordsEve

    var id: Self { self }

    /// The skill it changes, or nil if it works without one.
    var skill: Skill? {
        switch self {
        case .ivaun: .clone
        case .obrem: .wall
        case .skaiv: .devour
        case .ostrel: .bounty
        case .kesht: .double
        case .maurn: .suicide
        case .cavorn: .bomb
        case .veshrin: .twist
        case .ulvenne: .ghost
        case .greatCircle, .answeringBell, .lastStand, .lordsEve: nil
        }
    }
}
