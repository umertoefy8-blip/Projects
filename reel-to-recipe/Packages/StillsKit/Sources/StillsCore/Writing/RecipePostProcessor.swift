import Foundation

public enum RecipePostProcessor {
    /// Clean up a writer's draft: trim text, drop empty lines, clamp confidences to 0...1,
    /// keep ingredient indices in range, fill missing step timers (`TimerDetector`), give every
    /// step a photo (`FrameSelector.best`) when candidates exist and the writer chose none or an
    /// unknown ID, pick a hero frame, dedupe tags, and default `servings` to 2.
    public static func finalize(_ draft: RecipeDraft, candidates: [FrameCandidate]) -> RecipeDraft {
        var out = draft

        out.title = clean(draft.title)
        if out.title.isEmpty { out.title = "Untitled recipe" }
        out.summary = cleanOptional(draft.summary)
        out.language = cleanOptional(draft.language)
        out.notes = draft.notes.map(clean).filter { !$0.isEmpty }

        // Ingredients: drop empty names; remember how old indices map to new ones.
        var indexMap: [Int: Int] = [:]
        var ingredients: [IngredientDraft] = []
        for (oldIndex, var ing) in draft.ingredients.enumerated() {
            ing.name = clean(ing.name)
            if ing.name.isEmpty { continue }
            ing.quantityText = cleanOptional(ing.quantityText)
            ing.unit = cleanOptional(ing.unit)
            ing.note = cleanOptional(ing.note)
            ing.group = cleanOptional(ing.group)
            ing.confidence = ing.confidence.isFinite ? min(1, max(0, ing.confidence)) : 0.5
            if let q = ing.quantity, !q.isFinite { ing.quantity = nil }
            indexMap[oldIndex] = ingredients.count
            ingredients.append(ing)
        }
        out.ingredients = ingredients

        // Steps.
        var steps: [StepDraft] = []
        for var step in draft.steps {
            step.text = clean(step.text)
            if step.text.isEmpty { continue }
            var seen = Set<Int>()
            step.ingredientIndices = step.ingredientIndices
                .compactMap { indexMap[$0] }
                .filter { seen.insert($0).inserted }
                .sorted()
            if step.timerSeconds == nil { step.timerSeconds = TimerDetector.seconds(in: step.text) }
            if let t = step.timerSeconds, t <= 0 { step.timerSeconds = nil }
            steps.append(step)
        }

        if !candidates.isEmpty {
            assignFrames(&steps, candidates: candidates)
        }
        out.steps = steps

        // Hero frame.
        let ids = Set(candidates.map(\.id))
        if let hero = out.heroFrameID, ids.contains(hero) {
            // keep
        } else if !candidates.isEmpty {
            let byID = Dictionary(candidates.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            if let lastID = steps.last?.frameID, let f = byID[lastID], f.score >= 0.5 {
                out.heroFrameID = f.id
            } else {
                out.heroFrameID = candidates.max { a, b in
                    a.score != b.score ? a.score < b.score : a.time > b.time
                }?.id
            }
        }

        // Numbers.
        if let s = out.servings, s > 0 {} else { out.servings = 2 }
        if out.totalMinutes == nil, let p = out.prepMinutes, let c = out.cookMinutes {
            out.totalMinutes = p + c
        }

        // Tags.
        var tagSeen = Set<String>()
        var tags: [String] = []
        for raw in draft.tags {
            let tag = clean(raw).lowercased()
            if tag.isEmpty || !tagSeen.insert(tag).inserted { continue }
            tags.append(tag)
            if tags.count == 6 { break }
        }
        out.tags = tags
        return out
    }

    // MARK: frames

    private static func assignFrames(_ steps: inout [StepDraft], candidates: [FrameCandidate]) {
        let ids = Set(candidates.map(\.id))
        let times = candidates.map(\.time)
        let minT = times.min() ?? 0, maxT = times.max() ?? 0
        let span = maxT - minT
        let n = max(steps.count, 1)

        var previous: String?
        for i in steps.indices {
            if let id = steps[i].frameID, ids.contains(id) {
                previous = id
                continue
            }
            let window: (Double, Double)
            switch (steps[i].startTime, steps[i].endTime) {
            case let (s?, e?): window = (min(s, e), max(s, e))
            case let (s?, nil): window = (s, s)
            case let (nil, e?): window = (e, e)
            case (nil, nil):
                window = (minT + span * Double(i) / Double(n), minT + span * Double(i + 1) / Double(n))
            }
            var pick = FrameSelector.best(in: candidates, from: window.0, to: window.1)
            if let p = pick, p.id == previous {
                let alternatives = candidates.filter {
                    $0.id != previous && $0.time >= window.0 && $0.time <= window.1
                }
                if let alt = FrameSelector.best(in: alternatives, from: window.0, to: window.1) {
                    pick = alt
                }
            }
            steps[i].frameID = pick?.id
            previous = pick?.id
        }
    }

    // MARK: text

    private static func clean(_ s: String) -> String {
        s.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    private static func cleanOptional(_ s: String?) -> String? {
        guard let s else { return nil }
        let c = clean(s)
        return c.isEmpty ? nil : c
    }
}
