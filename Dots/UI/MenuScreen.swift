import SwiftUI

/// The frame shared by the menus: a title at the top, the scene, and words with a main
/// action resting on the dark ground, or beside the scene where the window is wide.
struct MenuScreen<Trailing: View, Top: View, Words: View, Action: View>: View {
    let title: LocalizedStringKey
    let layout: MenuLayout
    let onBack: () -> Void
    @ViewBuilder let trailing: Trailing
    /// Goes right under the title.
    @ViewBuilder let top: Top
    @ViewBuilder let words: Words
    @ViewBuilder let action: Action

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(spacing: 0) {
            MenuHeader(title: title, isWide: layout.isWide, onBack: onBack) { trailing }
            if layout.isWide {
                column
                    .frame(width: layout.columnWidth)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 28)
            } else {
                // Lies on the bright mist, so it gets a shade of its own.
                top.background {
                    LinearGradient(
                        stops: [
                            .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.8), location: 0),
                            .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.72), location: 0.65),
                            .init(color: Theme.void.opacity(0), location: 1)
                        ],
                        startPoint: .top, endPoint: .bottom)
                        .padding(.top, -MenuLayout.headerHeight)
                        .padding(.bottom, -50)
                        .padding(.horizontal, -layout.size.width)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                }
                column
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .background { if layout.isWide { sideShade } }
    }

    /// Scrolls only where the words don't fit, such as with large type on a small screen.
    /// The main action stays in place.
    private var column: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                VStack(spacing: 18) {
                    if layout.isWide { top }
                    words
                    action
                }
                .modifier(ColumnEdges(layout: layout))
                .background { if !layout.isWide { lowerShade } }
                if layout.isWide { Spacer(minLength: 0) }
            }
            VStack(spacing: 8) {
                ScrollView {
                    VStack(spacing: 18) {
                        if layout.isWide { top }
                        words
                    }
                    .padding(.vertical, 12)
                }
                .scrollBounceBehavior(.basedOnSize)
                action
            }
            .modifier(ColumnEdges(layout: layout))
            .background { Theme.void.opacity(reduceTransparency ? 1 : 0.82).ignoresSafeArea() }
        }
    }

    /// Starts a little above the words, however many there are.
    private var lowerShade: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.void.opacity(0), location: 0),
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.62), location: 0.2),
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.88), location: 0.42),
                .init(color: Theme.void.opacity(0.97), location: 1)
            ],
            startPoint: .top, endPoint: .bottom)
            .padding(.top, -80)
            .ignoresSafeArea(edges: [.horizontal, .bottom])
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var sideShade: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.95), location: 0),
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.84), location: 0.62),
                .init(color: Theme.void.opacity(0), location: 1)
            ],
            startPoint: .trailing, endPoint: UnitPoint(x: 0.36, y: 0.5))
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Keeps words off the edges, and in the middle of a wide phone or an upright iPad.
private struct ColumnEdges: ViewModifier {
    let layout: MenuLayout

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, layout.isWide ? 0 : 24)
            .padding(.bottom, 12)
            .frame(maxWidth: layout.columnWidth)
            .frame(maxWidth: .infinity)
    }
}

/// The way back, the screen's name, and room for one more thing.
struct MenuHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    var isWide = false
    let onBack: () -> Void
    @ViewBuilder let trailing: Trailing

    var body: some View {
        ZStack {
            HStack(spacing: 4) {
                IconButton(title: "Back", systemImage: "chevron.left", action: onBack)
                    .keyboardShortcut(.cancelAction)
                if isWide { name }
                Spacer(minLength: 0)
                trailing
            }
            if !isWide { name }
        }
        .padding(.horizontal, 8)
        .frame(height: MenuLayout.headerHeight)
        // The bar can't grow, so its type stops growing too.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .background {
            LinearGradient(
                colors: [Theme.void.opacity(0.72), Theme.void.opacity(0)], startPoint: .top, endPoint: .bottom)
                .padding(.bottom, -36)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }

    private var name: some View {
        Text(title)
            .font(.display(21, relativeTo: .headline))
            .foregroundStyle(Theme.bone)
            .accessibilityAddTraits(.isHeader)
    }
}
