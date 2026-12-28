import SwiftUI

/// Who won, over the last ring in the upper half of the screen.
struct ResultView: View {
    let model: GameModel
    let winner: Player
    let ending: MatchEnding
    /// Whether the words and numbers make an entrance.
    var performs = true
    /// Shows how the last ring was built, or nil if there is nothing to show.
    var onReplay: (() -> Void)?
    /// Opens the Trial after this one, or nil if there is none.
    var onNextTrial: (() -> Void)?
    let onRematch: () -> Void
    let onExit: () -> Void

    @State private var start: Date?
    /// How much has come in: the scores, the line, the buttons.
    @State private var step = 0
    /// Whether the buttons have been there long enough not to be hit by chance.
    @State private var takesTouches = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.interfaceScale) private var scale
    /// The words then stay in the lower half, below the ring.
    @Environment(\.isShortInterface) private var isShort

    var body: some View {
        ViewThatFits(in: .vertical) {
            column
                .frame(maxWidth: .infinity)
                .background { shade }
                .frame(maxHeight: .infinity, alignment: .bottom)
            ScrollView { column.frame(maxWidth: .infinity) }
                .defaultScrollAnchor(.bottom)
                .background { Theme.void.opacity(reduceTransparency ? 1 : 0.85).ignoresSafeArea() }
        }
        .accessibilityAddTraits(.isModal)
        .background {
            // Nobody has to wait for the entrance. Later, touches reach the board again.
            if step < 3 {
                Color.clear.contentShape(.rect).ignoresSafeArea().onTapGesture { finish() }
            }
        }
        .task { await enter() }
        .task(id: step) {
            guard step == 3 else { return }
            try? await Task.sleep(for: .seconds(ResultBeat.guarded))
            if !Task.isCancelled { takesTouches = true }
        }
    }

    /// The words are cut one by one. The scores, the line and the buttons don't wait for them.
    private func enter() async {
        guard performs, !isVoiceOverOn else { return finish() }
        start = .now
        var passed = 0.0
        for (next, time) in zip(1...3, [ResultBeat.scores, ResultBeat.line, ResultBeat.buttons]) {
            try? await Task.sleep(for: .seconds(time - passed))
            passed = time
            guard !Task.isCancelled, step < next else { return }
            withAnimation(.easeOut(duration: 0.25)) { step = next }
        }
    }

    private func finish() {
        guard step < 3 else { return }
        start = nil
        withAnimation(.easeOut(duration: 0.15)) { step = 3 }
    }

    private var words: [String] { title.split(separator: " ").map(String.init) }
    /// When the scores have counted up.
    private var countEnd: Double { ResultBeat.scores + Beat.count.end }

    private var column: some View {
        VStack(spacing: 0) {
            CutText(words: words, font: .display(isShort ? 36 : 52, relativeTo: .largeTitle), start: start)
                .opacity(start == nil && step == 0 ? 0 : 1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            subtitle
                .font(.display(isShort ? 17 : 20, relativeTo: .headline))
                .boneText(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
                .opacity(step >= 2 ? 1 : 0)
            HStack(spacing: 14) {
                score(for: .black)
                Rectangle()
                    .fill(Theme.bronze)
                    .frame(width: 26, height: 1)
                    .accessibilityHidden(true)
                score(for: .red)
            }
            .padding(.vertical, isShort ? 8 : 18)
            .opacity(step >= 1 ? 1 : 0)
            buttons
                .opacity(step >= 3 ? 1 : 0)
                .offset(y: step >= 3 || reduceMotion ? 0 : 10)
                .allowsHitTesting(takesTouches)
        }
        .foregroundStyle(Theme.bone)
        .multilineTextAlignment(.center)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .frame(maxWidth: 440)
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    /// The scene sinks into the dark from about half the height of the screen, and is as
    /// good as gone behind the scores, where lit slabs would drown the thin line.
    private var shade: some View {
        let strength = { (opacity: Double) in reduceTransparency ? 1 : opacity }
        return VStack(spacing: 0) {
            LinearGradient(
                stops: [
                    .init(color: Theme.void.opacity(0), location: 0),
                    .init(color: Theme.void.opacity(0.1), location: 0.28),
                    .init(color: Theme.void.opacity(0.32), location: 0.6),
                    .init(color: Theme.void.opacity(strength(0.6)), location: 1)
                ],
                startPoint: .top, endPoint: .bottom)
                .frame(height: isShort ? 100 : scale > 1 ? 250 : 170)
            LinearGradient(
                stops: [
                    .init(color: Theme.void.opacity(strength(0.6)), location: 0),
                    .init(color: Theme.void.opacity(strength(0.86)), location: 0.3),
                    .init(color: Theme.void.opacity(strength(0.92)), location: 0.6),
                    .init(color: Theme.void.opacity(strength(0.95)), location: 1)
                ],
                startPoint: .top, endPoint: .bottom)
        }
        .padding(.top, isShort ? -100 : scale > 1 ? -250 : -170)
        .ignoresSafeArea(edges: [.horizontal, .bottom])
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func score(for player: Player) -> some View {
        let isWinner = player == winner
        return HStack(spacing: 14) {
            ForceMark(player: player, size: isShort ? 28 : 34, isLit: isWinner)
            Performed(start: start, length: countEnd + Beat.hitLight.end) { time in
                let score = model.board.score(for: player)
                let share = time.map { Beat.count($0 - ResultBeat.scores) } ?? 1
                // The winner's number is struck once it is whole.
                let hit = isWinner ? time.map { $0 - countEnd + 0.06 }.flatMap { $0 > 0 ? $0 : nil } : nil
                let heat = hit.map(Beat.hitLight.callAsFunction) ?? 0
                Text(Int((Double(score) * share).rounded(.down)), format: .number)
                    .font(.display((isWinner ? 58 : 44) * (isShort ? 0.75 : 1), relativeTo: .largeTitle))
                    .monospacedDigit()
                    .foregroundStyle(Theme.bone.mix(with: Theme.color(for: player), by: 0.6 * heat))
                    .shadow(color: Theme.color(for: player).opacity(heat), radius: 12)
                    .scaleEffect(reduceMotion ? 1 : hit.map(Beat.lastHitSize.callAsFunction) ?? 1)
            }
                .opacity(isWinner || contrast == .increased ? 1 : 0.75)
                .frame(minWidth: 52)
        }
        .environment(\.layoutDirection, player == .black ? .leftToRight : .rightToLeft)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.name(of: player))
        .accessibilityValue(Text("^[\(model.board.score(for: player)) point](inflect: true)"))
    }

    private var buttons: some View {
        VStack(spacing: 10) {
            if isNight {
                // The gifts, the road or the end of the night follow.
                Button("Go on", action: onExit)
                    .buttonStyle(BronzeButtonStyle())
            } else if let nextTrial, let onNextTrial {
                Button("Next: \(nextTrial.keeper)", action: onNextTrial)
                    .buttonStyle(BronzeButtonStyle())
            } else {
                Button(rematchTitle, action: onRematch)
                    .buttonStyle(BronzeButtonStyle())
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 16) { quietButtons }
                VStack(spacing: 4) { quietButtons }
            }
            .buttonStyle(QuietButtonStyle())
        }
    }

    @ViewBuilder private var quietButtons: some View {
        if nextTrial != nil, onNextTrial != nil {
            Button(action: onRematch) { Text("Rematch").fixedSize().frame(maxWidth: .infinity) }
        }
        if let onReplay {
            Button(action: onReplay) { Text("Replay").fixedSize().frame(maxWidth: .infinity) }
                .accessibilityHint("Shows how the last ring was built")
        }
        if !isNight {
            Button(action: onExit) { Text("Leave").fixedSize().frame(maxWidth: .infinity) }
        }
    }

    private var isNight: Bool { model.options.night }

    private var isLoss: Bool { model.options.opponent == .computer && winner == .red }

    private var nextTrial: Trial? {
        guard !isNight, model.hasBeatenTrial, let trial = model.options.trial else { return nil }
        return Trial.all.first { $0.id == trial.id + 1 }
    }

    private var title: String {
        if model.options.opponent == .friend { return String(localized: "The \(model.name(of: winner)) wins") }
        if winner == .black {
            if !model.board.colossus.isEmpty { return String(localized: "The giant falls") }
            // The last word goes to whoever filled the field, not to a ring.
            if case .fullField = ending { return String(localized: "The field is yours") }
            return String(localized: "The ring holds")
        }
        guard let trial = model.options.trial else {
            return isNight ? String(localized: "The Brood wins") : String(localized: "The computer wins")
        }
        return String(localized: "\(trial.keeper) wins")
    }

    private var rematchTitle: LocalizedStringKey { isLoss ? "Try again" : "Rematch" }

    /// What happened, in a line. The scores right below have the numbers.
    @ViewBuilder private var subtitle: some View {
        if isNight {
            VStack(spacing: 4) {
                Text(battle)
                Text(aftermath).foregroundStyle(Theme.corona)
            }
        } else if model.hasBeatenTrial, let trial = model.options.trial {
            ViewThatFits(in: .horizontal) {
                Text("\(trial.keeper), \(trial.epithet), has fallen.")
                Text("\(trial.keeper) has fallen.")
            }
        } else {
            Text(isLoss ? loss : victory)
        }
    }

    /// How this battle of the Night went.
    private var battle: LocalizedStringKey {
        if !model.board.colossus.isEmpty { return giantBattle }
        if case .fullField(let isLevel) = ending { return fullField(isLevel: isLevel) }
        if winner == .red {
            return model.board.score(for: .black) == model.options.target - 1
                ? "You were one point short." : "The field is lost."
        }
        if let trial = model.options.trial { return "\(trial.keeper) has fallen." }
        return "The way is open."
    }

    /// Only a ring round the giant beats him, so the player's own points explain nothing here.
    private var giantBattle: LocalizedStringKey {
        guard winner == .red else { return "The night is over." }
        if case .fullField = ending { return "No square is left. The giant still stands." }
        return "The Brood has its \(model.options.target) points. The giant still stands."
    }

    /// What it means for the banners and the fallen.
    private var aftermath: LocalizedStringKey {
        let banners = model.options.banners
        guard winner == .black else {
            switch banners - 1 {
            case ...0: return "The last banner falls."
            case 1: return "A banner falls. One still stands."
            case let left: return "A banner falls. \(left) still stand."
            }
        }
        switch model.board.heldFallen(by: .black).count {
        case 0: return "The fallen stay where they are."
        case 1: return "One of the fallen comes home."
        default: return banners < model.options.mostBanners ? "Both fallen come home. A banner rises." : "Both fallen come home."
        }
    }

    private func fullField(isLevel: Bool) -> LocalizedStringKey {
        guard isLevel else { return "No square is left. The higher score wins." }
        // Whoever moved second wins a level match.
        return winner == .black
            ? "Level. You moved second, and that wins." : "Level. The enemy moved second, and that wins."
    }

    private var victory: LocalizedStringKey {
        switch ending {
        case .fullField(let isLevel):
            if isLevel, model.options.opponent == .friend {
                return "Level. The \(model.name(of: winner)) moved second, and that wins."
            }
            return fullField(isLevel: isLevel)
        case .firstRing: return "One ring closed. It was enough."
        case .close: return "It came down to the last ring."
        case .clear:
            return model.options.opponent == .computer
                ? "The computer had no answer."
                : "The \(model.name(of: winner.opponent)) had no answer."
        }
    }

    private var loss: LocalizedStringKey {
        if ending == .firstRing { return "One ring closed. It was enough." }
        if case .fullField(let isLevel) = ending { return fullField(isLevel: isLevel) }
        if model.board.score(for: .black) == model.options.target - 1 {
            return "You were one point short."
        }
        if ending == .close { return "It came down to the last ring." }
        return "\(model.options.trial?.keeper ?? "The Brood") holds the field."
    }
}
