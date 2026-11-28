import Foundation

// STUB — owned by the text agent. Keep the public signature; replace the body.
public enum TimerDetector {
    /// Seconds of the longest duration mentioned in a step ("simmer for 3–4 minutes" → 240,
    /// "1 hour 20 min" → 4800, "half an hour" → 1800); nil when none.
    public static func seconds(in text: String) -> Int? { nil }
}
