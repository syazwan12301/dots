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
    @AppStorage(StorageKey.seenRules) private var hasSeenRules = false
    @AppStorage(StorageKey.trials) private var progress = TrialProgress()
    @State private var match = FirstMatch()
    @State private var newest: FirstMatchGuide.Landing?
    @State private var gain: Gain?
    /// When the ground gives way in the latest capture, in seconds after the move.
    @State private var hit = 0.0
    /// The scores mean nothing before there is a point.
    @State private var showsScores = false

    /// One wait: for the next thing the Brood does, or for a player who may be stuck.
    private struct Beat: Equatable {
        let match: FirstMatch
        let isPaused: Bool
    }

    var body: some View {
        ZStack {
            FirstMatchGuide(stage: stage, match: match, newest: newest, isPaused: isPaused)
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
            .frame(maxWidth: 640)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .scrim(.top, height: isShort ? 150 : 230)
        .scrim(.bottom, height: isShort ? 170 : 300)
        .animation(.easeOut(duration: 0.5), value: match.step)
        .animation(.easeOut(duration: 0.5), value: match.needsLight)
        .onAppear(perform: begin)
        .onChange(of: match, initial: true) { showBoard() }
        .onChange(of: match.center) {
            // Everything happens within two squares of here. A tablet can go closer than a phone.
            if let center = match.center { stage.focus(on: center, zoom: isWide ? 0.7 : 0.96) }
        }
        .task(id: match.step) { await speak() }
        .task(id: Beat(match: match, isPaused: isPaused)) { await wait() }
        .accessibilityAction(.escape) { leave(for: nil) }
    }

    private var isShort: Bool { verticalSizeClass == .compact }

    private var isWide: Bool { horizontalSizeClass == .regular && !isShort }

    private var scores: some View {
        ScoreView(
            target: nil,
            scores: [.black: match.board.score(for: .black), .red: match.board.score(for: .red)],
            names: [.black: String(localized: "You"), .red: String(localized: "Brood")],
            // The story ends in the player's light.
            current: match.step == .finished ? .black : match.board.current,
            delay: hit)
            .opacity(showsScores ? 1 : 0)
            .animation(.easeOut(duration: 0.6), value: showsScores)
            .accessibilityHidden(!showsScores)
    }

    private var sentence: some View {
        ZStack {
            if let sentence = match.step.sentence {
                Text(sentence)
                    .font(.display(26, relativeTo: .title2))
                    .foregroundStyle(Theme.bone)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .shade()
                    .frame(maxWidth: 340)
                    // A new sentence fades in over the old one instead of changing letter by letter.
                    .id(match.step)
                    .transition(.opacity)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .allowsHitTesting(false)
    }

    /// The seal keeps its place while it's away, so the sentence never moves.
    private var controls: some View {
        SkillBar(
            board: match.board, player: .black,
            isEnabled: match.step == .skill || match.step == .target,
            selected: match.step == .target ? FirstMatch.skill : nil,
            size: isShort ? 52 : 68, showsNames: !isShort,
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
        stage.isHero = false
        stage.controlsHeight = 230
        stage.names = BoardNames(black: "You", red: "Brood", viewer: .black)
        stage.onPlace = { point in
            let event = match.place(at: point)
            if event != nil { newest = FirstMatchGuide.Landing(point: point, date: .now) }
            report(event)
        }
        stage.onTarget = { point in
            // The same tap means a soldier or the skill, whichever the player is holding.
            if match.step == .target {
                report(match.useSkill(at: point))
            } else {
                stage.onPlace?(point)
            }
        }
        stage.onMiss = { match.askForLight() }
    }

    private func showBoard() {
        stage.selectedSkill = match.step == .target ? FirstMatch.skill : nil
        // Until the skill is picked up, no soldier can be sent, so the board shouldn't promise one.
        stage.show(match.board, acceptsMoves: match.isPlayersMove && match.step != .skill)
        // Marks keep every other square closed, but the first soldier can go anywhere.
        // The guide points at a good place for it instead.
        stage.showTargets(match.step == .first ? [] : match.marks)
        stage.mood = .dawn(match.daylight)
    }

    private func wait() async {
        guard !isPaused else { return }
        if let pause = match.pause {
            // Leaves time to hear what happened.
            try? await Task.sleep(for: isVoiceOverOn ? pause * 2 : pause)
            guard !Task.isCancelled else { return }
            report(match.advance())
        } else if match.isPlayersMove, !match.needsLight {
            try? await Task.sleep(for: .seconds(7))
            guard !Task.isCancelled else { return }
            match.askForLight()
        }
    }

    private func report(_ event: FirstMatch.Event?) {
        let feedback = Feedback.shared
        switch event {
        case .placed(let player):
            feedback.play(player == .black ? .placeBlack : .placeRed)
        case .used(let skill):
            feedback.play(skill)
        case .captured(let impact, let skill):
            if let skill { feedback.play(skill) }
            feedback.play(impact, isLoss: impact.player == .red, isPlaced: skill == nil)
            hit = BoardTiming.capture(stones: impact.stones).hit
            gain = Gain(impact, delay: hit)
            showsScores = true
        case nil:
            break
        }
    }

    /// Says the sentence aloud, and where the marks are. The board says what happened by itself.
    private func speak() async {
        guard isVoiceOverOn, let sentence = match.step.sentence else { return }
        // The board speaks first.
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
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
        stage.showTargets([])
        stage.selectedSkill = nil
        stage.names = BoardNames()
        stage.onPlace = nil
        stage.onTarget = nil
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
