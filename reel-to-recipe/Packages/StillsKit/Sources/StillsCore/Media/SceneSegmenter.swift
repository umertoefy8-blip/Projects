import Foundation

/// Splits a sample series into visual scenes from consecutive feature-print distances.
public enum SceneSegmenter {
    /// Adaptive cut threshold: mean + `sigmas`·sd of the distances (floored at `floor`).
    public static func threshold(distances: [Double], sigmas: Double = 1.5, floor: Double = 0.05) -> Double {
        let d = distances.filter { $0.isFinite }
        guard d.count > 1 else { return max(floor, d.first ?? floor) }
        let mean = d.reduce(0, +) / Double(d.count)
        let variance = d.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(d.count)
        return max(floor, mean + sigmas * variance.squareRoot())
    }

    /// Scene index per sample. `distances[i]` is the distance between sample `i-1` and `i`
    /// (`distances[0]` is ignored). A new scene starts at `i` when its distance exceeds the
    /// threshold and the current scene already has at least `minSceneLength` samples.
    public static func sceneIndices(
        distances: [Double],
        minSceneLength: Int = 3,
        sigmas: Double = 1.5,
        floor: Double = 0.05
    ) -> [Int] {
        guard !distances.isEmpty else { return [] }
        let limit = threshold(distances: Array(distances.dropFirst()), sigmas: sigmas, floor: floor)
        var result = [Int](repeating: 0, count: distances.count)
        var scene = 0
        var length = 1
        for i in 1..<max(distances.count, 1) {
            if distances[i] > limit && length >= max(minSceneLength, 1) {
                scene += 1
                length = 1
            } else {
                length += 1
            }
            result[i] = scene
        }
        return result
    }
}
