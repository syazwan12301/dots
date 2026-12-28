import SwiftUI

/// The nine lords of the Brood, met one after the other on a road through the mist.
struct TrialsView: View {
    let layout: MenuLayout
    let progress: TrialProgress
    @Binding var selection: Int
    /// The lord who fell since this was last open, until his seal has cracked.
    @Binding var fallen: Int?
    /// When the lord on stage last roared.
    var roar: Date?
    let onSkills: () -> Void
    let onFace: (Trial) -> Void
    let onBack: () -> Void

    private var trial: Trial { Trial.all.first { $0.id == selection } ?? Trial.all[0] }
    private var isOpen: Bool { progress.isOpen(trial.id) }
    private var isBeaten: Bool { progress.beaten.contains(trial.id) }

    var body: some View {
        MenuScreen(title: "Lords", layout: layout, onBack: onBack) {
            Button("Skills", action: onSkills)
                .buttonStyle(ChoiceButtonStyle(isSelected: false))
                .accessibilityHint("Choose the skills you bring")
        } top: {
            EmptyView()
        } words: {
            VStack(spacing: 10 * layout.scale) {
                March(progress: progress, selection: $selection, fallen: $fallen, width: layout.columnWidth, scale: max(1, layout.controlScale))
                    .padding(.horizontal, layout.isWide ? 0 : -layout.margin)
                lord
            }
        } action: {
            Button(actionTitle) { onFace(trial) }
                .buttonStyle(BronzeButtonStyle())
                .keyboardShortcut(.defaultAction)
                .disabled(!isOpen)
        }
        .animation(.easeOut(duration: 0.3), value: selection)
        .contentShape(.rect)
        .simultaneousGesture(swipe)
        .onChange(of: selection) { Feedback.shared.play(.tap) }
    }

    private var lord: some View {
        VStack(spacing: 0) {
            Text(trial.keeper)
                .font(.display(50 * layout.scale, relativeTo: .largeTitle))
                .foregroundStyle(Theme.bone)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .trembles(with: roar)
                .accessibilityAddTraits(.isHeader)
            Text("\(trial.epithet), at \(Text(trial.field.titleInSentence))")
                .font(.display(19 * layout.scale, relativeTo: .title3))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(Theme.bone.opacity(0.78))
            LordQuote(trial: trial, size: 21 * layout.scale)
                .foregroundStyle(Theme.bone)
                .frame(maxWidth: 310 * layout.scale)
                .padding(.vertical, 14 * layout.scale)
            facts
            if let oath = trial.oath {
                OathLine(oath: oath)
                    .frame(maxWidth: 340 * layout.scale)
                    .padding(.top, 8)
            }
        }
        .frame(maxWidth: .infinity)
        // Each lord is a new page. His words blow away with him, and the next gather with the next.
        .id(trial.id)
        .transition(.smoke(leaving: MenuBeat.lordLeaves, coming: MenuBeat.lordComes))
    }

    private var facts: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) { factItems }
            VStack(spacing: 4) { factItems }
        }
        .font(.ui(.subheadline))
        .foregroundStyle(Theme.bone.opacity(0.82))
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var factItems: some View {
        HStack(spacing: 7) {
            SkillIcon(skill: trial.skill, color: Theme.bone, size: 22)
            Text(trial.skill.title).foregroundStyle(Theme.bone)
        }
        Text("First to \(trial.target)")
        Text(trial.level.title)
        if trial.turnLimit != nil { Text("Frenzy") }
    }

    private var actionTitle: LocalizedStringKey {
        if isBeaten { return "Face \(trial.keeper) again" }
        if isOpen { return "Face \(trial.keeper)" }
        guard let next = progress.next else { return "Locked" }
        return "Beat \(next.keeper) first"
    }

    /// Steps along the road from anywhere on the scene. The edge is left to going back.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 30)
            .onEnded { drag in
                let (across, down) = (drag.translation.width, drag.translation.height)
                // The road scrolls by itself, and lies below the scene.
                guard drag.startLocation.x > 32, drag.startLocation.y < layout.size.height * 0.45,
                      abs(across) > 50, abs(across) > abs(down) * 1.5
                else { return }
                let id = selection + (across < 0 ? 1 : -1)
                if Trial.all.contains(where: { $0.id == id }) { selection = id }
            }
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
    @Previewable @State var fallen: Int? = 3
    GeometryReader { proxy in
        TrialsView(
            layout: MenuLayout(size: proxy.size), progress: TrialProgress(rawValue: "1,2,3"),
            selection: $selection, fallen: $fallen, onSkills: {}, onFace: { _ in }, onBack: {})
    }
    .background(Theme.basalt)
}
