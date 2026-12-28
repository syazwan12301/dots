import Accessibility
import SwiftUI

/// Keeps one stage alive behind everything, and moves between the menus and the match
/// drawn over it.
struct ContentView: View {
    /// A menu opened from the title screen, or over a match.
    enum Screen: Hashable {
        case night
        case duel
        case lords
        case skills(Player)
        case settings
        case rules
    }

    /// What the stage should be showing.
    private struct Scene: Equatable {
        let hero: HeroFrame
        let cast: Cast
        let mood: StageMood
        let isMenu: Bool
        /// The field under their feet, or nil for the match's own.
        let field: Field.Place?
        /// The islands of the night, while the road is on show.
        var road: RoadScene?
    }

    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    /// Read so that everything is drawn again when Bold Text changes: see `Font.display`.
    @Environment(\.legibilityWeight) private var legibilityWeight
    @AppStorage(StorageKey.trials) private var progress = TrialProgress()
    @AppStorage(StorageKey.seenRules) private var hasSeenRules = false
    @AppStorage(StorageKey.matches) private var matches = 0
    @AppStorage(StorageKey.skills) private var loadout = Loadout.standard
    @State private var stage = BoardStage()
    @State private var store = MatchStore()
    @State private var night = NightFlow()
    @State private var match: GameModel?
    /// Whether the guided first match is on.
    @State private var isLearning = false
    /// The menus opened so far. The last one shows, and none means the title screen.
    @State private var path: [Screen]
    /// The same, for menus opened during a match.
    @State private var cover: [Screen] = []
    @State private var chosenTrial: Int
    /// The skill open in Skills. The scene can act it out from here.
    @State private var chosenSkill = Skill.clone
    /// The lord who fell since the Trials were last open. His seal cracks there.
    @State private var fallen: Int?
    /// When the giant or a lord last roared.
    @State private var roar: Date?
    @State private var passage = Passage()

    init(path: [Screen] = []) {
        _path = State(initialValue: path)
        // Already right in the first frame, instead of moving there from the first lord.
        let progress = TrialProgress(rawValue: UserDefaults.standard.string(forKey: StorageKey.trials) ?? "")
        _chosenTrial = State(initialValue: progress.next?.id ?? 1)
    }

    private var isPlaying: Bool { match != nil || isLearning }
    private var isPaused: Bool { !cover.isEmpty || scenePhase != .active }

