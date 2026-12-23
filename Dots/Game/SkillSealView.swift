import SwiftUI

/// A skill as a round seal: worked bronze round dark stone when ready, and bare stone
/// with a notch for every move while it cools.
struct SkillSealView: View {
    enum Phase: Equatable {
        case ready, chosen, unavailable
        case cooling(movesLeft: Int)
    }

    let skill: Skill
    let phase: Phase
    let light: Color
    var size: CGFloat = 68

    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            Circle()
                .fill(LinearGradient(
                    stops: [
                        .init(color: Color(red: 0.235, green: 0.255, blue: 0.286), location: 0),
                        .init(color: Color(red: 0.102, green: 0.114, blue: 0.129), location: 0.45),
                        .init(color: Theme.void, location: 1)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(0.75), radius: 8, y: 7)
            switch phase {
            case .ready: ready
            case .chosen: chosen
            case .unavailable: unavailable
            case .cooling(let movesLeft): cooling(movesLeft)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private var iconSize: CGFloat { size * 0.49 }

    private var ready: some View {
        ZStack {
            rim
            stone
            Circle()
                .fill(RadialGradient(
                    colors: [light.opacity(0.18), light.opacity(0)],
                    center: .center, startRadius: 0, endRadius: size * 0.34))
            SkillIcon(skill: skill, color: light, size: iconSize)
                .shadow(color: light.opacity(0.45), radius: 5)
        }
    }

    private var unavailable: some View {
        ZStack {
            rim.opacity(contrast == .increased ? 1 : 0.3)
            stone
            SkillIcon(skill: skill, color: Theme.ash, size: iconSize)
                .opacity(0.9)
        }
    }

    private var chosen: some View {
        ZStack {
            rim
            Circle()
                .fill(RadialGradient(
                    stops: [
                        .init(color: Color(red: 1, green: 0.922, blue: 0.776), location: 0),
                        .init(color: Color(red: 0.827, green: 0.663, blue: 0.439), location: 0.45),
                        .init(color: Color(red: 0.541, green: 0.396, blue: 0.216), location: 1)
                    ],
                    center: UnitPoint(x: 0.35, y: 0.28), startRadius: 0, endRadius: size * 0.6))
                .padding(size * 0.09)
            SkillIcon(skill: skill, color: Theme.void, size: iconSize)
            Circle()
                .stroke(Theme.corona, lineWidth: 1.2)
                .padding(-size * 0.09)
                .shadow(color: Theme.corona.opacity(0.7), radius: 6)
        }
    }

    private func cooling(_ movesLeft: Int) -> some View {
        let done = max(0, skill.cooldown - movesLeft)
        return ZStack {
            SealNotches(notches: done..<skill.cooldown, count: skill.cooldown, length: size * 0.06, inset: size * 0.04)
                .stroke(Theme.ash.opacity(0.75), lineWidth: 1.4)
            SealNotches(notches: 0..<done, count: skill.cooldown, length: size * 0.09, inset: size * 0.025)
                .stroke(Theme.corona.mix(with: Theme.bronze, by: 0.45), lineWidth: 2)
            Circle()
                .fill(LinearGradient(
                    colors: [Theme.void, Color(red: 0.114, green: 0.125, blue: 0.145)],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                .padding(size * 0.15)
            Text(movesLeft, format: .number)
                .font(.display(size * 0.4, relativeTo: .title2))
                .monospacedDigit()
                .foregroundStyle(Theme.bone.opacity(0.9))
                .dynamicTypeSize(.large)
        }
    }

    /// Lit from the upper left, like everything on the board.
    private var rim: some View {
        Circle()
            .strokeBorder(
                AngularGradient(
                    stops: [
                        .init(color: Color(red: 0.984, green: 0.890, blue: 0.722), location: 0),
                        .init(color: Color(red: 0.765, green: 0.604, blue: 0.392), location: 0.12),
                        .init(color: Color(red: 0.478, green: 0.357, blue: 0.208), location: 0.30),
                        .init(color: Color(red: 0.231, green: 0.165, blue: 0.090), location: 0.48),
                        .init(color: Color(red: 0.369, green: 0.271, blue: 0.153), location: 0.60),
                        .init(color: Theme.bronze, location: 0.80),
                        .init(color: Color(red: 0.984, green: 0.890, blue: 0.722), location: 1)
                    ],
                    center: .center, angle: .degrees(225)),
                lineWidth: 3)
    }

    private var stone: some View {
        Circle()
            .fill(RadialGradient(
                stops: [
                    .init(color: Color(red: 0.212, green: 0.231, blue: 0.263), location: 0),
                    .init(color: Theme.basalt, location: 0.6),
                    .init(color: Color(red: 0.047, green: 0.051, blue: 0.063), location: 1)
                ],
                center: UnitPoint(x: 0.34, y: 0.26), startRadius: 0, endRadius: size * 0.6))
            .overlay { Circle().stroke(Theme.void, lineWidth: 1) }
            .padding(size * 0.09)
    }
}

/// Short cuts pointing at the middle, clockwise from the top.
private nonisolated struct SealNotches: Shape {
    let notches: Range<Int>
    let count: Int
    let length: CGFloat
    let inset: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            let radius = min(rect.width, rect.height) / 2 - inset
            for notch in notches {
                let angle = CGFloat(notch) / CGFloat(count) * 2 * .pi - .pi / 2
                let direction = CGPoint(x: cos(angle), y: sin(angle))
                path.move(to: CGPoint(
                    x: rect.midX + direction.x * radius, y: rect.midY + direction.y * radius))
                path.addLine(to: CGPoint(
                    x: rect.midX + direction.x * (radius - length),
                    y: rect.midY + direction.y * (radius - length)))
            }
        }
    }
}

#Preview {
    HStack(spacing: 20) {
        SkillSealView(skill: .clone, phase: .ready, light: Theme.corona)
        SkillSealView(skill: .devour, phase: .chosen, light: Theme.corona)
        SkillSealView(skill: .bomb, phase: .cooling(movesLeft: 4), light: Theme.corona)
        SkillSealView(skill: .ghost, phase: .unavailable, light: Theme.ember)
    }
    .padding(40)
    .background(Theme.void)
}
