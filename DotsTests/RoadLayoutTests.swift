import Foundation
import Testing
@testable import Dots

struct RoadLayoutTests {
    private let road = RoadLayout(count: 9, width: 393, seal: 54, gap: 26)

    @Test(arguments: 0..<9)
    func chosenSealIsInTheMiddle(index: Int) {
        let middle = road.offset(for: index) + CGFloat(index) * road.step + road.seal / 2
        #expect(abs(middle - road.width / 2) < 0.001)
        #expect(road.isVisible(index, offset: road.offset(for: index)))
    }

    @Test func dragPicksTheNearestSeal() {
        #expect(road.index(from: 3, draggedBy: -road.step) == 4)
        #expect(road.index(from: 3, draggedBy: road.step * 0.4) == 3)
        #expect(road.index(from: 3, draggedBy: 5_000) == 0)
        #expect(road.index(from: 3, draggedBy: -5_000) == 8)
    }

    @Test func roadHoldsBackPastItsEnds() {
        #expect(road.offset(for: 0, drag: 100) == road.offset(for: 0) + 30)
        #expect(road.offset(for: 8, drag: -100) == road.offset(for: 8) - 30)
        #expect(road.offset(for: 3, drag: 40) == road.offset(for: 3) + 40)
    }
}
