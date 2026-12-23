import SwiftUI

/// The frame shared by the menus: a title, something round or inside the eclipse, and
/// words with a main action below it, or beside it where the window is wide.
struct EclipseScreen<Trailing: View, Dial: View, Words: View, Action: View>: View {
    let title: LocalizedStringKey
    let layout: EclipseLayout
    let onBack: () -> Void
    @ViewBuilder let trailing: Trailing
    @ViewBuilder let dial: Dial
    @ViewBuilder let words: Words
    @ViewBuilder let action: Action

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack(alignment: .top) {
            MenuHeader(title: title, isWide: layout.isWide, onBack: onBack) { trailing }
                .accessibilitySortPriority(1)
            dial
            panel
                .padding(.horizontal, layout.isWide ? 0 : 24)
                .frame(width: layout.panel.width, height: layout.panel.height)
                .position(x: layout.panel.midX, y: layout.panel.midY)
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .background { veil }
    }

    /// Scrolls only where the words don't fit, such as with large type on a small screen.
    /// The main action stays in place.
    private var panel: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                Spacer(minLength: 0).frame(maxHeight: layout.isWide ? .infinity : slack)
                words
                if layout.isWide { Color.clear.frame(height: 28) } else { Spacer(minLength: 12) }
                action
                if layout.isWide { Spacer(minLength: 0) }
            }
            VStack(spacing: 8) {
                ScrollView {
                    words.padding(.vertical, 8)
                }
                .scrollBounceBehavior(.basedOnSize)
                action
            }
        }
        .padding(.bottom, 12)
    }

    /// Tall screens leave some of their spare height above the words too.
    private var slack: CGFloat { max(0, (layout.panel.height - 360) * 0.4) }

    /// Darkens the stage behind the words, so they read whatever the eclipse does.
    private var veil: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.94), location: 0),
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.8), location: 0.6),
                .init(color: Theme.void.opacity(0.35), location: 0.85),
                .init(color: Theme.void.opacity(0), location: 1)
            ],
            startPoint: layout.isWide ? .trailing : .bottom,
            endPoint: layout.isWide
                ? UnitPoint(x: max(0, layout.panel.minX / max(layout.size.width, 1) - 0.12), y: 0.5)
                : UnitPoint(x: 0.5, y: max(0, layout.panel.minY / max(layout.size.height, 1) - 0.1)))
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
        .frame(height: EclipseLayout.headerHeight)
        // The bar can't grow, so its type stops growing too.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private var name: some View {
        Text(title)
            .font(.display(21, relativeTo: .headline))
            .foregroundStyle(Theme.bone)
            .accessibilityAddTraits(.isHeader)
    }
}
