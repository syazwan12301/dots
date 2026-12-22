import SwiftUI

/// Moves between the home screen and the match in progress.
struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(StorageKey.skills) private var loadout = Loadout.standard
    @State private var match: GameModel?
    @State private var setup: MatchOptions.Opponent?
    @State private var showsSettings = false

    var body: some View {
        ZStack {
            if let match {
                GameView(model: match, isPaused: showsSettings || scenePhase != .active) {
                    showsSettings = true
                } onExit: {
                    self.match = nil
                }
                .transition(.opacity)
            } else {
                HomeView { opponent in
                    Feedback.shared.play(.tap)
                    setup = opponent
                } onSettings: {
                    showsSettings = true
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: match == nil)
        .sheet(item: $setup) { opponent in
            SetupView(opponent: opponent) { options in
                Feedback.shared.play(.tap)
                var options = options
                options.skills = loadout.skills
                match = GameModel(options: options)
                setup = nil
            }
        }
        .sheet(isPresented: $showsSettings) { SettingsView() }
        // The game is drawn on white paper, so keep the whole app light.
        .preferredColorScheme(.light)
        .onChange(of: scenePhase, initial: true) {
            if scenePhase == .active {
                Feedback.shared.updateMusic()
            } else {
                Feedback.shared.pauseMusic()
            }
        }
    }
}

#Preview {
    ContentView()
}
