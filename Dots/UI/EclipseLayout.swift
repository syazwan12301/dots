import Foundation

/// Where the eclipse, the seals round it and the words beside it go on each menu.
///
/// Everything is in points, measured from the top left of the safe area. The stage draws
/// the eclipse and the interface draws what surrounds it, so both take their numbers here.
nonisolated struct EclipseLayout: Equatable, Sendable {
    enum Kind: Sendable {
        case home, trials, setup, skills, settings
    }

    static let headerHeight: CGFloat = 48
    static let sealCount = 9

    let kind: Kind
    let size: CGSize
    /// The eclipse on the left and the words on the right, instead of one above the other.
    let isWide: Bool
    let center: CGPoint
    /// Radius of the black disc.
    let disc: CGFloat
    /// Radius of the ring the seals sit on.
    let orbit: CGFloat
    /// Width of one seal.
    let seal: CGFloat
    /// The words and the main action.
    let panel: CGRect
    /// How much larger or smaller than on a usual iPhone names and titles are.
    let scale: CGFloat
    /// Whether the choice of side gets a line of its own under the title.
    let hasSideRow: Bool

    init(_ kind: Kind, size: CGSize) {
        self.kind = kind
        self.size = size
        let width = size.width
        let height = size.height
        let header = Self.headerHeight
        let isWide = width > height * 0.95
        self.isWide = isWide
        scale = isWide
            ? min(max(height / 640, 0.85), 1.3) : min(max(min(width / 393, height / 759), 0.85), 1.45)
        hasSideRow = kind == .skills && !isWide && height >= 640

        switch kind {
        case .home:
            disc = isWide ? min(height * 0.265, width * 0.2) : min(width * 0.445, height * 0.235)
            orbit = 0
            seal = 0
            center = CGPoint(x: width / 2, y: isWide ? height * 0.355 : height * 0.29)
            let top = center.y + disc + (height < 700 || isWide ? 18 : 32)
            let panelWidth = min(width - 48, 440)
            panel = CGRect(x: (width - panelWidth) / 2, y: top, width: panelWidth, height: height - top)
        case .settings:
            // Only part of it shows, behind the top right corner.
            disc = height * 0.225
            orbit = 0
            seal = 0
            center = CGPoint(x: width * 0.93, y: height * -0.03)
            let panelWidth = min(width, 620)
            panel = CGRect(
                x: (width - panelWidth) / 2, y: header, width: panelWidth, height: height - header)
        case .trials, .setup, .skills:
            if isWide {
                orbit = min(width * 0.235, (height - header) * 0.4)
                seal = min(max(orbit * 0.3, 44), 72)
                disc = orbit * (kind == .setup ? 0.7 : 0.6)
                center = CGPoint(x: width * 0.3, y: header / 2 + (height - header / 2) * 0.52)
                let left = center.x + orbit + seal * 0.6 + width * 0.045
                panel = CGRect(
                    x: left, y: header,
                    width: min(width - left - max(24, width * 0.05), 440), height: height - header)
            } else {
                let isSkills = kind == .skills
                let top = header + (hasSideRow ? 46 : 0)
                let bottom: CGFloat
                if kind == .setup {
                    orbit = 0
                    seal = 0
                    disc = min(width * 0.26, height * 0.137)
                    center = CGPoint(x: width / 2, y: top + 14 + disc)
                    bottom = center.y + disc + 54
                } else {
                    orbit = min((width - 92) / 2, height * (isSkills ? 0.193 : 0.2))
                    seal = min(max(orbit * 0.31, 44), 72)
                    disc = orbit * (isSkills ? 0.585 : 0.61)
                    center = CGPoint(x: width / 2, y: top + seal * 0.6 + 6 + orbit)
                    // Skills have their names under their seals.
                    bottom = center.y + orbit + seal * 0.6 + (isSkills ? 26 : 14)
                }
                let panelWidth = min(width, 560)
                panel = CGRect(
                    x: (width - panelWidth) / 2, y: bottom, width: panelWidth, height: height - bottom)
            }
        }
    }

    /// The middle of a seal. The first is at the top, and the rest follow clockwise.
    func position(ofSeal index: Int) -> CGPoint {
        point(angle: Double(index) / Double(Self.sealCount) * 2 * .pi, radius: orbit)
    }

    /// The middle of one of the three sockets inside the disc.
    func position(ofSocket index: Int) -> CGPoint {
        let point = point(angle: Double(index) / 3 * 2 * .pi, radius: disc * 0.5)
        // A triangle looks too high when its middle is in the middle.
        return CGPoint(x: point.x, y: point.y + disc * 0.06)
    }

    /// The middle of one of `count` small numbers that follow the lower rim.
    func position(ofMark index: Int, of count: Int) -> CGPoint {
        let radius = disc + 30
        let step = 48 / Double(radius)
        return point(angle: .pi - (Double(index) - Double(count - 1) / 2) * step, radius: radius)
    }

    /// `angle` is in radians, clockwise from the top.
    private func point(angle: Double, radius: CGFloat) -> CGPoint {
        CGPoint(x: center.x + radius * sin(angle), y: center.y - radius * cos(angle))
    }

    /// The same eclipse for the stage, which also covers the area outside the safe area.
    func hero(origin: CGPoint, fullSize: CGSize, phase: Double) -> HeroFrame {
        guard fullSize.width > 0, fullSize.height > 0 else { return .standard }
        return HeroFrame(
            center: SIMD2(
                Float((center.x + origin.x) / fullSize.width),
                Float((center.y + origin.y) / fullSize.height)),
            radius: Float(disc / fullSize.height),
            phase: Float(phase))
    }
}
