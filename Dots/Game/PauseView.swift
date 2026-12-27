import SwiftUI

/// The match has stopped, with everything that isn't playing in one place.
struct PauseView: View {
    /// Whether there is anything to come back to.
    let isUnderway: Bool
    var isNight = false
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
                    Text(isNight ? "The night will wait for you." : "Your match will wait for you.")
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

/// The banners, and the oaths both sides fight by.
struct NightNote: View {
    let model: GameModel
    let onClose: () -> Void

    var body: some View {
        MatchVeil {
            VStack(spacing: 18) {
                if model.options.night {
                    VStack(spacing: 10) {
                        BannerRow(standing: model.options.banners, height: 34)
                        Text("^[\(model.options.banners) banner](inflect: true) standing")
                            .font(.display(26, relativeTo: .title2))
                            .accessibilityHidden(true)
                        Text("Win while you hold both fallen, and a banner rises.")
                            .font(.ui(.callout))
                            .boneText(0.85)
                    }
                    .arrives(0)
                }
                oaths(of: .black, title: "Your oaths")
                    .arrives(1)
                oaths(of: .red, title: enemy)
                    .arrives(2)
                Button("Go on", action: onClose)
                    .buttonStyle(BronzeButtonStyle())
                    .padding(.top, 8)
                    .arrives(3)
            }
        }
        .accessibilityAction(.escape, onClose)
    }

    private var enemy: LocalizedStringKey {
        if let lord = model.options.trial?.keeper { return "\(lord) fights by" }
        return "The Brood fights by"
    }

    @ViewBuilder private func oaths(of player: Player, title: LocalizedStringKey) -> some View {
        // Always in the same order.
        let sworn = Oath.allCases.filter { model.board.hasOath($0, player) }
        if !sworn.isEmpty {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    ForceMark(player: player, size: 20)
                    Text(title)
                        .font(.ui(.footnote, weight: .medium))
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                ForEach(sworn) { OathNote(oath: $0) }
            }
        }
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
