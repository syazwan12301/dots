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
    private let columns = [GridItem(.adaptive(minimum: 320, maximum: 480), spacing: 40, alignment: .top)]

    var body: some View {
        VStack(spacing: 44) {
            LazyVGrid(columns: columns, spacing: 44) {
                RuleSection(
                    title: "Close a ring",
                    text: "Take turns to send one fighter. They link on all eight sides. Close a ring, and every enemy inside is captured: 1 point each."
                ) {
                    picture(Position.ring)
                }
                RuleSection(
                    title: "Lean on the edge",
                    text: "The edge can close a ring for you, on one side or in a corner, but never on two opposite sides. A pit is not an edge: ring around it."
                ) {
                    picture(Position.edge)
                }
                RuleSection(
                    title: "Bring the fallen home",
                    text: "Nobody can stand on their squares. A ring around a fallen soldier is worth 2 points while it holds."
                ) {
                    picture(Position.fallen)
                }
                RuleSection(
                    title: "Break a ring",
                    text: "Capture one fighter of a ring and it opens: everyone inside goes free. Step into an empty ring and you are captured, unless that move breaks it."
                ) {
                    picture(Position.broken)
                }
                RuleSection(
                    title: "Win the field",
                    text: "Reach the score first. When no square is left, the higher score wins. If the scores are level, whoever moved second wins."
                ) {
                    ScoreView(
                        target: 5, scores: [.black: 4, .red: 2],
                        names: [.black: "Vigil", .red: "Brood"], current: .black)
                        .padding(.vertical, 24)
                }
                RuleSection(
                    title: "Use your skills",
                    text: "One a turn, before your fighter. They begin half ready, and whoever moves second waits two turns less. They cool as you send fighters. In Frenzy a move has 2 seconds, and no skill can be taken back."
                ) {
                    HStack(alignment: .top, spacing: 26) {
                        seal(.clone, .ready, "Ready")
                        seal(.devour, .chosen, "Chosen")
                        seal(.bomb, .cooling(movesLeft: 7), "^[\(7) move](inflect: true) left")
                    }
                    .padding(.vertical, 16)
                }
                RuleSection(
                    title: "Last the Night",
                    text: "Nine battles until dawn. Win, and take a skill or an oath. Lose, and a banner falls; the last one ends the night. Only a beaten lord lets you pass. Hold both fallen as you win, and a banner rises again. Skills cool on between battles."
                ) {
                    VStack(spacing: 14) {
                        HStack(spacing: 12) {
                            FieldPicture(place: .span, square: 15, isChosen: true)
                            FieldPicture(place: .causeway, square: 15)
                        }
                        .frame(height: 124)
                        Banners(standing: 2, most: 3)
                    }
                }
            }
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(Skill.allCases) { skill in SkillRow(skill: skill) }
            }
        }
        .foregroundStyle(Theme.bone)
        .padding(.horizontal, 24)
        .frame(maxWidth: 1_000)
        .frame(maxWidth: .infinity)
    }

    private func picture(_ board: Board) -> some View {
        MiniBoard(board: board, columns: 7, rows: 5)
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

/// The positions in the pictures, on small fields of 7 by 5 squares with (0, 0) in the middle.
private enum Position {
    static let ring = on(
        [" ..... ", ".......", ".......", ".......", " ..... "],
        black: [(0, -2), (1, -1), (1, 0), (0, 1), (-1, 0), (-1, -1)],
        red: [(0, -1), (0, 0), (2, 1), (-2, -1), (2, -1)])

    /// The Vigil leans on the left side, and the Brood needs only two in the corner.
    static let edge = on(
        [" ..... ", ".......", "...o...", ".......", " ......"],
        black: [(-3, -1), (-2, 0), (-3, 1), (3, 2), (1, -1)],
        red: [(-3, 0), (2, 2), (3, 1), (0, 1)])

    static let fallen = on(
        [" ..... ", "..f....", ".......", "....f..", " ..... "],
        black: [(-1, -2), (0, -1), (-1, 0), (-2, -1)],
        red: [(2, 0), (-1, 1), (2, 2)])

    /// The Vigil had captured the one in the middle, until the Brood closed a larger ring.
    static let broken = on(
        [" ..... ", ".......", ".......", ".......", " ..... "],
        black: [(0, -1), (-1, 0), (1, 0), (0, 1)], red: [(0, 0)],
        thenRed: [(0, -2), (-1, -1), (1, -1), (-2, 0), (2, 0), (-1, 1), (1, 1), (0, 2)])

    /// Fighters are sent in order: red's, then black's, then any more of red's.
    private static func on(
        _ plan: [String], black: [(Int, Int)], red: [(Int, Int)], thenRed: [(Int, Int)] = []
    ) -> Board {
        var board = Board(target: 100, field: Field(id: .crown, plan: plan))
        for (moves, player) in [(red, Player.red), (black, .black), (thenRed, .red)] {
            for (column, row) in moves { board.place(at: Point(column: column, row: row), by: player) }
        }
        return board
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
