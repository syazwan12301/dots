import SwiftUI

/// Choices made before a match: the score to win, the level and who starts.
struct SetupView: View {
    let opponent: MatchOptions.Opponent
    let onStart: (MatchOptions) -> Void

    @Environment(\.dismiss) private var dismiss
    @AppStorage(StorageKey.target) private var target = 5
    @AppStorage(StorageKey.level) private var level = ComputerPlayer.Level.easy
    @AppStorage(StorageKey.frenzy) private var isFrenzy = false
    @AppStorage(StorageKey.skills) private var blackLoadout = Loadout.standard
    @AppStorage(StorageKey.redSkills) private var redLoadout = Loadout.standard
    @State private var skillsPlayer: Player?
    @State private var first = Player.black

    private let presets = [3, 5, 10, 20]
    private let range = 1...50

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text(opponent == .computer ? "Play Computer" : "2 Players")
                    .font(.game(.title2, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                IconButton(title: "Close", systemImage: "xmark") { dismiss() }
            }
            .padding(20)

            ScrollView {
                VStack(spacing: 16) {
                    targetCard
                    choiceCard("Mode", detail: modeDetail) {
                        choice("Normal", isSelected: !isFrenzy) { isFrenzy = false }
                        choice("Frenzy", icon: "bolt.fill", isSelected: isFrenzy) { isFrenzy = true }
                    }
                    if opponent == .computer {
                        choiceCard("Level", detail: levelDetail) {
                            choice("Easy", isSelected: level == .easy) { level = .easy }
                            choice("Hard", isSelected: level == .hard) { level = .hard }
                        }
                    }
                    choiceCard("Who starts?", detail: "Black is a solid dot, red is a ring.") {
                        choice(blackName, dot: .black, isSelected: first == .black) { first = .black }
                        choice(redName, dot: .red, isSelected: first == .red) { first = .red }
                    }
                    skillsCard
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }

            Button {
                onStart(MatchOptions(
                    opponent: opponent, level: level, target: target, first: first,
                    skills: blackLoadout.skills, redSkills: redSkills,
                    turnLimit: isFrenzy ? MatchOptions.frenzyLimit : nil))
            } label: {
                Label("Start Match", systemImage: "play.fill")
                    .font(.game(.title3, weight: .heavy))
            }
            .buttonStyle(ChunkyButtonStyle(fill: Theme.highlighter))
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Theme.paper.ignoresSafeArea())
        .sheet(item: $skillsPlayer) { SkillsView(player: $0) }
        .sensoryFeedback(.selection, trigger: target) { _, _ in
            UserDefaults.standard.isOn(StorageKey.haptics)
        }
    }

    private var blackName: LocalizedStringKey { opponent == .computer ? "You" : "Black" }
    private var redName: LocalizedStringKey { opponent == .computer ? "Computer" : "Red" }
    private var modeDetail: LocalizedStringKey {
        isFrenzy ? "2 seconds to move, or you lose your turn." : "Take all the time you need."
    }
    private var levelDetail: LocalizedStringKey {
        level == .easy ? "Goes for captures, but misses yours." : "Blocks you and sets traps."
    }

    /// The computer gets as many skills as the player brings.
    private var redSkills: [Skill] {
        opponent == .friend ? redLoadout.skills : Loadout.random(count: blackLoadout.skills.count).skills
    }

    private var skillsCard: some View {
        card("Skills", detail: opponent == .friend
             ? "Each player picks 3. Use 1 per turn." : "The computer picks its skills by chance.") {
            skillsRow(blackName, player: .black, loadout: blackLoadout)
            if opponent == .friend { skillsRow(redName, player: .red, loadout: redLoadout) }
        }
    }

    private func skillsRow(_ name: LocalizedStringKey, player: Player, loadout: Loadout) -> some View {
        Button { skillsPlayer = player } label: {
            HStack(spacing: 8) {
                PlayerDot(player: player, size: 18)
                Text(name).font(.game(.headline))
                Spacer(minLength: 0)
                LoadoutIcons(loadout: loadout, color: Theme.color(for: player))
                Image(systemName: "chevron.right").font(.headline)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("\(Text(name)) skills"))
        .accessibilityValue("\(loadout.skills.count) of \(Loadout.slotCount) slots filled")
    }

    private var targetCard: some View {
        card("Score to win", detail: "First to capture this many dots wins.") {
            HStack {
                IconButton(title: "Lower", systemImage: "minus") { target -= 1 }
                    .disabled(target <= range.lowerBound)
                    .opacity(target <= range.lowerBound ? 0.35 : 1)
                Spacer()
                Text("\(target)")
                    .font(.system(size: 60, weight: .black, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(target)))
                    .animation(.snappy, value: target)
                    .accessibilityLabel("\(target) dots to win")
                Spacer()
                IconButton(title: "Higher", systemImage: "plus") { target += 1 }
                    .disabled(target >= range.upperBound)
                    .opacity(target >= range.upperBound ? 0.35 : 1)
            }
            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { preset in
                    choice("\(preset)", isSelected: target == preset) { target = preset }
                }
            }
        }
    }

    private func card(
        _ title: LocalizedStringKey, detail: LocalizedStringKey,
        @ViewBuilder content: () -> some View
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.game(.headline, weight: .heavy))
                Text(detail)
                    .font(.game(.subheadline, weight: .medium))
                    .foregroundStyle(Theme.ink.opacity(0.65))
            }
            content()
        }
        .foregroundStyle(Theme.ink)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: .rect(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.gridLine, lineWidth: 2) }
    }

    private func choiceCard(
        _ title: LocalizedStringKey, detail: LocalizedStringKey,
        @ViewBuilder choices: () -> some View
    ) -> some View {
        card(title, detail: detail) {
            HStack(spacing: 8) { choices() }
        }
    }

    private func choice(
        _ title: LocalizedStringKey, dot: Player? = nil, icon: String? = nil, isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let dot { PlayerDot(player: dot, size: 18) }
                if let icon { Image(systemName: icon).accessibilityHidden(true) }
                Text(title)
                    .font(.game(.headline))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(Theme.ink)
            .frame(maxWidth: .infinity, minHeight: 48)
            .background(isSelected ? Theme.highlighter.opacity(0.45) : .white, in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? Theme.ink : Theme.gridLine, lineWidth: isSelected ? 2.5 : 2)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

#Preview {
    SetupView(opponent: .computer) { _ in }
}
