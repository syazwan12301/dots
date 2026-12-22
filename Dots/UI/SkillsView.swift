import SwiftUI

/// Chooses which skills to bring into matches.
struct SkillsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(StorageKey.skills) private var loadout = Loadout.standard

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Skills")
                    .font(.game(.title2, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                IconButton(title: "Close", systemImage: "xmark") { dismiss() }
            }
            .padding(20)

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        ForEach(0..<Loadout.slotCount, id: \.self) { index in
                            slot(index < loadout.skills.count ? loadout.skills[index] : nil, number: index + 1)
                        }
                    }
                    Text("Use 1 skill per turn, then place your dot as usual. Your opponent gets the same skills.")
                        .font(.game(.subheadline, weight: .medium))
                        .foregroundStyle(Theme.ink.opacity(0.65))
                        .fixedSize(horizontal: false, vertical: true)

                    Text("All skills")
                        .font(.game(.headline, weight: .heavy))
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 8)
                    ForEach(Skill.allCases) { skill in card(skill) }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
        }
        .foregroundStyle(Theme.ink)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background(Theme.paper.ignoresSafeArea())
        .animation(.snappy, value: loadout)
    }

    @ViewBuilder
    private func slot(_ skill: Skill?, number: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 20)
        if let skill {
            Button { toggle(skill) } label: {
                VStack(spacing: 8) {
                    SkillIcon(skill: skill, size: 40)
                    Text(skill.title)
                        .font(.game(.subheadline))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(8)
                .frame(maxWidth: .infinity, minHeight: 108)
                .background(Theme.highlighter.opacity(0.45), in: shape)
                .overlay { shape.strokeBorder(Theme.ink, lineWidth: 2.5) }
                .overlay(alignment: .topTrailing) {
                    Image(systemName: "minus.circle.fill")
                        .padding(8)
                        .accessibilityHidden(true)
                }
                .contentShape(shape)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Removes it from slot \(number)")
        } else {
            VStack(spacing: 8) {
                Image(systemName: "plus").font(.system(size: 24, weight: .bold))
                Text("Slot \(number)").font(.game(.subheadline))
            }
            .foregroundStyle(Theme.ink.opacity(0.5))
            .frame(maxWidth: .infinity, minHeight: 108)
            .background(.white, in: shape)
            .overlay {
                shape.strokeBorder(Theme.ink.opacity(0.35), style: StrokeStyle(lineWidth: 2.5, dash: [7, 6]))
            }
            .accessibilityElement(children: .combine)
            .accessibilityValue("Empty")
        }
    }

    private func card(_ skill: Skill) -> some View {
        let isEquipped = loadout.skills.contains(skill)
        return HStack(spacing: 14) {
            SkillIcon(skill: skill, size: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(skill.title).font(.game(.headline, weight: .heavy))
                Text(skill.summary)
                    .font(.game(.subheadline, weight: .medium))
                    .foregroundStyle(Theme.ink.opacity(0.75))
                    .fixedSize(horizontal: false, vertical: true)
                Label("\(skill.cooldown) moves", systemImage: "hourglass")
                    .font(.game(.footnote))
                    .foregroundStyle(Theme.ink.opacity(0.65))
                    .accessibilityLabel("Cooldown: \(skill.cooldown) moves")
            }
            Spacer(minLength: 0)
            Button { toggle(skill) } label: {
                Text(isEquipped ? "Remove" : "Equip")
                    .font(.game(.subheadline))
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(isEquipped ? .white : Theme.highlighter, in: .capsule)
                    .overlay { Capsule().strokeBorder(Theme.ink, lineWidth: 2) }
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .disabled(!isEquipped && loadout.isFull)
            .opacity(!isEquipped && loadout.isFull ? 0.4 : 1)
        }
        .padding(16)
        .background(.white, in: .rect(cornerRadius: 20))
        .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(Theme.gridLine, lineWidth: 2) }
        .accessibilityElement(children: .contain)
    }

    private func toggle(_ skill: Skill) {
        if loadout.skills.contains(skill) { loadout.remove(skill) } else { loadout.equip(skill) }
        Feedback.shared.play(.tap)
    }
}

#Preview {
    SkillsView()
}
