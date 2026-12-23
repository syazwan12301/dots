import SwiftUI

/// The terms of a duel or a practice match. It starts with the score to win.
struct SetupView: View {
    let layout: MenuLayout
    let opponent: MatchOptions.Opponent
    @Binding var first: Player
    let onSkills: (Player) -> Void
    let onBegin: (MatchOptions) -> Void
    let onBack: () -> Void

    @AppStorage(StorageKey.target) private var target = 5
    @AppStorage(StorageKey.level) private var level = ComputerPlayer.Level.easy
    @AppStorage(StorageKey.frenzy) private var isFrenzy = false
    @AppStorage(StorageKey.skills) private var blackLoadout = Loadout.standard
    @AppStorage(StorageKey.redSkills) private var redLoadout = Loadout.standard

    private let presets = [3, 5, 10, 20]
    private let range = 1...50

    var body: some View {
        MenuScreen(
            title: opponent == .computer ? "Practice" : "Duel", layout: layout, onBack: onBack
        ) {
            EmptyView()
        } top: {
            EmptyView()
        } words: {
            VStack(spacing: 14) {
                VStack(spacing: 0) {
                    score
                    HStack(spacing: 8) {
                        ForEach(presets, id: \.self) { preset($0) }
                    }
                }
                sides
                terms
            }
        } action: {
            Button("Begin", action: begin)
                .buttonStyle(BronzeButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
    }

    // MARK: - Score

    private var score: some View {
        HStack(spacing: 28) {
            step("Lower", systemImage: "minus", by: -1)
            VStack(spacing: 0) {
                Text("First to")
                    .font(.ui(.subheadline))
                    .foregroundStyle(Theme.bone.opacity(0.78))
                Text(target, format: .number)
                    .font(.engraved(layout.isShort ? 56 : 72 * layout.scale))
                    .foregroundStyle(Theme.bone)
                    .contentTransition(.numericText(value: Double(target)))
                    .animation(.easeOut(duration: 0.25), value: target)
                    .frame(minWidth: 96)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Score to win")
            .accessibilityValue(Text(target, format: .number))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: change(by: 1)
                case .decrement: change(by: -1)
                @unknown default: break
                }
            }
            step("Higher", systemImage: "plus", by: 1)
        }
    }

    private func step(_ title: LocalizedStringKey, systemImage: String, by amount: Int) -> some View {
        IconButton(title: title, systemImage: systemImage) { change(by: amount) }
            .buttonRepeatBehavior(.enabled)
            .disabled(!range.contains(target + amount))
    }

    private func preset(_ value: Int) -> some View {
        Button {
            guard value != target else { return }
            target = value
            Feedback.shared.play(.tap)
        } label: {
            Text(value, format: .number)
                .font(.engraved(18))
                .foregroundStyle(value == target ? Theme.corona : Theme.bone.opacity(0.75))
                .shadow(color: Theme.void, radius: 5)
                .overlay(alignment: .bottom) {
                    Rectangle()
                        .fill(Theme.bronze)
                        .frame(height: value == target ? 1.5 : 0)
                        .offset(y: 2)
                }
                .frame(width: 46, height: 46)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("First to \(value)"))
        .accessibilityAddTraits(value == target ? .isSelected : [])
    }

    private func change(by amount: Int) {
        guard range.contains(target + amount) else { return }
        target += amount
        Feedback.shared.play(.tap)
    }

    // MARK: - Sides

    private var blackName: LocalizedStringKey { opponent == .computer ? "You" : "Vigil" }
    private var redName: LocalizedStringKey { opponent == .computer ? "Computer" : "Brood" }

    private var sides: some View {
        HStack(alignment: .top, spacing: 0) {
            editableSide(blackName, player: .black, loadout: blackLoadout)
            LinearGradient(
                colors: [Theme.bronze.opacity(0), Theme.bronze.opacity(0.7), Theme.bronze.opacity(0)],
                startPoint: .top, endPoint: .bottom)
                .frame(width: 1, height: 72)
                .accessibilityHidden(true)
            if opponent == .friend {
                editableSide(redName, player: .red, loadout: redLoadout)
            } else {
                side(redName, player: .red) {
                    Text("Skills by chance")
                        .font(.ui(.footnote))
                        .foregroundStyle(Theme.bone.opacity(0.75))
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func editableSide(_ name: LocalizedStringKey, player: Player, loadout: Loadout) -> some View {
        Button { onSkills(player) } label: {
            side(name, player: player) {
                LoadoutIcons(loadout: loadout, color: Theme.color(for: player))
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(Text(name)), skills"))
        .accessibilityValue(loadout.skills.reduce(Text(verbatim: "")) { Text("\($0) \(Text($1.title))") })
        .accessibilityHint("Choose skills")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onSkills(player) }
    }

    private func side(
        _ name: LocalizedStringKey, player: Player, @ViewBuilder skills: () -> some View
    ) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 9) {
                ForceMark(player: player, size: 30)
                Text(name)
                    .font(.display(23, relativeTo: .title2))
                    .foregroundStyle(Theme.bone)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            skills().frame(minHeight: 40)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    // MARK: - Terms

    private var terms: some View {
        VStack(spacing: 0) {
            ChoiceRow(
                title: "First move",
                options: [.init(value: .black, title: blackName), .init(value: .red, title: redName)],
                selection: $first)
            if opponent == .computer {
                ChoiceRow(
                    title: "Level", detail: levelDetail,
                    options: ComputerPlayer.Level.allCases.map {
                        ChoiceRow<ComputerPlayer.Level>.Option(value: $0, title: $0.title)
                    },
                    selection: $level)
            }
            ChoiceRow(
                title: "Pace", detail: isFrenzy ? "2 seconds a move" : "No clock",
                options: [.init(value: false, title: "Calm"), .init(value: true, title: "Frenzy")],
                selection: $isFrenzy)
        }
    }

    private var levelDetail: LocalizedStringKey {
        switch level {
        case .easy: "Misses your traps"
        case .hard: "Blocks and plans"
        case .master: "Reads far ahead"
        }
    }

    private func begin() {
        // The computer gets as many skills as the player brings.
        let redSkills = opponent == .friend
            ? redLoadout.skills : Loadout.random(count: blackLoadout.skills.count).skills
        onBegin(MatchOptions(
            opponent: opponent, level: level, target: target, first: first,
            skills: blackLoadout.skills, redSkills: redSkills,
            turnLimit: isFrenzy ? MatchOptions.frenzyLimit : nil))
    }
}

#Preview {
    @Previewable @State var first = Player.black
    GeometryReader { proxy in
        SetupView(
            layout: MenuLayout(size: proxy.size), opponent: .computer, first: $first,
            onSkills: { _ in }, onBegin: { _ in }, onBack: {})
    }
    .background(Theme.basalt)
}
