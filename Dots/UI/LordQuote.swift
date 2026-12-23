import SwiftUI

/// What a lord has to say, in lines of about the same length.
struct LordQuote: View {
    let trial: Trial
    let size: CGFloat

    var body: some View {
        BalancedLines {
            Text("“\(LineBalance.joined(trial.line))”")
                .font(.display(size, relativeTo: .title3))
                .lineSpacing(3)
                .multilineTextAlignment(.center)
        }
    }
}

/// Makes a text as narrow as it can be without needing another line.
private nonisolated struct BalancedLines: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let text = subviews.first else { return .zero }
        let natural = text.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let width = LineBalance.width(widest: natural.width.rounded(.up)) {
            text.sizeThatFits(ProposedViewSize(width: $0, height: nil)).height
        }
        return CGSize(width: width, height: natural.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(
            at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
            proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}
