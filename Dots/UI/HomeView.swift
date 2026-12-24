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
    let lead: Lead
    /// The lord to meet next, or nil once all are beaten.
    let nextTrial: Trial?
    /// When the giant last roared.
    var roar: Date?
    let onLead: () -> Void
    let onOpen: (ContentView.Screen) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// When the name began to be forged, or nil once it stands.
    @State private var forging: Date? = wasForged ? nil : .now
    /// Whether the words are still to come. Until then a tap finishes the name.
    @State private var isSkippable = !wasForged
    /// Once per launch is enough.
    private static var wasForged = false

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
        .overlay {
            if forging != nil, isSkippable {
                Color.clear
                    .contentShape(.rect)
                    .onTapGesture { forging = nil }
                    .accessibilityHidden(true)
            }
        }
        .onAppear {
            guard forging != nil else { return }
            Self.wasForged = true
            // Counted from the first picture: the launch itself may have taken a while.
            forging = reduceMotion ? nil : .now.addingTimeInterval(0.15)
        }
        .task(id: forging) {
            guard let forging else { return }
            do {
                try await Task.sleep(for: .seconds(forging.timeIntervalSinceNow + MenuBeat.ringClosed))
                Feedback.shared.play(.lock)
                let wordsShow = MenuBeat.wordsStart + 0.15
                try await Task.sleep(for: .seconds(wordsShow - MenuBeat.ringClosed))
                isSkippable = false
                try await Task.sleep(for: .seconds(MenuBeat.titleLength - wordsShow))
                self.forging = nil
            } catch {
                // Skipped, or already on another screen.
            }
        }
    }

    private var content: some View {
        VStack(spacing: 0) {
            ForgedTitle(start: forging)
                .frame(maxWidth: 290 * layout.scale, maxHeight: 74 * layout.scale)
                .shadow(color: Theme.void.opacity(0.7), radius: 12)
                .trembles(with: roar)
                .padding(.bottom, 20 * layout.scale)
            leadButton
                .followsTitle(0, from: forging)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { places }
                VStack(spacing: 0) { places }
            }
            .followsTitle(2, from: forging)
            .padding(.top, 10)
            footer
                .followsTitle(4, from: forging)
        }
        .padding(.horizontal, layout.margin)
        .frame(maxWidth: layout.isRoomy ? 580 : 480)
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
        .buttonStyle(LitLineButtonStyle(delay: forging == nil ? 0 : MenuBeat.wordsStart))
        .keyboardShortcut(.defaultAction)
        .animation(.easeOut(duration: 0.3), value: lead)
    }

    @ViewBuilder private var places: some View {
        if lead != .trials { place("Trials", .trials) }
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
        case .trials: "Trials"
        }
    }

    private var leadDetail: LocalizedStringKey {
        switch lead {
        case .firstLight: return "Learn by playing, in a minute"
        case .resume(let options):
            if let trial = options.trial { return "Against \(trial.keeper)" }
            return options.opponent == .friend ? "Your duel" : "Your practice match"
        case .trials:
            guard let nextTrial else { return "All nine lords are stone" }
            return "\(nextTrial.keeper) waits"
        }
    }
}

/// The one lit line of a menu: a band of bronze light between two hairlines.
private struct LitLineButtonStyle: ButtonStyle {
    /// How long its hairlines wait before they draw themselves.
    let delay: Double

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Theme.bone)
            .multilineTextAlignment(.center)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background {
                EllipticalGradient(
                    colors: [Theme.bronze.opacity(0.42), Theme.bronze.opacity(0)],
                    center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
            }
            .background { TouchLight(isPressed: configuration.isPressed, color: Theme.bronze.opacity(0.7), radius: 170) }
            .overlay(alignment: .top) { Hairline(delay: delay) }
            .overlay(alignment: .bottom) { Hairline(delay: delay) }
            .contentShape(.rect)
            .modifier(Struck(isPressed: configuration.isPressed))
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
