import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(StorageKey.sounds) private var sounds = true
    @AppStorage(StorageKey.music) private var music = true
    @AppStorage(StorageKey.silentMode) private var silentMode = false
    @AppStorage(StorageKey.haptics) private var haptics = true
    @AppStorage(StorageKey.matches) private var matches = 0
    @AppStorage(StorageKey.wins) private var wins = 0
    @State private var confirmsReset = false

    var body: some View {
        NavigationStack {
            List {
                Section("Sound & feel") {
                    toggle("Sound effects", detail: "Dots, captures and results",
                           icon: "speaker.wave.2.fill", isOn: $sounds)
                    toggle("Music", detail: "A calm tune while you play",
                           icon: "music.note", isOn: $music)
                    toggle("Play in silent mode", detail: "Hear the game even when your device is silenced",
                           icon: "bell.slash.fill", isOn: $silentMode)
                    toggle("Haptics", detail: "Taps you can feel",
                           icon: "iphone.radiowaves.left.and.right", isOn: $haptics)
                }

                Section("Game") {
                    NavigationLink {
                        RulesPages()
                            .navigationTitle("How to play")
                            .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("How to play", systemImage: "questionmark.circle.fill")
                    }
                    Button("Reset wins and matches", systemImage: "arrow.counterclockwise") {
                        confirmsReset = true
                    }
                    .disabled(matches == 0)
                }

                Section {
                    LabeledContent("Version", value: version)
                }
            }
            .font(.game(.body, weight: .semibold))
            .foregroundStyle(Theme.ink)
            .scrollContentBackground(.hidden)
            .background(Theme.paper)
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .confirmationDialog(
                "Reset wins and matches?", isPresented: $confirmsReset, titleVisibility: .visible
            ) {
                Button("Reset", role: .destructive) {
                    matches = 0
                    wins = 0
                }
            }
        }
        .tint(Theme.ink)
        .onChange(of: music) { Feedback.shared.updateMusic() }
        .onChange(of: silentMode) {
            Feedback.shared.updateSession()
            Feedback.shared.updateMusic()
            Feedback.shared.play(.tap)
        }
        .onChange(of: sounds) { Feedback.shared.play(.tap) }
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }

    private func toggle(
        _ title: LocalizedStringKey, detail: LocalizedStringKey, icon: String, isOn: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isOn) {
            Label {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    Text(detail)
                        .font(.game(.footnote, weight: .medium))
                        .foregroundStyle(Theme.ink.opacity(0.65))
                }
            } icon: {
                Image(systemName: icon)
            }
        }
        .tint(Theme.red)
    }
}

#Preview {
    SettingsView()
}
