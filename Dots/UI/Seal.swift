import SwiftUI

/// A round piece of cut stone with a skill's sign in it.
struct Seal: View {
    enum Look {
        /// Chosen or won: a burning ring.
        case lit
        /// Can be picked: a bronze ring.
        case open
        /// Can't be picked yet: dark stone, its sign barely visible.
        case dark
        /// An empty place: a broken ring.
        case empty
    }

    let skill: Skill?
    let look: Look
    var color = Theme.corona
    let size: CGFloat
    var isSelected = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(
                colors: look == .open || look == .lit
                    ? [Color(red: 0.16, green: 0.175, blue: 0.2), Theme.void] : [Theme.void, Theme.void],
                startPoint: .topLeading, endPoint: UnitPoint(x: 0.75, y: 0.8)))
            Circle().strokeBorder(rim, style: StrokeStyle(
                lineWidth: look == .lit ? max(1.75, size * 0.035) : look == .open ? 1.25 : 1, dash: look == .empty ? [3, 4] : []))
            if let skill {
                SkillIcon(skill: skill, color: ink, size: size * 0.56)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: color.opacity(look == .lit ? 0.5 : 0), radius: size * 0.12)
        .overlay {
            if isSelected {
                Circle().strokeBorder(Theme.bone, lineWidth: 1).padding(-size * 0.1)
            }
        }
        .scaleEffect(isSelected ? 1.16 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.25), value: isSelected)
        .animation(.easeOut(duration: 0.3), value: look)
        .contentShape(.circle)
    }

    private var rim: LinearGradient {
        let colors: [Color] = switch look {
        case .lit: [color, color]
        // Lit from the upper left, like everything on the board.
        case .open: [Color(red: 0.87, green: 0.74, blue: 0.55), Theme.bronze.opacity(0.6)]
        case .dark: [Theme.bronze.opacity(0.45), Theme.bronze.opacity(0.25)]
        case .empty: [Theme.bronze.opacity(0.7), Theme.bronze.opacity(0.7)]
        }
        return LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var ink: Color {
        switch look {
        case .lit: color
        case .open: Theme.bone
        case .dark, .empty: Theme.ash.opacity(0.6)
        }
    }
}
