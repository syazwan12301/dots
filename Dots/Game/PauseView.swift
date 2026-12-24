import SwiftUI

/// The match has stopped, with everything that isn't playing in one place.
struct PauseView: View {
    /// Whether there is anything to come back to.
    let isUnderway: Bool
    let onResume: () -> Void
    let onRules: () -> Void
    let onSettings: () -> Void
    let onLeave: () -> Void

    var body: some View {
        MatchVeil {
            VStack(spacing: 8) {
                Text("Paused")
                    .font(.display(46, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
                    .padding(.bottom, 24)
                    .arrives(0)
                Button("Resume", action: onResume)
                    .buttonStyle(BronzeButtonStyle())
                    .arrives(1)
                Group {
                    Button(action: onRules) { Text("How to play").frame(maxWidth: .infinity) }.arrives(2)
                    Button(action: onSettings) { Text("Settings").frame(maxWidth: .infinity) }.arrives(3)
                    Button(action: onLeave) { Text("Leave").frame(maxWidth: .infinity) }.arrives(4)
                }
                .buttonStyle(QuietButtonStyle())
                if isUnderway {
                    Text("Your match will be waiting on the first screen.")
                        .font(.ui(.footnote))
                        .boneText(0.85)
                        .padding(.top, 12)
                        .arrives(5)
                }
            }
        }
        .accessibilityAction(.escape, onResume)
    }
}

/// A Frenzy match that was left waits here, so its clock doesn't start unseen.
struct ReturnView: View {
    let onResume: () -> Void
    let onLeave: () -> Void

    var body: some View {
        MatchVeil {
            VStack(spacing: 8) {
                Text("Ready?")
                    .font(.display(46, relativeTo: .largeTitle))
                    .accessibilityAddTraits(.isHeader)
                    .arrives(0)
                Text("The clock starts when you go on.")
                    .font(.ui(.callout))
                    .boneText(0.85)
                    .padding(.bottom, 24)
                    .arrives(1)
                Button("Go on", action: onResume)
                    .buttonStyle(BronzeButtonStyle())
                    .arrives(2)
                Button(action: onLeave) { Text("Leave").frame(maxWidth: .infinity) }
                    .buttonStyle(QuietButtonStyle())
                    .arrives(3)
            }
        }
        .accessibilityAction(.escape, onLeave)
    }
}

/// Words in the middle of the resting board, which the stage has dimmed. It scrolls when it doesn't fit.
private struct MatchVeil<Content: View>: View {
    @ViewBuilder let content: Content

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ViewThatFits(in: .vertical) {
            column
            ScrollView { column }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Theme.void.opacity(reduceTransparency ? 1 : contrast == .increased ? 0.5 : 0).ignoresSafeArea() }
        .contentShape(.rect)
        .accessibilityAddTraits(.isModal)
    }

    private var column: some View {
        content
            .foregroundStyle(Theme.bone)
            .multilineTextAlignment(.center)
            .frame(maxWidth: 340)
            .padding(.horizontal, 32)
            .padding(.vertical, 24)
    }
}

#Preview {
    PauseView(isUnderway: true, onResume: {}, onRules: {}, onSettings: {}, onLeave: {})
}
