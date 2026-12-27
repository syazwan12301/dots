import SwiftUI

/// Something that has just happened to a seal, and is worth showing.
struct SealMoment: Equatable {
    enum Kind {
        /// The skill was used.
        case struck
        /// One move less to wait.
        case ticked
        /// The skill can be used again.
        case readied
        /// The skill waits for a target.
        case chosen
    }

    let kind: Kind
    let start: Date

    var length: Double {
        switch kind {
        case .struck: Beat.strikeHeat.end
        case .ticked: Beat.tickHeat.end
        case .readied: Beat.fillHeat.end
        case .chosen: Beat.chosenRing.end
        }
    }
}

/// A skill as a round seal: worked bronze round dark stone when ready, and bare iron
/// with a notch for every move while it cools.
struct SkillSealView: View {
    enum Phase: Equatable {
        case ready, chosen, unavailable
        case cooling(movesLeft: Int)
    }

    let skill: Skill
    let phase: Phase
    let light: Color
    var size: CGFloat = 68
    var moment: SealMoment?
    /// Whether an oath changes the skill. Two bronze links then hang from the seal.
    var isSworn = false

    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDimFlashingLights) private var dimsFlashes

    var body: some View {
        Performed(start: moment?.start, length: moment?.length ?? 0) { time in
            seal(at: time)
        }
        .overlay(alignment: .bottom) {
            if isSworn {
                HStack(spacing: -size * 0.03) {
                    ForEach(0..<2, id: \.self) { _ in
                        Circle()
                            .stroke(Theme.corona.mix(with: Theme.bronze, by: 0.4), lineWidth: 1.6)
                            .frame(width: size * 0.14, height: size * 0.14)
                    }
                }
                .padding(2)
                .background { Capsule().fill(Theme.void) }
                .offset(y: size * 0.07)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func seal(at time: Double?) -> some View {
        ZStack {
            Circle()
                .fill(LinearGradient(
                    stops: [
                        .init(color: Color(red: 0.235, green: 0.255, blue: 0.286), location: 0),
                        .init(color: Color(red: 0.102, green: 0.114, blue: 0.129), location: 0.45),
                        .init(color: Theme.void, location: 1)
                    ],
                    startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: .black.opacity(0.75), radius: 8, y: 7)
            switch phase {
            case .ready, .unavailable:
                if let time = self.time(time, of: .readied) { readied(at: time) } else { rested }
            case .chosen: chosen(at: self.time(time, of: .chosen))
            case .cooling(let movesLeft):
                if let time = self.time(time, of: .struck) {
                    struck(at: time, movesLeft: movesLeft)
                } else {
                    cooling(movesLeft, tick: self.time(time, of: .ticked))
                }
            }
        }
        .frame(width: size, height: size)
    }

    /// The seconds since the moment began, if it is of this kind.
    private func time(_ time: Double?, of kind: SealMoment.Kind) -> Double? {
        moment?.kind == kind ? time : nil
    }

    /// How bright a flash may be.
    private var flash: Double { dimsFlashes ? 0.35 : 1 }
    private var iconSize: CGFloat { size * 0.49 }

    // MARK: - At rest

    @ViewBuilder private var rested: some View {
        if phase == .unavailable { unavailable } else { ready }
    }

    private var ready: some View {
        ZStack {
            rim
            stone
            Circle()
                .fill(RadialGradient(
                    colors: [light.opacity(0.18), light.opacity(0)],
                    center: .center, startRadius: 0, endRadius: size * 0.34))
            SkillIcon(skill: skill, color: light, size: iconSize)
                .shadow(color: light.opacity(0.45), radius: 5)
        }
    }

    private var unavailable: some View {
        ZStack {
            rim.opacity(contrast == .increased ? 1 : 0.3)
            stone
            SkillIcon(skill: skill, color: Theme.ash, size: iconSize)
                .opacity(0.9)
        }
    }

    private func chosen(at time: Double?) -> some View {
        let heat = time.map(Beat.chosenHeat.callAsFunction) ?? 1
        let reach = reduceMotion ? Beat.chosenRing(1) : Beat.chosenRing(time ?? 1)
        return ZStack {
            rim
            stone
            Circle()
                .fill(RadialGradient(
                    stops: [
                        .init(color: Color(red: 1, green: 0.922, blue: 0.776), location: 0),
                        .init(color: Color(red: 0.827, green: 0.663, blue: 0.439), location: 0.45),
                        .init(color: Color(red: 0.541, green: 0.396, blue: 0.216), location: 1)
                    ],
                    center: UnitPoint(x: 0.35, y: 0.28), startRadius: 0, endRadius: size * 0.6))
                .padding(size * 0.09)
                // The metal floods outwards from the sign.
                .mask { Circle().scaleEffect(reduceMotion ? 1 : heat) }
                .opacity(reduceMotion ? heat : 1)
            SkillIcon(skill: skill, color: light.mix(with: Theme.void, by: heat), size: iconSize)
            Circle()
                .stroke(Theme.corona, lineWidth: 1.2)
                .shadow(color: Theme.corona.opacity(0.7), radius: 6)
                .scaleEffect(reach)
                .opacity(0.3 + 0.7 * heat)
        }
    }

    private func cooling(_ movesLeft: Int, tick: Double?) -> some View {
        let done = max(0, skill.cooldown - movesLeft)
        let heat = tick.map(Beat.tickHeat.callAsFunction) ?? 0
        return ZStack {
            notches(done: done, heat: heat)
            iron(warmth: Double(done) / Double(max(1, skill.cooldown)))
            number(movesLeft, heat: heat * 0.8)
                .scaleEffect(reduceMotion ? 1 : tick.map(Beat.tickSize.callAsFunction) ?? 1)
        }
    }

    // MARK: - Moments

    /// The seal draws in, bursts with the blow on the board, and cools to iron.
    private func struck(at time: Double, movesLeft: Int) -> some View {
        let heat = Beat.strikeHeat(time)
        let isBlown = time >= BoardTiming.cast
        let cut = Beat.numberCut(time)
        return ZStack {
            ZStack {
                if isBlown { notches(done: max(0, skill.cooldown - movesLeft), heat: 0).opacity(cut) }
                rim.opacity(isBlown ? 1 - cut : 1)
                iron(warmth: 0)
                Circle()
                    .fill(RadialGradient(
                        colors: [Heat.color(heat, cold: Theme.void), Heat.color(heat * 0.7, cold: Theme.void)],
                        center: UnitPoint(x: 0.45, y: 0.4), startRadius: 0, endRadius: size * 0.42))
                    .padding(size * 0.15)
                    .opacity(min(1, heat * 1.4))
                SkillIcon(skill: skill, color: isBlown ? Theme.void : light, size: iconSize)
                    .opacity(1 - cut)
                if cut > 0 {
                    number(movesLeft, heat: heat)
                        .opacity(cut)
                        .blur(radius: reduceMotion ? 0 : 3 * (1 - cut))
                }
            }
            .scaleEffect(reduceMotion ? 1 : Beat.strikeSize(time))
            if !reduceMotion, isBlown {
                shock(at: time)
            }
        }
    }

    private func shock(at time: Double) -> some View {
        let shock = Beat.shockLight(time)
        return ZStack {
            Circle()
                .stroke(Theme.corona, lineWidth: max(0.5, 3.5 * shock))
                .scaleEffect(Beat.shockSize(time))
                .opacity(shock * flash)
            Cracks(count: 9, from: 0.98, to: 1.75, reach: Beat.crackReach(time))
                .stroke(
                    Heat.color(Beat.crackLight(time), cold: Theme.deepEmber),
                    style: StrokeStyle(lineWidth: 0.5 + 1.1 * Beat.crackLight(time), lineCap: .round, lineJoin: .bevel))
                .shadow(color: light.opacity(0.8), radius: 4)
                .opacity(Beat.crackLight(time) * flash)
            Circle()
                .fill(RadialGradient(
                    colors: [.white, Theme.corona.opacity(0.6), Theme.corona.opacity(0)],
                    center: .center, startRadius: 0, endRadius: size * 0.72))
                .scaleEffect(1.44)
                .opacity(Beat.strikeFlash(time) * 0.9 * flash)
        }
        .allowsHitTesting(false)
    }

    /// Heat rises through the iron until the sign stands in it, and light runs round the rim.
    private func readied(at time: Double) -> some View {
        let heat = Beat.fillHeat(time)
        let fill = Beat.fill(time)
        let sign = Beat.signCut(time)
        return ZStack {
            iron(warmth: 1).opacity(1 - sign)
            rested.opacity(sign)
            Circle()
                .fill(LinearGradient(
                    colors: [Heat.color(heat, cold: Theme.bronze), Heat.color(heat * 0.55, cold: Theme.bronze)],
                    startPoint: .top, endPoint: .bottom))
                .padding(size * 0.09)
                .mask(alignment: .bottom) {
                    Rectangle().frame(height: size * (reduceMotion ? 1 : fill))
                }
                .opacity(min(1, heat * (reduceMotion ? 0.5 : 1.3)))
            SkillIcon(skill: skill, color: Heat.color(heat, cold: light), size: iconSize)
                .opacity(sign * heat)
            if !reduceMotion {
                Circle()
                    .trim(from: 0, to: 0.16)
                    .stroke(
                        AngularGradient(
                            colors: [Theme.corona.opacity(0), .white], center: .center,
                            startAngle: .zero, endAngle: .degrees(58)),
                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                    .padding(1.5)
                    .shadow(color: Theme.corona, radius: 5)
                    .rotationEffect(.degrees(360 * Beat.glint(time) + 160))
                    .opacity(Beat.glintLight(time) * flash)
            }
        }
    }

    // MARK: - Parts

    private func number(_ movesLeft: Int, heat: Double) -> some View {
        Text(movesLeft, format: .number)
            .font(.display(size * 0.4, relativeTo: .title2))
            .monospacedDigit()
            .foregroundStyle(Heat.color(heat, cold: Theme.bone.opacity(0.9)))
            .dynamicTypeSize(.large)
    }

    /// The latest notch is still hot when it has just been struck.
    private func notches(done: Int, heat: Double) -> some View {
        let metal = Theme.corona.mix(with: Theme.bronze, by: 0.45)
        return ZStack {
            SealNotches(notches: done..<max(done, skill.cooldown), count: skill.cooldown, length: size * 0.06, inset: size * 0.04)
                .stroke(Theme.ash.opacity(0.75), lineWidth: 1.4)
            SealNotches(notches: 0..<done, count: skill.cooldown, length: size * 0.09, inset: size * 0.025)
                .stroke(metal, lineWidth: 2)
            if heat > 0, done > 0 {
                SealNotches(notches: done - 1..<done, count: skill.cooldown, length: size * 0.11, inset: 0)
                    .stroke(Heat.color(heat, cold: metal), style: StrokeStyle(lineWidth: 2 + 1.6 * heat, lineCap: .round))
                    .shadow(color: Theme.corona.opacity(heat), radius: 5)
            }
        }
    }

    /// The dark face of a used seal. It warms from below as the skill comes back.
    private func iron(warmth: Double) -> some View {
        Circle()
            .fill(LinearGradient(
                colors: [Theme.void, Color(red: 0.114, green: 0.125, blue: 0.145)],
                startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay {
                Circle().fill(LinearGradient(
                    stops: [
                        .init(color: Theme.deepEmber.opacity(0.75), location: 0),
                        .init(color: Theme.deepEmber.opacity(0.25), location: 0.5 * warmth),
                        .init(color: Theme.deepEmber.opacity(0), location: max(0.01, warmth))
                    ],
                    startPoint: .bottom, endPoint: .top))
                    .opacity(warmth > 0 ? 1 : 0)
            }
            .padding(size * 0.15)
    }

    /// Lit from the upper left, like everything on the board.
    private var rim: some View {
        Circle()
            .strokeBorder(
                AngularGradient(
                    stops: [
                        .init(color: Color(red: 0.984, green: 0.890, blue: 0.722), location: 0),
                        .init(color: Color(red: 0.765, green: 0.604, blue: 0.392), location: 0.12),
                        .init(color: Color(red: 0.478, green: 0.357, blue: 0.208), location: 0.30),
                        .init(color: Color(red: 0.231, green: 0.165, blue: 0.090), location: 0.48),
                        .init(color: Color(red: 0.369, green: 0.271, blue: 0.153), location: 0.60),
                        .init(color: Theme.bronze, location: 0.80),
                        .init(color: Color(red: 0.984, green: 0.890, blue: 0.722), location: 1)
                    ],
                    center: .center, angle: .degrees(225)),
                lineWidth: 3)
    }

    private var stone: some View {
        Circle()
            .fill(RadialGradient(
                stops: [
                    .init(color: Color(red: 0.212, green: 0.231, blue: 0.263), location: 0),
                    .init(color: Theme.basalt, location: 0.6),
                    .init(color: Color(red: 0.047, green: 0.051, blue: 0.063), location: 1)
                ],
                center: UnitPoint(x: 0.34, y: 0.26), startRadius: 0, endRadius: size * 0.6))
            .overlay { Circle().stroke(Theme.void, lineWidth: 1) }
            .padding(size * 0.09)
    }
}

/// Short cuts pointing at the middle, clockwise from the top.
private nonisolated struct SealNotches: Shape {
    let notches: Range<Int>
    let count: Int
    let length: CGFloat
    let inset: CGFloat

    func path(in rect: CGRect) -> Path {
        Path { path in
            let radius = min(rect.width, rect.height) / 2 - inset
            for notch in notches {
                let angle = CGFloat(notch) / CGFloat(count) * 2 * .pi - .pi / 2
                let direction = CGPoint(x: cos(angle), y: sin(angle))
                path.move(to: CGPoint(
                    x: rect.midX + direction.x * radius, y: rect.midY + direction.y * radius))
                path.addLine(to: CGPoint(
                    x: rect.midX + direction.x * (radius - length),
                    y: rect.midY + direction.y * (radius - length)))
            }
        }
    }
}

#Preview {
    HStack(spacing: 20) {
        SkillSealView(skill: .clone, phase: .ready, light: Theme.corona)
        SkillSealView(skill: .devour, phase: .chosen, light: Theme.corona)
        SkillSealView(skill: .bomb, phase: .cooling(movesLeft: 4), light: Theme.corona)
        SkillSealView(skill: .ghost, phase: .unavailable, light: Theme.ember)
    }
    .padding(40)
    .background(Theme.void)
}
