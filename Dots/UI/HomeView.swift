import SwiftUI

struct HomeView: View {
    let onPlay: (MatchOptions.Opponent) -> Void
    let onSettings: () -> Void

    @AppStorage(StorageKey.matches) private var matches = 0
    @AppStorage(StorageKey.wins) private var wins = 0
    @AppStorage(StorageKey.skills) private var loadout = Loadout.standard
    @State private var showsRules = false
    @State private var showsSkills = false

    private let picture = Board(
        black: [(2, 0), (1, 1), (3, 1), (1, 2), (4, 2), (2, 3), (3, 3)],
        red: [(2, 1), (2, 2), (3, 2), (5, 1), (0, 3), (5, 3)]
    )

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                IconButton(title: "How to play", systemImage: "questionmark") { showsRules = true }
                Spacer()
                IconButton(title: "Settings", systemImage: "gearshape.fill", action: onSettings)
            }

            Spacer(minLength: 12)

            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 270)
                .accessibilityLabel("dots")
            Text("Surround. Capture. Win.")
                .font(.game(.title3, weight: .semibold))
                .foregroundStyle(Theme.ink.opacity(0.7))
                .padding(.top, 8)

            MiniBoard(board: picture, columns: 6, rows: 4, showsGrid: false)
                .frame(maxWidth: 300, maxHeight: 210)
                .padding(.vertical, 16)

            Spacer(minLength: 12)

            if matches > 0 {
                HStack(spacing: 10) {
                    stat("Matches", value: matches)
                    stat("Wins", value: wins)
                    stat("Win rate", value: wins * 100 / matches, suffix: "%")
                }
                .padding(.bottom, 16)
            }

            VStack(spacing: 12) {
                modeButton(
                    "Play Computer", detail: "Sharpen your skills solo",
                    icon: "cpu", fill: Theme.highlighter
                ) { onPlay(.computer) }
                modeButton(
                    "2 Players", detail: "Face a friend on this device",
                    icon: "person.2.fill", fill: .white
                ) { onPlay(.friend) }
                skillsButton
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { PaperBackground() }
        .sheet(isPresented: $showsRules) { RulesView() }
        .sheet(isPresented: $showsSkills) { SkillsView() }
    }

    private var skillsButton: some View {
        Button { showsSkills = true } label: {
            HStack(spacing: 10) {
                Text("Skills").font(.game(.title3, weight: .heavy))
                Spacer(minLength: 0)
                ForEach(0..<Loadout.slotCount, id: \.self) { index in
                    ZStack {
                        if index < loadout.skills.count {
                            SkillIcon(skill: loadout.skills[index], size: 24)
                        } else {
                            Image(systemName: "plus").opacity(0.4)
                        }
                    }
                    .frame(width: 40, height: 40)
                    .background(Theme.paper, in: .rect(cornerRadius: 12))
                    .overlay {
                        RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.gridLine, lineWidth: 2)
                    }
                }
                Image(systemName: "chevron.right")
            }
        }
        .buttonStyle(ChunkyButtonStyle())
        .accessibilityLabel("Skills")
        .accessibilityValue("\(loadout.skills.count) of \(Loadout.slotCount) slots filled")
    }

    private func stat(_ title: LocalizedStringKey, value: Int, suffix: String = "") -> some View {
        VStack(spacing: 2) {
            Text("\(value)\(suffix)")
                .font(.game(.title3, weight: .heavy))
                .monospacedDigit()
            Text(title)
                .font(.game(.caption, weight: .semibold))
                .foregroundStyle(Theme.ink.opacity(0.65))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.white, in: .rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.gridLine, lineWidth: 2) }
        .accessibilityElement(children: .combine)
    }

    private func modeButton(
        _ title: LocalizedStringKey, detail: LocalizedStringKey, icon: String, fill: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 24, weight: .bold))
                    .frame(width: 36)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.game(.title3, weight: .heavy))
                    Text(detail).font(.game(.subheadline, weight: .medium))
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .accessibilityHidden(true)
            }
        }
        .buttonStyle(ChunkyButtonStyle(fill: fill))
    }
}

#Preview {
    HomeView(onPlay: { _ in }, onSettings: {})
}
