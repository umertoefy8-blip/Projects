import Foundation

public enum IngredientLineParser {
    /// Parse one caption line such as "- 200g wheat noodles", "3 cloves garlic, minced" or
    /// "• 1 tbsp chili flakes (or more)". Returns nil for lines that are not ingredients
    /// (headings, hashtags, sentences). Result has `source: .caption`.
    public static func parse(_ line: String) -> IngredientDraft? {
        parse(line, inIngredientSection: false)
    }

    private static let nonIngredientFirstWords: Set<String> = [
        "minute", "minutes", "min", "mins", "hour", "hours", "second", "seconds", "day", "days",
        "week", "weeks", "year", "years", "step", "steps", "way", "ways", "tip", "tips", "things",
        "ingredient", "ingredients", "people", "persons", "servings", "serving", "views", "likes",
        "followers", "reasons", "times", "min.", "hrs", "hr", "kcal", "calories", "cal", "k",
    ]

    private static let imperativeVerbs: Set<String> = [
        "add", "mix", "stir", "cook", "boil", "heat", "bake", "fry", "chop", "slice", "cut", "pour",
        "blend", "whisk", "combine", "season", "serve", "simmer", "drain", "toss", "preheat", "place",
        "put", "let", "bring", "cover", "mash", "knead", "roast", "grill", "make", "enjoy", "top",
        "garnish", "sprinkle", "spread", "fold", "melt", "wash", "peel", "dice", "mince", "turn",
        "remove", "reduce", "transfer", "set", "take", "use", "start", "finish", "save", "follow",
        "try", "watch", "comment", "tag", "check", "link", "like", "share", "subscribe",
    ]

    /// Like `parse(_:)`, but in an ingredient section short lines without a quantity ("olive oil")
    /// are accepted with confidence 0.6.
    public static func parse(_ line: String, inIngredientSection: Bool) -> IngredientDraft? {
        var s = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        s = TextClean.stripLeadingMarkers(s)
        s = TextClean.stripTrailingNoise(s)
        guard !s.isEmpty else { return nil }

        // numbered list marker, only when a quantity follows
        if let r = s.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) {
            let rest = String(s[r.upperBound...])
            if QuantityParser.parse(rest).value != nil {
                s = rest
            } else {
                return nil
            }
        }
        s = TextClean.stripLeadingMarkers(s)
        guard !s.isEmpty, !TextClean.isHashtagOnly(s), !TextClean.isHeading(s) else { return nil }

        let q = QuantityParser.parse(s)
        let words = TextClean.wordCount(s)
        if words > 10 { return nil }

        if let value = q.value {
            var rem = q.remainder
            // alternative measure: "200g / 7oz pasta", "1 cup (240 ml) milk"
            rem = dropAlternativeMeasure(rem)
            let (name, note) = splitNote(rem)
            guard !name.isEmpty else { return nil }
            if q.unit == nil, let fw = name.lowercased().split(separator: " ").first,
               nonIngredientFirstWords.contains(String(fw)) {
                return nil
            }
            if name.range(of: #"[\p{L}]"#, options: .regularExpression) == nil { return nil }
            var quantityText: String?
            if let f = s.first, f.isLetter {
                var consumed = String(s.dropLast(min(s.count, q.remainder.count))).trimmingCharacters(in: .whitespaces)
                if consumed.lowercased().hasSuffix(" of") { consumed = String(consumed.dropLast(3)) }
                quantityText = consumed.isEmpty ? nil : consumed
            }
            return IngredientDraft(
                quantity: value, quantityText: quantityText, unit: q.unit,
                name: lowerFirst(name), note: note, source: .caption,
                confidence: q.unit != nil ? 0.9 : 0.8
            )
        }

        // no quantity
        if s.hasSuffix("!") || s.hasSuffix("?") { return nil }
        if let r = s.range(of: #"[,\s]*\bto taste\b"#, options: [.regularExpression, .caseInsensitive]) {
            let name = String(s[..<r.lowerBound]).trimmingCharacters(in: CharacterSet(charactersIn: " ,;:-"))
            if !name.isEmpty, TextClean.wordCount(name) <= 6 {
                return IngredientDraft(name: lowerFirst(name), note: "to taste", source: .caption, confidence: 0.8)
            }
        }
        guard inIngredientSection, words <= 5 else { return nil }
        if s.hasSuffix(".") || s.hasSuffix(":") { return nil }
        if let fw = s.lowercased().split(separator: " ").first, imperativeVerbs.contains(String(fw)) { return nil }
        let (name, note) = splitNote(s)
        guard !name.isEmpty, name.contains(where: { $0.isLetter }) else { return nil }
        return IngredientDraft(name: lowerFirst(name), note: note, source: .caption, confidence: 0.6)
    }

    private static func lowerFirst(_ s: String) -> String {
        guard let f = s.first else { return s }
        // keep acronyms / all-caps words unchanged
        let firstWord = s.split(separator: " ").first.map(String.init) ?? s
        if firstWord.count > 1, firstWord == firstWord.uppercased() { return s }
        return f.lowercased() + s.dropFirst()
    }

    private static func dropAlternativeMeasure(_ rem: String) -> String {
        var r = rem
        if r.hasPrefix("/") {
            let alt = QuantityParser.parse(String(r.dropFirst()))
            if alt.value != nil, alt.unit != nil { r = alt.remainder }
        } else if r.hasPrefix("("), let close = r.firstIndex(of: ")") {
            let inner = String(r[r.index(after: r.startIndex)..<close])
            let alt = QuantityParser.parse(inner)
            if alt.value != nil, alt.unit != nil, alt.remainder.isEmpty {
                r = String(r[r.index(after: close)...]).trimmingCharacters(in: .whitespaces)
            }
        }
        return r
    }

    /// Split at the first comma or parenthesis into (name, note).
    private static func splitNote(_ s: String) -> (String, String?) {
        guard let idx = s.firstIndex(where: { $0 == "," || $0 == "(" }) else {
            return (s.trimmingCharacters(in: .whitespaces), nil)
        }
        let name = String(s[..<idx]).trimmingCharacters(in: .whitespaces)
        var note = String(s[idx...])
        note = note.replacingOccurrences(of: "(", with: "").replacingOccurrences(of: ")", with: "")
        note = note.trimmingCharacters(in: CharacterSet(charactersIn: " ,;"))
        note = note.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return (name, note.isEmpty ? nil : note)
    }
}
