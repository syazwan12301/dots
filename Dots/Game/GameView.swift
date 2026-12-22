import SpriteKit
import SwiftUI

/// One match: the score at the top and the board below.
struct GameView: View {
    let model: GameModel
    let onExit: () -> Void

    @State private var scene = GameScene(size: CGSize(width: 320, height: 440))

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Button("Menu", systemImage: "chevron.left", action: onExit)
                    .frame(minWidth: 44, minHeight: 44)
                Spacer()
                Button("New Game", systemImage: "arrow.counterclockwise") { model.restart() }
                    .frame(minWidth: 44, minHeight: 44)
            }

            HStack(spacing: 12) {
                ScoreCard(model: model, player: .black)
                ScoreCard(model: model, player: .red)
            }

            Text(status)
                .font(.headline)

            SpriteView(scene: scene)
                .accessibilityLabel("Game board")
        }
        .padding(.horizontal)
        .background(Color.white)
        .onAppear {
            scene.onPlace = { model.place(at: $0) }
        }
        .onChange(of: model.board, initial: true) {
            scene.show(model.board, acceptsMoves: !model.isComputerTurn)
        }
    }

    private var status: String {
        let board = model.board
        if board.isFinished {
            guard let winner = board.leader else { return "Draw!" }
            let name = model.name(of: winner)
            return name == "You" ? "You win!" : "\(name) wins!"
        }
        if model.isComputerTurn { return "Computer is thinking…" }
        let name = model.name(of: board.current)
        return name == "You" ? "Your turn" : "\(name)'s turn"
    }
}

private struct ScoreCard: View {
    let model: GameModel
    let player: Player

    var body: some View {
        let isActive = model.board.current == player && !model.board.isFinished
        let color: Color = player == .black ? .black : .red

        HStack {
            Image(systemName: player == .black ? "circle.fill" : "circle")
                .accessibilityHidden(true)
            Text(model.name(of: player))
            Spacer()
            Text("\(model.board.score(for: player))")
                .font(.title2.bold())
                .monospacedDigit()
        }
        .foregroundStyle(color)
        .padding(12)
        .background(color.opacity(isActive ? 0.12 : 0.03), in: .rect(cornerRadius: 12))
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .stroke(color, lineWidth: isActive ? 2 : 0)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    GameView(model: GameModel(opponent: .friend)) {}
}
