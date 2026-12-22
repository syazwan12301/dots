import SwiftUI

/// Shows the menu, or the match in progress.
struct ContentView: View {
    @State private var match: GameModel?

    var body: some View {
        Group {
            if let match {
                GameView(model: match) { self.match = nil }
            } else {
                menu
            }
        }
        // The board is drawn as white paper, so keep the whole app light.
        .preferredColorScheme(.light)
    }

    private var menu: some View {
        VStack(spacing: 16) {
            Text("dots")
                .font(.system(size: 64, weight: .black, design: .rounded))
            Text("Connect your dots around enemy dots to capture them.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .padding(.bottom, 24)

            Button { match = GameModel(opponent: .computer) } label: {
                Label("Play Computer", systemImage: "cpu")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)

            Button { match = GameModel(opponent: .friend) } label: {
                Label("2 Players", systemImage: "person.2.fill")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .controlSize(.large)
        .tint(.black)
        .padding(32)
        .frame(maxWidth: 420)
    }
}

#Preview {
    ContentView()
}
