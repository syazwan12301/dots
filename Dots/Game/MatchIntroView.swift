import SwiftUI

/// Who plays whom, for a moment before the first fighter. A touch skips it.
struct MatchIntroView: View {
    let model: GameModel
    let onEnd: () -> Void

    /// How long it stays, in seconds.
    static let length = 1.6

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverOn
    /// Leaves less room for words below the lord's feet, at about two thirds of the height.
    @Environment(\.isShortInterface) private var isShort
    @State private var start = Date.now
    @State private var showsNames = false

    var body: some View {
        Button(action: onEnd) {
            announcement
                .foregroundStyle(Theme.bone)
                .multilineTextAlignment(.center)
                .opacity(showsNames ? 1 : 0)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityElement(children: .combine)
        .accessibilityHint(model.options.night ? "" : "Starts the match")
        .task {
            if model.options.trial != nil { Feedback.shared.play(.keeper) }
            start = .now
            withAnimation(.easeOut(duration: 0.25)) { showsNames = true }
            // Long enough to hear it all with VoiceOver.
            try? await Task.sleep(for: .seconds(isVoiceOverOn ? 8 : Self.length))
            if !Task.isCancelled { onEnd() }
        }
    }

    /// Those who are about to fight stand on the field, above or beside the words.
    private var announcement: some View {
        GeometryReader { proxy in
            let layout = MenuLayout(size: proxy.size)
            VStack(spacing: 0) {
                if !layout.isWide { Spacer(minLength: 12) }
                if let trial = model.options.trial {
                    HStack(spacing: 10) {
                        ForceMark(player: .red, size: isShort ? 22 : 26)
                        (model.options.night ? Text(model.options.field.title) : Text("Trial \(trial.id)"))
                            .font(.display(isShort ? 17 : 20, relativeTo: .headline))
                    }
                    .padding(.bottom, isShort ? 0 : 8)
                    LordGreeting(trial: trial, isShort: isShort, start: start)
                } else if model.options.night {
                    battle
                } else {
                    forces
                }
                terms
                    .padding(.top, isShort ? 10 : 24)
            }
            .padding(.horizontal, 24)
            .padding(.top, isShort ? 8 : 28)
            .padding(.bottom, bottomSpace(in: layout))
            .frame(width: layout.isWide ? layout.columnWidth + 48 : proxy.size.width)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
            .background { shade(isWide: layout.isWide).ignoresSafeArea() }
        }
    }

    /// Two names alone would lie far below the fighters they belong to.
    private func bottomSpace(in layout: MenuLayout) -> CGFloat {
        if isShort { return 8 }
        return layout.isWide || model.options.trial != nil || model.options.night ? 28 : layout.size.height * 0.14
    }

    /// Dark behind the words only, so that the lord stays in sight.
    private func shade(isWide: Bool) -> some View {
        LinearGradient(
            stops: [
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.9), location: 0),
                .init(color: Theme.void.opacity(reduceTransparency ? 1 : 0.72), location: 0.32),
                .init(color: Theme.void.opacity(0), location: 0.58)
            ],
            startPoint: isWide ? .trailing : .bottom, endPoint: isWide ? .leading : .top)
    }

    /// A battle on the road has no lord to name.
    private var battle: some View {
        VStack(spacing: isShort ? 0 : 4) {
            CutText(
                words: [model.options.encounter.name],
                font: .display(isShort ? 40 : 52, relativeTo: .largeTitle), start: start, delay: 0.1)
                .minimumScaleFactor(0.5)
            Text(model.options.field.title)
                .font(.display(isShort ? 17 : 22, relativeTo: .title3))
                .boneText(0.85)
        }
    }

    /// The names meet like blades, each below its own side.
    private var forces: some View {
        Performed(start: start, length: 1) { time in
            let light = time.map(Beat.clashLight.callAsFunction) ?? 0
            HStack(alignment: .top, spacing: 0) {
                force(.black, at: time)
                Rectangle()
                    .fill(Theme.bronze.mix(with: .white, by: light))
                    .frame(width: 1 + 2 * light, height: isShort ? 56 : 84)
                    .scaleEffect(y: reduceMotion ? 1 : time.map(Beat.clashLine.callAsFunction) ?? 1)
                    .shadow(color: Theme.corona.opacity(light), radius: 14)
                    .overlay {
                        if let time, !reduceMotion {
                            Sparks(
                                time: time - Beat.clashTime, count: 26, color: Theme.corona, angles: 185...355, reach: 130)
                        }
                    }
                    .frame(width: 1)
                    .accessibilityHidden(true)
                force(.red, at: time)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
    }

    private func force(_ player: Player, at time: Double?) -> some View {
        let distance = reduceMotion ? 0 : 150 * (time.map(Beat.clash.callAsFunction) ?? 0)
        return VStack(spacing: isShort ? 6 : 12) {
            ForceMark(player: player, size: isShort ? 24 : 30)
            Text(model.name(of: player))
                .font(.display(isShort ? 32 : 40, relativeTo: .largeTitle))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: 240)
        .offset(x: player == .black ? -distance : distance)
        .opacity(time.map(Beat.clashShown.callAsFunction) ?? 1)
    }

    private var terms: some View {
        let stack = isShort ? AnyLayout(HStackLayout(spacing: 14)) : AnyLayout(VStackLayout(spacing: 4))
        return stack {
            if model.board.colossus.isEmpty {
                Text("First to \(model.options.target)")
            } else {
                Text("Close one ring around him")
            }
            if model.options.encounter == .outnumbered { Text("Two monsters are there already") }
            if model.options.ownFallen { Text("The fallen here are your own") }
            if let limit = model.options.turnLimit {
                Text("^[\(Int(limit / .seconds(1))) second](inflect: true) a move")
            }
        }
        .font(.ui(.subheadline))
        .boneText(0.85)
    }
}

/// A lord's name, and what they have to say.
private struct LordGreeting: View {
    let trial: Trial
    let isShort: Bool
    let start: Date

    var body: some View {
        VStack(spacing: 0) {
            CutText(
                words: [trial.keeper], font: .display(isShort ? 40 : 56, relativeTo: .largeTitle), start: start, delay: 0.2)
                .minimumScaleFactor(0.5)
            Text(trial.epithet)
                .font(.display(isShort ? 17 : 22, relativeTo: .title3))
                .boneText(0.85)
            Hairline()
                .frame(width: 160)
                .padding(.vertical, isShort ? 8 : 20)
            LordQuote(trial: trial, size: isShort ? 19 : 22)
                .frame(maxWidth: 320)
        }
    }
}
