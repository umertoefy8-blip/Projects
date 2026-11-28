import Foundation

/// Sharpness measurement: Laplacian variance and its normalisation to 0...1.
public enum SharpnessScale {
    /// Variance at or below this maps to 0 (flat or very blurry frame).
    public static let lowVariance = 5.0
    /// Variance at or above this maps to 1 (crisp detail), on a 0...255 grayscale image.
    public static let highVariance = 1500.0

    /// Log-scaled mapping of a Laplacian variance to 0...1.
    public static func normalize(variance: Double) -> Double {
        guard variance.isFinite, variance > lowVariance else { return 0 }
        let t = (log(variance) - log(lowVariance)) / (log(highVariance) - log(lowVariance))
        return min(max(t, 0), 1)
    }

    /// Variance of the 3×3 Laplacian (kernel 0 1 0 / 1 -4 1 / 0 1 0) over the interior of an
    /// 8-bit grayscale image stored row-major with `bytesPerRow` stride. Returns 0 if the
    /// image is smaller than 3×3.
    public static func laplacianVariance(pixels: [UInt8], width: Int, height: Int, bytesPerRow: Int? = nil) -> Double {
        let stride = bytesPerRow ?? width
        guard width >= 3, height >= 3, pixels.count >= stride * (height - 1) + width else { return 0 }
        var sum = 0.0
        var sumSq = 0.0
        var n = 0.0
        for y in 1..<(height - 1) {
            let row = y * stride
            for x in 1..<(width - 1) {
                let c = Int(pixels[row + x])
                let l = Int(pixels[row + x - 1]) + Int(pixels[row + x + 1])
                    + Int(pixels[row - stride + x]) + Int(pixels[row + stride + x]) - 4 * c
                let v = Double(l)
                sum += v
                sumSq += v * v
                n += 1
            }
        }
        guard n > 0 else { return 0 }
        let mean = sum / n
        return max(sumSq / n - mean * mean, 0)
    }
}
