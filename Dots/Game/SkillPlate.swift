import SwiftUI

/// A skill that somebody has just used.
struct Casting: Equatable {
    let skill: Skill
    let player: Player
    /// The caster's name, or nil when it was the one holding the phone.
    let name: String?
    let start: Date
}

/// The name of a skill as it strikes: letters cut in metal, lit from within by the blow and
/// gone again. It stands where the status line does, clear of the fighters.
struct SkillPlate: View {
    let casting: Casting

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimsFlashes
    @Environment(\.interfaceScale) private var scale

    var body: some View {
        let force = Theme.color(for: casting.player)
        Performed(start: casting.start, length: Beat.plateShown.end) { time in
            if let time {
                let light = Beat.plateLight(time) * (dimsFlashes ? 0.6 : 1)
                VStack(spacing: 2) {
                    if let name = casting.name {
                        Text(name)
                            .font(.ui(.footnote, weight: .medium))
                            .foregroundStyle(Theme.bone)
                    }
                    HStack(spacing: 10) {
                        line(at: time, from: .trailing, force: force)
                        SkillIcon(skill: casting.skill, color: force.mix(with: Heat.lit(force), by: light), size: 26 * scale)
                        Text(casting.skill.title)
                            .font(.display(30, relativeTo: .title))
                            .foregroundStyle(
                                Theme.bone.mix(with: Heat.lit(force), by: light)
                                    .shadow(.inner(color: Theme.void.opacity(0.7 * (1 - light)), radius: 1, y: 1.5)))
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .layoutPriority(1)
                        line(at: time, from: .leading, force: force)
                    }
                    .shadow(color: force.opacity(0.85 * light), radius: 12)
                }
                .shade()
                .scaleEffect(reduceMotion ? 1 : Beat.plateSpread(time))
                .opacity(Beat.plateShown(time))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .allowsHitTesting(false)
        // The status line says it too.
        .accessibilityHidden(true)
    }

    /// Runs outwards from the name with the blow.
    private func line(at time: Double, from start: UnitPoint, force: Color) -> some View {
        LinearGradient(
            colors: [force, Theme.bronze.opacity(0)],
            startPoint: start, endPoint: start == .leading ? .trailing : .leading)
            .frame(height: 1.5)
            .scaleEffect(x: reduceMotion ? 1 : Beat.plateLine(time), anchor: start)
    }
}
