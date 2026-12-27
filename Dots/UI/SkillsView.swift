import SwiftUI

/// Chooses the three skills each side brings.
struct SkillsView: View {
    let layout: MenuLayout
    @Binding var shown: Skill
    let onBack: () -> Void

    @State private var player: Player
    /// The skill just taken, while it's stamped into its slot.
    @State private var taken: (skill: Skill, date: Date)?
    @AppStorage(StorageKey.skills) private var blackLoadout = Loadout.standard
    @AppStorage(StorageKey.redSkills) private var redLoadout = Loadout.standard

    init(layout: MenuLayout, player: Player, shown: Binding<Skill>, onBack: @escaping () -> Void) {
        self.layout = layout
        self.onBack = onBack
        _shown = shown
        _player = State(initialValue: player)
    }

    private var loadout: Loadout {
        get { player == .black ? blackLoadout : redLoadout }
        nonmutating set {
            if player == .black { blackLoadout = newValue } else { redLoadout = newValue }
        }
    }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isTaken: Bool { loadout.skills.contains(shown) }
    private var light: Color { Theme.color(for: player) }

    var body: some View {
        MenuScreen(title: layout.isShort ? "" : "Skills", layout: layout, onBack: onBack) {
            EmptyView()
        } top: {
            VStack(spacing: 8) {
                // Without room for a line of its own, the choice of side stands in for the title.
                sides
                    .padding(.top, layout.isShort ? -MenuLayout.headerHeight : 0)
                sockets
            }
        } words: {
            VStack(spacing: 18) {
                words
                choices
            }
        } action: {
            Button(actionTitle) { toggle(shown) }
                .buttonStyle(BronzeButtonStyle())
                .disabled(!isTaken && loadout.isFull)
        }
        .animation(.easeOut(duration: 0.3), value: loadout)
        .animation(.easeOut(duration: 0.3), value: player)
    }

    private var sides: some View {
        HStack(spacing: 18) {
            side("Vigil", player: .black)
            side("Brood", player: .red)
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
                ForceMark(player: player, size: layout.isRoomy ? 28 : 22, isLit: isSelected)
                Text(name)
            }
        }
        .buttonStyle(ChoiceButtonStyle(isSelected: isSelected))
        .accessibilityLabel(Text("Skills of the \(Text(name))"))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Chosen skills

    private var sockets: some View {
        HStack(spacing: 16) {
            ForEach(0..<Loadout.slotCount, id: \.self) { socket($0) }
        }
    }

    @ViewBuilder
    private func socket(_ index: Int) -> some View {
        let size = layout.isShort ? 50 : 54 * layout.controlScale
        if index < loadout.skills.count {
            let skill = loadout.skills[index]
            Button { remove(skill) } label: {
                Seal(skill: skill, look: .lit, color: light, size: size)
                    .stamped(at: taken?.skill == skill ? taken?.date : nil, size: size)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("Slot \(index + 1), \(Text(skill.title))"))
            .accessibilityHint("Removes it")
            // The stamp is its entrance.
            .transition(.asymmetric(insertion: reduceMotion ? .opacity : .identity, removal: .opacity))
        } else {
            Seal(skill: nil, look: .empty, size: size)
                .accessibilityElement()
                .accessibilityLabel(Text("Slot \(index + 1), empty"))
        }
    }

    // MARK: - All skills

    /// Five over four, so that all nine show at once.
    private var choices: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(Skill.allCases.prefix(5)) { seal($0) }
            }
            HStack(alignment: .top, spacing: 0) {
                ForEach(Skill.allCases.dropFirst(5)) { seal($0) }
            }
            .padding(.horizontal, layout.columnWidth / 14)
        }
    }

    private func seal(_ skill: Skill) -> some View {
        let isTaken = loadout.skills.contains(skill)
        let isShown = skill == shown
        return Button {
            guard !isShown else { return }
            shown = skill
            Feedback.shared.play(.tap)
        } label: {
            VStack(spacing: 12) {
                Seal(
                    skill: skill, look: isTaken ? .lit : .open, color: light,
                    size: layout.isShort ? 44 : 50 * layout.controlScale, isSelected: isShown)
                Text(skill.title)
                    .font(.ui(.caption))
                    .foregroundStyle(Theme.bone.opacity(isShown ? 1 : 0.8))
                    // Never squeezed: caption is as small as text gets.
                    .fixedSize()
                    .dynamicTypeSize(...(layout.isRoomy ? DynamicTypeSize.xxxLarge : .xxLarge))
            }
            // At three the rest step back, but can still be read.
            .opacity(isTaken || isShown || !loadout.isFull ? 1 : 0.6)
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(skill.title))
        .accessibilityShowsLargeContentViewer { Text(skill.title) }
        .accessibilityValue(isTaken ? "Taken" : "")
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }

    private var words: some View {
        VStack(spacing: 0) {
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
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: layout.isRoomy ? 420 : 320)
                .padding(.top, 6)
            Text("Ready again after \(shown.cooldown) moves")
                .font(.ui(.subheadline))
                .foregroundStyle(Theme.bone.opacity(0.75))
                .padding(.top, 10)
            Group {
                Text(player == .red
                    ? "The Brood’s skills are for duels." : "For duels and lords. In the Night you find your own.")
                    .font(.ui(.subheadline))
                    .foregroundStyle(Theme.bone.opacity(0.75))
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .id(shown)
        // One after the other, or two names would overlap.
        .transition(.asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.1)),
            removal: .opacity.animation(.easeIn(duration: 0.1))))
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
            taken = (skill, .now)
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
    @Previewable @State var shown = Skill.clone
    GeometryReader { proxy in
        SkillsView(layout: MenuLayout(size: proxy.size), player: .black, shown: $shown, onBack: {})
    }
    .background(Theme.basalt)
}
