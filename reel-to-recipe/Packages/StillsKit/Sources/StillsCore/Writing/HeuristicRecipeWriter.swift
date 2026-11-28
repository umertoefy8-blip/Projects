import Foundation

/// Rule-based last resort: reads ingredient and step lines out of the caption and on-screen text.
public struct HeuristicRecipeWriter: RecipeWriting {
    public init() {}

    public var kind: WriterKind { .heuristic }

    public func isAvailable() async -> Bool { true }

    private static let genericTags: Set<String> = [
        "fyp", "foryou", "foryoupage", "viral", "recipe", "recipes", "food", "foodie", "foodtiktok",
        "cooking", "easyrecipe", "easyrecipes", "reels", "shorts", "tiktok", "yum", "delicious",
    ]

    private enum Section { case none, ingredients, steps }

    public func write(_ input: ExtractionInput) async throws -> RecipeDraft {
        let caption = input.source.caption ?? ""
        let lines = caption.split(whereSeparator: { $0.isNewline }).map {
            String($0).trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }

        var ingredients: [IngredientDraft] = []
        var stepTexts: [String] = []
        var metaLines: [String] = []
        var section: Section = .none
        var group: String?

        for line in lines {
            if TextClean.isIngredientHeading(line) {
                section = .ingredients; group = nil; metaLines.append(line); continue
            }
            if TextClean.isStepHeading(line) {
                section = .steps; group = nil; metaLines.append(line); continue
            }
            let cleaned = TextClean.stripTrailingNoise(line)
            if cleaned.isEmpty || TextClean.isHashtagOnly(cleaned) { continue }

            switch section {
            case .steps:
                let text = Self.stripNumbering(TextClean.stripLeadingMarkers(cleaned))
                if !text.isEmpty { stepTexts.append(text) }
            case .ingredients:
                if var ing = IngredientLineParser.parse(cleaned, inIngredientSection: true) {
                    ing.group = group
                    ingredients.append(ing)
                } else if let g = Self.groupHeading(cleaned) {
                    group = g
                } else if let stepText = Self.numberedStep(cleaned) {
                    section = .steps
                    stepTexts.append(stepText)
                } else {
                    metaLines.append(line)
                }
            case .none:
                if let stepText = Self.numberedStep(cleaned) {
                    stepTexts.append(stepText)
                } else if let ing = IngredientLineParser.parse(cleaned), Self.plausibleOutsideSection(ing, cleaned) {
                    ingredients.append(ing)
                } else {
                    metaLines.append(line)
                }
            }
        }

        // On-screen text: ingredient lines only found on screen.
        if let overlays = input.analysis?.overlays {
            var seen = Set(ingredients.map { $0.name.lowercased() })
            for overlay in overlays {
                for raw in overlay.text.split(whereSeparator: { $0.isNewline }) {
                    guard var ing = IngredientLineParser.parse(String(raw)),
                          Self.plausibleOutsideSection(ing, String(raw)) else { continue }
                    let key = ing.name.lowercased()
                    if seen.contains(key) { continue }
                    seen.insert(key)
                    ing.source = .onScreen
                    ing.evidenceTime = overlay.start
                    ingredients.append(ing)
                }
            }
        }

        guard !ingredients.isEmpty || !stepTexts.isEmpty else { throw RecipeWritingError.noRecipeFound }

        let steps = stepTexts.map { text -> StepDraft in
            StepDraft(
                text: text,
                timerSeconds: TimerDetector.seconds(in: text),
                ingredientIndices: Self.matchIngredients(ingredients, in: text)
            )
        }

        let meta = metaLines.joined(separator: "\n")
        return RecipeDraft(
            title: Self.title(from: lines),
            servings: Self.servings(in: meta),
            totalMinutes: Self.totalMinutes(in: meta),
            ingredients: ingredients,
            steps: steps,
            tags: Self.tags(in: caption)
        )
    }

    // MARK: - Pieces

    private static func plausibleOutsideSection(_ ing: IngredientDraft, _ line: String) -> Bool {
        let t = line.trimmingCharacters(in: .whitespaces)
        if ing.unit != nil { return true }
        if t.hasSuffix(".") || t.hasSuffix("!") || t.hasSuffix("?") { return false }
        return TextClean.wordCount(ing.name) <= 3 && (ing.quantity ?? 0) <= 24
    }

