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

    /// Too low to give everything a line of its own, such as an iPhone SE or a small folded phone.
    var isShort: Bool { !isWide && size.height < 680 }

    /// A tablet, or a window as large as one.
    var isRoomy: Bool { min(size.width, size.height) >= 700 }

    /// How large controls are, compared with a usual iPhone.
    var controlScale: CGFloat { isRoomy ? 1.25 : size.width < 340 ? 0.8 : 1 }

    /// Beside a wide safe area, words are far enough from the edge already.
    var margin: CGFloat { size.width < 340 ? 0 : 24 }

    /// The widest the words get.
    var columnWidth: CGFloat {
        isWide
            ? min(size.width * 0.44, isRoomy ? 560 : 460)
            : min(size.width, isRoomy ? 680 : 560)
    }

    /// How much larger or smaller than on a usual iPhone names and titles are.
    var scale: CGFloat {
        isWide
            ? min(max(size.height / 640, 0.85), 1.3)
            : min(max(min(size.width / 393, size.height / 759), 0.85), 1.4)
    }

    /// Puts the soldier in the part of the screen without words. The giant he faces fills
    /// the space beside and above him. In the Trials a lord stands there instead, up to 1.7
    /// times as tall.
    ///
    /// The camera sinks as he moves up the screen, and stops just above the ground. A small
    /// soldier can't stand higher than about 0.3.
    func hero(for place: Place, phase: Double) -> HeroFrame {
        let (x, y, radius): (Float, Float, Float) = switch (place, isWide) {
        case (.home, _) where isShort: (0.38, 0.42, 0.11)
        case (.home, _): (0.38, 0.45, 0.12)
        case (.trials, false) where isShort: (0.5, 0.385, 0.095)
        case (.setup, false) where isShort: (0.38, 0.3, 0.055)
        case (.skills, false) where isShort: (0.38, 0.3, 0.05)
        case (.trials, false): (0.5, 0.4, 0.112)
        case (.setup, false): (0.38, 0.3, 0.07)
        case (.skills, false): (0.38, 0.41, 0.07)
        case (.settings, false): (0.82, 0.28, 0.1)
        case (.settings, true): (0.16, 0.6, 0.17)
        default: (0.28, 0.6, 0.17)
        }
        return HeroFrame(center: SIMD2(x, y), radius: radius, phase: Float(phase))
    }
}
