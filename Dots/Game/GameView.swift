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
        case pause, rules, night
    }

    @Environment(\.interfaceScale) private var scale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(StorageKey.showThreats) private var showsThreats = true
    @AppStorage(StorageKey.battleSpeed) private var speed = BattleSpeed.full
    @AppStorage(StorageKey.matches) private var matches = 0
    @AppStorage(StorageKey.wins) private var wins = 0
    @State private var cover: Cover?
    @State private var hasBegun = false
    @State private var hasAnnounced = false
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
    /// Whether the player has tapped the winning moment away.
    @State private var isSkipping = false
    /// The screen, and what the interface covers of it: its edges, in points of the window.
    @State private var screen = CGRect.zero
    @State private var free = Edges()

    /// Nil where nothing covers the screen, or where it isn't laid out yet.
    private struct Edges: Equatable {
        var top: Double?, left: Double?, bottom: Double?, right: Double?
    }

    var body: some View {
        timed
            .onAppear(perform: appear)
            .onDisappear(perform: disappear)
    }

    // MARK: - Connections

    /// What goes away or comes by itself after a while.
    private var timed: some View {
        stageConnected
            .task(id: Finish(isOver: model.board.isFinished, isSkipped: isSkipping)) { await presentResult() }
            .task(id: isReplaying) { await playReplay() }
            .task(id: model.clock?.end) { await hurry() }
            .task(id: model.isComputerTurn) { await watchThinking() }
            .task(id: casting) {
                if casting != nil, await rest(Beat.plateShown.end) { casting = nil }
            }
            .task(id: notice) {
                if notice != nil, await rest(2.2) { notice = nil }
            }
            .task(id: explained) {
                if explained != nil, await rest(4) { explained = nil }
            }
    }

    /// Returns false if something else has come up meanwhile.
    private func rest(_ seconds: Double) async -> Bool {
        try? await Task.sleep(for: .seconds(seconds))
        return !Task.isCancelled
    }

    private func watchThinking() async {
        isThinkingLong = false
        if model.isComputerTurn, await rest(1.4) { isThinkingLong = true }
    }

    /// Shows the match on the stage.
    private var stageConnected: some View {
        settingsConnected
            .onChange(of: model.board, initial: true) { old, new in
                show(new)
                // Here and not with the events, of which one move can send two.
                if old != new { soundFallen() }
            }
            .onChange(of: model.selectedSkill) { showTargets() }
            .onChange(of: stage.pressedSquare) {
                if stage.pressedSquare != nil { Feedback.shared.play(.aim) }
            }
            .onChange(of: hidesBoard, initial: true) { stage.isCovered = hidesBoard }
            .onChange(of: rests, initial: true) { stage.isResting = rests }
            // The menus share the stage, and must find it awake.
            .onDisappear { if stage.isHero { stage.isResting = false } }
    }

    private func show(_ board: Board) {
        notice = nil
        explained = nil
        stage.show(board, acceptsMoves: !model.isComputerTurn && !board.isFinished)
    }

    private func showTargets() {
        let skill = model.selectedSkill
        stage.selectedSkill = skill
        stage.showTargets(
            skill.map(model.board.targets) ?? [], small: skill?.affectsBox == true || skill == .wall)
    }

    private var settingsConnected: some View {
        layers
            .background {
                // Measured inside, because outside of it there is only the safe area.
                Color.clear
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { screen = $0 }
                    .ignoresSafeArea()
            }
            // The whole field fits between the scores and the seals.
            .onChange(of: insets) { if let insets { stage.insets = insets } }
            .onChange(of: showsThreats, initial: true) { stage.showsThreats = showsThreats }
            .onChange(of: speed, initial: true) {
                // Against the clock the camera mustn't look at a ring and move squares under a finger.
                stage.isSwift = speed == .swift || isFrenzy
                model.isSwift = speed == .swift
            }
            .onChange(of: isCovered, initial: true) {
                model.isPaused = isCovered
                if isCovered { Feedback.shared.stop(.hurry) }
            }
            .onChange(of: cover) { AccessibilityNotification.ScreenChanged().post() }
            .onChange(of: showsResult) { AccessibilityNotification.ScreenChanged().post() }
    }

    // MARK: - Layout

    /// From back to front.
    private var layers: some View {
        ZStack {
            if !showsResult {
                hud
                    .opacity(isIntroducing || isAnnouncing ? 0 : 1)
                    .accessibilityHidden(hidesBoard)
                    .transition(.opacity)
            }
            moments
            introduction
            outcome
            covers
        }
        .animation(.easeOut(duration: 0.4), value: isIntroducing)
        .animation(.easeOut(duration: 0.3), value: isAnnouncing)
        .animation(.easeOut(duration: 0.4), value: showsResult)
        .animation(.easeOut(duration: 0.3), value: isReplaying)
        .animation(.easeOut(duration: 0.25), value: cover)
        .animation(.easeOut(duration: 0.25), value: model.isWaitingToResume)
    }

    /// What hangs over a square of the field for a moment.
    @ViewBuilder private var moments: some View {
        if let gain {
            GainView(gain: gain, stage: stage) { self.gain = nil }
                .id(gain.id)
        }
        if !model.board.isFinished {
            PressPreview(model: model, stage: stage)
        } else if !showsResult, !isReplaying {
            // Nobody has to wait for the result.
            Color.clear.contentShape(.rect).ignoresSafeArea()
                .onTapGesture { isSkipping = true }
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var introduction: some View {
        if isIntroducing {
            MatchIntroView(model: model, onEnd: begin)
                .transition(.opacity)
        } else if isAnnouncing {
            // The board is already there and takes touches, so the words only pass by.
            MatchIntroView(model: model, onEnd: { hasAnnounced = true })
                .allowsHitTesting(false)
                .transition(.opacity)
        }
    }

    @ViewBuilder private var outcome: some View {
        if isReplaying {
            Button("Skip", action: endReplay)
                .buttonStyle(QuietButtonStyle())
                .padding(.bottom, 24)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .transition(.opacity)
        } else if showsResult, let winner = model.board.winner, let ending {
            ResultView(
                model: model, winner: winner, ending: ending, performs: !hasPresented && !isSkipping,
                onReplay: replay == nil ? nil : { isReplaying = true },
                onNextTrial: onNextTrial == nil ? nil : { openNextTrial() },
                onRematch: rematch, onExit: leave)
                .transition(.opacity)
        }
    }

    private var isFrenzy: Bool { model.options.turnLimit != nil }
    private var isIntroducing: Bool { !hasBegun && isFresh && !model.options.night }
    /// In the Night the camera has just come down from the road, and nobody faces off first.
    private var isAnnouncing: Bool { model.options.night && isFresh && !hasAnnounced }
    /// Whether nobody has been sent yet. Some may stand there from the start.
    private var isFresh: Bool { model.record.actions.isEmpty }
    private var isCovered: Bool { isPaused || cover != nil }
    /// Whether the board lies still and dim behind a few words.
    private var rests: Bool { cover != nil || model.isWaitingToResume }
    /// Whether assistive technology should skip the board, which lies outside this view.
    private var hidesBoard: Bool {
        isIntroducing || isCovered || model.isWaitingToResume || showsResult || isReplaying
    }

    private var hud: some View {
        GeometryReader { proxy in
            let layout = MenuLayout(size: proxy.size)
            if layout.isWide { besideField } else { aroundField }
        }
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

    /// The scores above the field and everything for the thumbs below it.
    private var aroundField: some View {
        VStack(spacing: 0) {
            scores(only: nil)
                .padding(.horizontal, 20)
                .onGeometryChange(for: Double.self) { $0.frame(in: .global).maxY } action: {
                    free = Edges(top: $0, bottom: free.bottom)
                }
            Spacer(minLength: 0)
            if !model.board.isFinished {
                VStack(spacing: 6) {
                    words
                        // Longer words grow upwards, over the field.
                        .frame(height: 40, alignment: .bottom)
                        .padding(.horizontal, hasNight ? 72 : 20)
                        .frame(maxWidth: .infinity)
                        .overlay(alignment: .bottomLeading) { nightButton }
                    HStack(alignment: .top, spacing: 0) {
                        pauseButton.padding(.top, (sealSize - 48) / 2)
                        seals(isUpright: false).frame(maxWidth: .infinity)
                        // Keeps the seals in the middle where nothing can be taken back.
                        undoButton.frame(minWidth: 48).padding(.top, (sealSize - 48) / 2)
                    }
                }
                .padding(.horizontal, 14)
                .onGeometryChange(for: Double.self) { $0.frame(in: .global).minY } action: { free.bottom = $0 }
                .transition(.opacity)
            }
        }
        .padding(.vertical, 2)
        .frame(maxWidth: 640 * max(1, scale))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The field's own haze lies behind the scores, unless the player wants solid ground there.
        .scrim(.top, height: reduceTransparency ? 150 * max(1, scale) : 0)
        .scrim(.bottom, height: (explained == nil ? 200 : 460) * max(1, scale))
    }

    /// On a wide screen height is scarce, so everything stands left and right of the field.
    private var besideField: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 20) {
                scores(only: .black)
                Spacer(minLength: 0)
                if !model.board.isFinished {
                    words.frame(maxWidth: .infinity)
                    HStack(spacing: 8) {
                        pauseButton
                        undoButton
                        nightButton
                    }
                }
            }
            .frame(width: 180 * scale)
            .onGeometryChange(for: Double.self) { $0.frame(in: .global).maxX } action: {
                free = Edges(left: $0, right: free.right)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 20) {
                scores(only: .red)
                Spacer(minLength: 0)
                if !model.board.isFinished { seals(isUpright: true) }
            }
            .frame(width: 180 * scale, alignment: .trailing)
            .onGeometryChange(for: Double.self) { $0.frame(in: .global).minX } action: { free.right = $0 }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 16)
        .environment(\.layoutDirection, .leftToRight)
    }

    private func scores(only player: Player?) -> some View {
        ScoreView(
            target: model.options.target,
            scores: [.black: model.board.score(for: .black), .red: model.board.score(for: .red)],
            names: [.black: model.name(of: .black), .red: model.name(of: .red)],
            current: model.board.isFinished ? nil : model.board.current,
            clock: model.clock, limit: model.options.turnLimit, delay: impactDelay,
            souls: model.lastImpact?.stones ?? 1,
            missed: model.lastTurnWasMissed ? model.board.current.opponent : nil,
            held: [.black: model.board.heldFallen(by: .black).count, .red: model.board.heldFallen(by: .red).count],
            racing: model.board.colossus.isEmpty ? [.black, .red] : [.red],
            only: player)
            .allowsHitTesting(false)
    }

    private var words: some View {
        ZStack(alignment: .bottom) {
            if let explained {
                SkillNote(skill: explained, oath: model.board.oaths[seatedPlayer]?.first { $0.skill == explained })
                    .transition(.opacity)
            } else if let casting, notice == nil {
                SkillPlate(casting: casting).id(casting.start)
            } else {
                StatusLine(text: status)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
            }
        }
    }

    private var pauseButton: some View {
        IconButton(title: "Pause", systemImage: "pause") {
            Feedback.shared.play(.tap)
            cover = .pause
        }
    }

    @ViewBuilder private var undoButton: some View {
        if model.offersUndo {
            IconButton(title: "Take back", systemImage: "arrow.uturn.backward") {
                model.undo()
                withAnimation(.easeOut(duration: 0.4)) { undone += 1 }
            }
            .rotationEffect(.degrees(reduceMotion ? 0 : -360 * Double(undone)))
            .disabled(!model.canUndo)
            .accessibilityHint(model.options.night ? "Once in a battle" : "Your skill, or your last turn")
        }
    }

    /// The banners still standing. It opens the oaths of both sides.
    @ViewBuilder private var nightButton: some View {
        if hasNight {
            Button {
                Feedback.shared.play(.tap)
                cover = .night
            } label: {
                Group {
                    if model.options.night {
                        BannerRow(standing: model.options.banners, height: 19 * scale)
                    } else {
                        Image(systemName: "link").foregroundStyle(Theme.corona)
                    }
                }
                .frame(minWidth: 48, minHeight: 44)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(model.options.night ? "The Night" : "Oaths")
            .accessibilityValue(model.options.night ? Text("^[\(model.options.banners) banner](inflect: true) standing") : Text(verbatim: ""))
            .accessibilityHint("Shows the oaths of this battle")
        }
    }

    private func seals(isUpright: Bool) -> some View {
        SkillBar(
            board: model.board,
            player: seatedPlayer,
            isEnabled: !model.isComputerTurn && !model.board.isFinished,
            selected: model.selectedSkill,
            size: sealSize,
            isUpright: isUpright,
            onTap: tap,
            onHold: { explained = $0 })
    }

    @ViewBuilder private var covers: some View {
        switch cover {
        case .pause:
            PauseView(
                isUnderway: model.isUnderway, isNight: model.options.night,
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
        case .night:
            NightNote(model: model) {
                Feedback.shared.play(.back)
                cover = nil
            }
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

    private var sealSize: CGFloat { 68 * scale }

    /// Whose skills lie at hand.
    private var seatedPlayer: Player { model.options.opponent == .computer ? .black : model.board.current }

    /// Whether there are banners or oaths to read about.
    private var hasNight: Bool { model.options.night || model.board.oaths.values.contains { !$0.isEmpty } }

    /// What the interface covers, once all of it has been laid out.
    private var insets: ScreenInsets? {
        guard screen.width > 0 else { return nil }
        if let top = free.top, let bottom = free.bottom, bottom > top {
            return ScreenInsets(top: top - screen.minY, left: 0, bottom: screen.maxY - bottom, right: 0)
        }
        if let left = free.left, let right = free.right, right > left {
            return ScreenInsets(top: 12, left: left - screen.minX, bottom: 12, right: screen.maxX - right)
        }
        return nil
    }

    /// Nil when the board and the scores already say it all.
    private var status: LocalizedStringKey? {
        if let notice { return "\(Text(notice))" }
        if let selectedSkill = model.selectedSkill {
            // Only an oath lets the player choose for Clone.
            return selectedSkill == .clone ? "Choose one of your free fighters" : selectedSkill.prompt
        }
        if model.lastTurnWasMissed {
            if model.options.opponent == .computer, model.board.current == .black {
                return "Time ran out. Your move"
            }
            return "Time ran out. \(subject(model.board.current)) to move"
        }
        if model.isComputerTurn {
            let name = subject(.red)
            if let skill = model.recentSkill { return "\(name) used \(Text(skill.title))" }
            return isThinkingLong ? "\(name) is thinking…" : nil
        }
        if model.board.dotsLeft > 1 { return "Send \(model.board.dotsLeft) fighters" }
        if model.board.placedThisTurn { return "1 more fighter" }
        if model.recentSkill != nil { return "Now send your fighter" }
        if isFresh {
            if model.options.opponent == .computer { return "Tap a square to begin" }
            return "The \(model.name(of: model.board.current)) begins. Tap a square"
        }
        return nil
    }

    // MARK: - Actions

    private func appear() {
        // Those who are about to fight are on stage until the match begins.
        stage.isHero = isIntroducing
        stage.mood = model.options.mood
        stage.onPlace = { model.place(at: $0) }
        stage.onTarget = { model.useSelectedSkill(at: $0) }
        stage.onSkill = { model.use($0, at: $1) }
        stage.onMiss = miss
        stage.names = BoardNames(
            black: model.name(of: .black), red: model.name(of: .red),
            viewer: model.options.opponent == .computer ? .black : nil,
            ownFallen: model.options.ownFallen)
        model.onEvent = handle
        // Coming back to a finished match, there is nothing to wait for.
        showsResult = model.board.isFinished
        if !isIntroducing { begin() }
    }

    private func disappear() {
        model.stop()
        // The stage outlives the match. When the next Trial follows, its view is already
        // here and has set everything for itself. In the menus no tap reaches the board.
        if stage.isHero { stage.isCovered = false }
    }

    private func begin() {
        guard !hasBegun else { return }
        hasBegun = true
        // The other side waits until its name has been read.
        model.start(after: .seconds(max(stage.open(), isAnnouncing ? MatchIntroView.length : 0)))
    }

    private func rematch() {
        Feedback.shared.play(.confirm)
        gain = nil
        casting = nil
        hasPresented = false
        isSkipping = false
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
        guard !model.board.isFinished else { return }
        // Answers as the board does.
        guard !model.isComputerTurn else { return refuse(MissedTap.waiting.words(opponent: opponent)) }
        notice = nil
        explained = nil
        let wasSelected = model.selectedSkill == skill
        model.select(nil)
        if wasSelected {
            Feedback.shared.play(.back)
            return
        }
        switch model.board.status(of: skill) {
        case .ready where model.board.needsTarget(skill):
            model.select(skill)
            Feedback.shared.play(.tap)
        case .ready: model.use(skill)
        case .cooling(let movesLeft): refuse("Ready in ^[\(movesLeft) move](inflect: true)")
        case .usedThisTurn: refuse("One skill a turn. Send your fighter")
        case .noTarget: refuse(skill.noTargetReason)
        }
    }

    /// Says why a tap sent nobody.
    private func miss(_ point: Point?) {
        let miss = MissedTap(
            at: point, on: model.board, isWaiting: model.isComputerTurn, isChoosingTarget: model.selectedSkill != nil)
        if let miss { refuse(miss.words(opponent: opponent)) }
    }

    /// A side at the start of a sentence. Only a lord goes without an article.
    private func subject(_ player: Player) -> String {
        if player == .red, let lord = model.options.trial?.keeper { return lord }
        if player == .red, model.options.opponent == .computer, !model.options.night {
            return String(localized: "The computer")
        }
        return String(localized: "The \(model.name(of: player))")
    }

    /// The one who isn't at the screen, in the middle of a sentence.
    private var opponent: String {
        model.options.trial?.keeper
            ?? (model.options.night ? String(localized: "the Brood") : String(localized: "the computer"))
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
        return impactDelay + (reduceMotion || impact.stones == 0 ? 0 : SoulFlight.hits(souls: impact.stones).last ?? 0)
    }

    /// How long after the move the captured ground gives way. Without a capture, a skill
    /// changes the score with its blow.
    private var impactDelay: Double {
        model.lastImpact.map { BoardTiming.capture(stones: $0.stones, isPlaced: model.recentSkill == nil).hit }
            ?? (model.recentSkill == nil ? 0 : BoardTiming.cast)
    }

    private struct Finish: Equatable {
        let isOver: Bool
        let isSkipped: Bool
    }

    /// Gives the winning capture its moment before the result comes in below it.
    private func presentResult() async {
        guard model.board.isFinished else {
            showsResult = false
            replay = nil
            return
        }
        if !showsResult, !isSkipping {
            let pause = model.lastImpact == nil ? ResultBeat.quietPause : ResultBeat.pause
            try? await Task.sleep(for: .seconds(impactDelay + pause))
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

    /// A ring round one of the fallen wakes him as the ground gives way. When it opens, the stone has him back.
    private func soundFallen() {
        if !model.lostFallen.isEmpty { Feedback.shared.play(.fallenLost, after: impactDelay) }
        if model.lastImpact?.fallen.isEmpty == false { Feedback.shared.play(.fallenHeld, after: impactDelay) }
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
        case .undone:
            feedback.play(.undo)
            stage.takeBack()
        case .captured(let player):
            if let impact = model.lastImpact {
                feedback.play(impact, isLoss: isLoss(for: player), isPlaced: model.recentSkill == nil)
                gain = Gain(impact, delay: impactDelay)
            }
        case .won(let player):
            let isFull = model.board.ending == .fullField
            // Without a capture, only the last fighter's landing is left to hear.
            if model.lastImpact == nil, isFull, let mover = model.board.lastMove.flatMap(model.board.dot) {
                feedback.play(mover == .black ? .placeBlack : .placeRed)
            }
            feedback.playEnd(
                model.lastImpact, isLoss: isLoss(for: player), isPlaced: model.recentSkill == nil, isFullField: isFull)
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
