import Foundation

/// How a menu is arranged in the space it has, and where the scene behind it goes.
nonisolated struct MenuLayout: Equatable, Sendable {
    enum Place: Sendable {
        case home, trials, setup, skills, settings
    }

    static let headerHeight: CGFloat = 48

    /// The safe area.
    let size: CGSize

    /// The scene on the left and the words on the right, instead of one above the other.
    var isWide: Bool { size.width > size.height * 0.95 }

    /// Too low to give everything a line of its own, such as a small folded phone.
    var isShort: Bool { !isWide && size.height < 640 }

    /// The widest the words get.
    var columnWidth: CGFloat {
        isWide ? min(size.width * 0.42, 460) : min(size.width, 560)
    }

    /// How much larger or smaller than on a usual iPhone names and titles are.
    var scale: CGFloat {
        isWide
            ? min(max(size.height / 640, 0.85), 1.3)
            : min(max(min(size.width / 393, size.height / 759), 0.85), 1.4)
    }

    /// Puts the soldier, and the giant he faces, in the part of the screen without words.
    func hero(for place: Place, phase: Double) -> HeroFrame {
        let (x, y, radius): (Float, Float, Float) = switch (place, isWide) {
        case (.home, _): (0.5, 0.45, 0.12)
        case (.trials, false): (0.5, 0.41, 0.108)
        case (.setup, false): (0.5, 0.29, 0.07)
        case (.skills, false): (0.5, 0.41, 0.07)
        case (.settings, false): (0.82, 0.28, 0.1)
        case (.settings, true): (0.16, 0.6, 0.17)
        default: (0.28, 0.6, 0.17)
        }
        return HeroFrame(center: SIMD2(x, y), radius: radius, phase: Float(phase))
    }
}
