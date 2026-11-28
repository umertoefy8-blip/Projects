#if canImport(AVFoundation)
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
import StillsCore

/// Small ImageIO / CoreGraphics helpers used by the video analyzer.
enum ImageUtilities {
    enum ImageError: Error {
        case encodingFailed
        case contextFailed
    }

    /// JPEG-encode `image` with ImageIO.
    static func jpegData(from image: CGImage, quality: Double) throws -> Data {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw ImageError.encodingFailed
        }
        let options: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImage(destination, image, options as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { throw ImageError.encodingFailed }
        return data as Data
    }

    /// Scale `image` so its long edge is at most `maxDimension` px (never upscales).
    static func downscaled(_ image: CGImage, maxDimension: Int) -> CGImage? {
        let w = image.width, h = image.height
        let longEdge = max(w, h)
        guard longEdge > maxDimension else { return image }
        let scale = Double(maxDimension) / Double(longEdge)
        let nw = max(Int((Double(w) * scale).rounded()), 1)
        let nh = max(Int((Double(h) * scale).rounded()), 1)
        guard let context = CGContext(
            data: nil, width: nw, height: nh, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: nw, height: nh))
        return context.makeImage()
    }

    /// 8-bit grayscale copy of `image` (long edge at most `maxDimension`), row-major, tightly packed.
    static func grayscalePixels(of image: CGImage, maxDimension: Int) -> (pixels: [UInt8], width: Int, height: Int)? {
        let w = image.width, h = image.height
        guard w > 0, h > 0 else { return nil }
        let scale = min(1.0, Double(maxDimension) / Double(max(w, h)))
        let nw = max(Int((Double(w) * scale).rounded()), 1)
        let nh = max(Int((Double(h) * scale).rounded()), 1)
        var pixels = [UInt8](repeating: 0, count: nw * nh)
        let ok = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: nw, height: nh, bitsPerComponent: 8, bytesPerRow: nw,
                space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue
            ) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: nw, height: nh))
            return true
        }
        return ok ? (pixels, nw, nh) : nil
    }

    /// Normalised (0...1) sharpness of a frame: log-scaled Laplacian variance on a 256 px grayscale copy.
    static func sharpness(of image: CGImage) -> Double {
        guard let gray = grayscalePixels(of: image, maxDimension: 256) else { return 0 }
        let variance = SharpnessScale.laplacianVariance(pixels: gray.pixels, width: gray.width, height: gray.height)
        return SharpnessScale.normalize(variance: variance)
    }
}
#endif
