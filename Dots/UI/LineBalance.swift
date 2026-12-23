import Foundation

/// Breaks short texts into lines of about the same length.
nonisolated enum LineBalance {
    /// The narrowest width that needs no more height than `widest` does.
    static func width(widest: CGFloat, height: (CGFloat) -> CGFloat) -> CGFloat {
        let limit = height(widest) + 0.5
        var (tooNarrow, enough): (CGFloat, CGFloat) = (0, widest)
        while enough - tooNarrow > 1 {
            let middle = (tooNarrow + enough) / 2
            if height(middle) <= limit { enough = middle } else { tooNarrow = middle }
        }
        return min(enough.rounded(.up), widest)
    }

    /// Keeps "I" and "a" with the word after them, and a short last word with the one before,
    /// so that none is left alone at the end of a line or on the last one.
    static func joined(_ text: String) -> String {
        let words = text.split(separator: " ")
        var result = ""
        for (index, word) in words.enumerated() {
            result += word
            guard index < words.count - 1 else { break }
            // Longer pairs could be too wide for a line of very large type.
            let endsText = index == words.count - 2 && word.count + words[index + 1].count <= 11
            result += word.count == 1 || endsText ? "\u{00A0}" : " "
        }
        return result
    }
}
