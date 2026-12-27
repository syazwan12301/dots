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
                    .shade()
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
    /// The oath that changes it for this player.
    var oath: Oath?

    @Environment(\.interfaceScale) private var scale

    var body: some View {
        VStack(spacing: 6) {
            Text(skill.title)
                .font(.display(28, relativeTo: .title))
            Text(skill.summary)
                .font(.ui(.callout))
                .fixedSize(horizontal: false, vertical: true)
            if let oath {
                Text(oath.summary)
                    .font(.ui(.callout))
                    .foregroundStyle(Theme.corona)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("Ready again after ^[\(skill.cooldown) move](inflect: true)")
                .font(.ui(.footnote))
                .boneText(0.85)
        }
        .foregroundStyle(Theme.bone)
        .multilineTextAlignment(.center)
        .shade()
        .frame(maxWidth: 340 * max(1, scale))
        .allowsHitTesting(false)
    }
}

extension MissedTap {
    /// `opponent` as in the middle of a sentence: "Skaiv" or "the Brood".
    func words(opponent: String) -> LocalizedStringResource {
        switch self {
        case .waiting: "Wait for \(opponent)"
        case .offField: "Off the field"
        case .fallen: "One of the fallen stands there"
        case .colossus: "The giant stands there"
        case .wall: "Walled off"
        case .captured: "Captured ground"
        case .taken: "Taken"
        case .unmarked: "Choose a marked square"
        }
    }
}

extension View {
    /// A soft patch of dark behind words over the field, whose slabs and light can be bright.
    func shade() -> some View {
        background {
            Theme.void.opacity(0.62)
                .clipShape(.rect(cornerRadius: 16))
                .padding(.horizontal, -18)
                .padding(.vertical, -10)
                .blur(radius: 12)
        }
    }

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
