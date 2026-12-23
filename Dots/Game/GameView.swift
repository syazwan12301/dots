import SpriteKit
import SwiftUI

/// One match: the endless board with the score and controls floating on top.
struct GameView: View {
    let model: GameModel
    /// Whether something outside the match, such as settings, is in front.
    var isPaused = false
    let onSettings: () -> Void
    let onExit: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(StorageKey.matches) private var matches = 0
    @AppStorage(StorageKey.wins) private var wins = 0
    @State private var scene = GameScene(size: CGSize(width: 400, height: 800))
    @State private var confirmsExit = false
    /// Explains why a tapped skill can't be used.
    @State private var notice: LocalizedStringKey?

    var body: some View {
        ZStack {
            SpriteView(scene: scene)
                .ignoresSafeArea()
                .accessibilityLabel("Game board")

            VStack(spacing: 12) {
                topBar
                Scoreboard(model: model)
                if let limit = model.options.turnLimit, !model.board.isFinished {
                    TurnTimer(clock: model.clock, limit: limit, color: Theme.color(for: model.board.current))
                }
                Spacer()
                if let winner = model.board.winner {
                    ResultView(model: model, winner: winner, onRematch: model.restart, onExit: onExit)
                        .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                } else {
                    bottomBar
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .frame(maxWidth: 560)

            if let winner = model.board.winner, !isLoss(for: winner) { Confetti() }
        }
        .animation(.snappy, value: model.board.isFinished)
        .onAppear {
            scene.onPlace = { model.place(at: $0) }
            scene.onTarget = { model.useSelectedSkill(at: $0) }
            model.onEvent = handle
            if isFrenzy { scene.controlsHeight += 40 }
            model.start()
        }
        .onDisappear { model.stop() }
        .onChange(of: isPaused || confirmsExit, initial: true) { model.isPaused = isPaused || confirmsExit }
        .onChange(of: model.board, initial: true) {
            notice = nil
            scene.show(model.board, acceptsMoves: !model.isComputerTurn && !model.board.isFinished)
        }
        .onChange(of: model.selectedSkill) {
            let skill = model.selectedSkill
            scene.showTargets(
                skill.map(model.board.targets) ?? [],
                small: skill?.affectsBox == true || skill == .wall)
        }
        .confirmationDialog("Leave this match?", isPresented: $confirmsExit, titleVisibility: .visible) {
            Button("Leave Match", role: .destructive, action: onExit)
            Button("Keep Playing", role: .cancel) {}
        } message: {
            Text("The match won't be saved.")
        }
    }

    private var isFrenzy: Bool { model.options.turnLimit != nil }

    private var topBar: some View {
        HStack {
            IconButton(title: "Home", systemImage: "chevron.left") {
                if model.isUnderway { confirmsExit = true } else { onExit() }
            }
            Spacer()
            Label("First to \(model.options.target)", systemImage: isFrenzy ? "bolt.fill" : "flag.fill")
                .font(.game(.headline, weight: .heavy))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .background(Theme.highlighter, in: .capsule)
                .overlay { Capsule().strokeBorder(Theme.ink, lineWidth: 2.5) }
            Spacer()
            IconButton(title: "Settings", systemImage: "gearshape.fill", action: onSettings)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 12) {
            statusBar
            if hasSkills {
                SkillBar(
                    board: model.board,
                    player: model.options.opponent == .computer ? .black : model.board.current,
                    isEnabled: !model.isComputerTurn,
                    selected: model.selectedSkill,
                    onTap: tap)
            }
        }
    }

    private var hasSkills: Bool {
        [Player.black, .red].contains {
            !model.board.skills(of: $0).isEmpty && !($0 == .red && model.options.opponent == .computer)
        }
    }

    private func tap(_ skill: Skill) {
        notice = nil
        let wasSelected = model.selectedSkill == skill
        model.select(nil)
        if wasSelected { return }
        switch model.board.status(of: skill) {
        case .ready where skill.needsTarget:
            model.select(skill)
            Feedback.shared.play(.tap)
        case .ready: model.use(skill)
        case .cooling(let movesLeft): notice = "Ready in ^[\(movesLeft) move](inflect: true)"
        case .usedThisTurn: notice = "1 skill per turn. Place your dot"
        case .noTarget: notice = skill.noTargetReason
        }
    }

    private var statusBar: some View {
        HStack {
            Text(status)
                .font(.game(.headline))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .frame(minHeight: 48)
                .background(.white, in: .rect(cornerRadius: 24))
                .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(Theme.ink, lineWidth: 2.5) }
            Spacer()
            IconButton(title: "Show all dots", systemImage: "viewfinder") { scene.showAllDots() }
        }
    }

    private var status: LocalizedStringKey {
        if let selectedSkill = model.selectedSkill { return selectedSkill.prompt }
        if let notice { return notice }
        if model.lastTurnWasMissed {
            return "Time's up! \(model.name(of: model.board.current))'s turn"
        }
        if model.isComputerTurn {
            if let skill = model.recentSkill { return "Computer used \(Text(skill.title))!" }
            return "Computer is thinking…"
        }
        if model.board.dotsLeft > 1 { return "Place 2 dots" }
        if model.board.placedThisTurn { return "1 more dot" }
        if model.recentSkill != nil { return "Now place your dot" }
        if model.board.dots.isEmpty { return "Tap a crossing to begin" }
        if model.options.opponent == .computer { return "Your turn" }
        return "\(model.name(of: model.board.current))'s turn"
    }

    private func isLoss(for winner: Player) -> Bool {
        model.options.opponent == .computer && winner == .red
    }

    private func handle(_ event: GameModel.Event) {
        let feedback = Feedback.shared
        let isAgainstComputer = model.options.opponent == .computer
        switch event {
        case .placed(let player):
            feedback.play(player == .black ? .placeBlack : .placeRed)
        case .usedSkill(let skill, let target):
            feedback.play(skill)
            if let target, skill.affectsBox { scene.showBox(around: target, turning: skill == .twist) }
        case .missedTurn: feedback.play(.timeout)
        case .captured(let player):
            feedback.play(isLoss(for: player) ? .captured : .capture)
        case .won(let player):
            feedback.play(isLoss(for: player) ? .lose : .win)
            if isAgainstComputer {
                matches += 1
                if player == .black { wins += 1 }
            }
        }
    }
}

/// Shows a player's time running out in Frenzy.
private struct TurnTimer: View {
    /// Nil while nobody is on the clock.
    let clock: TurnClock?
    let limit: Duration
    let color: Color

