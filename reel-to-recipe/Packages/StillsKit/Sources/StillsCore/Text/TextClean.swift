import Foundation

/// Shared string cleanup for caption parsing (internal to StillsCore).
enum TextClean {
    static let bulletChars: Set<Character> = ["-", "–", "—", "*", "•", "·", "‣", "◦", "▪", "■", "□", "►", "▶", "→", "✓", "✔", "☑", "✅"]

    static func isEmojiScalar(_ s: Unicode.Scalar) -> Bool {
        s.properties.isEmojiPresentation || (s.properties.isEmoji && s.value > 0xFF)
            || s.value == 0xFE0F || s.value == 0xFE0E || s.value == 0x200D
    }

    static func stripEmoji(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for sc in s.unicodeScalars where !isEmojiScalar(sc) { out.append(sc) }
        return String(out)
    }

    /// Removes leading bullets, dashes, check marks and emoji.
    static func stripLeadingMarkers(_ s: String) -> String {
        var scalars = Array(s.unicodeScalars)
        while let f = scalars.first {
            let ch = Character(f)
            if f.properties.isWhitespace || bulletChars.contains(ch) || isEmojiScalar(f)
                || f.properties.generalCategory == .otherSymbol {
                scalars.removeFirst()
            } else {
                break
            }
        }
        var v = String.UnicodeScalarView()
        v.append(contentsOf: scalars)
        return String(v)
    }

    static func stripURLs(_ s: String) -> String {
        s.replacingOccurrences(of: #"(?:https?://|www\.)\S+"#, with: "", options: .regularExpression)
    }

    /// Removes URLs and trailing hashtags.
    static func stripTrailingNoise(_ s: String) -> String {
        var t = stripURLs(s).trimmingCharacters(in: .whitespaces)
        while let last = t.split(whereSeparator: { $0.isWhitespace }).last, last.hasPrefix("#") {
            t = String(t.dropLast(last.count)).trimmingCharacters(in: .whitespaces)
        }
        return t
    }

    static func wordCount(_ s: String) -> Int {
        s.split(whereSeparator: { $0.isWhitespace }).count
    }

    static let ingredientHeadings: Set<String> = [
        "ingredients", "ingredient", "ingredient list", "ingredients list", "you'll need", "youll need",
        "you will need", "what you need", "what you'll need", "you need", "what you'll need", "shopping list",
        "recipe", "the recipe", "full recipe", "recipe below", "ingredients below",
    ]
    static let stepHeadings: Set<String> = [
        "method", "instructions", "instruction", "steps", "step by step", "directions", "direction",
        "how to make it", "how to make", "how to", "preparation", "procedure", "to make", "make it",
    ]

    /// Lowercased heading text with markers, emoji, trailing punctuation and parentheses removed.
    static func headingKey(_ line: String) -> String {
        var s = stripEmoji(stripLeadingMarkers(line)).lowercased()
        s = s.replacingOccurrences(of: #"\([^)]*\)"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "’", with: "'")
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " \t:.-–—*_~|"))
        return s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    static func isIngredientHeading(_ line: String) -> Bool { ingredientHeadings.contains(headingKey(line)) }
    static func isStepHeading(_ line: String) -> Bool { stepHeadings.contains(headingKey(line)) }
    static func isHeading(_ line: String) -> Bool { isIngredientHeading(line) || isStepHeading(line) }

    static func isHashtagOnly(_ line: String) -> Bool {
        let parts = line.split(whereSeparator: { $0.isWhitespace })
        return !parts.isEmpty && parts.allSatisfy { $0.hasPrefix("#") || !$0.contains(where: { $0.isLetter || $0.isNumber }) }
    }
}
