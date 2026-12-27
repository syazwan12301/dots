import SwiftUI

/// One line of the terms of a match: what is being decided, and the options.
struct ChoiceRow<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let title: LocalizedStringKey

        var id: Value { value }
    }

    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    let options: [Option]
    var minHeight: CGFloat = 58
    /// Whether a line above it parts it from the row before.
    var showsLine = true
    @Binding var selection: Value

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                label.fixedSize()
                Spacer(minLength: 8)
                choices
            }
            VStack(alignment: .leading, spacing: 2) {
                label
                choices
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 4)
        .frame(minHeight: minHeight)
        .overlay(alignment: .top) { if showsLine { Hairline() } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(title))
    }

    private var label: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.ui(.callout))
                .foregroundStyle(Theme.bone)
            if let detail {
                Text(detail)
                    .font(.ui(.footnote))
                    .foregroundStyle(Theme.bone.opacity(0.75))
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var choices: some View {
        HStack(spacing: 2) {
            ForEach(options) { option in
                Button(option.title) {
                    guard selection != option.value else { return }
                    selection = option.value
                    Feedback.shared.play(.tap)
                }
                .buttonStyle(ChoiceButtonStyle(isSelected: selection == option.value))
                .accessibilityAddTraits(selection == option.value ? .isSelected : [])
            }
        }
    }
}

/// Draws itself from the middle under what was just chosen.
struct ChosenLine: View {
    let isChosen: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Rectangle()
            .fill(Theme.bronze)
            .frame(height: 1.5)
            .scaleEffect(x: isChosen || reduceMotion ? 1 : 0)
            .opacity(isChosen ? 1 : 0)
            .animation(isChosen ? .arriving(0.4) : .easeIn(duration: 0.14), value: isChosen)
    }
}

/// A word that lights up and gets a line under it once chosen.
struct ChoiceButtonStyle: ButtonStyle {
    let isSelected: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.display(18, relativeTo: .body))
            .foregroundStyle(isSelected || configuration.isPressed ? Theme.corona : Theme.bone.opacity(0.72))
            .lineLimit(1)
            .padding(.horizontal, 9)
            .padding(.vertical, 7)
            .overlay(alignment: .bottom) {
                ChosenLine(isChosen: isSelected)
            }
            .background { TouchLight(isPressed: configuration.isPressed, color: Theme.bronze.opacity(0.4), radius: 60) }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(.rect)
            .animation(.easeOut(duration: 0.2), value: isSelected)
    }
}
