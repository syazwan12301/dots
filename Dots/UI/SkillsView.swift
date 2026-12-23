import SwiftUI

/// Chooses the three skills each side brings. The nine lie round the eclipse, and the
/// chosen ones inside it.
struct SkillsView: View {
    let layout: EclipseLayout
    let onBack: () -> Void

    @State private var player: Player
    @State private var shown: Skill
    @AppStorage(StorageKey.skills) private var blackLoadout = Loadout.standard
    @AppStorage(StorageKey.redSkills) private var redLoadout = Loadout.standard

    init(layout: EclipseLayout, player: Player, onBack: @escaping () -> Void) {
        self.layout = layout
        self.onBack = onBack
        _player = State(initialValue: player)
        _shown = State(initialValue: .clone)
    }

    private var loadout: Loadout {
        get { player == .black ? blackLoadout : redLoadout }
        nonmutating set {
            if player == .black { blackLoadout = newValue } else { redLoadout = newValue }
        }
    }

    private var isTaken: Bool { loadout.skills.contains(shown) }
    private var light: Color { Theme.color(for: player) }

    var body: some View {
        EclipseScreen(title: title, layout: layout, onBack: onBack) {
            if layout.isWide { sides }
        } dial: {
            if layout.hasSideRow {
                sides.position(x: layout.size.width / 2, y: EclipseLayout.headerHeight + 22)
            } else if !layout.isWide {
                // Too short for a line of its own, so the sides stand in for the title.
                sides.position(x: layout.size.width / 2, y: EclipseLayout.headerHeight / 2)
            }
            SealRing(layout: layout) { index in
                if Skill.allCases.indices.contains(index) { seal(Skill.allCases[index]) }
            }
            ForEach(0..<Loadout.slotCount, id: \.self) { index in
                socket(index).position(layout.position(ofSocket: index))
            }
        } words: {
            words
        } action: {
            Button(actionTitle) { toggle(shown) }
                .buttonStyle(BronzeButtonStyle())
                .disabled(!isTaken && loadout.isFull)
        }
        .animation(.easeOut(duration: 0.3), value: loadout)
        .animation(.easeOut(duration: 0.3), value: player)
    }

    private var title: LocalizedStringKey {
        layout.isWide || layout.hasSideRow ? "Skills" : ""
    }

    private var sides: some View {
        HStack(spacing: 18) {
            side("Onyx", player: .black)
            side("Ember", player: .red)
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func side(_ name: LocalizedStringKey, player: Player) -> some View {
        let isSelected = self.player == player
        return Button {
            guard !isSelected else { return }
            self.player = player
            Feedback.shared.play(.tap)
        } label: {
            HStack(spacing: 7) {
                ForceMark(player: player, size: 22, isLit: isSelected)
                Text(name)
            }
        }
        .buttonStyle(ChoiceButtonStyle(isSelected: isSelected))
        .accessibilityLabel(Text("\(Text(name))’s skills"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func seal(_ skill: Skill) -> some View {
        let isTaken = loadout.skills.contains(skill)
        let isShown = skill == shown
        return Button {
            guard !isShown else { return }
            shown = skill
            Feedback.shared.play(.tap)
        } label: {
            Seal(
                skill: skill, look: isTaken ? .lit : .open, color: light,
                size: layout.seal, isSelected: isShown)
                // At three the rest step back, but can still be read.
                .opacity(isTaken || isShown || !loadout.isFull ? 1 : 0.6)
                .overlay(alignment: .top) {
                    Text(skill.title)
                        .font(.system(size: min(max(layout.seal * 0.25, 12), 15)))
                        .foregroundStyle(Theme.bone.opacity(isShown ? 1 : 0.8))
                        .shadow(color: Theme.void, radius: 4)
                        .fixedSize()
                        .offset(y: layout.seal * (isShown ? 1.14 : 1.05) + 2)
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(skill.title))
        .accessibilityValue(isTaken ? "Taken" : "")
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }

    @ViewBuilder
    private func socket(_ index: Int) -> some View {
        let size = min(layout.disc * 0.56, 72)
        if index < loadout.skills.count {
            let skill = loadout.skills[index]
            Button { remove(skill) } label: {
                Seal(skill: skill, look: .lit, color: light, size: size)
                    .frame(minWidth: 44, minHeight: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Slot \(index + 1), \(Text(skill.title))"))
            .accessibilityHint("Removes it")
            .transition(.opacity)
        } else {
            Seal(skill: nil, look: .empty, size: size)
                .accessibilityElement()
                .accessibilityLabel(Text("Slot \(index + 1), empty"))
        }
    }

    private var words: some View {
        VStack(alignment: layout.isWide ? .leading : .center, spacing: 0) {
            Text(shown.title)
                .font(.display(42 * layout.scale, relativeTo: .largeTitle))
                .foregroundStyle(Theme.bone)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(shown.summary)
                .font(.ui(.body))
                .foregroundStyle(Theme.bone)
                .lineSpacing(3)
                .multilineTextAlignment(layout.isWide ? .leading : .center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 310, alignment: layout.isWide ? .leading : .center)
                .padding(.top, 6)
            Text("Ready again after \(shown.cooldown) moves")
                .font(.ui(.subheadline))
                .foregroundStyle(Theme.bone.opacity(0.75))
                .padding(.top, 10)
            if player == .red {
                Text("Ember’s skills are for duels.")
                    .font(.ui(.subheadline))
                    .foregroundStyle(Theme.bone.opacity(0.75))
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, alignment: layout.isWide ? .leading : .center)
        .id(shown)
        .transition(.opacity)
        .animation(.easeOut(duration: 0.25), value: shown)
    }

    private var actionTitle: LocalizedStringKey {
        if isTaken { return "Remove \(Text(shown.title))" }
        return loadout.isFull ? "Remove a skill first" : "Take \(Text(shown.title))"
    }

    private func toggle(_ skill: Skill) {
        if loadout.skills.contains(skill) {
            remove(skill)
        } else {
            loadout.equip(skill)
            Feedback.shared.play(.confirm)
        }
    }

    /// Leaves it on show, so that taking it again is one tap.
    private func remove(_ skill: Skill) {
        loadout.remove(skill)
        shown = skill
        Feedback.shared.play(.back)
    }
}

#Preview {
    GeometryReader { proxy in
        SkillsView(layout: EclipseLayout(.skills, size: proxy.size), player: .black, onBack: {})
    }
    .background(Theme.void)
}
