import Foundation

public enum FrameSelector {
    /// Combined 0...1 quality score for a frame:
    /// 0.45·sharpness + 0.35·aesthetics + 0.20·(1 − min(1, textCoverage·3)), ×0.3 for utility images.
    public static func score(_ metrics: FrameMetrics) -> Double {
        let textPenalty = min(1, max(0, metrics.textCoverage) * 3)
        var value = 0.45 * metrics.sharpness + 0.35 * metrics.aesthetics + 0.20 * (1 - textPenalty)
        if metrics.isUtility { value *= 0.3 }
        return min(1, max(0, value))
    }

    /// Pick up to `maxCount` diverse, high-quality frames (best per scene first, then by score,
    /// at least `minSpacing` seconds apart). Result sorted by time.
    public static func shortlist(_ frames: [FrameCandidate], maxCount: Int = 24, minSpacing: Double = 0.75) -> [FrameCandidate] {
        guard maxCount > 0, !frames.isEmpty else { return [] }
        func better(_ a: FrameCandidate, _ b: FrameCandidate) -> Bool {
            if a.score != b.score { return a.score > b.score }
            return a.time < b.time
        }
        // Best frame of each scene.
        var bestPerScene: [Int: FrameCandidate] = [:]
        for f in frames {
            if let cur = bestPerScene[f.metrics.sceneIndex] {
                if better(f, cur) { bestPerScene[f.metrics.sceneIndex] = f }
            } else {
                bestPerScene[f.metrics.sceneIndex] = f
            }
        }
        let sceneBest = bestPerScene.values.sorted(by: better)
        let sceneBestIDs = Set(sceneBest.map(\.id))
        let rest = frames.filter { !sceneBestIDs.contains($0.id) }.sorted(by: better)

        var chosen: [FrameCandidate] = []
        for f in sceneBest + rest {
            if chosen.count >= maxCount { break }
            if chosen.contains(where: { abs($0.time - f.time) < minSpacing }) { continue }
            chosen.append(f)
        }
        return chosen.sorted { $0.time != $1.time ? $0.time < $1.time : $0.id < $1.id }
    }

    /// Best frame for a step spanning `start...end` seconds; nearest frame in time if none is
    /// inside the window; nil only when `candidates` is empty.
    public static func best(in candidates: [FrameCandidate], from start: Double, to end: Double) -> FrameCandidate? {
        guard !candidates.isEmpty else { return nil }
        let lo = min(start, end), hi = max(start, end)
        let inside = candidates.filter { $0.time >= lo && $0.time <= hi }
        if let pick = inside.max(by: { a, b in
            a.score != b.score ? a.score < b.score : a.time > b.time
        }) {
            return pick
        }
        func distance(_ f: FrameCandidate) -> Double { f.time < lo ? lo - f.time : f.time - hi }
        return candidates.min { a, b in
            let da = distance(a), db = distance(b)
            if da != db { return da < db }
            return a.score > b.score
        }
    }
}
