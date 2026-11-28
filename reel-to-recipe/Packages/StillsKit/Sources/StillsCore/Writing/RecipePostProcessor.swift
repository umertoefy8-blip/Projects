import Foundation

// STUB — owned by the writing agent. Keep the public signature; replace the body.
public enum RecipePostProcessor {
    /// Clean up a writer's draft: trim text, drop empty lines, clamp confidences to 0...1,
    /// keep ingredient indices in range, fill missing step timers (`TimerDetector`), give every
    /// step a photo (`FrameSelector.best`) when candidates exist and the writer chose none or an
    /// unknown ID, pick a hero frame, dedupe tags, and default `servings` to 2.
    public static func finalize(_ draft: RecipeDraft, candidates: [FrameCandidate]) -> RecipeDraft { draft }
}
