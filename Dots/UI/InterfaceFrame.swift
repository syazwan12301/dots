import SwiftUI

/// Holds everything drawn over the board. Keeps it in the middle of the screen where only
/// one side has a safe area, and makes type and controls larger where there is much room.
struct InterfaceFrame<Content: View>: View {
    /// Gets the size there is to use.
    @ViewBuilder let content: (CGSize) -> Content

    @Environment(\.dynamicTypeSize) private var typeSize

    /// Narrower than this, room is worth more than being in the middle.
    private let narrowest: CGFloat = 290

    var body: some View {
        GeometryReader { proxy in
            let insets = proxy.safeAreaInsets
            let missing = min(
                abs(insets.leading - insets.trailing), max(0, proxy.size.width - narrowest))
            let size = CGSize(width: proxy.size.width - missing, height: proxy.size.height)
            let layout = MenuLayout(size: size)
            content(size)
                .frame(width: size.width, height: size.height)
                // Part of the safe area, so that shades still reach the edges of the screen.
                .safeAreaPadding(insets.leading < insets.trailing ? .leading : .trailing, missing)
                .environment(\.interfaceScale, layout.controlScale)
                .environment(\.isShortInterface, layout.isShort)
                .dynamicTypeSize(layout.isRoomy ? larger : typeSize)
        }
    }

    /// Two steps up. Someone who has chosen very large type already has what they need.
    private var larger: DynamicTypeSize {
        let sizes = DynamicTypeSize.allCases
        guard typeSize < .xxxLarge, let index = sizes.firstIndex(of: typeSize) else { return typeSize }
        return min(sizes[min(index + 2, sizes.count - 1)], .xxxLarge)
    }
}

private struct InterfaceScaleKey: EnvironmentKey {
    static let defaultValue: CGFloat = 1
}

private struct ShortInterfaceKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// How large controls are, compared with a usual iPhone.
    var interfaceScale: CGFloat {
        get { self[InterfaceScaleKey.self] }
        set { self[InterfaceScaleKey.self] = newValue }
    }

    /// Whether an upright screen is too low for the usual sizes, such as on an iPhone Duo.
    var isShortInterface: Bool {
        get { self[ShortInterfaceKey.self] }
        set { self[ShortInterfaceKey.self] = newValue }
    }
}
