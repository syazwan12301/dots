import Accessibility
import SwiftUI

/// "First Light": the first match, taught by playing it. Draws over the board, which
/// another view shows.
struct FirstMatchView: View {
    let stage: BoardStage
    /// Whether something outside the match is in front, or the app is in the background.
    var isPaused = false
    /// Gets the Trial to begin, or nil to go back.
    let onDone: (Trial?) -> Void

    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.interfaceScale) private var scale
    @Environment(\.isShortInterface) private var isShortInterface
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(StorageKey.seenRules) private var hasSeenRules = false
    @AppStorage(StorageKey.trials) private var progress = TrialProgress()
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

    /// One wait: for the next thing the Brood does, or for a player who may be stuck.
    private struct Pause: Equatable {
        let match: FirstMatch
        let hasBegun: Bool
        let isPaused: Bool
    }

    var body: some View {
        ZStack {
            // The first touch only skips the scene. The next one is for the board.
            Color.clear
                .contentShape(.rect)
                .onTapGesture(perform: open)
                .ignoresSafeArea()
                .allowsHitTesting(!hasBegun)
                .accessibilityHidden(true)
            FirstMatchGuide(stage: stage, match: match, isPaused: isPaused || !hasBegun)
                .opacity(hasBegun ? 1 : 0)
                // The two who faced each other stand there until halfway down.
                .animation(.easeOut(duration: 0.5).delay(0.8), value: hasBegun)
            if let gain {
                GainView(gain: gain, stage: stage) { self.gain = nil }
                    .id(gain.id)
            }
            VStack(spacing: 18) {
                scores
                Spacer(minLength: 0)
                sentence
                if match.step == .finished {
                    ending.transition(.opacity)
                } else {
                    controls.transition(.opacity)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 6)
            .padding(.bottom, 12)
            .frame(maxWidth: 640 * max(1, scale))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // The field's own haze lies behind the scores, unless the player wants solid ground there.
        .scrim(.top, height: reduceTransparency && showsScores ? (isShort ? 150 : 230 * max(1, scale)) : 0)
        .background { MatchPointEdge(players: pressed, delay: lastSoul) }
        .scrim(.bottom, height: (isShort ? 210 : 300) * max(1, scale))
        .animation(.easeOut(duration: 0.5), value: hasBegun)
        .animation(.easeOut(duration: 0.5), value: match.step)
        .animation(.easeOut(duration: 0.5), value: match.needsLight)
        .onAppear(perform: begin)
        // Room for the scores above, and for the sentence and the seal below.
        .onChange(of: controlsHeight, initial: true) { _, height in stage.controlsHeight = height }
        .onChange(of: match, initial: true) { showBoard() }
        .onChange(of: hasBegun) { showBoard() }
        .onChange(of: match.center) {
            // Everything happens within two squares of here. A tablet can go closer than a phone.
            if let center = match.center { stage.focus(on: center, zoom: isWide ? 1 : 0.96) }
        }
        .task(id: hasBegun ? match.step : nil) { await speak() }
        .task(id: Pause(match: match, hasBegun: hasBegun, isPaused: isPaused)) { await wait() }
        .accessibilityAction(.escape) { leave(for: nil) }
    }

    private var isShort: Bool { verticalSizeClass == .compact || isShortInterface }

    /// The end has two buttons under its sentence.
    private var controlsHeight: Double {
        let isEnding = match.step == .settled || match.step == .finished
        return (isShort ? 140 : 190 * max(1, scale)) + (isEnding ? 40 : 0)
    }

    /// Who needs one more point.
    private var pressed: Set<Player> {
        Set([Player.black, .red].filter { match.board.score(for: $0) == match.board.target - 1 })
    }

    /// When the last soul of the latest capture has reached the score.
    private var lastSoul: Double { hit + (reduceMotion ? 0 : SoulFlight.hits(souls: souls).last ?? 0) }

    private var isWide: Bool { horizontalSizeClass == .regular && !isShort }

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

    private var sentence: some View {
        ZStack {
            if hasBegun, let sentence = match.step.sentence {
                Text(sentence)
                    .font(.display(26, relativeTo: .title2))
                    .foregroundStyle(Theme.bone)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .shade()
                    .frame(maxWidth: 340 * max(1, scale))
                    // A new sentence fades in over the old one instead of changing letter by letter.
                    .id(match.step)
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.5).delay(lag)),
                        removal: .opacity.animation(.easeOut(duration: 0.25))))
            }
            if let casting { SkillPlate(casting: casting).id(casting.start) }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .allowsHitTesting(false)
    }

    /// The sentence waits until the monster before it has landed, or the skill's name has gone.
    private var lag: Double {
        switch match.step {
        case .join, .around, .close: BoardTiming.fall + 0.2
        case .striking: Beat.plateShown.end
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
                    leave(for: nil)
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
        case .skill, .target, .freed, .yoursAgain, .last, .settled: true
        default: false
        }
    }

    private var isSealCalling: Bool { match.step == .skill && match.needsLight }

    private var ending: some View {
        VStack(spacing: 8) {
            // Nobody who has beaten a Trial needs to be shown to the first.
            if progress.beaten.isEmpty, let trial = Trial.all.first {
                Button("Begin the first Trial") {
                    Feedback.shared.play(.confirm)
                    leave(for: trial)
                }
                .buttonStyle(BronzeButtonStyle())
                Button {
                    Feedback.shared.play(.back)
                    leave(for: nil)
                } label: {
                    Text("Not now").frame(maxWidth: .infinity)
                }
                .buttonStyle(QuietButtonStyle())
            } else {
                Button("Done") {
                    Feedback.shared.play(.confirm)
                    leave(for: nil)
                }
                .buttonStyle(BronzeButtonStyle())
            }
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
            report(match.place(at: point))
        }
        stage.onTarget = { point in
            // The same tap means a soldier or the skill, whichever the player is holding.
            if match.step == .target {
                report(match.useSkill(at: point), at: point)
            } else {
                stage.onPlace?(point)
            }
        }
        // VoiceOver can pick the skill and the monster in one go.
        stage.onSkill = { skill, point in
            guard skill == FirstMatch.skill else { return }
            if match.step == .skill { match.toggleSkill() }
            report(match.useSkill(at: point), at: point)
        }
        stage.onMiss = { match.askForLight() }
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
        if match.step == .settled { showEnd() }
        // Marks keep every other square closed, but the first soldier can go anywhere.
        // The guide points at a good place for it instead.
        stage.showTargets(match.step == .first ? [] : match.marks)
        // Night falls as the camera comes down.
        stage.mood = hasBegun ? .dawn(match.daylight) : .standard
    }

    /// Draws back until the ring and the last soldier are both in the picture. If that soldier
    /// went too far away, the ring matters more.
    private func showEnd() {
        guard let center = match.center, let last = match.board.lastMove else { return }
        stage.controlsHeight = controlsHeight
        if max(abs(last.column - center.column), abs(last.row - center.row)) <= 8 {
            stage.showAllDots()
        } else {
            stage.focus(on: center)
        }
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
        guard isVoiceOverOn, hasBegun, let sentence = match.step.sentence else { return }
        // The board speaks first.
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled, !hasLeft else { return }
        var words = String(localized: sentence)
        if let last = match.board.lastMove, (1...2).contains(match.marks.count) {
            let places = match.marks
                .sorted { ($0.row, $0.column) < ($1.row, $1.column) }
                .map { BoardSpeech.steps(from: last, to: $0) }
                .joined(separator: ", or ")
            words += " \(places) from the last move."
        }
        var announcement = AttributedString(words)
        announcement.accessibilitySpeechAnnouncementPriority = .low
        AccessibilityNotification.Announcement(announcement).post()
    }

    /// Hands the stage back as it was found. This can't wait for the view to disappear,
    /// because by then the next match has already set up the stage.
    private func leave(for trial: Trial?) {
        hasLeft = true
        stage.showTargets([])
        stage.selectedSkill = nil
        stage.names = BoardNames()
        stage.onPlace = nil
        stage.onTarget = nil
        stage.onSkill = nil
        stage.onMiss = nil
        stage.mood = .standard
        onDone(trial)
    }
}

