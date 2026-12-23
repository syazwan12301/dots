import SwiftUI

/// Who won, over the last loop turning slowly in the upper half of the screen.
struct ResultView: View {
    let model: GameModel
    let winner: Player
    /// Shows how the last loop was built, or nil if there is nothing to show.
    var onReplay: (() -> Void)?
    /// Opens the Trial after this one, or nil if there is none.
    var onNextTrial: (() -> Void)?
    let onRematch: () -> Void
    let onExit: () -> Void

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ViewThatFits(in: .vertical) {
            column.frame(maxHeight: .infinity, alignment: .bottom)
            ScrollView { column }
                .defaultScrollAnchor(.bottom)
        }
        .frame(maxWidth: .infinity)
        .scrim(.bottom, height: 560)
        .accessibilityAddTraits(.isModal)
    }

    private var column: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.display(62, relativeTo: .largeTitle))
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(subtitle)
                .font(.display(20, relativeTo: .headline))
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
            .padding(.vertical, 18)
            buttons
        }
        .foregroundStyle(Theme.bone)
        .multilineTextAlignment(.center)
        .dynamicTypeSize(...DynamicTypeSize.accessibility3)
        .frame(maxWidth: 440)
        .padding(.horizontal, 24)
        .padding(.bottom, 12)
    }

    private func score(for player: Player) -> some View {
        let isWinner = player == winner
        return HStack(spacing: 14) {
            ForceMark(player: player, size: 34, isLit: isWinner)
            Text(model.board.score(for: player), format: .number)
                .font(.display(isWinner ? 58 : 44, relativeTo: .largeTitle))
                .monospacedDigit()
                .opacity(isWinner || contrast == .increased ? 1 : 0.75)
                .frame(minWidth: 52)
        }
        .environment(\.layoutDirection, player == .black ? .leftToRight : .rightToLeft)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.name(of: player))
        .accessibilityValue(Text("\(model.board.score(for: player))"))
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
                .accessibilityHint("Shows how the last loop was built")
        }
        Button(action: onExit) { Text("Leave").fixedSize().frame(maxWidth: .infinity) }
    }

    private var isLoss: Bool { model.options.opponent == .computer && winner == .red }

    private var nextTrial: Trial? {
        guard model.hasBeatenTrial, let trial = model.options.trial else { return nil }
        return Trial.all.first { $0.id == trial.id + 1 }
    }

    private var title: LocalizedStringKey {
        if model.options.opponent == .computer, winner == .black { return "You win" }
        return "\(model.name(of: winner)) wins"
    }

    private var rematchTitle: LocalizedStringKey { isLoss ? "Try again" : "Rematch" }

    private var subtitle: LocalizedStringKey {
        let (won, lost) = (model.board.score(for: winner), model.board.score(for: winner.opponent))
        if isLoss {
            return "You were ^[\(max(1, model.options.target - lost)) point](inflect: true) short"
        }
        if let trial = model.options.trial {
            return "\(trial.keeper), \(trial.epithet), is beaten"
        }
        // A capture can lift both scores past the target.
        guard won > lost else { return "On the last move" }
        return "By ^[\(won - lost) point](inflect: true)"
    }
}
