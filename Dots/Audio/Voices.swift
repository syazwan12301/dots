import Foundation

/// What a fighter lets out. Each goes with a clip, starts with it, and holds its beat inside the file:
/// a roar breaks out 0.4 s in, and the first breath after stone comes at 0.25 s.
nonisolated enum Voice: CaseIterable {
    case roar, death, hurt, wake, growl, effort

    /// The recordings a fighter speaks with, and how large the body is that they come from:
    /// a lower rate is a bigger one. Nil if this fighter stays quiet.
    func sound(of model: UnitModel) -> (sound: Feedback.Sound, rate: Float)? {
        switch model {
        case .shieldbearer: vigil(1)
        case .halberdier: vigil(1.05)
        case .veteran: vigil(0.97)
        case .ravener: brood(.roarRavener, 1.1)
        case .brute: brood(.roarBrute, 0.88)
        case .maw: brood(.roarMaw, 0.96)
        case .giant: self == .roar ? (.roarGiant, 1) : nil
        // Nine lords share three throats. The later the Trial, the larger he sounds.
        case .lord(let id): self == .roar ? (.roarLord, 1.2 - 0.025 * Float(id)) : nil
        case .gate, .wall, .prop, .debris: nil
        }
    }

    private func vigil(_ rate: Float) -> (Feedback.Sound, Float) {
        switch self {
        case .roar: (.roarBlack, rate)
        case .death: (.deathBlack, rate)
        case .hurt: (.hurtBlack, rate)
        case .wake: (.wakeBlack, rate)
        case .growl: (.growlBlack, rate)
        case .effort: (.effortBlack, rate)
        }
    }

    private func brood(_ roar: Feedback.Sound, _ rate: Float) -> (Feedback.Sound, Float)? {
        switch self {
        // Each body has a roar of its own, so it isn't bent any further.
        case .roar: (roar, 1)
        case .death: (.deathRed, rate)
        case .hurt: (.hurtRed, rate)
        case .wake: (.wakeRed, rate)
        case .growl: (.growlRed, rate)
        // Its breath is in the landing.
        case .effort: nil
        }
    }

    /// What the body adds to the voice, and when: a shieldbearer beats his shield before he shouts, a
    /// halberdier spins his pole and grounds it, and the dying fall.
    func body(of model: UnitModel) -> (sound: Feedback.Sound, delay: TimeInterval)? {
        switch (self, model) {
        case (.roar, .shieldbearer): (.shieldBeat, 0)
        case (.roar, .halberdier): (.poleGround, 0)
        case (.death, .shieldbearer), (.death, .halberdier), (.death, .veteran): (.fallBlack, 0.7)
        case (.death, .ravener), (.death, .brute), (.death, .maw): (.fallRed, 0.7)
        default: nil
        }
    }

    /// How often it is heard when asked for. What happens every turn would grow tiresome.
    var chance: Double {
        switch self {
        case .effort: 0.35
        case .growl: 0.5
        default: 1
        }
    }
}

extension Feedback.Sound {
    /// The larger, the more it matters. Nil if this isn't a voice.
    nonisolated var voiceRank: Int? {
        switch self {
        case .roarGiant, .roarLord: 5
        case .roarBlack, .roarRavener, .roarBrute, .roarMaw: 4
        case .deathBlack, .deathRed: 3
        case .wakeBlack, .wakeRed: 2
        case .hurtBlack, .hurtRed: 1
        case .growlBlack, .growlRed, .effortBlack: 0
        default: nil
        }
    }
}
