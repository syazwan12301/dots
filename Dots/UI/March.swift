import SwiftUI

/// The road past the nine lords. The chosen one stands in the middle, the beaten ones
/// have turned to stone, and the rest wait in the mist ahead.
struct March: View {
    let progress: TrialProgress
    @Binding var selection: Int
    /// Who has just fallen. Set back to nil once his seal has cracked.
    @Binding var fallen: Int?
    let width: CGFloat
    /// How large the seals are, compared with a usual iPhone.
    let scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState(resetTransaction: Transaction(animation: .easeOut(duration: 0.35))) private var drag: CGFloat = 0

    /// When the fire began to run along the road, and from whose fall.
    @State private var burning: Date?
    @State private var broken: Int?

    private var layout: RoadLayout {
        RoadLayout(count: Trial.all.count, width: width, seal: 54 * scale, gap: 26 * scale)
    }

    private var index: Int { Trial.all.firstIndex { $0.id == selection } ?? 0 }

    var body: some View {
        let offset = layout.offset(for: index, drag: drag)
        Performed(start: burning, length: burnLength) { time in
            HStack(spacing: layout.gap) {
                ForEach(Array(Trial.all.enumerated()), id: \.element.id) { index, trial in
                    lord(trial, time: time)
                        // Out of sight, it can't be touched either.
                        .opacity(layout.isVisible(index, offset: offset) ? 1 : 0)
                }
            }
            .background(alignment: .leading) { road(time: time) }
        }
        .fixedSize()
        .offset(x: offset)
        .animation(.easeInOut(duration: 0.4), value: selection)
        .transaction { if reduceMotion { $0.animation = nil } }
        // Room for the ring round the chosen seal.
        .padding(.vertical, 12)
        .frame(width: width, alignment: .leading)
        .environment(\.layoutDirection, .leftToRight)
        .mask {
            // Both ends of the road are lost in mist.
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                    .init(color: .black, location: 0.8), .init(color: .clear, location: 1)
                ],
                startPoint: .leading, endPoint: .trailing)
        }
        .contentShape(.rect)
        .onAppear {
            guard !reduceMotion else { return }
            (broken, burning) = (fallen, .now)
        }
        .onDisappear { fallen = nil }
        .task(id: burning) {
            guard broken != nil, burning != nil else { return }
            guard (try? await Task.sleep(for: .seconds(MenuBeat.fallHit))) != nil else { return }
            Feedback.shared.play(.petrify)
        }
        .highPriorityGesture(walk)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lord")
        .accessibilityValue(spoken)
        .accessibilityHint(progress.isOpen(selection) ? "" : "Beat the lord before him to open it")
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: select(index + 1)
            case .decrement: select(index - 1)
            @unknown default: break
            }
        }
    }

    private var walk: some Gesture {
        DragGesture(minimumDistance: 8)
            .updating($drag) { value, drag, _ in drag = value.translation.width }
            .onEnded { select(layout.index(from: index, draggedBy: $0.predictedEndTranslation.width)) }
    }

    private func select(_ index: Int) {
        guard Trial.all.indices.contains(index) else { return }
        selection = Trial.all[index].id
    }

    private var spoken: Text {
        let trial = Trial.all[index]
        let state: LocalizedStringKey = progress.beaten.contains(trial.id)
            ? "Beaten" : progress.isOpen(trial.id) ? "Open" : "Locked"
        return Text("Trial \(trial.id), \(trial.keeper) \(trial.epithet), \(Text(state))")
    }

    private var burnLength: Double { broken == nil ? MenuBeat.roadSpark.end : MenuBeat.fallLength }

    /// How far the fire has run, from 0 at the first lord, in steps from lord to lord.
    private func burnt(at time: Double?) -> Double {
        let reached = Double(min(progress.beaten.count, Trial.all.count - 1))
        guard let time else { return reached }
        guard broken != nil else { return reached * MenuBeat.roadBurn(time) }
        return max(0, reached - 1) + min(1, reached) * MenuBeat.fallRoad(time)
    }

    /// Lit as far as the army has come. The fire runs there when the road appears.
    private func road(time: Double?) -> some View {
        let burnt = layout.step * CGFloat(burnt(at: time))
        let spark = time.map { broken == nil ? MenuBeat.roadSpark($0) : MenuBeat.fallRoadSpark($0) } ?? 0
        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(Theme.bronze.opacity(0.45))
                .frame(width: layout.step * CGFloat(Trial.all.count - 1), height: 1)
            Rectangle()
                .fill(Theme.corona.opacity(0.85))
                .frame(width: burnt, height: 1.5)
                .shadow(color: Theme.ember.opacity(spark), radius: 5)
                .overlay(alignment: .trailing) {
                    if spark > 0, burnt > 0 {
                        Circle()
                            .fill(RadialGradient(
                                stops: [
                                    .init(color: .white, location: 0), .init(color: Theme.corona, location: 0.12),
                                    .init(color: Theme.ember.opacity(0.5), location: 0.35),
                                    .init(color: Theme.ember.opacity(0), location: 1)
                                ],
                                center: .center, startRadius: 0, endRadius: 22))
                            .frame(width: 44, height: 44)
                            .opacity(spark)
                            .offset(x: 22)
                    }
                }
        }
        .frame(height: 2)
        .padding(.leading, layout.seal / 2)
    }

    private func lord(_ trial: Trial, time: Double?) -> some View {
        let isBeaten = progress.beaten.contains(trial.id)
        // He waits in the dark until the fire gets to him.
        let isAhead = !isBeaten && time != nil && burnt(at: time) < CGFloat(trial.id - 1) - 0.12
        return Button { selection = trial.id } label: {
            ZStack {
                if isBeaten {
                    FallenSeal(
                        skill: trial.skill, size: layout.seal, isSelected: trial.id == selection,
                        time: trial.id == broken ? time : nil)
                } else {
                    Seal(
                        skill: trial.skill, look: progress.isOpen(trial.id) && !isAhead ? .lit : .dark,
                        color: Theme.ember, size: layout.seal, isSelected: trial.id == selection)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

/// The seal of a beaten lord. When he has just fallen it cracks while it still burns, and
/// then goes cold.
private struct FallenSeal: View {
    let skill: Skill
    let size: CGFloat
    let isSelected: Bool
    /// Seconds into the fall, or nil long after it.
    let time: Double?

    var body: some View {
        let heat = time.map(MenuBeat.fallHeat.callAsFunction) ?? 0
        let shake = time.map { MenuBeat.fallShake($0) * sin($0 * 140) } ?? 0
        Seal(skill: skill, look: .stone, size: size, isSelected: isSelected)
            .overlay {
                if let time {
                    Seal(skill: skill, look: .lit, color: Theme.ember, size: size)
                        .opacity(MenuBeat.fallLife(time))
                        .scaleEffect(isSelected ? 1.16 : 1)
                }
            }
            .overlay {
                Cracks(count: 5, from: 0.3, to: 1, reach: time.map(MenuBeat.fallCrack.callAsFunction) ?? 1)
                    .stroke(
                        Heat.color(heat, cold: Theme.void.opacity(0.5)),
                        style: StrokeStyle(lineWidth: 1.2 + 1.2 * heat, lineJoin: .miter))
                    .shadow(color: Theme.ember.opacity(heat), radius: 5)
                    .scaleEffect(isSelected ? 1.16 : 1)
                    .allowsHitTesting(false)
            }
            .background {
                if let time {
                    Sparks(
                        time: time - MenuBeat.fallHit, count: 16, color: Theme.ember, angles: 0...360,
                        reach: size * 1.2)
                }
            }
            .offset(x: 2 * shake)
    }
}
