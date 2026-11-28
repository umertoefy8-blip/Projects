import Foundation

// STUB — owned by the writing agent. Keep the public signatures; replace the bodies.
public enum FrameSelector {
    /// Combined 0...1 quality score for a frame.
    public static func score(_ metrics: FrameMetrics) -> Double { 0 }

    /// Pick up to `maxCount` diverse, high-quality frames (best per scene first, then by score,
    /// at least `minSpacing` seconds apart). Result sorted by time.
    public static func shortlist(_ frames: [FrameCandidate], maxCount: Int = 24, minSpacing: Double = 0.75) -> [FrameCandidate] {
        frames
    }

    /// Best frame for a step spanning `start...end` seconds; nearest frame in time if none is
    /// inside the window; nil only when `candidates` is empty.
    public static func best(in candidates: [FrameCandidate], from start: Double, to end: Double) -> FrameCandidate? {
        candidates.first
    }
}
