import SwiftUI

/// The title screen: the name inside the eclipse, and a few words below it.
struct HomeView: View {
    /// What the lit line offers. It is always the most useful thing to do next.
    enum Lead: Equatable {
        case firstLight
        case resume(MatchOptions)
        case trials
    }

    let layout: EclipseLayout
    let lead: Lead
    /// The Keeper to meet next, or nil once all are beaten.
    let nextTrial: Trial?
    let onLead: () -> Void
    let onOpen: (ContentView.Screen) -> Void

    var body: some View {
        ZStack(alignment: .top) {
            Wordmark(size: layout.disc * 0.56)
                .position(layout.center)
            VStack(spacing: 0) {
                menu
                Spacer(minLength: 0)
                footer
            }
            .frame(width: layout.panel.width, height: layout.panel.height)
            .position(x: layout.panel.midX, y: layout.panel.midY)
        }
        .frame(width: layout.size.width, height: layout.size.height)
        .scrim(.bottom, height: layout.panel.height + 90)
    }

    /// Side by side where they don't fit below each other.
    private var menu: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                leadButton
                VStack(spacing: 2) { places }.padding(.top, 8)
            }
            VStack(spacing: 0) {
                leadButton
                HStack(spacing: 12) { places }.padding(.top, 4)
            }
            ScrollView {
                VStack(spacing: 0) {
                    leadButton
                    places
                }
            }
        }
    }

    private var leadButton: some View {
        Button(action: onLead) {
            VStack(spacing: 1) {
                Text(leadTitle)
                    .font(.display(34, relativeTo: .title))
                Text(leadDetail)
                    .font(.ui(.subheadline))
                    .foregroundStyle(Theme.bone.opacity(0.8))
            }
        }
        .buttonStyle(LitLineButtonStyle())
        .keyboardShortcut(.defaultAction)
    }

    @ViewBuilder private var places: some View {
        if lead != .trials { place("Trials", .trials) }
        place("Duel", .setup(.friend))
        place("Practice", .setup(.computer))
    }

    private func place(_ title: LocalizedStringKey, _ screen: ContentView.Screen) -> some View {
        Button(title) { onOpen(screen) }
            .buttonStyle(WordButtonStyle(font: .display(26, relativeTo: .title2)))
    }

    private var footer: some View {
        HStack {
            Button("Skills") { onOpen(.skills(.black)) }
            Spacer(minLength: 8)
            Button("How to play") { onOpen(.rules) }
            Spacer(minLength: 8)
            Button("Settings") { onOpen(.settings) }
        }
        .buttonStyle(WordButtonStyle(font: .ui(.subheadline), opacity: 0.75))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.bottom, 6)
    }

    private var leadTitle: LocalizedStringKey {
        switch lead {
        case .firstLight: "First Light"
        case .resume: "Continue"
        case .trials: "Trials"
        }
    }

    private var leadDetail: LocalizedStringKey {
        switch lead {
        case .firstLight: "Learn by playing, in a minute"
        case .resume(let options):
            if let trial = options.trial {
                "Against \(trial.keeper)"
            } else if options.opponent == .friend {
                "Your duel"
            } else {
                "Your practice match"
            }
        case .trials:
            if let nextTrial { "\(nextTrial.keeper) waits" } else { "All nine Keepers are beaten" }
        }
    }
}

/// The name of the game, with an ember held in the "o" as in the logo.
private struct Wordmark: View {
    let size: CGFloat

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            Text(verbatim: "d")
            Text(verbatim: "o")
                .overlay(alignment: .centerFirstTextBaseline) {
                    Circle()
                        .fill(RadialGradient(
                            colors: [Theme.corona, Theme.ember, Theme.deepEmber],
                            center: .center, startRadius: 0, endRadius: size * 0.055))
                        .frame(width: size * 0.1, height: size * 0.1)
                        .shadow(color: Theme.ember.opacity(0.9), radius: size * 0.06)
                        // The middle of a small letter is this far above the baseline.
                        .alignmentGuide(.firstTextBaseline) { $0.height / 2 + size * 0.23 }
                }
            Text(verbatim: "ts")
        }
        .font(.engraved(size))
        .foregroundStyle(Theme.bone)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("dots")
        .accessibilityAddTraits(.isHeader)
    }
}

/// The one lit line of a menu: a band of bronze light between two hairlines.
private struct LitLineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Theme.corona)
            .multilineTextAlignment(.center)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                EllipticalGradient(
                    colors: [Theme.bronze.opacity(configuration.isPressed ? 0.6 : 0.34), Theme.bronze.opacity(0)],
                    center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            }
            .overlay(alignment: .top) { Hairline() }
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(.rect)
            .animation(.easeOut(duration: 0.2), value: configuration.isPressed)
    }
}

/// A plain word that lights up while pressed.
private struct WordButtonStyle: ButtonStyle {
    let font: Font
    var opacity = 1.0

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(font)
            .foregroundStyle(configuration.isPressed ? Theme.corona : Theme.bone.opacity(opacity))
            .padding(.horizontal, 12)
            .frame(minWidth: 44, minHeight: 46)
            .contentShape(.rect)
            .animation(.easeOut(duration: 0.2), value: configuration.isPressed)
    }
}

#Preview {
    GeometryReader { proxy in
        HomeView(
            layout: EclipseLayout(.home, size: proxy.size), lead: .trials, nextTrial: Trial.all.first,
            onLead: {}, onOpen: { _ in })
    }
    .background(Theme.void)
}
