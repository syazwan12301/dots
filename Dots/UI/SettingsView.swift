import SwiftUI

struct SettingsView: View {
    let layout: MenuLayout
    let onRules: () -> Void
    let onBack: () -> Void

    @AppStorage(StorageKey.sounds) private var sounds = true
    @AppStorage(StorageKey.music) private var music = true
    @AppStorage(StorageKey.ambience) private var ambience = true
    @AppStorage(StorageKey.silentMode) private var silentMode = false
    @AppStorage(StorageKey.haptics) private var haptics = true
    @AppStorage(StorageKey.showThreats) private var showsThreats = true
    @AppStorage(StorageKey.battleSpeed) private var speed = BattleSpeed.full
    @AppStorage(StorageKey.matches) private var matches = 0
    @AppStorage(StorageKey.wins) private var wins = 0
    @State private var confirmsReset = false

    var body: some View {
        VStack(spacing: 0) {
            MenuHeader(title: "", onBack: onBack) { EmptyView() }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Settings")
                        .font(.display(46 * layout.scale, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.bone)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 20)
                        .padding(.bottom, 12)
                    howToPlay
                    battle
                    toggles
                    record
                    notes
                }
                .padding(.horizontal, 28)
                .frame(maxWidth: layout.isWide ? 620 : layout.columnWidth)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .background { Theme.void.opacity(0.72).ignoresSafeArea() }
        .confirmationDialog(
            "Reset wins and matches?", isPresented: $confirmsReset, titleVisibility: .visible
        ) {
            Button("Reset", role: .destructive) {
                matches = 0
                wins = 0
            }
        }
        .onChange(of: music) { Feedback.shared.updateMusic() }
        .onChange(of: ambience) { Feedback.shared.updateMusic() }
        .onChange(of: silentMode) {
            Feedback.shared.updateSession()
            Feedback.shared.updateMusic()
        }
        .onChange(of: [sounds, music, ambience, silentMode, haptics, showsThreats]) { Feedback.shared.play(.tap) }
    }

    private var battle: some View {
        VStack(spacing: 0) {
            toggle("Show threats", detail: "Your fighter raises his guard when he could be captured next", isOn: $showsThreats)
                .toggleStyle(LampToggleStyle())
            ChoiceRow(
                title: "Battle speed", detail: speed == .full ? "Every blow takes its time" : "Short blows, quick answers",
                options: [.init(value: .full, title: "Full"), .init(value: .swift, title: "Swift")],
                minHeight: 62, showsLine: false, selection: $speed)
                .overlay(alignment: .bottom) { Hairline() }
        }
    }

    private var toggles: some View {
        VStack(spacing: 0) {
            toggle("Sound effects", detail: "Fighters, rings and results", isOn: $sounds)
            toggle("Music", detail: "A slow score under the battle", isOn: $music)
            toggle("Ambience", detail: "Wind, ash and distant fire", isOn: $ambience)
            toggle("Play in silent mode", detail: "Even when your device is silenced", isOn: $silentMode)
            toggle("Haptics", detail: "Impacts you can feel", isOn: $haptics)
        }
        .toggleStyle(LampToggleStyle())
    }

    private func toggle(
        _ title: LocalizedStringKey, detail: LocalizedStringKey, isOn: Binding<Bool>
    ) -> some View {
        Toggle(isOn: isOn) { SettingLabel(title: title, detail: Text(detail)) }
            .settingRow()
    }

    private var howToPlay: some View {
        Button(action: onRules) {
            HStack {
                SettingLabel(title: "How to play", detail: nil)
                Spacer(minLength: 12)
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Theme.bronze)
                    .padding(.trailing, 8)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .settingRow()
    }

    private var record: some View {
        HStack {
            SettingLabel(title: "Record", detail: Text("^[\(wins) win](inflect: true) in ^[\(matches) match](inflect: true)"))
                .accessibilityElement(children: .combine)
            Spacer(minLength: 12)
            Button("Reset") { confirmsReset = true }
                .buttonStyle(QuietButtonStyle())
                .disabled(matches == 0)
                .accessibilityLabel("Reset wins and matches")
        }
        .settingRow()
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("""
                The game collects no data. Your settings and match history are kept on your device, and in \
                your own backup if you make one. Deleting the app removes them from the device. There are \
                no accounts, ads or analytics.
                """)
            Text("Version \(version)")
        }
        .font(.ui(.footnote))
        .foregroundStyle(Theme.bone.opacity(0.7))
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, 20)
    }

    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–"
    }
}

private struct SettingLabel: View {
    let title: LocalizedStringKey
    let detail: Text?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.ui(.body))
                .foregroundStyle(Theme.bone)
            detail?
                .font(.ui(.footnote))
                .foregroundStyle(Theme.bone.opacity(0.75))
        }
        .multilineTextAlignment(.leading)
    }
}

private extension View {
    func settingRow() -> some View {
        padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 62, alignment: .leading)
            .overlay(alignment: .bottom) { Hairline() }
    }
}

/// A lamp on a bronze wire: hollow and dark on the left when off, burning on the right when on.
struct LampToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        let isOn = configuration.isOn
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 0)
                ZStack(alignment: isOn ? .trailing : .leading) {
                    Rectangle()
                        .fill(Theme.bronze.opacity(isOn ? 0.9 : 0.5))
                        .frame(height: 1)
                    Circle()
                        .fill(Theme.void)
                        .strokeBorder(isOn ? Theme.corona : Theme.ash, lineWidth: isOn ? 2.25 : 1.25)
                        .overlay {
                            Circle().fill(Theme.corona).frame(width: 6, height: 6).opacity(isOn ? 1 : 0)
                        }
                        .frame(width: 24, height: 24)
                        .shadow(color: Theme.corona.opacity(isOn ? 0.6 : 0), radius: 6)
                }
                .frame(width: 50, height: 30)
                .padding(.trailing, 2)
            }
            .contentShape(.rect)
            .animation(.easeOut(duration: 0.22), value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

#Preview {
    GeometryReader { proxy in
        SettingsView(layout: MenuLayout(size: proxy.size), onRules: {}, onBack: {})
    }
    .background(Theme.void)
}
