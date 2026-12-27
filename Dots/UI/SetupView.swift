import SwiftUI

/// The terms of a duel, against a friend or the computer. It starts with the field.
struct SetupView: View {
    let layout: MenuLayout
    /// The fields to choose from.
    var fields = Field.Place.allCases.filter { $0 != .hill }
    let onSkills: (Player) -> Void
    let onBegin: (MatchOptions) -> Void
    let onBack: () -> Void

    @AppStorage(StorageKey.opponent) private var opponent = MatchOptions.Opponent.computer
    @AppStorage(StorageKey.field) private var field = Field.Place.span
    @AppStorage(StorageKey.target) private var target = 5
    @AppStorage(StorageKey.level) private var level = ComputerPlayer.Level.easy
    @AppStorage(StorageKey.frenzy) private var isFrenzy = false
    @AppStorage(StorageKey.skills) private var blackLoadout = Loadout.standard
    @AppStorage(StorageKey.redSkills) private var redLoadout = Loadout.standard
    @State private var first = Player.black

    private var place: Field.Place { fields.contains(field) ? field : .span }

    var body: some View {
        MenuScreen(title: "Duel", layout: layout, onBack: onBack) {
            EmptyView()
        } top: {
            EmptyView()
        } words: {
            VStack(spacing: layout.isShort ? 6 : 12) {
                if layout.isWide { heading } else { picture.overlay(alignment: .bottom) { heading } }
                shapes
                terms
            }
        } action: {
            Button("Begin", action: begin)
                .buttonStyle(BronzeButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .background { AbyssBackdrop() }
        .onAppear {
            // Older versions let any score be chosen.
            target = MatchOptions.targets.min { abs($0 - target) < abs($1 - target) } ?? 5
        }
        .background(alignment: .leading) { if layout.isWide { picture.frame(width: layout.size.width * 0.54) } }
    }

    // MARK: - Field

    private var square: CGFloat {
        if layout.isWide { return min(layout.size.width * 0.05, layout.size.height * 0.07) }
        // Low screens keep a line free for its name.
        return layout.isShort ? 12.5 : 22 * layout.scale
    }

    /// The chosen field, large.
    private var picture: some View {
        FieldPicture(place: place, square: square, isChosen: true)
            .id(place)
            .transition(.opacity)
            .animation(.easeOut(duration: 0.3), value: place)
            .frame(maxWidth: .infinity, minHeight: layout.isShort ? 90 : 130, maxHeight: layout.isWide ? .infinity : 260 * layout.scale)
    }

    private var heading: some View {
        VStack(spacing: 0) {
            Text(place.title)
                .font(.display(30 * layout.scale, relativeTo: .title))
                .foregroundStyle(Theme.bone)
                .accessibilityAddTraits(.isHeader)
            if !layout.isShort {
                Text(place.line)
                    .font(.display(16, relativeTo: .subheadline))
                    .foregroundStyle(Theme.bone.opacity(0.8))
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .shadow(color: Theme.void, radius: 8)
        .id(place)
        .transition(.smoke(leaving: 0.14, coming: 0.28))
        .animation(.easeOut(duration: 0.28), value: place)
    }

    private var shapes: some View {
        HStack(spacing: 0) {
            ForEach(fields) { option in
                let isChosen = option == place
                Button {
                    guard !isChosen else { return }
                    field = option
                    Feedback.shared.play(.tap)
                } label: {
                    FieldPicture(place: option, square: 5.4 * layout.controlScale, isChosen: isChosen)
                        .frame(height: 46 * layout.controlScale)
                        .overlay(alignment: .bottom) { ChosenLine(isChosen: isChosen).frame(width: 26) }
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(option.title))
                .accessibilityHint(Text(option.line))
                .accessibilityAddTraits(isChosen ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Field")
    }

    // MARK: - Terms

    private var rowHeight: CGFloat { layout.isShort ? 46 : 52 }

    private var terms: some View {
        VStack(spacing: 0) {
            ChoiceRow(
                title: "Against",
                options: [.init(value: .computer, title: "The computer"), .init(value: .friend, title: "A friend")],
                minHeight: rowHeight, selection: $opponent)
            if opponent == .computer {
                ChoiceRow(
                    title: "Level", detail: layout.isShort ? nil : levelDetail,
                    options: ComputerPlayer.Level.allCases.map {
                        ChoiceRow<ComputerPlayer.Level>.Option(value: $0, title: $0.title)
                    },
                    minHeight: rowHeight, selection: $level)
            }
            ChoiceRow(
                title: "Score", detail: layout.isShort ? nil : "First to \(target)",
                options: [.init(value: 3, title: "Short"), .init(value: 5, title: "Standard"), .init(value: 7, title: "Long")],
                minHeight: rowHeight, selection: $target)
            ChoiceRow(
                title: "Pace", detail: layout.isShort ? nil : isFrenzy ? "2 seconds a move" : "No clock",
                options: [.init(value: false, title: "Calm"), .init(value: true, title: "Frenzy")],
                minHeight: rowHeight, selection: $isFrenzy)
            ChoiceRow(
                title: "First move",
                options: [.init(value: .black, title: blackName), .init(value: .red, title: redName)],
                minHeight: rowHeight, selection: $first)
            skills(opponent == .computer ? "Your skills" : "The Vigil’s skills", player: .black, loadout: blackLoadout)
            if opponent == .friend { skills("The Brood’s skills", player: .red, loadout: redLoadout) }
        }
        .animation(.easeOut(duration: 0.25), value: opponent)
    }

    private var blackName: LocalizedStringKey { opponent == .computer ? "You" : "Vigil" }
    private var redName: LocalizedStringKey { opponent == .computer ? "Computer" : "Brood" }

    private func skills(_ title: LocalizedStringKey, player: Player, loadout: Loadout) -> some View {
        Button { onSkills(player) } label: {
            HStack(spacing: 8) {
                Text(title)
                    .font(.ui(.callout))
                    .foregroundStyle(Theme.bone)
                Spacer(minLength: 8)
                LoadoutIcons(loadout: loadout, color: Theme.color(for: player))
            }
            .frame(minHeight: rowHeight)
            .overlay(alignment: .top) { Hairline() }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(loadout.skills.reduce(Text(verbatim: "")) { Text("\($0) \(Text($1.title))") })
        .accessibilityHint("Choose skills")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { onSkills(player) }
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
        var options = MatchOptions(
            opponent: opponent, level: level, target: target, first: first,
            skills: blackLoadout.skills, redSkills: redSkills,
            turnLimit: isFrenzy ? MatchOptions.frenzyLimit : nil)
        options.field = place
        onBegin(options)
    }
}

#Preview {
    GeometryReader { proxy in
        SetupView(layout: MenuLayout(size: proxy.size), onSkills: { _ in }, onBegin: { _ in }, onBack: {})
    }
    .background(Theme.basalt)
}