    private static func groupHeading(_ line: String) -> String? {
        let t = line.trimmingCharacters(in: .whitespaces)
        var s = TextClean.stripEmoji(TextClean.stripLeadingMarkers(t))
        guard TextClean.wordCount(s) <= 5 else { return nil }
        let endsColon = s.hasSuffix(":")
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " :"))
        if endsColon || s.lowercased().hasPrefix("for the ") {
            if s.lowercased().hasPrefix("for the ") { s = String(s.dropFirst(8)) }
            else if s.lowercased().hasPrefix("for ") { s = String(s.dropFirst(4)) }
            guard !s.isEmpty, QuantityParser.parse(s).value == nil else { return nil }
            return s.prefix(1).uppercased() + s.dropFirst()
        }
        return nil
    }

    /// For lines like "1. Boil the noodles" / "Step 2: mix" / "3) ...": the text without
    /// numbering when it has at least 4 words and does not itself start with a quantity.
    private static func numberedStep(_ line: String) -> String? {
        let t = TextClean.stripLeadingMarkers(line)
        guard t.range(of: #"^(?:step\s*\d+\s*[:.)\-–]?|\d+\s*[.)])\s*"#, options: [.regularExpression, .caseInsensitive]) != nil else {
            return nil
        }
        let text = stripNumbering(t)
        guard TextClean.wordCount(text) >= 4 else { return nil }
        if t.range(of: #"^\d"#, options: .regularExpression) != nil, QuantityParser.parse(text).value != nil,
           QuantityParser.parse(text).unit != nil {
            return nil
        }
        return text
    }

    private static func stripNumbering(_ s: String) -> String {
        let r = s.replacingOccurrences(
            of: #"^(?:step\s*\d+\s*[:.)\-–]?|\d+\s*[.)])\s*"#, with: "", options: [.regularExpression, .caseInsensitive])
        return r.trimmingCharacters(in: .whitespaces)
    }

    private static func stem(_ w: String) -> String {
        var s = w.lowercased().trimmingCharacters(in: CharacterSet.letters.inverted)
        if s.hasSuffix("ies"), s.count > 4 { return String(s.dropLast(3)) + "y" }
        if s.hasSuffix("oes"), s.count > 4 { return String(s.dropLast(2)) }
        if s.hasSuffix("ss") { return s }
        if s.hasSuffix("s"), s.count > 3 { s.removeLast() }
        return s
    }

    private static func matchIngredients(_ ingredients: [IngredientDraft], in text: String) -> [Int] {
        let stepWords = Set(text.split(whereSeparator: { !$0.isLetter }).map { stem(String($0)) })
        var out: [Int] = []
        for (i, ing) in ingredients.enumerated() {
            guard let last = ing.name.split(whereSeparator: { $0.isWhitespace }).last else { continue }
            let main = stem(String(last))
            if main.count >= 3, stepWords.contains(main) { out.append(i) }
        }
        return out
    }

    private static func title(from lines: [String]) -> String {
        for line in lines {
            if TextClean.isHeading(line) { continue }
            var s = TextClean.stripURLs(line)
            if TextClean.isHashtagOnly(s) { continue }
            let trimmedLead = s.trimmingCharacters(in: .whitespaces)
            if let f = trimmedLead.first, TextClean.bulletChars.contains(f) { continue }
            if let ing = IngredientLineParser.parse(s), ing.quantity != nil { continue }
            s = TextClean.stripEmoji(s)
            s = s.replacingOccurrences(of: #"#[\p{L}\p{N}_]+"#, with: "", options: .regularExpression)
            s = s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
            s = s.trimmingCharacters(in: CharacterSet(charactersIn: " -–—|:~*"))
            if s.isEmpty { continue }
            return s.count <= 80 ? s : "Untitled recipe"
        }
        return "Untitled recipe"
    }

    private static func tags(in caption: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: #"#([\p{L}\p{N}_]+)"#) else { return [] }
        let ns = caption as NSString
        var out: [String] = []
        for m in re.matches(in: caption, range: NSRange(location: 0, length: ns.length)) {
            let tag = ns.substring(with: m.range(at: 1)).lowercased()
            if genericTags.contains(tag) || out.contains(tag) { continue }
            out.append(tag)
            if out.count == 6 { break }
        }
        return out
    }

    private static func firstInt(_ pattern: String, in text: String, group: Int = 1) -> Int? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return nil }
        let ns = text as NSString
        guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)),
              m.range(at: group).location != NSNotFound else { return nil }
        return Int(ns.substring(with: m.range(at: group)))
    }

    private static func servings(in text: String) -> Int? {
        let patterns = [
            #"\bserves\s+(\d+)"#,
            #"\bfor\s+(\d+)\s+(?:people|persons|servings|ppl|adults|portions)"#,
            #"\bmakes\s+(\d+)"#,
            #"\bservings?\s*[:\-]?\s*(\d+)"#,
            #"\bserves\s*[:\-]\s*(\d+)"#,
        ]
        for p in patterns {
            if let n = firstInt(p, in: text), n > 0, n < 100 { return n }
        }
        return nil
    }

    private static func totalMinutes(in text: String) -> Int? {
        let unitPart = #"(minutes?|mins?|hours?|hrs?)\b"#
        let patterns = [
            #"\b(?:ready in|in|under|within|takes?|just|only|about)\s+(\d+(?:\.\d+)?)(?:\s*[-–]\s*\d+)?\s*"# + unitPart,
            #"\b(\d+)[-\s]?(minute|min)\b"#,
        ]
        for (idx, p) in patterns.enumerated() {
            guard let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive) else { continue }
            let ns = text as NSString
            guard let m = re.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) else { continue }
            if idx == 1 {
                // "15-minute" / "15 min" adjective form: require hyphen to avoid "5 min later"
                let whole = ns.substring(with: m.range)
                guard whole.contains("-") || text.lowercased().contains("ready") else { continue }
            }
            guard let n = Double(ns.substring(with: m.range(at: 1))) else { continue }
            let unit = ns.substring(with: m.range(at: idx == 0 ? 2 : 2)).lowercased()
            let mins = unit.hasPrefix("h") ? n * 60 : n
            if mins > 0 { return Int(mins.rounded()) }
        }
        return nil
    }
}
