import SwiftUI

/// The nine Keepers round the eclipse, and the chosen one's challenge.
struct TrialsView: View {
    let layout: EclipseLayout
    let progress: TrialProgress
    @Binding var selection: Int
    let onSkills: () -> Void
    let onFace: (Trial) -> Void
    let onBack: () -> Void

    private var trial: Trial { Trial.all.first { $0.id == selection } ?? Trial.all[0] }
    private var isOpen: Bool { progress.isOpen(trial.id) }

    var body: some View {
        EclipseScreen(title: "Trials", layout: layout, onBack: onBack) {
            Button("Skills", action: onSkills)
                .buttonStyle(ChoiceButtonStyle(isSelected: false))
                .accessibilityHint("Choose the skills you bring")
        } dial: {
            // The ring lights up as far as the Trials are won.
            SealRing(layout: layout, progress: Double(progress.beaten.count) / Double(Trial.all.count)) { index in
                if Trial.all.indices.contains(index) { seal(Trial.all[index]) }
            }
            Text(verbatim: trial.numeral)
                .font(.engraved(layout.disc * 0.76))
                .tracking(layout.disc * 0.03)
                .foregroundStyle(isOpen ? Theme.bone : Theme.ash.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(width: layout.disc * 1.5)
                .contentTransition(.opacity)
                .position(layout.center)
                .accessibilityHidden(true)
        } words: {
            words
        } action: {
            Button(actionTitle) { onFace(trial) }
                .buttonStyle(BronzeButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(!isOpen)
        }
        .animation(.easeOut(duration: 0.3), value: selection)
        .simultaneousGesture(swipe)
    }

    private func seal(_ trial: Trial) -> some View {
        let isBeaten = progress.beaten.contains(trial.id)
        let isSelected = trial.id == selection
        return Button { choose(trial.id) } label: {
            Seal(
                skill: trial.skill, look: isBeaten ? .lit : progress.isOpen(trial.id) ? .open : .dark,
                size: layout.seal, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Trial \(trial.id), \(trial.keeper) \(trial.epithet)"))
        .accessibilityValue(isBeaten ? "Beaten" : progress.isOpen(trial.id) ? "Open" : "Locked")
        .accessibilityHint(isBeaten || progress.isOpen(trial.id) ? "" : "Beat the Keeper before to open it")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var words: some View {
        VStack(alignment: layout.isWide ? .leading : .center, spacing: 0) {
            Text(trial.keeper)
                .font(.display(50 * layout.scale, relativeTo: .largeTitle))
                .foregroundStyle(Theme.bone)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(trial.epithet)
                .font(.display(18 * layout.scale, relativeTo: .title3))
                .foregroundStyle(Theme.bone.opacity(0.75))
            Text("“\(trial.line)”")
                .font(.display(21 * layout.scale, relativeTo: .title3))
                .foregroundStyle(Theme.bone)
                .lineSpacing(3)
                .multilineTextAlignment(layout.isWide ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 300 * layout.scale)
                .padding(.vertical, 14 * layout.scale)
            facts
        }
        .opacity(isOpen ? 1 : 0.55)
        .frame(maxWidth: .infinity, alignment: layout.isWide ? .leading : .center)
        // Each Keeper is a new page, so the words fade instead of sliding.
        .id(trial.id)
        .transition(.opacity)
    }

    private var facts: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 14) { factItems }
            VStack(alignment: layout.isWide ? .leading : .center, spacing: 4) { factItems }
        }
        .font(.ui(.subheadline))
        .foregroundStyle(Theme.bone.opacity(0.8))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var factItems: some View {
        HStack(spacing: 7) {
            SkillIcon(skill: trial.skill, color: Theme.bone, size: 24)
                .accessibilityHidden(true)
            Text(trial.skill.title).foregroundStyle(Theme.bone)
        }
        Text("First to \(trial.target)")
        Text(trial.level.title)
        if trial.turnLimit != nil { Text("Frenzy") }
        if progress.beaten.contains(trial.id) { Text("Beaten") }
    }

    private var actionTitle: LocalizedStringKey {
        if isOpen {
            return progress.beaten.contains(trial.id) ? "Face \(trial.keeper) again" : "Face \(trial.keeper)"
        }
        guard let next = progress.next else { return "Locked" }
        return "Beat \(next.keeper) first"
    }

    private func choose(_ id: Int) {
        guard id != selection, Trial.all.contains(where: { $0.id == id }) else { return }
        selection = id
        Feedback.shared.play(progress.isOpen(id) ? .tap : .denied)
    }

    /// Steps to the Keeper before or after. The edge of the screen is left to going back.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { drag in
                let (across, down) = (drag.translation.width, drag.translation.height)
                guard drag.startLocation.x > 32, abs(across) > 50, abs(across) > abs(down) * 1.5 else { return }
                choose(selection + (across < 0 ? 1 : -1))
            }
    }
}

private extension Trial {
    var numeral: String {
        let numerals = ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX"]
        return numerals.indices.contains(id - 1) ? numerals[id - 1] : "\(id)"
    }
}

extension ComputerPlayer.Level {
    var title: LocalizedStringKey {
        switch self {
        case .easy: "Easy"
        case .hard: "Hard"
        case .master: "Master"
        }
    }
}

#Preview {
    @Previewable @State var selection = 4
    GeometryReader { proxy in
        TrialsView(
            layout: EclipseLayout(.trials, size: proxy.size), progress: TrialProgress(rawValue: "1,2,3"),
            selection: $selection, onSkills: {}, onFace: { _ in }, onBack: {})
    }
    .background(Theme.void)
}
