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
    /// One below the other, for the side of a wide screen.
    var isUpright = false
    /// Also called while the bar isn't enabled, so that a tap never goes unanswered.
    let onTap: (Skill) -> Void
    /// A long press asks what a skill does.
    let onHold: (Skill) -> Void

    /// Whether the present touch was a long press, so that letting go doesn't use the skill.
    @State private var wasHeld = false
    /// The moves left when each side's seals were last in sight. In a Duel they take turns
    /// here, and a skill that has come back meanwhile shows it on its owner's next turn.
    @State private var seen: [Player: [Skill: Int]] = [:]
    @State private var moments: [Skill: SealMoment] = [:]

    var body: some View {
        let stack = isUpright
            ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
        stack {
            ForEach(board.skills(of: player)) { skill in seal(skill) }
        }
        // One side's seals never turn into the other's.
        .id(player)
        .transition(.opacity)
        .onChange(of: waits, initial: true) { notice() }
        .onChange(of: selected) {
            if let selected { moments[selected] = SealMoment(kind: .chosen, start: .now) }
        }
        .animation(.easeOut(duration: 0.25), value: player)
        .animation(.easeOut(duration: 0.25), value: isEnabled)
        .animation(.easeOut(duration: 0.25), value: selected)
    }

    private struct Waits: Equatable {
        let player: Player
        let moves: [Skill: Int]
    }

    private var waits: Waits {
        Waits(player: player, moves: Dictionary(
            uniqueKeysWithValues: board.skills(of: player).map { ($0, board.cooldown(of: $0, for: player)) }))
    }

    /// Starts what has changed since this side's seals were last in sight.
    private func notice() {
        let before = seen[player]
        seen[player] = waits.moves
        moments = [:]
        guard let before else { return }
        for (skill, now) in waits.moves {
            guard let old = before[skill], old != now else { continue }
            moments[skill] = SealMoment(
                kind: now == 0 ? .readied : now > old ? .struck : .ticked, start: .now)
        }
    }

    private func seal(_ skill: Skill) -> some View {
        let phase = phase(of: skill)
        let isBright = phase == .ready || phase == .chosen

        return Button {
            if !wasHeld { onTap(skill) }
        } label: {
            VStack(spacing: size < 60 ? 4 : 6) {
                SkillSealView(skill: skill, phase: phase, light: Theme.color(for: player), size: size,
                    moment: moments[skill], isSworn: oath(on: skill) != nil)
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
        .accessibilityHint(oath(on: skill).map { Text("\(Text(skill.summary)) \(Text($0.summary))") } ?? Text(skill.summary))
        .accessibilityAddTraits(selected == skill ? .isSelected : [])
    }

    /// The oath that changes this skill for its owner.
    private func oath(on skill: Skill) -> Oath? {
        board.oaths[player]?.first { $0.skill == skill }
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

/// Winds up under the thumb, and tells a tap from a long press.
private struct SealButtonStyle: ButtonStyle {
    let onPress: () -> Void
    let onHold: () -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .brightness(configuration.isPressed ? 0.07 : 0)
            .animation(.easeOut(duration: configuration.isPressed ? 0.09 : 0.2), value: configuration.isPressed)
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
