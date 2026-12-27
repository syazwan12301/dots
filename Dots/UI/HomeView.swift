import SwiftUI

/// The title screen: the scene, the name, and a few words on the dark ground below it.
struct HomeView: View {
    /// What the lit line offers. It is always the most useful thing to do next.
    enum Lead: Equatable {
        case firstLight
        /// The night to go on with, or nil to begin one.
        case night(NightRun?)
    }

    let layout: MenuLayout
    let lead: Lead
    /// The hardest night that can be begun.
    var openLevel = 1
    /// Fallen soldiers brought home over all nights.
    var souls = 0
    /// A duel or a lord's battle that was left before its end.
    var waiting: MatchOptions?
    /// When the giant last roared.
    var roar: Date?
    let onLead: () -> Void
    var onContinue: () -> Void = {}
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
            if let waiting {
                Button(action: onContinue) { Text(waitingTitle(waiting)) }
                    .buttonStyle(WordButtonStyle(font: .ui(.subheadline)))
                    .padding(.top, 4)
                    .followsTitle(1, from: forging)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { places }
                VStack(spacing: 0) { places }
            }
            .padding(.top, waiting == nil ? 10 : 0)
            .followsTitle(2, from: forging)
            footer
                .followsTitle(4, from: forging)
        }
        .padding(.horizontal, layout.margin)
        .frame(maxWidth: layout.isRoomy ? 580 : 480)
        .frame(maxWidth: .infinity)
    }

    private var leadButton: some View {
        Button(action: onLead) {
            VStack(spacing: 2) {
                Text(leadTitle)
                    .font(.display(34, relativeTo: .title))
                HStack(spacing: 12) {
                    Text(leadDetail)
                        .font(.ui(.subheadline))
                        .foregroundStyle(Theme.bone.opacity(0.85))
                    if case .night(let run?) = lead, !run.isOver {
                        Banners(standing: run.banners, most: run.mostBanners, height: 18)
                    }
                }
            }
        }
        .buttonStyle(LitLineButtonStyle(delay: forging == nil ? 0 : MenuBeat.wordsStart))
        .keyboardShortcut(.defaultAction)
        .animation(.easeOut(duration: 0.3), value: lead)
    }

    @ViewBuilder private var places: some View {
        if lead == .firstLight { place("The Night", .night) }
        place("Duel", .duel)
        place("Lords", .lords)
    }

    private func place(_ title: LocalizedStringKey, _ screen: ContentView.Screen) -> some View {
        Button(title) { onOpen(screen) }
            .buttonStyle(WordButtonStyle(font: .display(24, relativeTo: .title2)))
    }

    private var footer: some View {
        VStack(spacing: 0) {
            HStack(spacing: 28) {
                Button("Skills") { onOpen(.skills(.black)) }
                Button("Settings") { onOpen(.settings) }
            }
            .buttonStyle(WordButtonStyle(font: .ui(.subheadline), opacity: 0.8))
            SoulsLine(souls: souls)
                .padding(.top, 2)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.top, 6)
        .padding(.bottom, 4)
    }

    private var leadTitle: LocalizedStringKey {
        switch lead {
        case .firstLight: "First Light"
        case .night(let run): run == nil ? "The Night" : "Continue"
        }
    }

    private var leadDetail: LocalizedStringKey {
        switch lead {
        case .firstLight: return "Learn by playing, in a minute"
        case .night(let run?):
            switch run.phase {
            case .won: return "Dawn"
            case .lost: return "The night is lost"
            default: return run.watchTitle
            }
        case .night(nil):
            return openLevel > 1 ? "Nights I to \(NightRun.numeral(openLevel)) are open" : "Nine battles until dawn"
        }
    }

    private func waitingTitle(_ options: MatchOptions) -> LocalizedStringKey {
        if let trial = options.trial { return "Back to \(trial.keeper)" }
        return "Back to your duel"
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
            layout: MenuLayout(size: proxy.size), lead: .night(nil), souls: 12, onLead: {}, onOpen: { _ in })
    }
    .background(Theme.basalt)
}
