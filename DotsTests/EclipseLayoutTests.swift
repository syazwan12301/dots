import Foundation
import Testing
@testable import Dots

/// Safe areas of an iPhone SE, two iPhones, a small foldable open and closed, and iPads
/// both ways up and in a narrow window.
nonisolated private let sizes = [
    CGSize(width: 375, height: 647), CGSize(width: 393, height: 759), CGSize(width: 440, height: 860),
    CGSize(width: 500, height: 585), CGSize(width: 930, height: 636), CGSize(width: 820, height: 1136),
    CGSize(width: 1180, height: 776), CGSize(width: 1376, height: 988), CGSize(width: 375, height: 988)
]

struct EclipseLayoutTests {
    @Test(arguments: sizes, [EclipseLayout.Kind.trials, .skills])
    func sealsAreTouchableAndOnScreen(size: CGSize, kind: EclipseLayout.Kind) {
        let layout = EclipseLayout(kind, size: size)
        #expect(layout.seal >= 44)
        let centers = (0..<EclipseLayout.sealCount).map { layout.position(ofSeal: $0) }
        // The chosen seal is a fifth larger.
        let half = layout.seal * 0.6
        for center in centers {
            #expect(center.x - half >= 0 && center.x + half <= size.width)
            #expect(center.y - half >= EclipseLayout.headerHeight && center.y + half <= size.height)
        }
        for (one, next) in zip(centers, centers.dropFirst()) {
            #expect(hypot(one.x - next.x, one.y - next.y) >= layout.seal * 1.1)
        }
        // Seals don't touch the disc either.
        #expect(layout.orbit - layout.disc > half)
    }

    @Test(arguments: sizes, [EclipseLayout.Kind.trials, .setup, .skills])
    func wordsStayClearOfTheEclipse(size: CGSize, kind: EclipseLayout.Kind) {
        let layout = EclipseLayout(kind, size: size)
        let reach = max(layout.disc, layout.orbit)
        #expect(layout.panel.width >= 280 && layout.panel.height >= 200)
        #expect(layout.panel.maxX <= size.width && layout.panel.maxY <= size.height)
        #expect(
            layout.isWide
                ? layout.panel.minX > layout.center.x + reach : layout.panel.minY > layout.center.y + reach)
    }

    @Test(arguments: sizes)
    func homeLeavesRoomForItsMenu(size: CGSize) {
        let layout = EclipseLayout(.home, size: size)
        #expect(layout.center.x - layout.disc >= 0)
        #expect(layout.panel.height >= 200)
    }

    @Test func stageSeesTheSameEclipse() {
        let layout = EclipseLayout(.home, size: CGSize(width: 400, height: 800))
        let hero = layout.hero(
            origin: CGPoint(x: 0, y: 60), fullSize: CGSize(width: 400, height: 900), phase: 0.5)
        #expect(hero.center.x == 0.5)
        #expect(abs(hero.center.y - Float((layout.center.y + 60) / 900)) < 0.0001)
        #expect(abs(hero.radius - Float(layout.disc / 900)) < 0.0001)
        #expect(hero.phase == 0.5)
    }
}
