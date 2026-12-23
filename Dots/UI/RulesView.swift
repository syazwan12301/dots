import SwiftUI

/// How to play, on one page to scroll through. Whoever shows it puts a dark veil behind.
struct RulesView: View {
    let onClose: () -> Void
    /// Plays the guided first match again, where that is possible.
    var onFirstLight: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(spacing: 44) {
                RulesContent()
                if let onFirstLight {
                    Button("Play First Light", action: onFirstLight)
                        .buttonStyle(QuietButtonStyle())
                }
            }
            .padding(.top, 12)
            .padding(.bottom, 56)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            HStack {
                Text("How to play")
                    .font(.display(38, relativeTo: .largeTitle))
                    .foregroundStyle(Theme.bone)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                IconButton(title: "Close", systemImage: "xmark", action: onClose)
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.leading, 24)
            .padding(.trailing, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: 1_000)
            .frame(maxWidth: .infinity)
            .background {
                LinearGradient(
                    stops: [
                        .init(color: Theme.void, location: 0),
                        .init(color: Theme.void.opacity(0.94), location: 0.7),
                        .init(color: Theme.void.opacity(0), location: 1)
                    ],
                    startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            }
        }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
    }
}

/// Every rule with a real position from the game, then every skill. Two columns where there is room.
struct RulesContent: View {
    /// A ring with room for two fighters inside.
    private static let ring = [(3, 0), (4, 1), (4, 2), (3, 3), (2, 2), (2, 1)]

    private let columns = [GridItem(.adaptive(minimum: 320, maximum: 480), spacing: 40, alignment: .top)]

    var body: some View {
        VStack(spacing: 44) {
            LazyVGrid(columns: columns, spacing: 44) {
                RuleSection(
                    title: "Send a fighter",
                    text: "Take turns. Tap any empty square to send one fighter there. The field never ends: drag to move, pinch to zoom."
                ) {
                    MiniBoard(
                        board: Board(black: [(2, 1), (3, 2)], red: [(4, 1), (2, 3), (5, 2)]),
                        columns: 7, rows: 4, mark: Point(column: 3, row: 1))
                }
                RuleSection(
                    title: "Close the ring",
                    text: "Your fighters link with every neighbor, corners too. Close a ring around enemies and they are captured: turned to stone, 1 point each. Captured ground is out of play."
                ) {
                    MiniBoard(
                        board: Board(black: Self.ring, red: [(3, 1), (3, 2), (5, 3), (1, 0), (5, 0)]),
                        columns: 7, rows: 4)
                }
                RuleSection(
                    title: "An empty ring waits",
                    text: "You can still play inside it. An enemy sent there is captured, unless it captures part of the ring first."
                ) {
                    MiniBoard(
                        board: Board(black: Self.ring, red: [(1, 1), (5, 2)]),
                        columns: 7, rows: 4,
                        emptyRing: Self.ring.map { Point(column: $0.0, row: $0.1) })
                }
                RuleSection(
                    title: "Take them back",
                    text: "Capture an enemy ring and your own fighters inside go free. A ring that loses a fighter opens too. Captured fighters can’t hold a ring."
                ) {
                    MiniBoard(
                        board: Board(
                            black: [(3, 1), (2, 2), (4, 2), (3, 3)], red: [(3, 2)],
                            thenRed: [(3, 0), (2, 1), (4, 1), (1, 2), (5, 2), (2, 3), (4, 3), (3, 4)]),
                        columns: 7, rows: 5)
                }
                RuleSection(
                    title: "Reach the score first",
                    text: "You choose the score to win before the match. It counts the enemies you hold captured now, so it can fall again. The first light to reach the middle wins."
                ) {
                    ScoreView(
                        target: 5, scores: [.black: 4, .red: 2],
                        names: [.black: "Vigil", .red: "Brood"], current: .black)
                        .padding(.vertical, 24)
                }
                RuleSection(
                    title: "Frenzy",
                    text: "You have 2 seconds a move. When the light round your crest burns out, the turn passes and no skill cools down. The clock starts after the first fighter, and again after a skill."
                ) {
                    ForceMark(player: .red, size: 64)
                        .background {
                            TurnFlame(share: 0.62, color: Theme.ember, diameter: 86)
                        }
                        .padding(.vertical, 28)
                }
            }
            RuleSection(
                title: "Use your skills",
                text: "Bring up to 3. Use one a turn, then send your fighter. A used skill comes back once you have sent enough fighters of your own. Hold a seal during a match to read what it does."
            ) {
                HStack(alignment: .top, spacing: 26) {
                    seal(.clone, .ready, "Ready")
                    seal(.devour, .chosen, "Chosen")
                    seal(.bomb, .cooling(movesLeft: 4), "^[\(4) move](inflect: true) left")
                }
                .padding(.vertical, 16)
            }
            .frame(maxWidth: 480)
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(Skill.allCases) { skill in SkillRow(skill: skill) }
            }
        }
        .foregroundStyle(Theme.bone)
        .padding(.horizontal, 24)
        .frame(maxWidth: 1_000)
        .frame(maxWidth: .infinity)
    }

    private func seal(_ skill: Skill, _ phase: SkillSealView.Phase, _ name: LocalizedStringKey) -> some View {
        VStack(spacing: 12) {
            SkillSealView(skill: skill, phase: phase, light: Theme.corona)
            Text(name)
                .font(.ui(.caption, weight: .medium))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: 90)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }
}

private struct RuleSection<Picture: View>: View {
    let title: LocalizedStringKey
    let text: LocalizedStringKey
    @ViewBuilder let picture: Picture

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            picture
                .frame(maxWidth: .infinity)
                .padding(.bottom, 10)
                .accessibilityHidden(true)
            Text(title)
                .font(.display(27, relativeTo: .title))
                .accessibilityAddTraits(.isHeader)
            Text(text)
                .font(.ui(.body))
                .boneText(0.85)
                .lineSpacing(3)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// What a skill does and how long it takes to come back.
private struct SkillRow: View {
    let skill: Skill

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(spacing: 18) {
            if !dynamicTypeSize.isAccessibilitySize {
                SkillIcon(skill: skill, color: Theme.corona, size: 36)
            }
            VStack(alignment: .leading, spacing: 3) {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline) {
                        name
                        Spacer(minLength: 12)
                        cooldown
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        name
                        cooldown
                    }
                }
                Text(skill.summary)
                    .font(.ui(.subheadline))
                    .boneText(0.85)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Hairline().opacity(0.6) }
        .accessibilityElement(children: .combine)
    }

    private var name: some View {
        Text(skill.title).font(.display(20, relativeTo: .headline))
    }

    private var cooldown: some View {
        Text("^[\(skill.cooldown) move](inflect: true)")
            .font(.ui(.footnote))
            .boneText(0.75)
    }
}

#Preview {
    RulesView(onClose: {})
        .background(Theme.void)
}
