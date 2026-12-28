import Accessibility
import SwiftUI

/// "First Light": the first match, taught by playing it. Draws over the board, which
/// another view shows.
struct FirstMatchView: View {
    /// Where the player goes from here.
    enum Next {
        case night, home
    }

    let stage: BoardStage
    /// Whether something outside the match is in front, or the app is in the background.
    var isPaused = false
    let onDone: (Next) -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.interfaceScale) private var scale
    @Environment(\.isShortInterface) private var isShortInterface
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(StorageKey.seenRules) private var hasSeenRules = false
    @State private var match = FirstMatch()
    /// Whether the soldier and the brute have faced each other, and the camera is on its way down.
    @State private var hasBegun = false
    /// This view outlives the match by a moment while it fades, and must leave the menus' stage alone.
    @State private var hasLeft = false
    @State private var gain: Gain?
    /// The skill used last. Its name shows for as long as it performs.
    @State private var casting: Casting?
    @State private var souls = 1
    /// When the ground gives way in the latest capture, in seconds after the move.
    @State private var hit = 0.0
    /// The scores mean nothing before there is a point.
    @State private var showsScores = false
    /// How often a square was refused, so that VoiceOver hears each time what to do instead.
    @State private var refusals = 0
    /// The screen, and what the interface covers of it, in points of the window.
    @State private var screen = CGRect.zero
    @State private var scoresEnd = 0.0
    @State private var words = CGRect.zero
    @State private var isBesideField = false

    /// One wait: for the next thing the Brood does, or for a player who may be stuck.
    private struct Pause: Equatable {
        let match: FirstMatch
        let hasBegun: Bool
        let isPaused: Bool
    }

    /// What to say aloud, and again after every refusal.
    private struct Speech: Equatable {
        let step: FirstMatch.Step
        let needsLitSquare: Bool
        let refusals: Int
    }

    var body: some View {
        ZStack {
            // A touch ends the scene or the present wait. While the player has a choice, it is
            // for the board.
            Color.clear
                .contentShape(.rect)
                .onTapGesture { if hasBegun { moveOn() } else { open() } }
                .ignoresSafeArea()
                .allowsHitTesting(!hasBegun || match.pause != nil)
                .accessibilityHidden(true)
            FirstMatchGuide(stage: stage, match: match, isPaused: isPaused || !hasBegun)
                .opacity(hasBegun ? 1 : 0)
                // The two who faced each other stand there until halfway down.
                .animation(.easeOut(duration: 0.5).delay(0.8), value: hasBegun)
            if let gain {
                GainView(gain: gain, stage: stage) { self.gain = nil }
                    .id(gain.id)
            }
            GeometryReader { proxy in
                let isWide = MenuLayout(size: proxy.size).isWide
                VStack(spacing: 0) {
                    scores
                        .onGeometryChange(for: Double.self) { $0.frame(in: .global).maxY } action: { scoresEnd = $0 }
                    Spacer(minLength: 0)
                    VStack(spacing: 18) {
                        sentence
                        if match.step == .finished {
                            ending.transition(.opacity)
                        } else {
                            controls.transition(.opacity)
                        }
                    }
                    .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { words = $0 }
                }
                .padding(.horizontal, 24)
                .padding(.top, 6)
                .padding(.bottom, 12)
                .frame(maxWidth: isWide ? 330 * max(1, scale) : 640 * max(1, scale))
                // A wide screen has more room beside the field than above and below it.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isWide ? .trailing : .center)
                .onChange(of: isWide, initial: true) { isBesideField = isWide }
            }
        }
        .background { MatchPointEdge(players: pressed, delay: lastSoul) }
        .background {
            // Measured inside, because outside of it there is only the safe area.
            Color.clear
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { screen = $0 }
                .ignoresSafeArea()
        }
        .animation(.easeOut(duration: 0.5), value: hasBegun)
        .animation(.easeOut(duration: 0.5), value: match.step)
        .animation(.easeOut(duration: 0.5), value: match.needsLight)
        .onAppear(perform: begin)
        // The whole field fits into what the words leave free.
        .onChange(of: insets) { if let insets, !hasLeft { stage.insets = insets } }
        .onChange(of: match, initial: true) { showBoard() }
        .onChange(of: hasBegun) { showBoard() }
        .task(id: hasBegun ? Speech(step: match.step, needsLitSquare: needsLitSquare, refusals: refusals) : nil) {
            await speak()
        }
        .task(id: Pause(match: match, hasBegun: hasBegun, isPaused: isPaused)) { await wait() }
        .accessibilityAction(.escape) { leave(for: .home) }
    }

    private var isShort: Bool { verticalSizeClass == .compact || isShortInterface }

    /// What the interface covers, once all of it has been laid out.
    private var insets: ScreenInsets? {
        guard screen.width > 0, words.width > 0, scoresEnd > 0 else { return nil }
        if isBesideField {
            return ScreenInsets(top: 12, left: 0, bottom: 12, right: screen.maxX - words.minX + 12)
        }
        return ScreenInsets(top: scoresEnd - screen.minY, left: 0, bottom: screen.maxY - words.minY, right: 0)
    }

    /// Who needs one more point.
    private var pressed: Set<Player> {
        Set([Player.black, .red].filter { match.board.score(for: $0) == match.board.target - 1 })
    }

    /// When the last soul of the latest capture has reached the score.
    private var lastSoul: Double { hit + (reduceMotion ? 0 : SoulFlight.hits(souls: souls).last ?? 0) }

    private var scores: some View {
        ScoreView(
            target: nil,
            scores: [.black: match.board.score(for: .black), .red: match.board.score(for: .red)],
            names: [.black: String(localized: "You"), .red: String(localized: "Brood")],
            // The story ends in the player's light.
            current: match.step == .finished ? .black : match.board.current,
            delay: hit, souls: souls)
            .opacity(showsScores ? 1 : 0)
            .animation(.easeOut(duration: 0.6), value: showsScores)
            .accessibilityHidden(!showsScores)
    }

    /// The first fighter was sent too close to the edge, or nobody has been sent for a while.
    private var needsLitSquare: Bool { match.step == .first && match.needsLight }

    private var currentSentence: LocalizedStringResource? {
        needsLitSquare ? "Choose a lit square." : match.step.sentence
    }

    private var sentence: some View {
        ZStack {
            if hasBegun, let sentence = currentSentence {
                Text(sentence)
                    .font(.display(26, relativeTo: .title2))
                    .foregroundStyle(Theme.bone)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .shade()
                    .frame(maxWidth: 340 * max(1, scale))
                    // A new sentence fades in over the old one instead of changing letter by letter.
                    // One that goes on over several steps stays.
                    .id(String(localized: sentence))
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.5).delay(lag)),
                        removal: .opacity.animation(.easeOut(duration: 0.25))))
            }
            if let casting { SkillPlate(casting: casting).id(casting.start) }
        }
        // Two lines fit, so that the field doesn't move from one sentence to the next.
        .frame(minHeight: (isShort ? 48 : 72) * scale, alignment: .bottom)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .allowsHitTesting(false)
    }

    /// The sentence waits until the monster before it has landed, or the ground has changed hands.
    private var lag: Double {
        switch match.step {
        case .join, .around, .close: BoardTiming.fall + 0.2
        case .captured: hit + 0.3
        default: 0
        }
    }

    /// The seal keeps its place while it's away, so the sentence never moves.
    private var controls: some View {
        SkillBar(
            board: match.board, player: .black,
            isEnabled: match.step == .skill || match.step == .target,
            selected: match.step == .target ? FirstMatch.skill : nil,
            size: (isShort ? 52 : 68) * scale, showsNames: !isShort,
            onTap: { _ in
                // It stays in sight after its use, but there is nothing left to pick up.
                guard match.step == .skill || match.step == .target else { return refuse() }
                Feedback.shared.play(.tap)
                match.toggleSkill()
            },
            onHold: { _ in })
            .shadow(color: Theme.corona.opacity(isSealCalling ? 0.7 : 0), radius: 18)
            .opacity(showsSeal ? 1 : 0)
            .disabled(!showsSeal)
            .accessibilityHidden(!showsSeal)
            .frame(maxWidth: .infinity)
            .overlay(alignment: .trailing) {
                Button("Skip") {
                    Feedback.shared.play(.back)
                    leave(for: .home)
                }
                .font(.ui(.callout))
                .boneText(0.85)
                .shade()
                .frame(minWidth: 56, minHeight: 48)
                .contentShape(.rect)
                .buttonStyle(.plain)
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .accessibilityHint("Leaves First Light. You can play it again from How to play.")
            }
    }

    private var showsSeal: Bool {
        switch match.step {
        case .skill, .target, .freed, .edge, .answer, .held: true
        default: false
        }
    }

    private var isSealCalling: Bool { match.step == .skill && match.needsLight }

    private var ending: some View {
        VStack(spacing: 8) {
            Button("Begin the Night") {
                Feedback.shared.play(.confirm)
                leave(for: .night)
            }
            .buttonStyle(BronzeButtonStyle())
            Button {
                Feedback.shared.play(.back)
                leave(for: .home)
            } label: {
                Text("Not now").frame(maxWidth: .infinity)
            }
            .buttonStyle(QuietButtonStyle())
        }
        .frame(maxWidth: 440)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    // MARK: - The board

    private func begin() {
        hasSeenRules = true
        // A soldier and a brute are on stage until the camera comes down.
        stage.isHero = true
        stage.names = BoardNames(black: "You", red: "Brood", viewer: .black)
        stage.onPlace = { point in
            guard let event = match.place(at: point) else { return refuse() }
            report(event)
        }
        stage.onTarget = { point in
            // The same tap means a soldier or the skill, whichever the player is holding.
            guard match.step == .target else { stage.onPlace?(point); return }
            guard let event = match.useSkill(at: point) else { return refuse() }
            report(event, at: point)
        }
        // VoiceOver can pick the skill and the monster in one go.
        stage.onSkill = { skill, point in
            guard skill == FirstMatch.skill else { return }
            if match.step == .skill { match.toggleSkill() }
            guard let event = match.useSkill(at: point) else { return refuse() }
            report(event, at: point)
        }
        stage.onMiss = { _ in refuse() }
    }

    /// Nobody can go there now. Heard as well as seen, and the way on lights up.
    private func refuse() {
        Feedback.shared.play(.denied)
        match.askForLight()
        refusals += 1
    }

    private func open() {
        guard !hasBegun, !hasLeft else { return }
        hasBegun = true
        stage.open()
    }

    private func showBoard() {
        guard !hasLeft else { return }
        stage.selectedSkill = match.step == .target ? FirstMatch.skill : nil
        // Until the skill is picked up, no soldier can be sent, so the board shouldn't promise one.
        stage.show(match.board, acceptsMoves: match.isPlayersMove && match.step != .skill)
        // Marks keep every other square closed, but the first soldier has many to
        // choose from. The guide points at one instead.
        stage.showTargets(match.step == .first ? [] : match.marks)
        // Night falls as the camera comes down.
        stage.mood = hasBegun ? .dawn(match.daylight) : FirstMatch.field.mood
    }

    /// The player has seen enough.
    private func moveOn() {
        guard !isPaused, !hasLeft, match.pause != nil else { return }
        report(match.advance())
    }

    private func wait() async {
        guard !isPaused, !hasLeft else { return }
        if !hasBegun {
            // There is nothing to hear yet.
            if !isVoiceOverOn { try? await Task.sleep(for: .seconds(1.6)) }
            guard !Task.isCancelled else { return }
            open()
        } else if let pause = match.pause {
            // Leaves time to hear what happened.
            try? await Task.sleep(for: isVoiceOverOn ? pause * 2 : pause)
            guard !Task.isCancelled, !hasLeft else { return }
            report(match.advance())
        } else if match.isPlayersMove, !match.needsLight {
            try? await Task.sleep(for: .seconds(7))
            guard !Task.isCancelled else { return }
            match.askForLight()
        }
    }

    /// `target` is where a skill was used.
    private func report(_ event: FirstMatch.Event?, at target: Point? = nil) {
        let feedback = Feedback.shared
        switch event {
        case .placed(let player):
            feedback.play(player == .black ? .placeBlack : .placeRed)
        case .used(let skill):
            perform(skill, at: target)
        case .captured(let impact, let skill):
            if let skill { perform(skill, at: target) }
            feedback.play(impact, isLoss: impact.player == .red, isPlaced: skill == nil)
            hit = BoardTiming.capture(stones: impact.stones, isPlaced: skill == nil).hit
            souls = impact.stones
            gain = Gain(impact, delay: hit)
            showsScores = true
        case nil:
            break
        }
    }

    /// Only the player has Devour, and only the Brood has Double.
    private func perform(_ skill: Skill, at target: Point?) {
        let player: Player = skill == FirstMatch.skill ? .black : .red
        stage.use(skill, by: player, at: target)
        Feedback.shared.play(skill)
        casting = Casting(
            skill: skill, player: player, name: player == .red ? String(localized: "Brood") : nil, start: .now)
    }

    /// Says the sentence aloud, and where the marks are. The board says what happened by itself.
    private func speak() async {
        guard isVoiceOverOn, hasBegun, let sentence = currentSentence else { return }
        // Said already.
        guard match.step != .answer, match.step != .held else { return }
        // The board speaks first.
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled, !hasLeft else { return }
        var words = String(localized: sentence)
        if needsLitSquare {
            // Light means nothing without sight, so name a square that will do.
            words += " For example, \(BoardSpeech.place(of: FirstMatch.suggestion, on: match.board.field))."
        } else if match.board.lastMove != nil, (1...3).contains(match.marks.count) {
            let places = match.marks
                .sorted()
                .map { BoardSpeech.place(of: $0, on: match.board.field) }
                .joined(separator: ", or ")
            words += " \(places)."
        }
        var announcement = AttributedString(words)
        announcement.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(announcement).post()
    }

    /// Hands the stage back as it was found. This can't wait for the view to disappear,
    /// because by then the next match has already set up the stage.
    private func leave(for next: Next) {
        hasLeft = true
        stage.showTargets([])
        stage.selectedSkill = nil
        stage.names = BoardNames()
        stage.onPlace = nil
        stage.onTarget = nil
        stage.onSkill = nil
        stage.onMiss = nil
        stage.mood = .standard
        onDone(next)
    }
}

