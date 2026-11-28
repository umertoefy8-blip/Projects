import Foundation

/// Plans which timestamps of a video to sample.
public enum SamplingPlan {
    /// Effective sampling rate: `sampleFPS`, lowered so that at most `maxSamples` are taken.
    public static func effectiveFPS(duration: Double, sampleFPS: Double, maxSamples: Int) -> Double {
        guard duration > 0, sampleFPS > 0, maxSamples > 0 else { return max(sampleFPS, 0) }
        return min(sampleFPS, Double(maxSamples) / duration)
    }

    /// Sample times in seconds, evenly spaced at the effective rate, centred in each interval,
    /// all strictly inside `0..<duration`. Always at least one time for a positive duration.
    public static func times(duration: Double, sampleFPS: Double, maxSamples: Int) -> [Double] {
        guard duration > 0, duration.isFinite, sampleFPS > 0, maxSamples > 0 else { return [] }
        let fps = effectiveFPS(duration: duration, sampleFPS: sampleFPS, maxSamples: maxSamples)
        var count = Int((duration * fps).rounded(.down))
        count = min(max(count, 1), maxSamples)
        let step = count == 1 ? duration : 1 / fps
        return (0..<count).map { i -> Double in
            let t = min((Double(i) + 0.5) * step, max(duration - 0.001, 0))
            return (t * 1000).rounded() / 1000
        }
    }

    /// Seconds between consecutive OCR'd samples.
    public static func ocrInterval(fps: Double, ocrEvery: Int) -> Double {
        guard fps > 0 else { return 0 }
        return Double(max(ocrEvery, 1)) / fps
    }

    /// Fills non-OCR'd samples (`nil`) with the nearest OCR'd neighbour's value (ties go to the
    /// earlier one). With no OCR'd sample at all, everything is 0.
    public static func fillNearest(_ values: [Double?]) -> [Double] {
        let known = values.enumerated().compactMap { i, v in v.map { (i, $0) } }
        guard !known.isEmpty else { return values.map { _ in 0 } }
        return values.indices.map { i in
            if let v = values[i] { return v }
            var best = known[0]
            for k in known where abs(k.0 - i) < abs(best.0 - i) { best = k }
            return best.1
        }
    }
}