    var body: some View {
        ZStack {
            BoardView(stage: stage)
                .ignoresSafeArea()
                .accessibilityHidden(!isPlaying || !cover.isEmpty)
                .accessibilitySortPriority(-1)
            InterfaceFrame { size in
                ZStack {
                    if isPlaying {
                        play
                            .accessibilityHidden(!cover.isEmpty)
                        if let screen = cover.last {
                            menu(screen, size: size, isOverMatch: true)
                        }
                    } else if let screen = path.last {
                        menu(screen, size: size, isOverMatch: false)
                    } else {
                        home(size: size)
                    }
                }
                .id(legibilityWeight)
                .background { TouchWatcher().allowsHitTesting(false).accessibilityHidden(true) }
                .onChange(of: scene(size: size), initial: true) { _, scene in show(scene) }
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        }
        .background(Theme.void)
        .statusBarHidden()
        .preferredColorScheme(.dark)
        .task {
            stage.onRoar = { roar = .now }
            await store.load()
            await night.store.load()
            night.level = night.store.record.openLevel
        }
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                Feedback.shared.updateMusic()
            } else {
                Feedback.shared.pauseMusic()
            }
        }
        .onChange(of: isPlaying) {
            // The field decides what the wind sounds like.
            if let match { Feedback.shared.field = match.options.field }
            Feedback.shared.place = isPlaying ? .match : .menu
        }
        .onChange(of: path) { AccessibilityNotification.ScreenChanged().post() }
        .onChange(of: cover) { AccessibilityNotification.ScreenChanged().post() }
        // Every change to the match is saved at once, so it survives leaving and closing the app.
        .onChange(of: match?.record) {
            guard let match else { return }
            if match.options.night {
                night.store.update(battle: match.record, board: match.board)
            } else {
                store.update(match.record, board: match.board)
            }
        }
        .onChange(of: match?.hasBeatenTrial) {
            guard let match, !match.options.night, match.hasBeatenTrial, let trial = match.options.trial else { return }
            if !progress.beaten.contains(trial.id) { fallen = trial.id }
            progress.beat(trial.id)
        }
    }

    // MARK: - Screens

    @ViewBuilder private var play: some View {
        if let match {
            GameView(
                model: match, stage: stage, isPaused: isPaused,
                onSettings: { open(.settings) },
                onNextTrial: match.options.trial == nil ? nil : { playNextTrial() },
                onExit: leave)
                .id(ObjectIdentifier(match))
                .transition(.passage(passage))
        } else {
            FirstMatchView(stage: stage, isPaused: isPaused, onDone: finishLearning)
                .transition(.passage(passage))
        }
    }

    private func home(size: CGSize) -> some View {
        HomeView(
            layout: MenuLayout(size: size), lead: lead, openLevel: night.store.record.openLevel,
            souls: night.store.record.souls, waiting: store.saved?.options, roar: roar,
            onLead: followLead, onContinue: resume, onOpen: open)
            .transition(.passage(passage))
    }

    private func menu(_ screen: Screen, size: CGSize, isOverMatch: Bool) -> some View {
        content(of: screen, size: size)
            .background {
                Theme.void
                    .opacity(veil(behind: screen, isOverMatch: isOverMatch))
                    .ignoresSafeArea()
            }
            .contentShape(.rect)
            .accessibilityAddTraits(isOverMatch ? .isModal : [])
            .accessibilityAction(.escape, goBack)
            .simultaneousGesture(edgeSwipe)
            .id(screen)
            .transition(.passage(passage))
    }

    /// The rules are long text, and a board behind a menu is busier than the title scene.
    private func veil(behind screen: Screen, isOverMatch: Bool) -> Double {
        guard isOverMatch || screen == .rules else { return 0 }
        return reduceTransparency ? 1 : 0.88
    }

    @ViewBuilder
    private func content(of screen: Screen, size: CGSize) -> some View {
        let layout = MenuLayout(size: size)
        switch screen {
        case .night:
            NightView(
                layout: layout, flow: night, progress: progress, place: { stage.place(ofIsland: $0) }, roar: roar,
                onMarch: march, onBack: goBack)
        case .lords:
            TrialsView(
                layout: layout, progress: progress, selection: $chosenTrial, fallen: $fallen, roar: roar,
                onSkills: { open(.skills(.black)) },
                onFace: { start(GameModel(options: MatchOptions(trial: $0, skills: loadout.skills))) },
                onBack: goBack)
        case .duel:
            SetupView(
                layout: layout, fields: Field.Place.allCases.filter { $0 != .hill || night.hasMetGiant },
                onSkills: { open(.skills($0)) },
                onBegin: { start(GameModel(options: $0)) },
                onBack: goBack)
        case .skills(let player):
            SkillsView(layout: layout, player: player, shown: $chosenSkill, onBack: goBack)
        case .settings:
            SettingsView(layout: layout, onRules: { open(.rules) }, onBack: goBack)
        case .rules:
            RulesView(onClose: goBack, onFirstLight: isPlaying ? nil : { learn() })
        }
    }

    /// Goes back with a swipe from the left edge, as in the rest of the system.
    private var edgeSwipe: some Gesture {
        DragGesture(minimumDistance: 20, coordinateSpace: .global)
            .onEnded { drag in
                let across = drag.translation.width
                if drag.startLocation.x < 28, across > 70, across > abs(drag.translation.height) { goBack() }
            }
    }

    // MARK: - Stage

    private func place(of screen: Screen?) -> MenuLayout.Place {
        switch screen {
        case nil: .home
        // Few words at the end of a lost one, so he can stand closer.
        case .night: night.run?.phase == .lost ? .home : .setup
        case .lords: .trials
        case .duel: .setup
        case .skills: .skills
        case .settings, .rules: .settings
        }
    }

    private func scene(size: CGSize) -> Scene {
        let isNight = !isPlaying && path.last == .night
        let nightScene = isNight ? night.scene : nil
        // A lord stays on stage while his match is announced.
        let trial: Trial? = if isPlaying {
            match?.options.trial
        } else if case .lord(let lord) = nightScene {
            lord
        } else if case .dawn(let lord) = nightScene {
            lord
        } else {
            path.last == .lords ? Trial.all.first { $0.id == chosenTrial } : nil
        }
        // Two people, one against the computer, or one who is learning see both sides face each other first.
        let isDuel = trial == nil && (isLearning || match?.board.dots.isEmpty == true)
        let mood: StageMood = if case .title(let mood) = nightScene {
            mood
        } else if case .dawn(let lord) = nightScene {
            .dawn.over(Field.named(lord.field).mood)
        } else {
            // His own light over his own ground, as in the battle that follows.
            trial.map { $0.mood.over(Field.named($0.field).mood) } ?? .standard
        }
        // In a night he stands there again, whatever happened to him in an earlier one.
        let isDawn = if case .dawn = nightScene { true } else { false }
        let isBeaten = isDawn || trial.map { !isNight && match?.options.night != true && progress.beaten.contains($0.id) } ?? false
        return Scene(
            hero: MenuLayout(size: size).hero(
                for: trial != nil || isDuel ? .trials : place(of: path.last),
                phase: Double(progress.beaten.count) / Double(Trial.all.count)),
            cast: isDuel ? .duel : trial.map { .lord(Lord(id: $0.id, isBeaten: isBeaten)) } ?? .title,
            mood: mood, isMenu: !isPlaying,
            field: match == nil ? trial?.field ?? .span : nil, road: nightScene == .road ? night.islands : nil)
    }

    /// The match sets the stage for itself.
    private func show(_ scene: Scene) {
        stage.hero = scene.hero
        stage.cast = scene.cast
        stage.place = scene.field
        guard scene.isMenu else { return }
        stage.isHero = true
        stage.mood = scene.mood
        stage.road = scene.road
    }

    // MARK: - Moving around

    /// Doesn't wait for the saved night to be read. Continue takes the line over by then.
    private var lead: HomeView.Lead {
        let isNew = !hasSeenRules && matches == 0 && progress.beaten.isEmpty && night.run == nil
        return isNew ? .firstLight : .night(night.run)
    }

    private func followLead() {
        switch lead {
        case .firstLight: learn()
        // A battle goes on where it was left. Everything else has its page.
        case .night: if case .battle = night.run?.phase { march() } else { open(.night) }
        }
    }

    private func open(_ screen: Screen) {
        if screen == .lords {
            chosenTrial = progress.next?.id ?? chosenTrial
            Feedback.shared.play(.keeper)
        } else {
            Feedback.shared.play(.tap)
        }
        passage.way = .deeper
        withAnimation {
            if isPlaying { cover.append(screen) } else { path.append(screen) }
        }
    }

    /// Goes down the chosen road. The camera dives onto its island, and there is the board.
    private func march() {
        let dives = path.last == .night && night.scene == .road && stage.road != nil
        guard dives else { return enterBattle() }
        stage.dive(to: night.road)
        Task {
            try? await Task.sleep(for: .seconds(stage.diveTime))
            enterBattle()
        }
    }

    private func enterBattle() {
        guard let battle = night.battle() else { return }
        // Leaving a finished battle leads back into the night.
        path = [.night]
        start(battle)
    }

    private func goBack() {
        Feedback.shared.play(.back)
        passage.way = .back
        withAnimation {
            if isPlaying { _ = cover.popLast() } else { _ = path.popLast() }
        }
    }

    private func learn() {
        passage.way = .dive
        withAnimation { isLearning = true }
    }

    private func finishLearning(_ next: FirstMatchView.Next) {
        switch next {
        case .night: path = [.night]
        case .home: path = []
        }
        leave()
    }

    private func resume() {
        if let saved = store.saved, let model = GameModel(record: saved) {
            start(model)
        } else {
            store.discard()
        }
    }

    private func start(_ model: GameModel) {
        passage.way = .dive
        withAnimation {
            match = model
            isLearning = false
            cover = []
        }
    }

    private func playNextTrial() {
        guard let trial = match?.options.trial,
              let next = Trial.all.first(where: { $0.id == trial.id + 1 }), progress.isOpen(next.id)
        else { return }
        chosenTrial = next.id
        start(GameModel(options: MatchOptions(trial: next, skills: loadout.skills)))
    }

    /// Goes back to where the match was started.
    private func leave() {
        if path.last == .lords, let next = progress.next { chosenTrial = next.id }
        // An unfinished battle waits on the first screen.
        if let match, match.options.night, !match.board.isFinished { path = [] }
        passage.way = .back
        withAnimation {
            match = nil
            isLearning = false
            cover = []
        }
    }
}

#Preview {
    ContentView()
}
