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
    /// The seal in the middle, which may be on its way to `selection`.
    @State private var position: Int?

    init(progress: TrialProgress, selection: Binding<Int>, width: CGFloat, scale: CGFloat) {
        self.progress = progress
        self.width = width
        self.scale = scale
        _selection = selection
        _position = State(initialValue: selection.wrappedValue)
    }

    private var seal: CGFloat { 54 * scale }
    private var gap: CGFloat { 26 * scale }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: gap) {
                ForEach(Trial.all) { trial in
                    lord(trial)
                }
            }
            .scrollTargetLayout()
            .background(alignment: .leading) { road }
            // Room for the ring round the chosen seal.
            .padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.viewAligned)
        .contentMargins(.horizontal, max(0, (width - seal) / 2), for: .scrollContent)
        .scrollPosition(id: $position, anchor: .center)
        .onChange(of: position) {
            if let position, position != selection { selection = position }
        }
        .onChange(of: selection) {
            guard position != selection else { return }
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.4)) { position = selection }
        }
        .frame(width: width)
        .mask {
            // Both ends of the road are lost in mist.
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                    .init(color: .black, location: 0.8), .init(color: .clear, location: 1)
                ],
                startPoint: .leading, endPoint: .trailing)
        }
    }

    /// Lit as far as the army has come.
    private var road: some View {
        let step = seal + gap
        return ZStack(alignment: .leading) {
            Rectangle()
                .fill(Theme.bronze.opacity(0.45))
                .frame(width: step * CGFloat(Trial.all.count - 1), height: 1)
            Rectangle()
                .fill(Theme.corona.opacity(0.85))
                .frame(width: step * CGFloat(min(progress.beaten.count, Trial.all.count - 1)), height: 1.5)
        }
        .padding(.leading, seal / 2)
        .accessibilityHidden(true)
    }

    private func lord(_ trial: Trial) -> some View {
        let isBeaten = progress.beaten.contains(trial.id)
        let isOpen = progress.isOpen(trial.id)
        let isSelected = trial.id == selection
        return Button { selection = trial.id } label: {
            Seal(
                skill: trial.skill, look: isBeaten ? .stone : isOpen ? .lit : .dark, color: Theme.ember,
                size: seal, isSelected: isSelected)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Trial \(trial.id), \(trial.keeper) \(trial.epithet)"))
        .accessibilityValue(isBeaten ? "Beaten" : isOpen ? "Open" : "Locked")
        .accessibilityHint(isOpen ? "" : "Beat the lord before to open it")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
