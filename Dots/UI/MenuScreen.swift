import SwiftUI

/// The frame shared by the menus: a title at the top, the scene, and words with a main
/// action resting on the dark ground, or beside the scene where the window is wide.
struct MenuScreen<Trailing: View, Top: View, Words: View, Action: View>: View {
    let title: LocalizedStringKey
    /// A small line under the title, and what VoiceOver adds to both.
    var detail: Text?
    var story: Text?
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
            if layout.isWide {
                header
                column
                    .frame(width: layout.columnWidth)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.trailing, 28)
            } else {
                VStack(spacing: 0) {
                    header
                    top
                }
                .frame(maxWidth: .infinity)
                .background { if Top.self != EmptyView.self { upperShade } }
                column
            }
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .background { if layout.isWide { sideShade } }
    }

    private var header: some View {
        MenuHeader(title: title, detail: detail, story: story, isWide: layout.isWide, onBack: onBack) { trailing }
    }

    /// What lies under the title is on the bright mist, so both get a darker shade.
    private var upperShade: some View {
        LinearGradient(
            stops: [
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.8), location: 0),
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.66), location: 0.6),
                .init(color: Theme.void.opacity(0), location: 1)
            ],
            startPoint: .top, endPoint: .bottom)
            .padding(.bottom, -56)
            .ignoresSafeArea(edges: [.top, .horizontal])
            .allowsHitTesting(false)
            .accessibilityHidden(true)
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
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.42), location: 0.1),
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.8), location: 0.2),
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.95), location: 0.34),
                .init(color: Theme.void.opacity(0.98), location: 1)
            ],
            startPoint: .top, endPoint: .bottom)
            .padding(.top, layout.isShort ? -36 : -80)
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
            .padding(.horizontal, layout.isWide ? 0 : layout.margin)
            .padding(.bottom, 12)
            .frame(maxWidth: layout.columnWidth)
            .frame(maxWidth: .infinity)
    }
}

/// The way back, the screen's name, and room for one more thing.
struct MenuHeader<Trailing: View>: View {
    let title: LocalizedStringKey
    var detail: Text?
    var story: Text?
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
        VStack(alignment: isWide ? .leading : .center, spacing: 0) {
            Text(title)
                .font(.display(21, relativeTo: .headline))
                .foregroundStyle(Theme.bone)
            detail?
                .font(.ui(.caption))
                .foregroundStyle(Theme.bone.opacity(0.8))
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(story ?? Text(verbatim: ""))
        .accessibilityAddTraits(.isHeader)
    }
}
