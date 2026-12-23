import Foundation
import Testing
@testable import Dots

struct LineBalanceTests {
    /// Fills lines as text does, with letters of about the right widths for a size of 20.
    private func lines(of text: String, width: CGFloat) -> [String] {
        var lines: [String] = []
        for word in text.split(separator: " ").map(String.init) {
            if let last = lines.last, length(last + " " + word) <= width {
                lines[lines.count - 1] = last + " " + word
            } else {
                lines.append(word)
            }
        }
        return lines
    }

    private func length(_ text: String) -> CGFloat {
        text.reduce(0) { sum, letter in
            sum + ("iljI.,'“”".contains(letter) ? 5 : " \u{00A0}".contains(letter) ? 5.5 : "mwWETY".contains(letter) ? 15 : 10.5)
        }
    }

    @Test(arguments: Trial.all)
    func noWordIsLeftAlone(trial: Trial) {
        let text = "“\(LineBalance.joined(trial.line))”"
        for widest in stride(from: CGFloat(200), through: 620, by: 4) {
            let width = LineBalance.width(widest: widest) { CGFloat(lines(of: text, width: $0).count) }
            let broken = lines(of: text, width: width)
            #expect(broken.count == lines(of: text, width: widest).count)
            guard broken.count > 1 else { continue }
            for line in broken {
                let words = line.split { " \u{00A0}".contains($0) }
                #expect(words.count > 1, "\(broken) at \(widest)")
                #expect(words.last?.count != 1, "\(broken) at \(widest)")
            }
            let lengths = broken.map(length)
            #expect((lengths.min() ?? 0) > (lengths.max() ?? 0) * 0.5, "\(broken) at \(widest)")
        }
    }

    @Test func shortWordsStayWithTheirNeighbors() {
        #expect(LineBalance.joined("It has a price. I set it.") == "It has a\u{00A0}price. I\u{00A0}set\u{00A0}it.")
        #expect(LineBalance.joined("Stone") == "Stone")
    }
}
