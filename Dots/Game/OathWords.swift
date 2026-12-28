import SwiftUI

extension Oath {
    /// A lord's own oath carries his name.
    var title: LocalizedStringKey {
        switch self {
        case .ivaun: "Ivaun's oath"
        case .obrem: "Obrem's oath"
        case .skaiv: "Skaiv's oath"
        case .ostrel: "Ostrel's oath"
        case .kesht: "Kesht's oath"
        case .maurn: "Maurn's oath"
        case .cavorn: "Cavorn's oath"
        case .veshrin: "Veshrin's oath"
        case .ulvenne: "Ulvenne's oath"
        case .greatCircle: "The great circle"
        case .answeringBell: "The answering bell"
        case .lastStand: "The last stand"
        case .lordsEve: "Lord's eve"
        }
    }

    var summary: LocalizedStringKey {
        switch self {
        case .ivaun: "Clone works around any free fighter, not only the last one."
        case .obrem: "Walls count as fighters in a ring."
        case .skaiv: "Devour is ready again at once if it closes a ring."
        case .ostrel: "Bounty also marks every enemy touching the one chosen."
        case .kesht: "Double sends three fighters."
        case .maurn: "After Suicide, send one more fighter this turn."
        case .cavorn: "Bomb spares free fighters on the side that uses it."
        case .veshrin: "Twist is ready again in half the time."
        case .ulvenne: "The first fighter captured in a battle can still hold rings."
        case .greatCircle: "A ring that takes three or more scores one extra while it holds."
        case .answeringBell: "When the enemy closes a ring, every skill is ready."
        case .lastStand: "Once a battle, when the enemy is two points or fewer from winning, send two fighters."
        case .lordsEve: "Every skill is ready when a lord's battle begins."
        }
    }
}

extension Encounter {
    /// The name of a battle that no lord leads, as large as his would be.
    var name: String {
        switch self {
        case .clash, .lord: String(localized: "Clash")
        case .outnumbered: String(localized: "Outnumbered")
        case .storm: String(localized: "Storm")
        case .giant: String(localized: "The giant")
        }
    }
}

/// One oath and what it does.
struct OathNote: View {
    let oath: Oath

    var body: some View {
        VStack(spacing: 2) {
            Text(oath.title)
                .font(.display(20, relativeTo: .headline))
            Text(oath.summary)
                .font(.ui(.callout))
                .boneText(0.85)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
