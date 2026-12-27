import SwiftUI

/// The Night outside of its battles. What it shows follows from the phase of the run.
struct NightView: View {
    let layout: MenuLayout
    let flow: NightFlow
    let progress: TrialProgress
    /// Where the stage shows an island of the road, or nil if it shows none.
    var place: (Int) -> CGPoint? = { _ in nil }
    /// When the lord on stage last roared.
    var roar: Date?
    /// Goes down the chosen road.
    let onMarch: () -> Void
    let onBack: () -> Void

    @State private var showsPack = false

    var body: some View {
        ZStack {
            if let run = flow.run {
                phase(of: run)
                    .id(key(of: run))
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.35).delay(0.2)),
                        removal: .opacity.animation(.easeIn(duration: 0.2))))
                if showsPack {
                    PackView(run: run, layout: layout, onClose: { showPack(false) }, onGiveUp: giveUp)
                        .transition(.opacity)
                }
            } else {
                DuskView(
                    layout: layout, record: flow.store.record, level: Bindable(flow).level,
                    onBegin: { answer(.dusk) { flow.begin(trials: progress) } }, onBack: onBack)
                    .transition(.opacity)
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
    }

    @ViewBuilder private func phase(of run: NightRun) -> some View {
        switch run.phase {
        case .firstSkill(let skills):
            GiftView(
                layout: layout, title: "Dusk", detail: "Take one skill into the night.", gifts: skills.map(Gift.skill),
                standing: run.banners, most: run.mostBanners,
                onTake: { index, _ in answer(.confirm) { flow.take(firstSkill: skills[index]) } }, onBack: onBack)
        case .gifts(let gifts):
            GiftView(
                layout: layout, title: "The field is yours", detail: "Take one thing with you.", gifts: gifts,
                fullLoadout: run.isLoadoutFull ? run.skills : [], standing: run.banners, most: run.mostBanners,
                onTake: { index, skill in
                    let isOath = gifts[index].kind == .oath
                    answer(isOath ? .oath : .gift) { flow.take(gift: index, leaving: skill) }
                    soundWatch()
                },
                onSkip: {
                    answer(.back) { flow.skipGift() }
                    soundWatch()
                }, onBack: onBack)
        case .roads(let roads):
            RoadView(
                layout: layout, run: run, roads: roads, selection: Bindable(flow).road, place: place, roar: roar,
                onPack: { showPack(true) }, onMarch: onMarch, onBack: onBack)
        case .battle:
            // Left before its first move.
            MenuScreen(title: "", layout: layout, onBack: onBack) {
                EmptyView()
            } top: {
                EmptyView()
            } words: {
                EmptyView()
            } action: {
                Button("Go on", action: onMarch).buttonStyle(BronzeButtonStyle())
            }
        case .won, .lost:
            NightEndView(layout: layout, run: run, record: flow.store.record, onLeave: leave)
        }
    }

    /// Changes when another page is due. Choosing between two roads isn't one.
    private func key(of run: NightRun) -> String {
        let phase = switch run.phase {
        case .firstSkill: "dusk"
        case .roads, .battle: "road"
        case .gifts: "gifts"
        case .won, .lost: "end"
        }
        return "\(phase) \(run.step) \(run.history.count)"
    }

    private func answer(_ sound: Feedback.Sound, _ change: () -> Void) {
        Feedback.shared.play(sound)
        withAnimation(.easeOut(duration: 0.3), change)
    }

    /// A bell between two watches, once the gift has been heard.
    private func soundWatch() {
        guard let run = flow.run, run.step % 3 == 0, run.step < NightRun.giantStep else { return }
        Task {
            try? await Task.sleep(for: .seconds(1))
            Feedback.shared.play(.watchPassed)
        }
    }

    private func showPack(_ isShown: Bool) {
        answer(isShown ? .tap : .back) { showsPack = isShown }
    }

    private func giveUp() {
        showsPack = false
        leave()
    }

    private func leave() {
        flow.end()
        onBack()
    }
}

// MARK: - Dusk

