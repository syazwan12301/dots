import SwiftUI

extension Skill {
    var title: LocalizedStringKey {
        switch self {
        case .clone: "Clone"
        case .devour: "Devour"
        case .ghost: "Ghost"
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
        case .clone: "Raise a fighter on each of the four corners around your last one."
        case .devour: "Turn one free enemy into your own."
        case .ghost: "Let one captured fighter hold rings again. It still counts as captured."
        case .double: "Send two fighters this turn."
        case .bomb: "Clear every fighter and wall from a 3×3 box, yours too."
        case .wall: "Close one empty crossing to both players. Rings go around it."
        case .twist: "Turn everything in a 3×3 box a quarter turn clockwise."
        case .bounty: "Make one free enemy worth 3 points once captured."
        case .suicide: "Give up one captured fighter. It no longer scores for your enemy."
        }
    }

    /// What to do after choosing a skill that needs a target.
    var prompt: LocalizedStringKey {
        switch self {
        case .clone, .double: ""
        case .devour: "Choose an enemy to turn"
        case .ghost: "Choose a captured fighter to wake"
        case .bomb: "Choose the middle of a box to clear"
        case .twist: "Choose the middle of a box to turn"
        case .wall: "Choose an empty crossing to close"
        case .bounty: "Choose an enemy to mark"
        case .suicide: "Choose a captured fighter to give up"
        }
    }

    /// Why the skill has nothing to act on.
    var noTargetReason: LocalizedStringResource {
        switch self {
        case .clone: "No room around your last fighter"
        case .devour: "No free enemy to turn"
        case .ghost, .suicide: "None of your fighters are captured"
        case .bounty: "No free enemy to mark"
        case .bomb: "Nothing to clear yet"
        case .twist: "No box to turn yet"
        case .double, .wall: "Nothing to use it on yet"
        }
    }
}