private extension FirstMatch.Step {
    /// The one thing to say, or nil while the board speaks for itself.
    var sentence: LocalizedStringResource? {
        switch self {
        case .first: "Send your first soldier."
        case .join: "Soldiers link diagonally too."
        case .around: "Surround the monster."
        case .close: "Close the ring."
        case .yours: "Those inside turn to stone."
        case .striking: "The Brood sends two at once."
        case .theirs: "Your ring can be captured too."
        case .skill: "Answer with a skill."
        case .target: "Turn one of them to your side."
        case .yoursAgain: "One fighter broke their ring."
        case .last: "You still have a soldier to send."
        case .finished: "That is the whole game."
        case .standing, .arrival, .reply, .captured, .lost, .freed, .settled: nil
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
        guard share < 1 else { return .standard }
        func mix(_ from: Float, _ to: Float) -> Float { from + (to - from) * share }
        func mix(_ from: SIMD3<Float>, _ to: SIMD3<Float>) -> SIMD3<Float> { from + (to - from) * share }
        let (night, day) = (StageMood.night, StageMood.standard)
        return StageMood(
            sky: mix(night.sky, day.sky), sun: mix(night.sun, day.sun),
            sunDirection: mix(night.sunDirection, day.sunDirection),
            sunStrength: mix(night.sunStrength, day.sunStrength),
            fog: mix(night.fog, day.fog), embers: mix(night.embers, day.embers))
    }
}

#Preview {
    FirstMatchView(stage: BoardStage()) { _ in }
        .background(Theme.basalt)
}