/// Before a night begins: what it is, and how hard it should be.
private struct DuskView: View {
    let layout: MenuLayout
    let record: NightRecord
    @Binding var level: Int
    let onBegin: () -> Void
    let onBack: () -> Void

    private static let rules: [LocalizedStringKey] = [
        "Nine battles until dawn.", "Every lord brings one more skill.", "Only two banners stand.",
        "The Brood moves first.", "From the second watch on, the Brood reads far ahead."
    ]

    var body: some View {
        MenuScreen(title: "", layout: layout, onBack: onBack) {
            EmptyView()
        } top: {
            EmptyView()
        } words: {
            VStack(spacing: 14 * layout.scale) {
                Text("The Night")
                    .font(.display(50 * layout.scale, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.bone)
                    .accessibilityAddTraits(.isHeader)
                if record.openLevel > 1 { levels }
                VStack(spacing: 8) {
                    ForEach(0..<min(level, Self.rules.count), id: \.self) { index in
                        Text(Self.rules[index])
                    }
                    if level < 3 { Text("Lose a battle, and a banner falls. Three fall, and the night is lost.") }
                    Text("Win while your rings hold both of the fallen, and one rises again.")
                }
                .font(.ui(.callout))
                .foregroundStyle(Theme.bone.opacity(0.88))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 340 * max(1, layout.controlScale))
                .animation(.easeOut(duration: 0.25), value: level)
                SoulsLine(souls: record.souls)
            }
            .frame(maxWidth: .infinity)
        } action: {
            Button("Begin", action: onBegin)
                .buttonStyle(BronzeButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .onAppear { level = min(max(level, 1), record.openLevel) }
    }

    private var levels: some View {
        HStack(spacing: 6) {
            ForEach(NightRun.levels, id: \.self) { level in
                let isOpen = level <= record.openLevel
                Button {
                    guard level != self.level else { return }
                    self.level = level
                    Feedback.shared.play(.tap)
                } label: {
                    Text(verbatim: NightRun.numeral(level)).frame(minWidth: 30)
                }
                .buttonStyle(ChoiceButtonStyle(isSelected: level == self.level))
                .disabled(!isOpen)
                .opacity(isOpen ? 1 : 0.4)
                .accessibilityLabel("Night \(level)")
                .accessibilityValue(isOpen ? "" : "Win the night before to open it")
                .accessibilityAddTraits(level == self.level ? .isSelected : [])
            }
        }
    }
}

extension NightRun {
    static func numeral(_ level: Int) -> String {
        let numerals = ["I", "II", "III", "IV", "V"]
        return numerals[min(max(level, 1), numerals.count) - 1]
    }

    var watchTitle: LocalizedStringKey {
        if step >= Self.giantStep { return "After the last watch" }
        return switch watch {
        case 0: "First watch"
        case 1: "Second watch"
        default: "Last watch"
        }
    }
}

/// What lasts from night to night.
struct SoulsLine: View {
    let souls: Int

    var body: some View {
        if souls > 0 {
            Text("^[\(souls) soldier](inflect: true) brought home")
                .font(.ui(.footnote))
                .foregroundStyle(Theme.bone.opacity(0.75))
        }
    }
}

// MARK: - The road

/// The islands ahead, and what waits on the chosen one.
private struct RoadView: View {
    let layout: MenuLayout
    let run: NightRun
    let roads: [Road]
    @Binding var selection: Int
    let place: (Int) -> CGPoint?
    let roar: Date?
    let onPack: () -> Void
    let onMarch: () -> Void
    let onBack: () -> Void

    @State private var isMarching = false
    @Environment(\.dynamicTypeSize) private var typeSize

    private var road: Road { roads[min(selection, roads.count - 1)] }
    private var trial: Trial? { Trial.all.first { $0.id == road.trial } }

    var body: some View {
        ZStack {
            // A lord, or the giant, stands there himself.
            if road.encounter != .lord, road.encounter != .giant {
                RoadMap(run: run, roads: roads, selection: $selection, isWide: layout.isWide, place: place)
            }
            MenuScreen(title: run.watchTitle, layout: layout, onBack: onBack) {
                Banners(standing: run.banners, most: run.mostBanners).padding(.trailing, 14)
            } top: {
                EmptyView()
            } words: {
                VStack(spacing: 12 * layout.scale) {
                    card
                        .id(selection)
                        .transition(.smoke(leaving: 0.16, coming: 0.3))
                    // The largest type covers the islands, so the roads can be chosen here too.
                    if roads.count > 1, typeSize.isAccessibilitySize { choice }
                    pack
                }
                .animation(.easeOut(duration: 0.3), value: selection)
            } action: {
                Button(action: march) { Text(road.encounter == .giant ? "Climb" : "March") }
                    .buttonStyle(BronzeButtonStyle())
                    .keyboardShortcut(.defaultAction)
            }
            // The words get out of the way of the dive.
            .opacity(isMarching ? 0 : 1)
        }
        .allowsHitTesting(!isMarching)
    }

    private func march() {
        guard !isMarching else { return }
        Feedback.shared.play(.march)
        withAnimation(.easeIn(duration: MenuBeat.screenLeaves)) { isMarching = true }
        onMarch()
    }

    private var choice: some View {
        VStack(spacing: 0) {
            ForEach(roads.indices, id: \.self) { index in
                Button(roads[index].field.title) { selection = index }
                    .buttonStyle(ChoiceButtonStyle(isSelected: index == selection))
                    .accessibilityAddTraits(index == selection ? .isSelected : [])
            }
        }
    }

    // MARK: - Card

    private var card: some View {
        VStack(spacing: 0) {
            name
                .font(.display(40 * layout.scale, relativeTo: .largeTitle))
                .foregroundStyle(Theme.bone)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .trembles(with: roar)
                .accessibilityAddTraits(.isHeader)
            story
            VStack(spacing: 5) {
                terms
                    .font(.ui(.callout, weight: .semibold))
                    .foregroundStyle(Theme.bone)
                if road.giftCount > 0 { Text(road.promise) }
                if let lord = run.lord, trial == nil, road.encounter != .giant {
                    Text("\(lord.keeper), \(lord.epithet), ends this watch")
                }
            }
            .font(.ui(.subheadline))
            .foregroundStyle(Theme.bone.opacity(0.82))
            .padding(.top, 12)
            if run.ownFallen { ownFallen }
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }

    private var name: Text {
        if let trial { return Text(trial.keeper) }
        return road.encounter == .giant ? Text("The sky stays dark") : Text(road.field.title)
    }

    @ViewBuilder private var story: some View {
        if let trial {
            Text("\(trial.epithet), on \(Text(road.field.titleInSentence))")
                .font(.display(17 * layout.scale, relativeTo: .headline))
                .foregroundStyle(Theme.bone.opacity(0.8))
            LordQuote(trial: trial, size: 20 * layout.scale)
                .foregroundStyle(Theme.bone)
                .frame(maxWidth: 310 * layout.scale)
                .padding(.top, 8)
        } else {
            Text(road.encounter == .giant ? "Nine lords are stone. Something larger gets up." : road.field.line)
                .font(.display(17 * layout.scale, relativeTo: .headline))
                .foregroundStyle(Theme.bone.opacity(0.8))
        }
    }

    private var terms: Text {
        switch road.encounter {
        case .clash: Text(road.terms)
        case .lord: road.level == .master ? Text("\(Text(road.terms)). Reads far ahead") : Text(road.terms)
        case .outnumbered, .storm, .giant: Text("\(Text(road.encounter.title)). \(Text(road.terms))")
        }
    }

    /// The two on the next field fell in the battle just lost.
    private var ownFallen: some View {
        VStack(spacing: 8) {
            Rectangle()
                .fill(LinearGradient(
                    colors: [Theme.corona.opacity(0), Theme.corona, Theme.corona.opacity(0)], startPoint: .leading, endPoint: .trailing))
                .frame(width: 180, height: 1)
                .accessibilityHidden(true)
            Text("The fallen there are your own men.")
                .font(.display(17, relativeTo: .headline))
                .foregroundStyle(Theme.corona)
        }
        .padding(.top, 12)
    }

    /// The skills and how long they still cool. Opens everything the player carries.
    private var pack: some View {
        Button(action: onPack) {
            HStack(spacing: 14) {
                ForEach(run.skills) { skill in
                    let left = run.cooldowns[skill] ?? 0
                    ZStack(alignment: .bottomTrailing) {
                        Seal(skill: skill, look: left > 0 ? .open : .lit, size: 38)
                        if left > 0 {
                            Text(left, format: .number)
                                .font(.ui(.caption, weight: .semibold))
                                .foregroundStyle(Theme.bone)
                                .padding(.horizontal, 5)
                                .background(Theme.void, in: .capsule)
                                .offset(x: 6, y: 3)
                        }
                    }
                }
                ForEach(run.oaths) { oath in
                    OathSeal(oath: oath, size: 34).opacity(run.isAwake(oath) ? 1 : 0.4)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .frame(minHeight: 48)
            .padding(.horizontal, 12)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("What you carry")
        .accessibilityValue(run.skills.reduce(Text("^[\(run.oaths.count) oath](inflect: true)")) { words, skill in
            let left = run.cooldowns[skill] ?? 0
            return left > 0 ? Text("\(words), \(Text(skill.title)) in \(left) moves") : Text("\(words), \(Text(skill.title)) ready")
        })
        .accessibilityAction(.default, onPack)
    }
}

// MARK: - The end

/// Dawn, or the last banner in the dust.
private struct NightEndView: View {
    let layout: MenuLayout
    let run: NightRun
    let record: NightRecord
    let onLeave: () -> Void

    @State private var start: Date?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isWon: Bool { run.phase == .won }
    /// Whether this night has just opened a harder one.
    private var opened: Int? { isWon && run.level < record.openLevel && run.level + 1 == record.openLevel ? record.openLevel : nil }

    var body: some View {
        MenuScreen(title: "", layout: layout, onBack: onLeave) {
            EmptyView()
        } top: {
            EmptyView()
        } words: {
            VStack(spacing: 8) {
                CutText(
                    words: isWon ? [String(localized: "Dawn")] : String(localized: "The night is lost").split(separator: " ").map(String.init),
                    font: .display((isWon ? 64 : 44) * layout.scale, relativeTo: .largeTitle), start: start)
                    .accessibilityAddTraits(.isHeader)
                Text(story)
                    .font(.display(19 * layout.scale, relativeTo: .title3))
                    .foregroundStyle(Theme.bone.opacity(0.85))
                VStack(spacing: 6) {
                    Text(run.broughtHome == 0
                        ? "Nobody came home tonight." : "^[\(run.broughtHome) soldier](inflect: true) came home tonight.")
                        .foregroundStyle(Theme.bone)
                    if record.souls > run.broughtHome { Text("\(record.souls) since the first night.") }
                    if let opened { Text("Night \(NightRun.numeral(opened)) can begin.").foregroundStyle(Theme.corona) }
                }
                .font(.ui(.callout))
                .foregroundStyle(Theme.bone.opacity(0.82))
                .padding(.vertical, 14)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        } action: {
            Button(isWon ? "Rest" : "Go home", action: onLeave)
                .buttonStyle(BronzeButtonStyle())
                .keyboardShortcut(.defaultAction)
        }
        .onAppear {
            Feedback.shared.play(isWon ? .dawn : .nightLost)
            if !reduceMotion { start = .now.addingTimeInterval(0.35) }
        }
    }

    private var story: LocalizedStringKey {
        if isWon {
            return run.history.last?.encounter == .giant
                ? "The mountain fell, and the sun was behind it." : "The Brood goes back under the stone."
        }
        return switch run.watch {
        case 0: "The last banner fell in the first watch."
        case 1: "The last banner fell in the second watch."
        default: "The last banner fell in the last watch."
        }
    }
}