/// A skill's sigil, cast in bronze: solid masses divided by even cuts. A shield is one fighter.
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
        (Self.outlines[skill] ?? Path()).fitted(in: rect)
    }

    private static let outlines: [Skill: Path] = {
        var outlines: [Skill: Path] = [:]
        for skill in Skill.allCases { outlines[skill] = Path(outline: data(for: skill)) }
        return outlines
    }()

    /// In a box 100 units wide.
    private static func data(for skill: Skill) -> String {
        switch skill {
        // Written by tools/icon/build.py from tools/icon/marks.py. Change it there.
        case .clone:
            "M 50 23 L 71.6 30.56 C 72.46 52.7 65.55 66.74 50 77 C 34.45 66.74 27.54 52.7 28.4 30.56 Z M 22.43 45.23 L 22 45.5 L 19.89 44.15 L 16.97 42.01 L 14.33 39.74 L 12.42 37.83 L 10.69 35.81 L 9.13 33.69 L 7.87 31.65 L 6.65 29.32 L 5.69 27.08 L 4.87 24.73 L 4.2 22.28 L 3.67 19.71 L 3.29 17.03 L 3.04 14.22 L 2.94 11.29 L 3 7.66 L 22 1.5 L 41 7.66 L 41.06 9.92 L 41.04 12.37 L 40.92 14.74 L 40.71 17.03 L 40.41 19.23 L 21.5 25.66 L 21.41 30.5 L 21.52 35.13 L 21.93 40.33 L 22.59 45.02 Z M 39.45 77.13 L 38.39 80.37 L 37.72 82.02 L 36.96 83.61 L 36.24 84.96 L 35.34 86.46 L 34.37 87.91 L 33.31 89.31 L 32.18 90.67 L 30.96 91.98 L 29.67 93.24 L 28.3 94.47 L 25.31 96.81 L 22 99 L 19.49 97.37 L 17.15 95.66 L 15 93.86 L 13.04 91.98 L 11.24 89.99 L 9.63 87.91 L 8.2 85.72 L 7.04 83.61 L 5.94 81.2 L 5.01 78.67 L 4.25 76.01 L 3.71 73.45 L 3.32 70.77 L 3.04 67.72 L 2.94 64.52 L 3 61.16 L 22 55 L 25.32 56.08 L 25.61 56.31 L 26.88 59.42 L 28.42 62.59 L 29.71 64.89 L 31.23 67.29 L 32.75 69.43 L 34.52 71.68 L 36.88 74.34 L 39.44 76.89 Z M 59.59 19.23 L 59.23 16.52 L 59.01 13.7 L 58.94 10.74 L 59 7.66 L 78 1.5 L 97 7.66 L 97.06 11.02 L 96.96 14.22 L 96.68 17.27 L 96.29 19.95 L 95.75 22.51 L 94.99 25.17 L 94.06 27.7 L 92.96 30.11 L 91.8 32.22 L 90.37 34.41 L 88.76 36.49 L 86.96 38.48 L 85 40.36 L 82.85 42.16 L 80.51 43.87 L 78 45.5 L 77.57 45.23 L 77.41 45.02 L 78.04 40.58 L 78.44 35.93 L 78.59 31.05 L 78.5 25.66 Z M 74.67 56.08 L 78 55 L 97 61.16 L 97.06 64.52 L 96.96 67.72 L 96.68 70.77 L 96.29 73.45 L 95.75 76.01 L 94.99 78.67 L 94.06 81.2 L 92.96 83.61 L 91.8 85.72 L 90.37 87.91 L 88.76 89.99 L 86.96 91.98 L 85 93.86 L 82.85 95.66 L 80.51 97.37 L 78 99 L 74.69 96.81 L 71.7 94.47 L 70.33 93.24 L 69.04 91.98 L 67.82 90.67 L 66.69 89.31 L 65.63 87.91 L 64.66 86.46 L 63.76 84.96 L 63.04 83.61 L 62.28 82.02 L 61.61 80.37 L 60.55 77.13 L 60.56 76.89 L 63.12 74.34 L 65.48 71.68 L 67.25 69.43 L 68.77 67.29 L 70.29 64.89 L 71.58 62.59 L 73.12 59.42 L 74.39 56.31 Z"
        case .devour:
            "M 88.22 29.44 C 99.25 49.04 94.11 73.77 76.19 87.35 C 58.28 100.94 33.08 99.22 17.18 83.32 C 1.28 67.42 -0.44 42.22 13.15 24.31 C 26.73 6.39 51.46 1.25 71.06 12.28 C 60.58 9.54 49.56 14.17 44.18 23.57 C 38.79 32.97 40.37 44.81 48.03 52.47 C 55.69 60.13 67.53 61.71 76.93 56.32 C 86.33 50.94 90.96 39.92 88.22 29.44 Z M 82.5 33.5 C 82.5 42.06 75.56 49 67 49 C 58.44 49 51.5 42.06 51.5 33.5 C 51.5 24.94 58.44 18 67 18 C 75.56 18 82.5 24.94 82.5 33.5 Z"
        case .ghost:
            "M 50 3 L 90 16.16 L 90.13 21.25 L 90.1 25.64 L 89.89 30.42 L 89.57 34.54 L 89.03 39.03 L 88.41 42.9 L 87.54 47.1 L 86.54 51 L 13.46 51 L 12.46 47.1 L 11.59 42.9 L 10.97 39.03 L 10.43 34.54 L 10.11 30.42 L 9.9 25.64 L 9.87 21.25 L 10 16.16 Z M 84.59 57 L 83.34 60.12 L 82.08 62.95 L 80.7 65.7 L 79.97 67 L 20.03 67 L 19.3 65.7 L 17.92 62.95 L 16.66 60.12 L 15.41 57 Z M 75.54 74 L 72.97 77.35 L 69.79 81 L 30.21 81 L 27.03 77.35 L 24.46 74 Z M 61.88 88.5 L 59.26 90.6 L 56.02 93 L 43.98 93 L 40.74 90.6 L 38.12 88.5 Z"
        case .double:
            "M 35 16 L 67 27.2 C 68.28 60 58.04 80.8 35 96 C 11.96 80.8 1.72 60 3 27.2 Z M 44.12 11.66 L 66 4 L 98 15.2 L 98.1 21.23 L 97.94 26.98 L 97.49 32.47 L 96.81 37.47 L 95.88 42.24 L 95.31 44.54 L 94.62 47.01 L 93.92 49.21 L 93.08 51.57 L 92.25 53.66 L 91.26 55.9 L 90.29 57.89 L 89.15 60.02 L 88.05 61.92 L 86.75 63.95 L 85.51 65.75 L 84.07 67.69 L 82.68 69.4 L 81.09 71.24 L 79.56 72.88 L 77.81 74.63 L 74.24 77.86 L 70.37 80.93 L 66 84 L 63.38 82.2 L 60.87 80.36 L 59.38 79.19 L 59.39 78.94 L 61.26 75.97 L 62.88 73.1 L 64.37 70.14 L 65.74 67.09 L 67.07 63.73 L 68.18 60.49 L 69.17 57.14 L 70.04 53.7 L 70.79 50.16 L 71.41 46.5 L 71.91 42.75 L 72.32 38.62 L 72.57 34.63 L 72.7 30.52 L 72.72 26.3 L 72.6 21.66 Z"
        case .bomb:
            "M 92.94 33.52 L 98.69 55.55 L 90.8 66.48 L 65 50 Z M 87.72 72.66 L 74.91 89.86 L 64.03 95.9 L 60.47 63.4 Z M 55.85 97.64 L 34.64 93.36 L 24.84 87.31 L 46.63 64.62 Z M 19.99 82.18 L 4.89 66.42 L 3.18 54.1 L 35.62 57.01 Z M 3.11 46.72 L 9.93 25.44 L 19.99 17.82 L 36.41 43.66 Z M 24.84 12.69 L 43.6 1.42 L 55.73 3.35 L 46.18 33.44 Z M 64.52 5.3 L 82.24 17.19 L 89.43 26.31 L 59.23 38.18 Z"
        case .wall:
            "M 20 20 L 54 5 L 54 94 L 16 94 Z M 61 8 L 80 19.5 L 84 94 L 61 94 Z"
        case .twist:
            "M 64 50 C 64 57.73 57.73 64 50 64 C 42.27 64 36 57.73 36 50 C 36 42.27 42.27 36 50 36 C 57.73 36 64 42.27 64 50 Z M 39.03 16.24 C 43.01 15.45 47.04 15.37 50.89 15.95 C 54.74 16.53 58.41 17.77 61.69 19.54 C 64.98 21.32 67.88 23.62 70.25 26.28 C 72.63 28.95 74.49 31.96 75.76 35.13 C 77.04 38.29 77.72 41.59 77.84 44.84 C 77.95 48.09 77.49 51.27 76.54 54.2 C 75.59 57.14 74.15 59.83 72.35 62.14 C 70.56 64.45 68.45 66.32 66.06 67.84 L 81.45 84.93 C 85.04 81.04 88 76.51 90.04 71.74 C 92.09 66.97 93.27 61.92 93.58 56.9 C 93.89 51.88 93.33 46.9 91.97 42.22 C 90.62 37.55 88.48 33.19 85.72 29.37 C 82.97 25.56 79.6 22.3 75.86 19.73 C 72.11 17.16 67.99 15.29 63.75 14.17 C 59.52 13.06 55.17 12.71 50.97 13.08 C 46.77 13.44 42.71 14.54 39.03 16.24 Z M 60.97 83.76 C 56.99 84.55 52.96 84.63 49.11 84.05 C 45.26 83.47 41.59 82.23 38.31 80.46 C 35.02 78.68 32.12 76.38 29.75 73.72 C 27.37 71.05 25.51 68.04 24.24 64.88 C 22.96 61.71 22.28 58.41 22.16 55.16 C 22.05 51.91 22.51 48.73 23.46 45.8 C 24.41 42.86 25.85 40.17 27.65 37.86 C 29.44 35.55 31.55 33.68 33.94 32.16 L 18.55 15.07 C 14.96 18.96 12 23.49 9.96 28.26 C 7.91 33.03 6.73 38.08 6.42 43.1 C 6.11 48.12 6.67 53.1 8.03 57.78 C 9.38 62.45 11.52 66.81 14.28 70.62 C 17.03 74.44 20.4 77.7 24.14 80.27 C 27.89 82.84 32.01 84.71 36.25 85.83 C 40.48 86.94 44.83 87.29 49.03 86.92 C 53.23 86.56 57.29 85.46 60.97 83.76 Z"
        case .bounty:
            "M 95 50 C 95 74.85 74.85 95 50 95 C 25.15 95 5 74.85 5 50 C 5 25.15 25.15 5 50 5 C 74.85 5 95 25.15 95 50 Z M 26 28 L 29 72 L 33 72 L 36 28 Z M 45 28 L 48 72 L 52 72 L 55 28 Z M 64 28 L 67 72 L 71 72 L 74 28 Z"
        case .suicide:
            "M 47 1 L 83.8 13.88 L 83.91 17.96 L 34.62 83.37 L 31.47 80.28 L 28.47 76.99 L 25.71 73.57 L 23.17 70 L 20.87 66.29 L 18.79 62.42 L 16.93 58.39 L 15.3 54.2 L 13.9 49.83 L 12.71 45.28 L 11.75 40.55 L 11.01 35.62 L 10.48 30.5 L 10.17 25.17 L 10.08 19.63 L 10.2 13.88 Z M 91.92 26.78 L 91.83 33.17 L 91.48 39.02 L 91.18 42.1 L 90.79 45.12 L 89.89 50.46 L 88.72 55.58 L 87.97 58.27 L 87.14 60.9 L 86.39 63.05 L 85.41 65.57 L 84.35 68.02 L 83.21 70.42 L 82.2 72.38 L 80.91 74.67 L 79.54 76.9 L 78.09 79.09 L 76.82 80.87 L 75.21 82.95 L 73.53 84.99 L 71.76 86.98 L 68.3 90.5 L 66.29 92.35 L 64.2 94.17 L 62.03 95.94 L 59.77 97.66 L 57.43 99.35 L 55 101 L 51.78 98.79 L 48.71 96.52 L 45.8 94.17 L 42.99 91.71 Z"
        // End of the written part.
        }
    }
}

extension Path {
    /// Reads SVG path data that uses only M, L, C and Z, with a space between all parts.
    nonisolated init(outline data: String) {
        self.init()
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
            case ("M", 2): move(to: point(0))
            case ("L", 2): addLine(to: point(0))
            case ("C", 6): addCurve(to: point(4), control1: point(0), control2: point(2))
            case ("Z", 0): closeSubpath()
            default: break
            }
        }
    }

    /// An outline drawn in a box 100 units wide, in the largest square that fits.
    nonisolated func fitted(in rect: CGRect) -> Path {
        let side = min(rect.width, rect.height)
        return applying(CGAffineTransform(
            a: side / 100, b: 0, c: 0, d: side / 100,
            tx: rect.midX - side / 2, ty: rect.midY - side / 2))
    }
}
