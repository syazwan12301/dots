import Foundation
import Testing
@testable import Dots

nonisolated struct RoadChainTests {
    private static let screens = [
        CGSize(width: 375, height: 667), CGSize(width: 393, height: 852), CGSize(width: 440, height: 956),
        CGSize(width: 820, height: 1180), CGSize(width: 1180, height: 820)
    ]

    /// Both islands have to be on the road's part of the screen, side by side, and large
    /// enough for a finger.
    @Test(arguments: screens) func islandsFitBesideEachOther(size: CGSize) {
        let isWide = size.width > size.height
        let width = size.width * (isWide ? 0.54 : 1)
        for step in 0..<NightRun.giantStep {
            let chain = RoadChain(size: size, isWide: isWide, step: step)
            let (left, right) = (chain.open(0, of: 2), chain.open(1, of: 2))
            let half = chain.square * 3.5 * 1.04
            #expect(left.center.x - half >= 0)
            #expect(left.center.x + half < right.center.x - half)
            #expect(right.center.x + half <= width)
            #expect(chain.square * 6 >= 44)
        }
    }

    /// Later islands climb towards the fire and get smaller and paler.
    @Test func distanceShrinks() {
        let chain = RoadChain(size: CGSize(width: 393, height: 852), isWide: false, step: 0)
        #expect(chain.later == [8, 7, 6, 5, 4, 3, 2, 1])
        for distance in 1..<8 {
            let (near, far) = (chain.ahead(distance), chain.ahead(distance + 1))
            #expect(far.center.y < near.center.y)
            #expect(far.square < near.square)
            #expect(far.far >= near.far)
            #expect(far.center.y > chain.fire.y)
        }
    }

    @Test func nothingLiesBeyondTheLastLord() {
        let size = CGSize(width: 393, height: 852)
        #expect(RoadChain(size: size, isWide: false, step: 7).later == [1])
        #expect(RoadChain(size: size, isWide: false, step: 8).later.isEmpty)
        #expect(RoadChain(size: size, isWide: false, step: NightRun.giantStep).later.isEmpty)
    }
}
