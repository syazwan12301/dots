import Accessibility
import SwiftUI

/// One match: the scores, skills and words over the board, which lies behind this view.
struct GameView: View {
    let model: GameModel
    let stage: BoardStage
    /// Whether something outside the match, such as settings, is in front.
    var isPaused = false
    let onSettings: () -> Void
    /// Opens the Trial after this one.
    var onNextTrial: (() -> Void)?
    let onExit: () -> Void

    private enum Cover {
        case pause, rules
    }

    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.interfaceScale) private var scale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(StorageKey.matches) private var matches = 0
    @AppStorage(StorageKey.wins) private var wins = 0
    @State private var cover: Cover?
    @State private var hasBegun = false
    @State private var showsResult = false
    @State private var replay: MatchReplay?
    @State private var ending: MatchEnding?
    @State private var isReplaying = false
    @State private var gain: Gain?
    @State private var casting: Casting?
    @State private var undone = 0
    /// Whether the result has had its entrance. After a replay it is simply there again.
    @State private var hasPresented = false
    /// Explains why a tapped skill can't be used.
    @State private var notice: LocalizedStringResource?
    /// The skill whose seal was held, to read what it does.
    @State private var explained: Skill?
    /// Whether the computer has been at it long enough to say so.
    @State private var isThinkingLong = false

    var body: some View {
        layers
            .onAppear(perform: appear)
            .onDisappear(perform: disappear)
            // Room for the scores above and the seals below.
            .onChange(of: isShort ? 140 : 190 * max(1, scale), initial: true) { _, height in
                stage.controlsHeight = height
            }
            .onChange(of: isCovered, initial: true) {
                model.isPaused = isCovered
                if isCovered { Feedback.shared.stop(.hurry) }
            }
            .onChange(of: hidesBoard, initial: true) { stage.isCovered = hidesBoard }
            .onChange(of: rests, initial: true) { stage.isResting = rests }
            // The menus share the stage, and must find it awake.
            .onDisappear { if stage.isHero { stage.isResting = false } }
            .onChange(of: cover) { AccessibilityNotification.ScreenChanged().post() }
            .onChange(of: showsResult) { AccessibilityNotification.ScreenChanged().post() }
            .onChange(of: model.board, initial: true) {
                notice = nil
                explained = nil
                stage.show(model.board, acceptsMoves: !model.isComputerTurn && !model.board.isFinished)
            }
            .onChange(of: model.selectedSkill) {
                let skill = model.selectedSkill
                stage.selectedSkill = skill
                stage.showTargets(
                    skill.map(model.board.targets) ?? [],
                    small: skill?.affectsBox == true || skill == .wall)
            }
            .task(id: model.board.isFinished) { await presentResult() }
            .task(id: isReplaying) { await playReplay() }
            .task(id: model.clock?.end) { await hurry() }
            .task(id: model.isComputerTurn) {
                isThinkingLong = false
                guard model.isComputerTurn else { return }
                try? await Task.sleep(for: .seconds(1.4))
                if !Task.isCancelled { isThinkingLong = true }
            }
            .task(id: casting) {
                guard casting != nil else { return }
                try? await Task.sleep(for: .seconds(Beat.plateShown.end))
                if !Task.isCancelled { casting = nil }
            }
            .task(id: notice) {
                guard notice != nil else { return }
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { notice = nil }
            }
            .task(id: explained) {
                guard explained != nil else { return }
                try? await Task.sleep(for: .seconds(4))
                if !Task.isCancelled { explained = nil }
            }
    }

    // MARK: - Layout

    /// From back to front.
    private var layers: some View {
        ZStack {
            if !showsResult {
                hud
                    .opacity(isIntroducing ? 0 : 1)
                    .accessibilityHidden(hidesBoard)
                    .transition(.opacity)
            }
            if let gain {
                GainView(gain: gain, stage: stage) { self.gain = nil }
                    .id(gain.id)
            }
            if isIntroducing {
                MatchIntroView(model: model, onEnd: begin)
                    .transition(.opacity)
            }
            if isReplaying {
                Button("Skip", action: endReplay)
                    .buttonStyle(QuietButtonStyle())
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    .transition(.opacity)
            } else if showsResult, let winner = model.board.winner, let ending {
                ResultView(
                    model: model, winner: winner, ending: ending, performs: !hasPresented,
                    onReplay: replay == nil ? nil : { isReplaying = true },
                    onNextTrial: onNextTrial == nil ? nil : { openNextTrial() },
                    onRematch: rematch, onExit: leave)
                    .transition(.opacity)
            }
            covers
        }
        .animation(.easeOut(duration: 0.4), value: isIntroducing)
        .animation(.easeOut(duration: 0.4), value: showsResult)
        .animation(.easeOut(duration: 0.3), value: isReplaying)
        .animation(.easeOut(duration: 0.25), value: cover)
        .animation(.easeOut(duration: 0.25), value: model.isWaitingToResume)
    }

    private var isShort: Bool { verticalSizeClass == .compact }
    private var isFrenzy: Bool { model.options.turnLimit != nil }
    private var isIntroducing: Bool { !hasBegun && model.board.dots.isEmpty }
    private var isCovered: Bool { isPaused || cover != nil }
    /// Whether the board lies still and dim behind a few words.
    private var rests: Bool { cover != nil || model.isWaitingToResume }
    /// Whether assistive technology should skip the board, which lies outside this view.
    private var hidesBoard: Bool {
        isIntroducing || isCovered || model.isWaitingToResume || showsResult || isReplaying
    }

    private var hud: some View {
        VStack(spacing: 0) {
            ScoreView(
                target: model.options.target,
                scores: [.black: model.board.score(for: .black), .red: model.board.score(for: .red)],
                names: [.black: model.name(of: .black), .red: model.name(of: .red)],
                current: model.board.isFinished ? nil : model.board.current,
                clock: model.clock, limit: model.options.turnLimit, delay: impactDelay,
                souls: model.lastImpact?.stones ?? 1,
                missed: model.lastTurnWasMissed ? model.board.current.opponent : nil)
                .padding(.horizontal, 24)
                .allowsHitTesting(false)
            Spacer(minLength: 0)
            if !model.board.isFinished {
                controls.transition(.opacity)
            }
        }
        .padding(.top, 6)
        .padding(.bottom, isShort ? 4 : 12)
        .frame(maxWidth: 640 * max(1, scale))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The field's own haze lies behind the scores, unless the player wants solid ground there.
        .scrim(.top, height: reduceTransparency ? (isShort ? 150 : 230 * max(1, scale)) : 0)
        .scrim(.bottom, height: isShort ? 170 : (explained == nil ? 270 : 500) * max(1, scale))
        .background { MatchPointEdge(players: pressed, delay: lastSoul) }
        .background {
            if isFrenzy {
                TurnHeat(clock: model.clock, color: Theme.color(for: model.board.current))
            }
        }
        .accessibilityAction(.escape) { model.select(nil) }
        .animation(.easeOut(duration: 0.25), value: explained)
        .animation(.easeOut(duration: 0.25), value: model.board.isFinished)
    }

    private var controls: some View {
        VStack(spacing: 18) {
            ZStack {
                if let explained {
                    SkillNote(skill: explained).transition(.opacity)
                } else if let casting, notice == nil {
                    SkillPlate(casting: casting).id(casting.start)
                } else {
                    StatusLine(text: status).transition(.opacity)
                }
            }
            // Clear of the button for taking a move back.
            .padding(.horizontal, 64)
            .frame(maxWidth: .infinity, minHeight: 48, alignment: .bottom)
            .overlay(alignment: .bottomTrailing) {
                if canEverUndo {
                    IconButton(title: "Take back your last turn", systemImage: "arrow.uturn.backward") {
                        model.undo()
                        withAnimation(.easeOut(duration: 0.4)) { undone += 1 }
                    }
                    .rotationEffect(.degrees(reduceMotion ? 0 : -360 * Double(undone)))
                    .disabled(!model.canUndo)
                    .padding(.trailing, 14)
                }
            }
            HStack(alignment: .top, spacing: 0) {
                IconButton(title: "Pause", systemImage: "pause") {
                    Feedback.shared.play(.tap)
                    cover = .pause
                }
                .padding(.top, (sealSize - 48) / 2)
                SkillBar(
                    board: model.board,
                    player: model.options.opponent == .computer ? .black : model.board.current,
                    isEnabled: !model.isComputerTurn && !model.board.isFinished,
                    selected: model.selectedSkill,
                    size: sealSize,
                    onTap: tap,
                    onHold: { explained = $0 })
                    .frame(maxWidth: .infinity)
                IconButton(title: "Show the whole field", systemImage: "viewfinder") { stage.showAllDots() }
                    .padding(.top, (sealSize - 48) / 2)
            }
            .padding(.horizontal, 14)
        }
    }

    @ViewBuilder private var covers: some View {
        switch cover {
        case .pause:
            PauseView(
                isUnderway: model.isUnderway,
                onResume: {
                    Feedback.shared.play(.back)
                    cover = nil
                },
                onRules: {
                    Feedback.shared.play(.tap)
                    cover = .rules
                },
                onSettings: onSettings, onLeave: leave)
                .transition(.opacity)
        case .rules:
            RulesView(onClose: {
                Feedback.shared.play(.back)
                cover = .pause
            })
            .background { Theme.void.opacity(reduceTransparency ? 1 : 0.94).ignoresSafeArea() }
            .transition(.opacity)
        case nil:
            if model.isWaitingToResume {
                ReturnView(
                    onResume: {
                        Feedback.shared.play(.confirm)
                        model.resume()
                    },
                    onLeave: leave)
                .transition(.opacity)
            }
        }
    }

    private var sealSize: CGFloat { (isShort ? 54 : 68) * scale }

    /// Taking a move back is for Practice only.
    private var canEverUndo: Bool {
        model.options.opponent == .computer && model.options.trial == nil && !isFrenzy
    }

    /// Nil when the board and the scores already say it all.
    private var status: LocalizedStringKey? {
        if let selectedSkill = model.selectedSkill { return selectedSkill.prompt }
        if let notice { return "\(Text(notice))" }
        if model.lastTurnWasMissed {
            if model.options.opponent == .computer, model.board.current == .black {
                return "Time ran out. Your move"
            }
            return "Time ran out. \(model.name(of: model.board.current)) to move"
        }
        if model.isComputerTurn {
            let name = model.name(of: .red)
            if let skill = model.recentSkill { return "\(name) used \(Text(skill.title))" }
            return isThinkingLong ? "\(name) is thinking…" : nil
        }
        if model.board.dotsLeft > 1 { return "Send 2 fighters" }
        if model.board.placedThisTurn { return "1 more fighter" }
        if model.recentSkill != nil { return "Now send your fighter" }
        if model.board.dots.isEmpty {
            if model.options.opponent == .computer { return "Tap a square to begin" }
            return "The \(model.name(of: model.board.current)) begins. Tap a square"
        }
        return nil
    }

    // MARK: - Actions

    private func appear() {
        // Those who are about to fight are on stage until the match begins.
        stage.isHero = isIntroducing
        stage.mood = model.options.trial?.mood ?? .standard
        stage.onPlace = { model.place(at: $0) }
        stage.onTarget = { model.useSelectedSkill(at: $0) }
        stage.onSkill = { model.use($0, at: $1) }
        stage.names = BoardNames(
            black: model.name(of: .black), red: model.name(of: .red),
            viewer: model.options.opponent == .computer ? .black : nil)
        model.onEvent = handle
        // Coming back to a finished match, there is nothing to wait for.
        showsResult = model.board.isFinished
        if !isIntroducing { begin() }
    }

    private func disappear() {
        model.stop()
        // The stage outlives the match. When the next Trial follows, its view is already
        // here and has set this for itself.
        if stage.isHero { stage.isCovered = false }
    }

    private func begin() {
        guard !hasBegun else { return }
        hasBegun = true
        model.start(after: .seconds(stage.open()))
    }

    private func rematch() {
        Feedback.shared.play(.confirm)
        gain = nil
        casting = nil
        hasPresented = false
        model.restart()
    }

    private func openNextTrial() {
        Feedback.shared.play(.confirm)
        onNextTrial?()
    }

    private func leave() {
        Feedback.shared.play(.back)
        onExit()
    }

    private func tap(_ skill: Skill) {
        notice = nil
        explained = nil
        let wasSelected = model.selectedSkill == skill
        model.select(nil)
        if wasSelected {
            Feedback.shared.play(.back)
            return
        }
        switch model.board.status(of: skill) {
        case .ready where skill.needsTarget:
            model.select(skill)
            Feedback.shared.play(.tap)
        case .ready: model.use(skill)
        case .cooling(let movesLeft): refuse("Ready in ^[\(movesLeft) move](inflect: true)")
        case .usedThisTurn: refuse("1 skill per turn. Send your fighter")
        case .noTarget: refuse(skill.noTargetReason)
        }
    }

    private func refuse(_ reason: LocalizedStringResource) {
        notice = reason
        // The words appear far from the seal, where VoiceOver wouldn't notice them.
        AccessibilityNotification.Announcement(AttributedString(localized: reason)).post()
        Feedback.shared.play(.denied)
    }

    // MARK: - Moments

    /// Who needs one more point. With a target of 1 that says nothing.
    private var pressed: Set<Player> {
        guard model.options.target > 1 else { return [] }
        return Set([Player.black, .red].filter(model.isMatchPoint))
    }

    /// When the last soul of the latest capture has reached the score.
    private var lastSoul: Double {
        guard let impact = model.lastImpact else { return 0 }
        return impactDelay + (reduceMotion ? 0 : SoulFlight.hits(souls: impact.stones).last ?? 0)
    }

    /// How long after the move the captured ground gives way. Without a capture, a skill
    /// changes the score with its blow.
    private var impactDelay: Double {
        model.lastImpact.map { BoardTiming.capture(stones: $0.stones, isPlaced: model.recentSkill == nil).hit }
            ?? (model.recentSkill == nil ? 0 : BoardTiming.cast)
    }

    /// Gives the winning capture its moment before the result covers it.
    private func presentResult() async {
        guard model.board.isFinished else {
            showsResult = false
            replay = nil
            return
        }
        if !showsResult {
            try? await Task.sleep(for: .seconds(1.6 + (model.recentSkill == nil ? 0 : BoardTiming.cast)))
            guard !Task.isCancelled else { return }
        }
        replay = MatchReplay(winningLoopOf: model.record)
        ending = MatchEnding(board: model.board, record: model.record)
        showsResult = true
    }

    private func playReplay() async {
        guard isReplaying, let replay else { return }
        let winner = model.board.winner
        stage.show(replay.start, acceptsMoves: false)
        for step in replay {
            try? await Task.sleep(for: step.pause)
            guard !Task.isCancelled else { return }
            stage.show(step.board, acceptsMoves: false)
            if step.isKey { Feedback.shared.play(winner == .black ? .placeBlack : .placeRed) }
        }
        try? await Task.sleep(for: .seconds(1.6))
        if !Task.isCancelled { endReplay() }
    }

    private func endReplay() {
        stage.show(model.board, acceptsMoves: false)
        hasPresented = true
        isReplaying = false
    }

    /// Sounds the last second of a turn.
    private func hurry() async {
        guard let clock = model.clock, let end = clock.end, clock.timeLeft > .seconds(1) else { return }
        try? await Task.sleep(until: end.advanced(by: .seconds(-1)), clock: .continuous)
        if !Task.isCancelled { Feedback.shared.play(.hurry) }
    }

    private func isLoss(for winner: Player) -> Bool {
        model.options.opponent == .computer && winner == .red
    }

    private func handle(_ event: GameModel.Event) {
        let feedback = Feedback.shared
        switch event {
        case .placed(let player):
            feedback.play(player == .black ? .placeBlack : .placeRed)
        case .usedSkill(let skill, let target):
            feedback.play(skill)
            stage.use(skill, by: model.board.current, at: target)
            let isOther = model.options.opponent == .computer && model.board.current == .red
            casting = Casting(
                skill: skill, player: model.board.current, name: isOther ? model.name(of: .red) : nil, start: .now)
        case .missedTurn: feedback.play(.timeout)
        case .freed: feedback.play(.freed)
        case .undone: feedback.play(.undo)
        case .captured(let player):
            if let impact = model.lastImpact {
                feedback.play(impact, isLoss: isLoss(for: player), isPlaced: model.recentSkill == nil)
                gain = Gain(impact, delay: impactDelay)
            }
        case .won(let player):
            feedback.playEnd(
                model.lastImpact, isLoss: isLoss(for: player), isPlaced: model.recentSkill == nil)
            gain = model.lastImpact.flatMap { Gain($0, delay: impactDelay) }
            if model.options.opponent == .computer {
                matches += 1
                if player == .black { wins += 1 }
            }
        }
    }
}

#Preview {
    GameView(model: GameModel(options: MatchOptions()), stage: BoardStage(), onSettings: {}, onExit: {})
}
