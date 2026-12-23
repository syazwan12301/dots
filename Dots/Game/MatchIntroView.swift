import SwiftUI

/// Who plays whom, for a moment before the first fighter. A touch skips it.
struct MatchIntroView: View {
    let model: GameModel
    let onEnd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var hasClosed = false
    @State private var showsNames = false

    var body: some View {
        Button(action: onEnd) {
            Group {
                if let trial = model.options.trial { announcement(of: trial) } else { duel }
            }
            .foregroundStyle(Theme.bone)
            .multilineTextAlignment(.center)
            .opacity(showsNames ? 1 : 0)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Starts the match")
        .task {
            if model.options.trial != nil { Feedback.shared.play(.keeper) }
            withAnimation(.easeOut(duration: 0.4)) { showsNames = true }
            withAnimation(.easeOut(duration: 1.5)) { hasClosed = true }
            // Long enough to hear it all with VoiceOver.
            try? await Task.sleep(for: .seconds(isVoiceOverOn ? 8 : 1.6))
            if !Task.isCancelled { onEnd() }
        }
    }

    private var markSize: CGFloat { verticalSizeClass == .compact ? 76 : 132 }

    private var duel: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 12)
            forces
            Spacer(minLength: 12)
            terms
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { veil.ignoresSafeArea() }
    }

    /// The lord himself stands on the field, above or beside the words.
    private func announcement(of trial: Trial) -> some View {
        GeometryReader { proxy in
            let layout = MenuLayout(size: proxy.size)
            VStack(spacing: 0) {
                if !layout.isWide { Spacer(minLength: 12) }
                HStack(spacing: 10) {
                    ForceMark(player: .red, size: 26)
                    Text("Trial \(trial.id)")
                        .font(.display(20, relativeTo: .headline))
                }
                .padding(.bottom, 8)
                LordGreeting(trial: trial)
                    .padding(.bottom, 24)
                terms
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
            .frame(width: layout.isWide ? layout.columnWidth + 48 : proxy.size.width)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .background { shade(isWide: layout.isWide).ignoresSafeArea() }
        }
    }

    /// Dark behind the words only, so that the lord stays in sight.
    private func shade(isWide: Bool) -> some View {
        LinearGradient(
            stops: [
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.9), location: 0),
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.72), location: 0.32),
                .init(color: Theme.void.opacity(0), location: 0.58)
            ],
            startPoint: isWide ? .trailing : .bottom, endPoint: isWide ? .leading : .top)
    }

    /// Dark behind the words, thinner towards the edges, where the field shows through.
    private var veil: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.void.opacity(reduceTransparency ? 0.9 : 0.25), location: 0),
                .init(color: Theme.void.opacity(reduceTransparency ? 0.9 : 0.56), location: 0.3),
                .init(color: Theme.void.opacity(reduceTransparency ? 0.9 : 0.56), location: 0.72),
                .init(color: Theme.void.opacity(reduceTransparency ? 0.9 : 0.5), location: 1)
            ],
            startPoint: .top, endPoint: .bottom)
    }

    /// The two sides close on each other and stop face to face.
    private var forces: some View {
        HStack(spacing: 0) {
            force(.black)
            Rectangle()
                .fill(Theme.bronze)
                .frame(width: 1, height: markSize + 60)
                .accessibilityHidden(true)
            force(.red)
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func force(_ player: Player) -> some View {
        let distance: CGFloat = hasClosed || reduceMotion ? 0 : 26
        return VStack(spacing: 20) {
            ForceMark(player: player, size: markSize)
                .offset(x: player == .black ? -distance : distance)
            Text(model.name(of: player))
                .font(.display(40, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .frame(maxWidth: 220)
    }

    private var terms: some View {
        VStack(spacing: 4) {
            Text("First to \(model.options.target)")
            if let limit = model.options.turnLimit {
                Text("^[\(Int(limit / .seconds(1))) second](inflect: true) a move")
            }
        }
        .font(.ui(.subheadline))
        .boneText(0.85)
    }
}

/// A lord's name, and what they have to say.
private struct LordGreeting: View {
    let trial: Trial

    var body: some View {
        VStack(spacing: 0) {
            Text(trial.keeper)
                .font(.display(56, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(trial.epithet)
                .font(.display(22, relativeTo: .title3))
                .boneText(0.85)
            Hairline()
                .frame(width: 160)
                .padding(.vertical, 20)
            Text("“\(trial.line)”")
                .font(.display(22, relativeTo: .title3))
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 320)
        }
    }
}
