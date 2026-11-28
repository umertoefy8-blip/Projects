import Foundation

/// Prompt pieces shared by the on-device writer and the request builder. The backend (TypeScript)
/// mirrors `instructions`.
public enum RecipePrompt {
    /// "m:ss"; minutes keep counting past 59.
    public static func timestamp(_ seconds: Double) -> String {
        let total = seconds.isFinite ? max(0, Int(seconds.rounded(.down))) : 0
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    /// "[m:ss] text" lines. Over budget: keep the beginning and the end, drop the middle and
    /// mark the gap with "[…]".
    public static func transcriptText(_ segments: [TranscriptSegment], maxCharacters: Int) -> String {
        let lines = segments.compactMap { seg -> String? in
            let text = seg.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : "[\(timestamp(seg.start))] \(text)"
        }
        return fit(lines, maxCharacters: maxCharacters)
    }

    /// "[m:ss–m:ss] text" lines for on-screen text, with the same budget rule.
    public static func overlayText(_ overlays: [TextOverlay], maxCharacters: Int) -> String {
        let lines = overlays.compactMap { o -> String? in
            let text = o.text.trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : "[\(timestamp(o.start))–\(timestamp(o.end))] \(text)"
        }
        return fit(lines, maxCharacters: maxCharacters)
    }

    static let gap = "[…]"

    static func fit(_ lines: [String], maxCharacters: Int) -> String {
        let full = lines.joined(separator: "\n")
        if full.count <= maxCharacters { return full }
        guard maxCharacters > 0, !lines.isEmpty else { return "" }
        let budget = max(0, maxCharacters - gap.count - 2)
        var head: [String] = [], tail: [String] = []
        var used = 0
        var lo = 0, hi = lines.count - 1
        var takeHead = true
        while lo <= hi {
            let line = takeHead ? lines[lo] : lines[hi]
            let cost = line.count + 1
            if used + cost > budget { break }
            used += cost
            if takeHead { head.append(line); lo += 1 } else { tail.insert(line, at: 0); hi -= 1 }
            takeHead.toggle()
        }
        if head.isEmpty && tail.isEmpty {
            return String(lines[0].prefix(maxCharacters))
        }
        return (head + [gap] + tail).joined(separator: "\n")
    }

    /// System instructions for any LLM writing a recipe from a video's evidence.
    public static let instructions = """
    You turn a cooking video into a clear, accurate recipe. The evidence is the post caption, \
    the spoken transcript, text shown on screen, and (when provided) frames from the video. \
    Use only that evidence. Do not add dishes, steps or facts it does not support.

    Ingredients:
    - List every ingredient the video uses, in the order it is first needed.
    - Label each ingredient's source: "caption" (written in the caption), "speech" (said out \
    loud), "on_screen" (shown as text), "seen" (visible in a frame but never named or measured), \
    or "inferred" (not present anywhere; filled in from typical recipes for this dish).
    - Never invent amounts. When an amount is not stated, estimate a sensible one, set \
    quantity_text to the spoken phrase if there is one (for example "a big spoonful"), set the \
    source to "seen" or "inferred", and set confidence to 0.5 or lower.
    - Quantities are for the stated number of servings. If the servings are not stated, \
    estimate them and say so in the notes.
    - Use these units only: g, kg, mg, ml, l, tsp, tbsp, cup, floz, oz, lb, clove, pinch, dash, \
    can, slice, bunch, handful, piece, sprig, stick. Use null for countable items such as \
    "2 eggs".
    - confidence is between 0 and 1: how sure you are of the name and the amount.

    Steps:
    - Keep each step short and imperative ("Boil the noodles for 4 minutes.").
    - Give each step start and end times in seconds, taken from the transcript timestamps, when \
    you can tell them.
    - List which ingredients each step uses.
    - If a step needs a timer, include its duration.

    Other rules:
    - Write the recipe in the language of the source.
    - Give a short title, an optional one-sentence summary, and prep and cook minutes only if \
    the video or caption implies them.
    - Add at most 6 short lowercase tags (cuisine, meal type, main ingredient, method).
    - Put creator tips worth keeping in the notes.
    - If the video contains no recipe, say so instead of making one up.
    """
}
