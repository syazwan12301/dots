import Foundation
import Testing
@testable import Dots

/// Safe areas from the smallest supported iPhone to the largest iPad, both ways up, and
/// a wide folding phone, closed and open.
nonisolated private let sizes = [
    CGSize(width: 375, height: 647), CGSize(width: 393, height: 759), CGSize(width: 440, height: 860),
    CGSize(width: 375, height: 560), CGSize(width: 720, height: 540), CGSize(width: 744, height: 1089),
    CGSize(width: 1180, height: 776), CGSize(width: 1032, height: 1332), CGSize(width: 320, height: 700)
]

struct MenuLayoutTests {
    @Test(arguments: sizes, [MenuLayout.Place.home, .trials, .setup, .skills])
    func soldierAndGiantAreOnScreen(size: CGSize, place: MenuLayout.Place) {
        let hero = MenuLayout(size: size).hero(for: place, phase: 0)
        // The giant's head is about three soldier halves above the soldier's middle.
        #expect(hero.center.y - 3.4 * hero.radius >= 0)
        #expect(hero.center.y + hero.radius <= 0.8)
    }

    @Test(arguments: sizes)
    func wordsFitBesideTheSoldier(size: CGSize) {
        let layout = MenuLayout(size: size)
        #expect(layout.columnWidth <= size.width)
        guard layout.isWide else { return }
        let hero = layout.hero(for: .trials, phase: 0)
        #expect(CGFloat(hero.center.x) * size.width < size.width - layout.columnWidth - 28)
    }

    @Test func phaseIsPassedOn() {
        let hero = MenuLayout(size: sizes[0]).hero(for: .home, phase: 0.5)
        #expect(hero.phase == 0.5)
    }
}
