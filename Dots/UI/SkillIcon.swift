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
        case .clone: "Set dots on the four corners around your last dot."
        case .devour: "Turn one free enemy dot into yours."
        case .ghost: "Let one of your captured dots form loops again. It still counts as captured."
        case .double: "Place two dots this turn."
        case .bomb: "Clear every dot and wall from a 3×3 box, yours too."
        case .wall: "Close one empty crossing to both players. Loops go around it."
        case .twist: "Turn everything in a 3×3 box a quarter turn clockwise."
        case .bounty: "Make one free enemy dot worth 3 points once captured."
        case .suicide: "Give up one of your captured dots. It no longer scores for your enemy."
        }
    }

    /// What to do after choosing a skill that needs a target.
    var prompt: LocalizedStringKey {
        switch self {
        case .clone, .double: ""
        case .devour: "Choose an enemy dot to turn"
        case .ghost: "Choose a captured dot to wake"
        case .bomb: "Choose the middle of a box to clear"
        case .twist: "Choose the middle of a box to turn"
        case .wall: "Choose an empty crossing to close"
        case .bounty: "Choose an enemy dot to mark"
        case .suicide: "Choose a captured dot to give up"
        }
    }

    /// Why the skill has nothing to act on.
    var noTargetReason: LocalizedStringResource {
        switch self {
        case .clone: "No room around your last dot"
        case .devour: "No free enemy dot to turn"
        case .ghost, .suicide: "None of your dots are captured"
        case .bounty: "No free enemy dot to mark"
        case .bomb: "Nothing to clear yet"
        case .twist: "No box to turn yet"
        case .double, .wall: "Nothing to use it on yet"
        }
    }
}

/// A skill's sigil, cast in bronze: a stone, or several, divided by even cuts.
struct SkillIcon: View {
    let skill: Skill
    var color = Theme.bone
    var size: CGFloat = 32

