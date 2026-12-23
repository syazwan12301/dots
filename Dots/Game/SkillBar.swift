import SwiftUI

/// The skills of the player whose turn it is, with their cooldowns.
struct SkillBar: View {
    let board: Board
    /// Whose skills to show.
    let player: Player
    let isEnabled: Bool
    let selected: Skill?
    let onTap: (Skill) -> Void

    var body: some View {
        HStack(spacing: 10) {
            let skills = board.skills(of: player)
            ForEach(skills) { skill in slot(skill) }
            if skills.isEmpty {
                Text("No skills")
                    .font(.game(.subheadline))
                    .foregroundStyle(Theme.ink.opacity(0.6))
                    .frame(maxWidth: .infinity, minHeight: 66)
            }
        }
    }

    private func slot(_ skill: Skill) -> some View {
        let movesLeft = board.cooldown(of: skill, for: player)
        let isReady = isEnabled && board.status(of: skill) == .ready
        let isSelected = selected == skill
        let shape = RoundedRectangle(cornerRadius: 18)

        return Button { onTap(skill) } label: {
            VStack(spacing: 4) {
                ZStack {
                    SkillIcon(skill: skill, color: Theme.color(for: player), size: 28)
                        .opacity(movesLeft > 0 ? 0.15 : isReady ? 1 : 0.4)
                    if movesLeft > 0 {
                        Text("\(movesLeft)")
                            .font(.system(.title2, design: .rounded, weight: .black))
                            .monospacedDigit()
                    }
                }
                .frame(height: 30)
                Text(skill.title)
                    .font(.game(.caption))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .opacity(isReady ? 1 : 0.6)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(isSelected ? Theme.highlighter : .white, in: shape)
            .overlay {
                shape.strokeBorder(isReady ? Theme.ink : Theme.gridLine, lineWidth: 2.5)
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .accessibilityLabel(Text(skill.title))
        .accessibilityValue(Text(availability(movesLeft: movesLeft, isReady: isReady)))
        .accessibilityHint(Text(skill.summary))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func availability(movesLeft: Int, isReady: Bool) -> LocalizedStringKey {
        if movesLeft > 0 { return "Ready in ^[\(movesLeft) move](inflect: true)" }
        return isReady ? "Ready" : "Not available"
    }
}
