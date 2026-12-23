import SwiftUI

/// Who plays whom, for a moment before the first dot. A touch skips it.
struct MatchIntroView: View {
    let model: GameModel
    let onEnd: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var hasMet = false
    @State private var showsNames = false

    var body: some View {
        Button(action: onEnd) {
            VStack(spacing: 0) {
                Spacer(minLength: 12)
                if let trial = model.options.trial {
                    Text("Trial \(trial.id)")
                        .font(.display(20, relativeTo: .headline))
                        .padding(.bottom, 34)
                }
                eclipse
                    .padding(.bottom, 34)
                if let trial = model.options.trial {
                    KeeperGreeting(trial: trial)
                } else {
                    names
                }
                Spacer(minLength: 12)
                terms
            }
            .foregroundStyle(Theme.bone)
            .multilineTextAlignment(.center)
            .opacity(showsNames ? 1 : 0)
            .padding(.horizontal, 24)
            .padding(.vertical, 28)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Theme.void.opacity(reduceTransparency ? 0.9 : 0.5).ignoresSafeArea() }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Starts the match")
        .task {
            if model.options.trial != nil { Feedback.shared.play(.keeper) }
            withAnimation(.easeOut(duration: 0.4)) { showsNames = true }
            withAnimation(.easeOut(duration: 1.5)) { hasMet = true }
            // Long enough to hear it all with VoiceOver.
            try? await Task.sleep(for: .seconds(isVoiceOverOn ? 8 : 1.6))
            if !Task.isCancelled { onEnd() }
        }
    }

    /// Onyx slides in front of Ember.
    private var eclipse: some View {
        let size: CGFloat = verticalSizeClass == .compact ? 76 : 150
        let distance = size * (hasMet || reduceMotion ? 0.24 : 0.62)
        return ZStack {
            ForceMark(player: .red, size: size).offset(x: distance)
            ForceMark(player: .black, size: size).offset(x: -distance)
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }

    private var names: some View {
        HStack(spacing: 18) {
            Text(model.name(of: .black))
                .frame(maxWidth: .infinity, alignment: .trailing)
            Rectangle()
                .fill(Theme.bronze)
                .frame(width: 1, height: 34)
                .accessibilityHidden(true)
            Text(model.name(of: .red))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(.display(44, relativeTo: .largeTitle))
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }

    private var terms: some View {
        VStack(spacing: 4) {
            Text("First to \(model.options.target)")
            if let limit = model.options.turnLimit {
                Text("^[\(Int(limit / .seconds(1))) second](inflect: true) a move")
            }
        }
        .font(.ui(.subheadline))
        .boneText(0.75)
    }
}

/// A Keeper's name, and what they have to say.
private struct KeeperGreeting: View {
    let trial: Trial

    var body: some View {
        VStack(spacing: 0) {
            Text(trial.keeper)
                .font(.display(56, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(trial.epithet)
                .font(.display(22, relativeTo: .title3))
                .boneText(0.75)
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