    var body: some View {
        // One light from the upper left: a bright edge towards it, shade on the far side.
        Sigil(skill: skill)
            .fill(
                color
                    .shadow(.inner(
                        color: .black.opacity(0.4), radius: size * 0.03, x: -size * 0.025, y: -size * 0.035))
                    .shadow(.inner(
                        color: .white.opacity(0.4), radius: size * 0.004, x: size * 0.014, y: size * 0.02)))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The three skill slots in a row.
struct LoadoutIcons: View {
    let loadout: Loadout
    var color = Theme.bone

    var body: some View {
        HStack(spacing: 10) {
            ForEach(0..<Loadout.slotCount, id: \.self) { index in
                let isFilled = index < loadout.skills.count
                ZStack {
                    Circle().fill(Theme.void.opacity(0.7))
                    Circle().strokeBorder(
                        Theme.bronze.opacity(isFilled ? 0.8 : 0.5),
                        style: StrokeStyle(lineWidth: 1, dash: isFilled ? [] : [3, 4]))
                    if isFilled {
                        SkillIcon(skill: loadout.skills[index], color: color, size: 22)
                    }
                }
                .frame(width: 40, height: 40)
            }
        }
    }
}

/// The outline of a skill's sigil, in the largest square that fits.
nonisolated struct Sigil: Shape {
    let skill: Skill

    func path(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        let fit = CGAffineTransform(
            a: side / 100, b: 0, c: 0, d: side / 100,
            tx: rect.midX - side / 2, ty: rect.midY - side / 2)
        return (Self.outlines[skill] ?? Path()).applying(fit)
    }

    private static let outlines: [Skill: Path] = {
        var outlines: [Skill: Path] = [:]
        for skill in Skill.allCases { outlines[skill] = outline(from: data(for: skill)) }
        return outlines
    }()

    /// Reads SVG path data that uses only M, L, C and Z, with a space between all parts.
    private static func outline(from data: String) -> Path {
        var path = Path()
        var command: Substring = ""
        var numbers: [CGFloat] = []
        func point(_ index: Int) -> CGPoint { CGPoint(x: numbers[index], y: numbers[index + 1]) }

        for part in data.split(separator: " ") {
            if let number = Double(part) {
                numbers.append(CGFloat(number))
            } else {
                command = part
                numbers = []
            }
            switch (command, numbers.count) {
            case ("M", 2): path.move(to: point(0))
            case ("L", 2): path.addLine(to: point(0))
            case ("C", 6): path.addCurve(to: point(4), control1: point(0), control2: point(2))
            case ("Z", 0): path.closeSubpath()
            default: break
            }
        }
        return path
    }

    /// In a box 100 units wide.
    private static func data(for skill: Skill) -> String {
        switch skill {
        // Written by tools/icon/build.py from tools/icon/marks.py. Change it there.
        case .clone:
            "M 70.5 50 C 70.5 61.32 61.32 70.5 50 70.5 C 38.68 70.5 29.5 61.32 29.5 50 C 29.5 38.68 38.68 29.5 50 29.5 C 61.32 29.5 70.5 38.68 70.5 50 Z M 25.61 39.63 C 17.83 41.23 9.92 37.53 6.15 30.53 C 2.38 23.53 3.65 14.89 9.27 9.27 C 14.89 3.65 23.53 2.38 30.53 6.15 C 37.53 9.92 41.23 17.83 39.63 25.61 C 33.32 28.29 28.29 33.32 25.61 39.63 Z M 39.63 74.39 C 41.23 82.17 37.53 90.08 30.53 93.85 C 23.53 97.62 14.89 96.35 9.27 90.73 C 3.65 85.11 2.38 76.47 6.15 69.47 C 9.92 62.47 17.83 58.77 25.61 60.37 C 28.29 66.68 33.32 71.71 39.63 74.39 Z M 60.37 25.61 C 58.77 17.83 62.47 9.92 69.47 6.15 C 76.47 2.38 85.11 3.65 90.73 9.27 C 96.35 14.89 97.62 23.53 93.85 30.53 C 90.08 37.53 82.17 41.23 74.39 39.63 C 71.71 33.32 66.68 28.29 60.37 25.61 Z M 74.39 60.37 C 82.17 58.77 90.08 62.47 93.85 69.47 C 97.62 76.47 96.35 85.11 90.73 90.73 C 85.11 96.35 76.47 97.62 69.47 93.85 C 62.47 90.08 58.77 82.17 60.37 74.39 C 66.68 71.71 71.71 66.68 74.39 60.37 Z"
        case .devour:
            "M 88.22 29.44 C 99.25 49.04 94.11 73.77 76.19 87.35 C 58.28 100.94 33.08 99.22 17.18 83.32 C 1.28 67.42 -0.44 42.22 13.15 24.31 C 26.73 6.39 51.46 1.25 71.06 12.28 C 60.58 9.54 49.56 14.17 44.18 23.57 C 38.79 32.97 40.37 44.81 48.03 52.47 C 55.69 60.13 67.53 61.71 76.93 56.32 C 86.33 50.94 90.96 39.92 88.22 29.44 Z M 82.5 33.5 C 82.5 42.06 75.56 49 67 49 C 58.44 49 51.5 42.06 51.5 33.5 C 51.5 24.94 58.44 18 67 18 C 75.56 18 82.5 24.94 82.5 33.5 Z"
        case .ghost:
            "M 80 34 C 80 50.57 66.57 64 50 64 C 33.43 64 20 50.57 20 34 C 20 17.43 33.43 4 50 4 C 66.57 4 80 17.43 80 34 Z M 66.5 32.5 C 66.5 23.39 59.11 16 50 16 C 40.89 16 33.5 23.39 33.5 32.5 C 33.5 41.61 40.89 49 50 49 C 59.11 49 66.5 41.61 66.5 32.5 Z M 6 71 C 35.32 69.67 64.68 69.67 94 71 C 66.85 87 33.15 87 6 71 Z M 25 88.5 C 41.64 87.17 58.36 87.17 75 88.5 C 60.26 99.83 39.74 99.83 25 88.5 Z"
        case .double:
            "M 70 60 C 70 77.67 55.67 92 38 92 C 20.33 92 6 77.67 6 60 C 6 42.33 20.33 28 38 28 C 55.67 28 70 42.33 70 60 Z M 29.51 22.96 C 36.07 9.65 50.51 2.14 65.17 4.4 C 79.84 6.65 91.35 18.16 93.6 32.83 C 95.86 47.49 88.35 61.93 75.04 68.49 C 77.96 55.74 74.12 42.38 64.87 33.13 C 55.62 23.88 42.26 20.04 29.51 22.96 Z"
        case .bomb:
            "M 92.94 33.52 L 98.69 55.55 L 90.8 66.48 L 65 50 Z M 87.72 72.66 L 74.91 89.86 L 64.03 95.9 L 60.47 63.4 Z M 55.85 97.64 L 34.64 93.36 L 24.84 87.31 L 46.63 64.62 Z M 19.99 82.18 L 4.89 66.42 L 3.18 54.1 L 35.62 57.01 Z M 3.11 46.72 L 9.93 25.44 L 19.99 17.82 L 36.41 43.66 Z M 24.84 12.69 L 43.6 1.42 L 55.73 3.35 L 46.18 33.44 Z M 64.52 5.3 L 82.24 17.19 L 89.43 26.31 L 59.23 38.18 Z"
        case .wall:
            "M 20 20 L 54 5 L 54 94 L 16 94 Z M 61 8 L 80 19.5 L 84 94 L 61 94 Z"
        case .twist:
            "M 64 50 C 64 57.73 57.73 64 50 64 C 42.27 64 36 57.73 36 50 C 36 42.27 42.27 36 50 36 C 57.73 36 64 42.27 64 50 Z M 39.03 16.24 C 43.01 15.45 47.04 15.37 50.89 15.95 C 54.74 16.53 58.41 17.77 61.69 19.54 C 64.98 21.32 67.88 23.62 70.25 26.28 C 72.63 28.95 74.49 31.96 75.76 35.13 C 77.04 38.29 77.72 41.59 77.84 44.84 C 77.95 48.09 77.49 51.27 76.54 54.2 C 75.59 57.14 74.15 59.83 72.35 62.14 C 70.56 64.45 68.45 66.32 66.06 67.84 L 81.45 84.93 C 85.04 81.04 88 76.51 90.04 71.74 C 92.09 66.97 93.27 61.92 93.58 56.9 C 93.89 51.88 93.33 46.9 91.97 42.22 C 90.62 37.55 88.48 33.19 85.72 29.37 C 82.97 25.56 79.6 22.3 75.86 19.73 C 72.11 17.16 67.99 15.29 63.75 14.17 C 59.52 13.06 55.17 12.71 50.97 13.08 C 46.77 13.44 42.71 14.54 39.03 16.24 Z M 60.97 83.76 C 56.99 84.55 52.96 84.63 49.11 84.05 C 45.26 83.47 41.59 82.23 38.31 80.46 C 35.02 78.68 32.12 76.38 29.75 73.72 C 27.37 71.05 25.51 68.04 24.24 64.88 C 22.96 61.71 22.28 58.41 22.16 55.16 C 22.05 51.91 22.51 48.73 23.46 45.8 C 24.41 42.86 25.85 40.17 27.65 37.86 C 29.44 35.55 31.55 33.68 33.94 32.16 L 18.55 15.07 C 14.96 18.96 12 23.49 9.96 28.26 C 7.91 33.03 6.73 38.08 6.42 43.1 C 6.11 48.12 6.67 53.1 8.03 57.78 C 9.38 62.45 11.52 66.81 14.28 70.62 C 17.03 74.44 20.4 77.7 24.14 80.27 C 27.89 82.84 32.01 84.71 36.25 85.83 C 40.48 86.94 44.83 87.29 49.03 86.92 C 53.23 86.56 57.29 85.46 60.97 83.76 Z"
        case .bounty:
            "M 95 50 C 95 74.85 74.85 95 50 95 C 25.15 95 5 74.85 5 50 C 5 25.15 25.15 5 50 5 C 74.85 5 95 25.15 95 50 Z M 26 28 L 29 72 L 33 72 L 36 28 Z M 45 28 L 48 72 L 52 72 L 55 28 Z M 64 28 L 67 72 L 71 72 L 74 28 Z"
        case .suicide:
            "M 32.62 81.03 C 15.98 75.62 4.8 60.02 5 42.53 C 5.21 25.03 16.76 9.7 33.52 4.68 C 50.28 -0.34 68.36 6.11 78.15 20.61 Z M 91.82 41.37 C 97.4 54.53 95.55 69.66 86.95 81.07 C 78.35 92.49 64.31 98.44 50.13 96.7 Z"
        // End of the written part.
        }
    }
}