    var body: some View {
        TimelineView(.animation(paused: clock?.end == nil)) { _ in
            let timeLeft = clock?.timeLeft ?? limit
            HStack(spacing: 8) {
                Image(systemName: "stopwatch.fill")
                Text(timeLeft / .seconds(1), format: .number.precision(.fractionLength(1)))
                    .monospacedDigit()
                Capsule()
                    .fill(color.opacity(0.15))
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule()
                                .fill(color)
                                .frame(width: proxy.size.width * (timeLeft / limit))
                        }
                    }
                    .frame(height: 10)
            }
            .font(.game(.subheadline, weight: .heavy))
            .foregroundStyle(color)
        }
        .padding(.horizontal, 12)
        .frame(height: 28)
        .background(.white, in: .capsule)
        .overlay { Capsule().strokeBorder(Theme.ink, lineWidth: 2) }
        .opacity(clock == nil ? 0.4 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Turn timer")
    }
}

/// Both players side by side. The side whose turn it is lights up.
private struct Scoreboard: View {
    let model: GameModel

    var body: some View {
        HStack(spacing: 0) {
            side(.black)
            side(.red)
        }
        .clipShape(.rect(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.ink, lineWidth: 2.5) }
    }

    private func side(_ player: Player) -> some View {
        let isActive = model.board.current == player && !model.board.isFinished
        let score = model.board.score(for: player)
        let color = Theme.color(for: player)
        let foreground = isActive ? Color.white : color

        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                PlayerDot(player: player, tint: foreground)
                Text(model.name(of: player))
                    .font(.game(.headline))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 4)
                Text("\(score)")
                    .font(.system(.title, design: .rounded, weight: .black))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(score)))
            }
            Capsule()
                .fill(foreground.opacity(0.25))
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(foreground)
                            .frame(width: proxy.size.width * progress(score))
                    }
                }
                .accessibilityHidden(true)
        }
        .foregroundStyle(foreground)
        .padding(12)
        .background(isActive ? color : .white)
        .animation(.snappy, value: model.board)
        .accessibilityElement(children: .combine)
        .accessibilityValue(isActive ? "Playing now" : "")
    }

    private func progress(_ score: Int) -> CGFloat {
        min(1, CGFloat(score) / CGFloat(model.options.target))
    }
}

#Preview {
    GameView(model: GameModel(options: MatchOptions()), onSettings: {}, onExit: {})
}
