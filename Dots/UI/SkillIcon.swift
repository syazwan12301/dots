import SwiftUI

extension Skill {
    var title: LocalizedStringKey {
        switch self {
        case .clone: "Clone"
        case .devour: "Devour"
        case .ghost: "Ghost Dot"
        }
    }

    var summary: LocalizedStringKey {
        switch self {
        case .clone: "Summon 4 dots in an X around your last dot."
        case .devour: "Turn 1 enemy dot into yours."
        case .ghost: "Let 1 captured dot link with your live dots."
        }
    }

    /// What to do after choosing a skill that needs a target.
    var prompt: LocalizedStringKey {
        switch self {
        case .clone: ""
        case .devour: "Pick an enemy dot"
        case .ghost: "Pick your captured dot"
        }
    }

    /// Why the skill has nothing to act on.
    var noTargetReason: LocalizedStringKey {
        switch self {
        case .clone: "No room around your last dot"
        case .devour: "No enemy dot to take"
        case .ghost: "None of your dots are captured"
        }
    }
}

/// Skill pictures drawn from the game's own dots.
struct SkillIcon: View {
    let skill: Skill
    var color = Theme.ink
    var size: CGFloat = 32

    var body: some View {
        Group {
            switch skill {
            case .clone: clone
            case .devour: devour
            case .ghost: ghost
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var clone: some View {
        ZStack {
            ForEach(0..<4) { corner in
                Circle()
                    .fill(color)
                    .frame(width: size * 0.26, height: size * 0.26)
                    .offset(
                        x: size * (corner % 2 == 0 ? -0.35 : 0.35),
                        y: size * (corner < 2 ? -0.35 : 0.35))
            }
            Circle()
                .strokeBorder(color, lineWidth: size * 0.09)
                .frame(width: size * 0.4, height: size * 0.4)
        }
    }

    /// One dot inside another, bigger one.
    private var devour: some View {
        ZStack {
            Circle().fill(color)
            Circle()
                .fill(color == Theme.red ? Theme.ink : Theme.red)
                .overlay { Circle().strokeBorder(.white, lineWidth: size * 0.07) }
                .frame(width: size * 0.42, height: size * 0.42)
                .offset(x: size * 0.16)
        }
    }

    private var ghost: some View {
        ZStack {
            GhostShape().fill(color)
            HStack(spacing: size * 0.13) {
                Circle().fill(.white).frame(width: size * 0.15)
                Circle().fill(.white).frame(width: size * 0.15)
            }
            .offset(y: -size * 0.1)
        }
        .padding(.horizontal, size * 0.08)
    }
}

/// A rounded top with three waves along the bottom.
private nonisolated struct GhostShape: Shape {
    func path(in rect: CGRect) -> Path {
        let radius = rect.width / 2
        let wave = rect.width / 6
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY - wave))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addArc(
            center: CGPoint(x: rect.midX, y: rect.minY + radius), radius: radius,
            startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - wave))
        for i in 0..<3 {
            let right = rect.maxX - CGFloat(i) * wave * 2
            path.addQuadCurve(
                to: CGPoint(x: right - wave * 2, y: rect.maxY - wave),
                control: CGPoint(x: right - wave, y: rect.maxY + wave))
        }
        path.closeSubpath()
        return path
    }
}
