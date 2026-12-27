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
        case .ghost: "Wake your captured fighters in one ring. They hold rings again, but still count as captured."
        case .double: "Send two fighters this turn."
        case .bomb: "Clear every fighter and wall from a 3×3 box, yours too."
        case .wall: "Close one empty square to both sides. Rings go around it."
        case .twist: "Turn everything in a 3×3 box a quarter turn clockwise."
        case .bounty: "Make one free enemy worth 3 points once captured."
        case .suicide: "Give up one captured fighter. The enemies on his four sides go with him."
        }
    }

    /// What to do after choosing a skill that needs a target.
    var prompt: LocalizedStringKey {
        switch self {
        case .clone, .double: ""
        case .devour: "Choose an enemy to turn"
        case .ghost: "Choose a captured fighter. All in his ring wake"
        case .bomb: "Choose the middle of a box to clear"
        case .twist: "Choose the middle of a box to turn"
        case .wall: "Choose an empty square to close"
        case .bounty: "Choose an enemy to mark"
        case .suicide: "Choose a captured fighter to give up"
        }
    }

    /// Why the skill has nothing to act on.
    var noTargetReason: LocalizedStringResource {
        switch self {
        case .clone: "No room around your last fighter"
        case .devour: "No free enemy to turn"
        case .ghost: "No captured fighter to wake"
        case .suicide: "No captured fighter to give up"
        case .bounty: "No free enemy to mark"
        case .bomb: "Nothing to clear yet"
        case .twist: "No box to turn yet"
        case .double, .wall: "Nothing to use it on yet"
        }
    }
}

/// A skill's sigil, cast in bronze: solid masses divided by even cuts.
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
            "M 64.31 18.31 C 64.31 26.21 57.9 32.62 50 32.62 C 42.1 32.62 35.69 26.21 35.69 18.31 C 35.69 10.41 42.1 4 50 4 C 57.9 4 64.31 10.41 64.31 18.31 Z M 50 37.73 C 64.31 37.73 74.53 43.87 75.56 58.18 L 79.64 96 L 20.36 96 L 24.44 58.18 C 25.47 43.87 35.69 37.73 50 37.73 Z M 17.98 10.98 C 17.98 13.73 15.75 15.96 13 15.96 C 10.25 15.96 8.02 13.73 8.02 10.98 C 8.02 8.23 10.25 6 13 6 C 15.75 6 17.98 8.23 17.98 10.98 Z M 13 16.67 C 17.98 16.67 21.53 18.8 21.89 23.78 L 23.31 38 L 2.69 38 L 4.11 23.78 C 4.47 18.8 8.02 16.67 13 16.67 Z M 17.98 66.98 C 17.98 69.73 15.75 71.96 13 71.96 C 10.25 71.96 8.02 69.73 8.02 66.98 C 8.02 64.23 10.25 62 13 62 C 15.75 62 17.98 64.23 17.98 66.98 Z M 13 72.67 C 17.98 72.67 21.53 74.8 21.89 79.78 L 23.31 94 L 2.69 94 L 4.11 79.78 C 4.47 74.8 8.02 72.67 13 72.67 Z M 91.98 10.98 C 91.98 13.73 89.75 15.96 87 15.96 C 84.25 15.96 82.02 13.73 82.02 10.98 C 82.02 8.23 84.25 6 87 6 C 89.75 6 91.98 8.23 91.98 10.98 Z M 87 16.67 C 91.98 16.67 95.53 18.8 95.89 23.78 L 97.31 38 L 76.69 38 L 78.11 23.78 C 78.47 18.8 82.02 16.67 87 16.67 Z M 91.98 66.98 C 91.98 69.73 89.75 71.96 87 71.96 C 84.25 71.96 82.02 69.73 82.02 66.98 C 82.02 64.23 84.25 62 87 62 C 89.75 62 91.98 64.23 91.98 66.98 Z M 87 72.67 C 91.98 72.67 95.53 74.8 95.89 79.78 L 97.31 94 L 76.69 94 L 78.11 79.78 C 78.47 74.8 82.02 72.67 87 72.67 Z"
        case .devour:
            "M 88.22 29.44 C 99.25 49.04 94.11 73.77 76.19 87.35 C 58.28 100.94 33.08 99.22 17.18 83.32 C 1.28 67.42 -0.44 42.22 13.15 24.31 C 26.73 6.39 51.46 1.25 71.06 12.28 C 60.58 9.54 49.56 14.17 44.18 23.57 C 38.79 32.97 40.37 44.81 48.03 52.47 C 55.69 60.13 67.53 61.71 76.93 56.32 C 86.33 50.94 90.96 39.92 88.22 29.44 Z M 82.5 33.5 C 82.5 42.06 75.56 49 67 49 C 58.44 49 51.5 42.06 51.5 33.5 C 51.5 24.94 58.44 18 67 18 C 75.56 18 82.5 24.94 82.5 33.5 Z"
        case .ghost:
            "M 52 1 C 57 15 73 21 73 37 C 79 32 82 26 81 17 C 94 32 97 51 91 68 C 85 85 70 97 50 97 C 30 97 15 85 9 68 C 4 52 8 38 19 27 C 19 34 22 39 28 41 C 28 25 48 21 52 1 Z M 55.5 87 L 55.5 68 L 75 62 L 77 49 L 50 56 L 23 49 L 25 62 L 44.5 68 L 44.5 87 Z"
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
            "M 43 5 C 23 8 12 24 12 46 L 16 88 L 39 95 L 39 61 L 21 55 L 20 43 L 41 48 L 50 37 L 39 27 L 47 16 Z M 70.34 6.49 C 92.75 12.06 99.96 30.41 96.52 52.14 L 86 93 L 59.23 95.85 L 64.54 62.27 L 85.24 59.47 L 89.09 47.93 L 59.01 49.24 L 69.62 39.78 L 60.32 28.19 L 70.1 17.58 Z"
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
