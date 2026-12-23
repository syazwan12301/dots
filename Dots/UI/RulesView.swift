import SwiftUI

/// The rules in a sheet of their own.
struct RulesView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            RulesPages()
                .navigationTitle("How to play")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        .tint(Theme.ink)
    }
}

/// One rule per page, each with a real position from the game.
struct RulesPages: View {
    @State var page = 0

    private struct Page: Identifiable {
        let id: Int
        let title: LocalizedStringKey
        let text: LocalizedStringKey
        let board: Board
    }

    private let pages = [
        Page(id: 0, title: "Place a dot",
             text: "Take turns. Tap any empty crossing to place one dot. The paper never ends: drag to move, pinch to zoom.",
             board: Board(black: [(2, 1), (3, 3)], red: [(2, 2), (1, 3)])),
        Page(id: 1, title: "Surround to capture",
             text: "Close a loop around enemy dots, straight or diagonal. Each dot inside is 1 point.",
             board: Board(black: [(2, 1), (1, 2), (3, 2), (2, 3)], red: [(2, 2), (4, 1), (0, 3)])),
        Page(id: 2, title: "Take them back",
             text: "Surround an enemy loop and your captured dots go free. Captured dots can't be used in a loop.",
             board: Board(
                black: [(2, 1), (1, 2), (3, 2), (2, 3)],
                red: [(2, 2)]
             ).adding(red: [(2, 0), (1, 1), (3, 1), (0, 2), (4, 2), (1, 3), (3, 3), (2, 4)])),
        Page(id: 3, title: "Reach the score first",
             text: "You choose the score before each match. The first player to reach it wins.",
             board: Board(
                black: [(1, 0), (0, 1), (2, 1), (0, 2), (3, 2), (1, 3), (2, 3)],
                red: [(1, 1), (1, 2), (2, 2), (4, 3)])),
        Page(id: 4, title: "Use your skills",
             text: "Each player brings up to 3 skills. Use 1 per turn, then place your dot. Clone, shown here, adds 4 dots in an X. Cooldowns count your own moves.",
             board: Board(black: [(2, 2), (1, 1), (3, 1), (1, 3), (3, 3)], red: [(0, 2), (4, 0)])),
    ]

    var body: some View {
        TabView(selection: $page) {
            ForEach(pages) { page in
                VStack(spacing: 16) {
                    MiniBoard(board: page.board, columns: 5, rows: 5)
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 320)
                        .padding(12)
                        .background(.white, in: .rect(cornerRadius: 24))
                        .overlay {
                            RoundedRectangle(cornerRadius: 24).strokeBorder(Theme.ink, lineWidth: 2.5)
                        }
                    Text(page.title)
                        .font(.game(.title2, weight: .heavy))
                        .accessibilityAddTraits(.isHeader)
                    Text(page.text)
                        .font(.game(.body, weight: .medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(Theme.ink.opacity(0.75))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: 440)
                .padding(24)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                ForEach(pages) { item in
                    Circle()
                        .fill(item.id == page ? Theme.ink : Theme.gridLine)
                        .frame(width: 10, height: 10)
                }
            }
            .padding(.bottom, 16)
            .accessibilityHidden(true)
        }
        .background(Theme.paper.ignoresSafeArea())
    }
}

private extension Board {
    func adding(red: [(Int, Int)]) -> Board {
        var board = self
        for (column, row) in red { board.place(at: Point(column: column, row: row), by: .red) }
        return board
    }
}

#Preview {
    RulesView()
}
