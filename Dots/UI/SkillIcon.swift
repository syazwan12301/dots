import SwiftUI

extension Skill {
    var title: LocalizedStringKey {
        switch self {
        case .clone: "Clone"
        case .devour: "Devour"
        case .ghost: "Ghost Dot"
        case .double: "Double"
        case .bomb: "Bomb"
        case .wall: "Wall"
        case .twist: "Twist"
        case .bounty: "Bounty"
        case .suicide: "Suicide"
        }
    }

    var summary: LocalizedStringKey {
        switch self {
        case .clone: "Summon 4 dots in an X around your last dot."
        case .devour: "Turn 1 enemy dot into yours."
        case .ghost: "Let 1 captured dot link with your live dots."
        case .double: "Place 2 dots this turn."
        case .bomb: "Clear a 3×3 box, including your own dots."
        case .wall: "Block 1 empty spot for the whole match."
        case .twist: "Turn a 3×3 box a quarter turn clockwise."
        case .bounty: "Make 1 enemy dot worth 3 points."
        case .suicide: "Remove 1 of your captured dots. Your enemy loses its points."
        }
    }

    /// What to do after choosing a skill that needs a target.
    var prompt: LocalizedStringKey {
        switch self {
        case .clone, .double: ""
        case .devour: "Pick an enemy dot"
        case .ghost: "Pick your captured dot"
        case .bomb, .twist: "Pick the middle of a 3×3 box"
        case .wall: "Pick an empty spot"
        case .bounty: "Pick an enemy dot"
        case .suicide: "Pick your captured dot"
        }
    }

    /// Why the skill has nothing to act on.
    var noTargetReason: LocalizedStringKey {
        switch self {
        case .clone: "No room around your last dot"
        case .devour: "No enemy dot to take"
        case .ghost, .suicide: "None of your dots are captured"
        case .bounty: "No enemy dot to mark"
        case .double, .bomb, .wall, .twist: "Nothing to use it on yet"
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
            case .double: double
            case .bomb: bomb
            case .wall: wall
            case .twist: twist
            case .bounty: bounty
            case .suicide: suicide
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
                .fill(accent)
                .overlay { Circle().strokeBorder(.white, lineWidth: size * 0.07) }
                .frame(width: size * 0.42, height: size * 0.42)
                .offset(x: size * 0.16)
        }
    }

    private var double: some View {
        ZStack {
            Circle().fill(color)
                .frame(width: size * 0.5, height: size * 0.5)
                .offset(x: -size * 0.22, y: size * 0.2)
            Circle().fill(color)
                .frame(width: size * 0.5, height: size * 0.5)
                .offset(x: size * 0.22, y: -size * 0.2)
        }
    }

    /// A round bomb with a lit fuse.
    private var bomb: some View {
        ZStack {
            Circle().fill(color)
                .frame(width: size * 0.7, height: size * 0.7)
                .offset(x: -size * 0.08, y: size * 0.12)
            Capsule().fill(color)
                .frame(width: size * 0.1, height: size * 0.34)
                .rotationEffect(.degrees(45))
                .offset(x: size * 0.22, y: -size * 0.2)
            Image(systemName: "sparkle")
                .font(.system(size: size * 0.36, weight: .black))
                .foregroundStyle(accent)
                .offset(x: size * 0.36, y: -size * 0.34)
        }
    }

    private var wall: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.16)
                .strokeBorder(color, lineWidth: size * 0.1)
            Image(systemName: "xmark")
                .font(.system(size: size * 0.42, weight: .black))
                .foregroundStyle(color)
        }
        .padding(size * 0.06)
    }

    private var twist: some View {
        ZStack {
            Image(systemName: "arrow.clockwise")
                .font(.system(size: size * 0.82, weight: .heavy))
                .foregroundStyle(color)
            Circle().fill(accent)
                .frame(width: size * 0.24, height: size * 0.24)
                .offset(y: size * 0.05)
        }
    }

    /// A dot in the crosshairs.
    private var bounty: some View {
        ZStack {
            Image(systemName: "scope")
                .font(.system(size: size * 0.92, weight: .bold))
                .foregroundStyle(color)
            Circle().fill(accent)
                .frame(width: size * 0.32, height: size * 0.32)
        }
    }

    /// A dot crossed out inside a broken ring.
    private var suicide: some View {
        ZStack {
            Circle().stroke(color, style: StrokeStyle(lineWidth: size * 0.08, dash: [size * 0.16, size * 0.12]))
                .padding(size * 0.05)
            Circle().fill(color).frame(width: size * 0.62, height: size * 0.62)
            Image(systemName: "xmark")
                .font(.system(size: size * 0.32, weight: .black))
                .foregroundStyle(.white)
        }
    }

    private var accent: Color { color == Theme.red ? Theme.ink : Theme.red }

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

/// The three skill slots in a row.
struct LoadoutIcons: View {
    let loadout: Loadout
    var color = Theme.ink

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<Loadout.slotCount, id: \.self) { index in
                ZStack {
                    if index < loadout.skills.count {
                        SkillIcon(skill: loadout.skills[index], color: color, size: 24)
                    } else {
                        Image(systemName: "plus").foregroundStyle(Theme.ink.opacity(0.4))
                    }
                }
                .frame(width: 40, height: 40)
                .background(Theme.paper, in: .rect(cornerRadius: 12))
                .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.gridLine, lineWidth: 2) }
            }
        }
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
