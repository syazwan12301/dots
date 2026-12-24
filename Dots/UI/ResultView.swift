import SwiftUI

/// Who won, over the last ring turning slowly in the upper half of the screen.
struct ResultView: View {
    let model: GameModel
    let winner: Player
    let ending: MatchEnding
    /// Shows how the last ring was built, or nil if there is nothing to show.
    var onReplay: (() -> Void)?
    /// Opens the Trial after this one, or nil if there is none.
    var onNextTrial: (() -> Void)?
    let onRematch: () -> Void
    let onExit: () -> Void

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
    }

    private var column: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.display(isShort ? 36 : 52, relativeTo: .largeTitle))
                .lineLimit(isShort ? 1 : 2)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            subtitle
                .font(.display(isShort ? 17 : 20, relativeTo: .headline))
                .boneText(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 2)
            HStack(spacing: 14) {
                score(for: .black)
                Rectangle()
                    .fill(Theme.bronze)
                    .frame(width: 26, height: 1)
                    .accessibilityHidden(true)
                score(for: .red)
            }
            .padding(.vertical, isShort ? 8 : 18)
            buttons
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
            Text(model.board.score(for: player), format: .number)
                .font(.display((isWinner ? 58 : 44) * (isShort ? 0.75 : 1), relativeTo: .largeTitle))
                .monospacedDigit()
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
            if let nextTrial, let onNextTrial {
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
        Button(action: onExit) { Text("Leave").fixedSize().frame(maxWidth: .infinity) }
    }

    private var isLoss: Bool { model.options.opponent == .computer && winner == .red }

    private var nextTrial: Trial? {
        guard model.hasBeatenTrial, let trial = model.options.trial else { return nil }
        return Trial.all.first { $0.id == trial.id + 1 }
    }

    private var title: LocalizedStringKey {
        if model.options.opponent == .friend { return "The \(model.name(of: winner)) wins" }
        if winner == .black { return "The ring holds" }
        guard let trial = model.options.trial else { return "The computer wins" }
        return "\(trial.keeper) wins"
    }

    private var rematchTitle: LocalizedStringKey { isLoss ? "Try again" : "Rematch" }

    /// What happened, in a line. The scores right below have the numbers.
    @ViewBuilder private var subtitle: some View {
        if model.hasBeatenTrial, let trial = model.options.trial {
            ViewThatFits(in: .horizontal) {
                Text("\(trial.keeper), \(trial.epithet), has fallen.")
                Text("\(trial.keeper) has fallen.")
            }
        } else {
            Text(isLoss ? loss : victory)
        }
    }

    private var victory: LocalizedStringKey {
        switch ending {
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
        if model.board.score(for: .black) == model.options.target - 1 {
            return "You were one fighter short."
        }
        if ending == .close { return "It came down to the last ring." }
        return "\(model.options.trial?.keeper ?? "The Brood") holds the field."
    }
}
