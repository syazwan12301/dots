import SwiftUI

/// The road past the nine lords. The chosen one stands in the middle, the beaten ones
/// have turned to stone, and the rest wait in the mist ahead.
struct March: View {
    let progress: TrialProgress
    @Binding var selection: Int
    let width: CGFloat
    /// How large the seals are, compared with a usual iPhone.
    let scale: CGFloat

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @GestureState(resetTransaction: Transaction(animation: .easeOut(duration: 0.35))) private var drag: CGFloat = 0

    private var layout: RoadLayout {
        RoadLayout(count: Trial.all.count, width: width, seal: 54 * scale, gap: 26 * scale)
    }

    private var index: Int { Trial.all.firstIndex { $0.id == selection } ?? 0 }

    var body: some View {
        let offset = layout.offset(for: index, drag: drag)
        HStack(spacing: layout.gap) {
            ForEach(Array(Trial.all.enumerated()), id: \.element.id) { index, trial in
                lord(trial)
                    // Out of sight, it can't be touched either.
                    .opacity(layout.isVisible(index, offset: offset) ? 1 : 0)
            }
        }
        .background(alignment: .leading) { road }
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
        .highPriorityGesture(walk)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lord")
        .accessibilityValue(spoken)
        .accessibilityHint(progress.isOpen(selection) ? "" : "Beat the lord before to open it")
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

    /// Lit as far as the army has come.
    private var road: some View {
        ZStack(alignment: .leading) {
            Rectangle()
                .fill(Theme.bronze.opacity(0.45))
                .frame(width: layout.step * CGFloat(Trial.all.count - 1), height: 1)
            Rectangle()
                .fill(Theme.corona.opacity(0.85))
                .frame(width: layout.step * CGFloat(min(progress.beaten.count, Trial.all.count - 1)), height: 1.5)
        }
        .padding(.leading, layout.seal / 2)
    }

    private func lord(_ trial: Trial) -> some View {
        let isBeaten = progress.beaten.contains(trial.id)
        let isOpen = progress.isOpen(trial.id)
        let isSelected = trial.id == selection
        return Button { selection = trial.id } label: {
            Seal(
                skill: trial.skill, look: isBeaten ? .stone : isOpen ? .lit : .dark, color: Theme.ember,
                size: layout.seal, isSelected: isSelected)
        }
        .buttonStyle(.plain)
    }
}
