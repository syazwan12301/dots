import SwiftUI

/// The title screen: the scene, the name, and a few words on the dark ground below it.
struct HomeView: View {
    /// What the lit line offers. It is always the most useful thing to do next.
    enum Lead: Equatable {
        case firstLight
        case resume(MatchOptions)
        case trials
    }

    let layout: MenuLayout
    /// Nil until it is known whether a match was left unfinished.
    let lead: Lead?
    /// The lord to meet next, or nil once all are beaten.
    let nextTrial: Trial?
    let onLead: () -> Void
    let onOpen: (ContentView.Screen) -> Void

    var body: some View {
        ViewThatFits(in: .vertical) {
            VStack(spacing: 0) {
                Spacer(minLength: 0)
                content.scrim(.bottom, height: 480 * layout.scale)
            }
            ScrollView { content }
                .background { Theme.void.opacity(0.6).ignoresSafeArea() }
        }
        .frame(width: layout.size.width, height: layout.size.height)
    }

    private var content: some View {
        VStack(spacing: 0) {
            Image("Logo")
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 290 * layout.scale, maxHeight: 74 * layout.scale)
                .shadow(color: Theme.void.opacity(0.7), radius: 12)
                .accessibilityLabel("Vigil and Brood")
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 20 * layout.scale)
            leadButton
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { places }
                VStack(spacing: 0) { places }
            }
            .padding(.top, 10)
            footer
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: 480)
        .frame(maxWidth: .infinity)
    }

    private var leadButton: some View {
        Button(action: onLead) {
            VStack(spacing: 1) {
                Text(leadTitle)
                    .font(.display(34, relativeTo: .title))
                Text(leadDetail)
                    .font(.ui(.subheadline))
                    .foregroundStyle(Theme.bone.opacity(0.85))
            }
        }
        .buttonStyle(LitLineButtonStyle())
        .keyboardShortcut(.defaultAction)
        .opacity(lead == nil ? 0 : 1)
        .animation(.easeOut(duration: 0.3), value: lead == nil)
        .disabled(lead == nil)
    }

    @ViewBuilder private var places: some View {
        if let lead, lead != .trials { place("Trials", .trials) }
        place("Duel", .setup(.friend))
        place("Practice", .setup(.computer))
    }

    private func place(_ title: LocalizedStringKey, _ screen: ContentView.Screen) -> some View {
        Button(title) { onOpen(screen) }
            .buttonStyle(WordButtonStyle(font: .display(24, relativeTo: .title2)))
    }

    private var footer: some View {
        HStack {
            Button("Skills") { onOpen(.skills(.black)) }
            Spacer(minLength: 8)
            Button("How to play") { onOpen(.rules) }
            Spacer(minLength: 8)
            Button("Settings") { onOpen(.settings) }
        }
        .buttonStyle(WordButtonStyle(font: .ui(.subheadline), opacity: 0.8))
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.top, 10)
        .padding(.bottom, 4)
    }

    private var leadTitle: LocalizedStringKey {
        switch lead {
        case .firstLight: "First Light"
        case .resume: "Continue"
        case .trials, nil: "Trials"
        }
    }

    private var leadDetail: LocalizedStringKey {
        switch lead {
        case .firstLight: return "Learn by playing, in a minute"
        case .resume(let options):
            if let trial = options.trial { return "Against \(trial.keeper)" }
            return options.opponent == .friend ? "Your duel" : "Your practice match"
        case .trials, nil:
            guard let nextTrial else { return "All nine lords are stone" }
            return "\(nextTrial.keeper) waits"
        }
    }
}

/// The one lit line of a menu: a band of bronze light between two hairlines.
private struct LitLineButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Theme.bone)
            .multilineTextAlignment(.center)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                EllipticalGradient(
                    colors: [Theme.bronze.opacity(configuration.isPressed ? 0.65 : 0.42), Theme.bronze.opacity(0)],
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
            layout: MenuLayout(size: proxy.size), lead: .trials, nextTrial: Trial.all.first,
            onLead: {}, onOpen: { _ in })
    }
    .background(Theme.basalt)
}