private extension FirstMatch.Step {
    /// The one thing to say, or nil while the board speaks for itself.
    var sentence: LocalizedStringResource? {
        switch self {
        case .first: "Send your first fighter."
        case .join: "Fighters link diagonally too."
        case .around: "Surround the monster."
        case .close: "Close the ring."
        case .captured: "A closed ring captures."
        case .skill: "Your ring fell. Use your skill."
        case .target: "Turn one of them to your side."
        case .edge, .answer, .held: "The edge holds the ring."
        case .finished: "Now bring your fallen home."
        case .standing, .arrival, .reply, .striking, .lost, .freed: nil
        }
    }
}

private extension StageMood {
    /// Just before sunrise: the light lies flat along the ground, and the mist is thick.
    static let night = StageMood(
        sky: SIMD3(0.38, 0.44, 0.54), sun: SIMD3(1, 0.62, 0.36),
        sunDirection: SIMD3(-0.88, 0.24, -0.40), sunStrength: 0.3, fog: 3)

    /// The sun comes up as the share goes from 0 to 1, and shadows grow shorter.
    static func dawn(_ share: Float) -> StageMood {
        let day = FirstMatch.field.mood
        guard share < 1 else { return day }
        func mix(_ from: Float, _ to: Float) -> Float { from + (to - from) * share }
        func mix(_ from: SIMD3<Float>, _ to: SIMD3<Float>) -> SIMD3<Float> { from + (to - from) * share }
        return StageMood(
            sky: mix(night.sky, day.sky), sun: mix(night.sun, day.sun),
            sunDirection: mix(night.sunDirection, day.sunDirection),
            sunStrength: mix(night.sunStrength, day.sunStrength),
            fog: mix(night.fog, day.fog), embers: mix(night.embers, day.embers))
            .over(day)
    }
}

#Preview {
    FirstMatchView(stage: BoardStage()) { _ in }
        .background(Theme.basalt)
}
