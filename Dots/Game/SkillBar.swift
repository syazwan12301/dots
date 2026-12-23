import SwiftUI

/// The skills of the player whose turn it is, as seals in thumb reach.
struct SkillBar: View {
    let board: Board
    /// Whose skills to show.
    let player: Player
    let isEnabled: Bool
    let selected: Skill?
    var size: CGFloat = 68
    var showsNames = true
    let onTap: (Skill) -> Void
    /// A long press asks what a skill does.
    let onHold: (Skill) -> Void

    /// Whether the present touch was a long press, so that letting go doesn't use the skill.
    @State private var wasHeld = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(board.skills(of: player)) { skill in seal(skill) }
        }
        .animation(.easeOut(duration: 0.25), value: player)
        .animation(.easeOut(duration: 0.25), value: isEnabled)
        .animation(.easeOut(duration: 0.25), value: selected)
    }

    private func seal(_ skill: Skill) -> some View {
        let phase = phase(of: skill)
        let isBright = phase == .ready || phase == .chosen

        return Button {
            if !wasHeld, isEnabled { onTap(skill) }
        } label: {
            VStack(spacing: size < 60 ? 5 : 9) {
                SkillSealView(skill: skill, phase: phase, light: Theme.color(for: player), size: size)
                if showsNames {
                    Text(skill.title)
                        .font(.ui(.caption, weight: .medium))
                        .boneText(isBright ? 1 : 0.75)
                        .shadow(color: Theme.void, radius: 4)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        // Never under 12 pt: in Frenzy the name is read at a glance.
                        .dynamicTypeSize(DynamicTypeSize.large...DynamicTypeSize.accessibility1)
                }
            }
            .frame(maxWidth: max(84, size * 1.24))
            .contentShape(.rect)
        }
        .buttonStyle(SealButtonStyle(
            onPress: { wasHeld = false },
            onHold: {
                wasHeld = true
                onHold(skill)
            }))
        .accessibilityLabel(Text(skill.title))
        .accessibilityValue(value(for: phase))
        .accessibilityHint(Text(skill.summary))
        .accessibilityAddTraits(selected == skill ? .isSelected : [])
    }

    private func phase(of skill: Skill) -> SkillSealView.Phase {
        if selected == skill { return .chosen }
        let movesLeft = board.cooldown(of: skill, for: player)
        if movesLeft > 0 { return .cooling(movesLeft: movesLeft) }
        return isEnabled && board.status(of: skill) == .ready ? .ready : .unavailable
    }

    private func value(for phase: SkillSealView.Phase) -> Text {
        switch phase {
        case .ready, .chosen: Text("Ready")
        case .unavailable: Text("Not available")
        case .cooling(let movesLeft): Text("Ready in ^[\(movesLeft) move](inflect: true)")
        }
    }
}

/// Sinks a little under the thumb, and tells a tap from a long press.
private struct SealButtonStyle: ButtonStyle {
    let onPress: () -> Void
    let onHold: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .brightness(configuration.isPressed ? -0.06 : 0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) {
                if configuration.isPressed { onPress() }
            }
            .task(id: configuration.isPressed) {
                guard configuration.isPressed else { return }
                try? await Task.sleep(for: .milliseconds(350))
                if !Task.isCancelled { onHold() }
            }
    }
}
