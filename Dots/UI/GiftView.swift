import SwiftUI

/// One of a few things to take: a skill at dusk, or a gift after a battle. A fourth skill
/// asks which one stays behind.
struct GiftView: View {
    let layout: MenuLayout
    let title: LocalizedStringKey
    /// A line under the title.
    let detail: LocalizedStringKey
    let gifts: [Gift]
    /// The skills the player carries, if all slots are taken.
    var fullLoadout: [Skill] = []
    let standing: Int
    let most: Int
    /// The place of the gift in the list, and the skill to leave for it.
    let onTake: (Int, Skill?) -> Void
    /// Goes on without a gift, or nil if one has to be taken.
    var onSkip: (() -> Void)?
    let onBack: () -> Void

    // Open, so that a test can begin at the question.
    @State var chosen: Int?
    /// Whether the question is now what to leave behind.
    @State var isReplacing = false
    @State private var left: Skill?

    private var gift: Gift? { chosen.flatMap { gifts.indices.contains($0) ? gifts[$0] : nil } }

    var body: some View {
        MenuScreen(title: "", layout: layout, onBack: isReplacing ? { ask(false) } : onBack) {
            Banners(standing: standing, most: most).padding(.trailing, 14)
        } top: {
            EmptyView()
        } words: {
            VStack(spacing: 0) {
                VStack(spacing: 4) {
                    Text(isReplacing ? "Leave one behind" : title)
                        .font(.display(40 * layout.scale, relativeTo: .largeTitle))
                        .foregroundStyle(Theme.bone)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    Text(isReplacing ? "Three skills are all you can carry." : detail)
                        .font(.ui(.callout))
                        .foregroundStyle(Theme.bone.opacity(0.82))
                }
                .multilineTextAlignment(.center)
                .padding(.bottom, 14)
                rows
            }
            .id(isReplacing)
            .transition(.asymmetric(
                insertion: .opacity.animation(.easeOut(duration: 0.25).delay(0.1)),
                removal: .opacity.animation(.easeIn(duration: 0.1))))
        } action: {
            VStack(spacing: 6) {
                Button(action: act) { actionTitle }
                    .buttonStyle(BronzeButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(isReplacing ? left == nil : chosen == nil)
                if let onSkip, !isReplacing {
                    Button("Take nothing", action: onSkip)
                        .buttonStyle(ChoiceButtonStyle(isSelected: false))
                }
            }
        }
        .announcesPage(isReplacing)
    }

    @ViewBuilder private var rows: some View {
        VStack(spacing: 0) {
            if isReplacing {
                ForEach(Array(fullLoadout.enumerated()), id: \.element) { order, skill in
                    row(.skill(skill), isChosen: left == skill, order: order) { left = skill }
                }
            } else {
                ForEach(Array(gifts.enumerated()), id: \.element) { index, gift in
                    row(gift, isChosen: chosen == index, order: index) { chosen = index }
                }
            }
        }
    }

    private func row(_ gift: Gift, isChosen: Bool, order: Int, choose: @escaping () -> Void) -> some View {
        Button {
            guard !isChosen else { return }
            choose()
            Feedback.shared.play(.tap)
        } label: {
            PackRow(gift: gift, isChosen: isChosen, isCompact: gifts.count > 3 || layout.isShort)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .arrives(order + 1)
    }

    private var actionTitle: Text {
        if isReplacing {
            guard let left else { return Text("Choose the one to leave") }
            return Text("Leave \(Text(left.title))")
        }
        return switch gift {
        case .skill(let skill): Text("Take \(Text(skill.title))")
        case .oath: Text("Swear this oath")
        case nil: Text("Choose one")
        }
    }

    private func act() {
        guard let chosen, let gift else { return }
        if case .skill = gift, !fullLoadout.isEmpty, left == nil {
            Feedback.shared.play(.tap)
            ask(true)
        } else {
            onTake(chosen, left)
        }
    }

    private func ask(_ isReplacing: Bool) {
        withAnimation {
            self.isReplacing = isReplacing
            left = nil
        }
    }
}

/// A skill or an oath with the sentence that says what it does.
struct PackRow: View {
    let gift: Gift
    var isChosen = false
    /// Moves until the skill is ready.
    var movesLeft = 0
    /// Whether an oath has the skill it needs.
    var isAwake = true
    var isCompact = false

    @Environment(\.interfaceScale) private var scale

    var body: some View {
        HStack(spacing: 18) {
            seal
                .frame(width: size * 1.25)
                .opacity(isAwake ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 2) {
                title
                    .font(.display(isCompact ? 20 : 22, relativeTo: .title3))
                    .foregroundStyle(isChosen ? Theme.corona : Theme.bone)
                summary
                    .font(.ui(isCompact ? .footnote : .subheadline))
                    .foregroundStyle(Theme.bone.opacity(0.88))
                note
                    .font(.ui(.footnote))
                    .foregroundStyle(Theme.bone.opacity(0.7))
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, isCompact ? 8 : 12)
        .frame(minHeight: 60)
        .overlay(alignment: .top) { Hairline() }
        .contentShape(.rect)
        .animation(.easeOut(duration: 0.2), value: isChosen)
        .accessibilityElement(children: .combine)
    }

    private var size: CGFloat { (isCompact ? 40 : 46) * max(1, scale) }

    @ViewBuilder private var seal: some View {
        switch gift {
        case .skill(let skill):
            Seal(skill: skill, look: isChosen ? .lit : .open, size: size, isSelected: isChosen)
        case .oath(let oath):
            OathSeal(oath: oath, isLit: isChosen, size: size)
        }
    }

    private var title: Text {
        switch gift {
        case .skill(let skill): Text(skill.title)
        case .oath(let oath): Text(oath.title)
        }
    }

    private var summary: Text {
        switch gift {
        case .skill(let skill): Text(skill.summary)
        case .oath(let oath): Text(oath.summary)
        }
    }

    @ViewBuilder private var note: some View {
        switch gift {
        case .skill(let skill):
            if movesLeft > 0 {
                Text("Ready in ^[\(movesLeft) move](inflect: true)")
            } else {
                Text("Ready again after \(skill.cooldown) moves")
            }
        case .oath(let oath):
            if !isAwake, let skill = oath.skill {
                Text("Sleeps until you carry \(Text(skill.title))")
            } else {
                Text("Oath, until dawn")
            }
        }
    }
}

/// An oath is cut into a square stone standing on its corner, so it can't be taken for a skill.
struct OathSeal: View {
    let oath: Oath
    var isLit = false
    let size: CGFloat

    var body: some View {
        let ink = isLit ? Theme.corona : Theme.bone
        ZStack {
            Group {
                Rectangle().fill(LinearGradient(
                    colors: [Color(red: 0.16, green: 0.175, blue: 0.2), Theme.void], startPoint: .leading, endPoint: .trailing))
                Rectangle().strokeBorder(isLit ? Theme.corona : Theme.bronze, lineWidth: isLit ? 1.75 : 1.25)
                Rectangle().strokeBorder(Theme.bronze.opacity(0.4), lineWidth: 1).padding(3)
            }
            .rotationEffect(.degrees(45))
            .frame(width: size * 0.76, height: size * 0.76)
            if let skill = oath.skill {
                SkillIcon(skill: skill, color: ink, size: size * 0.42)
            } else {
                ForceMark(player: .black, size: size * 0.42)
            }
        }
        .frame(width: size, height: size)
        .shadow(color: Theme.corona.opacity(isLit ? 0.5 : 0), radius: size * 0.12)
        .animation(.easeOut(duration: 0.3), value: isLit)
        .accessibilityHidden(true)
    }
}

/// What a lord has sworn to, in one sentence. Without it his rings look like a mistake.
struct OathLine: View {
    let oath: Oath

    var body: some View {
        Text("\(Text(oath.title).fontWeight(.semibold).foregroundStyle(Theme.corona)): \(Text(oath.summary))")
            .font(.ui(.subheadline))
            .foregroundStyle(Theme.bone.opacity(0.88))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Everything the player carries through the night.
struct PackView: View {
    let run: NightRun
    let layout: MenuLayout
    let onClose: () -> Void
    let onGiveUp: () -> Void

    @State private var confirms = false

    var body: some View {
        VStack(spacing: 0) {
            MenuHeader(title: "What you carry", onBack: onClose) { EmptyView() }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(run.skills) { skill in
                        PackRow(gift: .skill(skill), movesLeft: run.cooldowns[skill] ?? 0)
                    }
                    ForEach(run.oaths) { oath in
                        PackRow(gift: .oath(oath), isAwake: run.isAwake(oath))
                    }
                    Hairline()
                    Text("Skills go on cooling from battle to battle.")
                        .font(.ui(.footnote))
                        .foregroundStyle(Theme.bone.opacity(0.75))
                        .padding(.vertical, 16)
                    Button("Give up this night") { confirms = true }
                        .buttonStyle(QuietButtonStyle())
                }
                .padding(.horizontal, 24)
                .frame(maxWidth: layout.columnWidth)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .background { Theme.void.opacity(0.94).ignoresSafeArea() }
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, onClose)
        .confirmationDialog("Give up this night?", isPresented: $confirms, titleVisibility: .visible) {
            Button("Give up", role: .destructive, action: onGiveUp)
        } message: {
            Text("The soldiers you brought home stay home.")
        }
    }
}
