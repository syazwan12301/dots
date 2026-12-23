import Foundation

/// Where the seals on the road of the Trials go. The chosen one is always in the middle.
nonisolated struct RoadLayout: Equatable, Sendable {
    let count: Int
    let width: CGFloat
    let seal: CGFloat
    let gap: CGFloat

    /// From one seal to the next.
    var step: CGFloat { seal + gap }

    /// How far the whole road is moved, while a finger has dragged it by `drag`.
    func offset(for index: Int, drag: CGFloat = 0) -> CGFloat {
        let start = (width - seal) / 2 - CGFloat(index) * step
        let range = (width - seal) / 2 - CGFloat(count - 1) * step...(width - seal) / 2
        let moved = start + drag
        // Past either end it follows the finger only a little.
        if moved > range.upperBound { return range.upperBound + (moved - range.upperBound) * 0.3 }
        if moved < range.lowerBound { return range.lowerBound + (moved - range.lowerBound) * 0.3 }
        return moved
    }

    /// The seal nearest to the middle once the road has been dragged.
    func index(from index: Int, draggedBy drag: CGFloat) -> Int {
        min(max(index - Int((drag / step).rounded()), 0), count - 1)
    }

    /// Whether any of a seal is within the width.
    func isVisible(_ index: Int, offset: CGFloat) -> Bool {
        let start = offset + CGFloat(index) * step
        return start + seal > 0 && start < width
    }
}
