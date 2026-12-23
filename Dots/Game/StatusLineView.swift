import SwiftUI

/// The one line of words over the board. It's there only when it says something the
/// board doesn't.
struct StatusLine: View {
    let text: LocalizedStringKey?

    var body: some View {
        ZStack {
            if let text {
                Text(text)
                    .font(.display(20, relativeTo: .headline))
                    .foregroundStyle(Theme.bone)
                    .multilineTextAlignment(.center)
                    .shadow(color: Theme.void, radius: 6)
                    .contentTransition(.opacity)
                    .transition(.opacity)
                    .accessibilityAddTraits(.updatesFrequently)
            }
        }
        .animation(.easeOut(duration: 0.25), value: text)
        .allowsHitTesting(false)
    }
}

/// What a skill does, while its seal is held.
struct SkillNote: View {
    let skill: Skill

    var body: some View {
        VStack(spacing: 6) {
            Text(skill.title)
                .font(.display(28, relativeTo: .title))
            Text(skill.summary)
                .font(.ui(.callout))
                .fixedSize(horizontal: false, vertical: true)
            Text("Ready again after ^[\(skill.cooldown) move](inflect: true)")
                .font(.ui(.footnote))
                .boneText(0.75)
        }
        .foregroundStyle(Theme.bone)
        .multilineTextAlignment(.center)
        .shadow(color: Theme.void, radius: 6)
        .frame(maxWidth: 340)
        .allowsHitTesting(false)
    }
}

extension View {
    /// Bone text that steps back a little, but not when the player asks for more contrast.
    func boneText(_ opacity: Double) -> some View { modifier(BoneText(opacity: opacity)) }
}

private struct BoneText: ViewModifier {
    let opacity: Double

    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content.foregroundStyle(Theme.bone.opacity(contrast == .increased ? 1 : opacity))
    }
}
