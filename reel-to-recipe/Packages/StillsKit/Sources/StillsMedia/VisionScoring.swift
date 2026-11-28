#if canImport(AVFoundation)
import Foundation
import CoreGraphics
import Vision
import StillsCore

/// Vision (Swift API, iOS 18+) wrappers: OCR, aesthetics and feature prints.
/// Each function is small and isolated so a signature fix is a one-line change.
enum VisionScoring {
    struct Aesthetics {
        var score: Double  // 0...1
        var isUtility: Bool
    }

    /// Reads on-screen text; coverage is each line's bounding-box area (fraction of the frame).
    static func recognizeText(in image: CGImage, at time: Double) async -> [StillsCore.TextObservation] {
        do {
            // VERIFY: `RecognizeTextRequest` properties (`recognitionLevel`, `usesLanguageCorrection`)
            // and `perform(on:)` taking a CGImage.
            var request = RecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            let observations = try await request.perform(on: image)
            return observations.compactMap { observation in
                guard let text = observation.topCandidates(1).first?.string
                    .trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
                // VERIFY: `NormalizedRect` has `width` and `height`.
                let box = observation.boundingBox
                let area = min(max(Double(box.width) * Double(box.height), 0), 1)
                return StillsCore.TextObservation(time: time, text: text, coverage: area)
            }
        } catch {
            return []
        }
    }

    /// Overall aesthetics score mapped from -1...1 to 0...1, plus the utility flag.
    static func aesthetics(of image: CGImage) async -> Aesthetics {
        do {
            // VERIFY: `CalculateImageAestheticsScoresRequest` returns an observation with
            // `overallScore` (Float, -1...1) and `isUtility` (Bool).
            let request = CalculateImageAestheticsScoresRequest()
            let observation = try await request.perform(on: image)
            let score = min(max((Double(observation.overallScore) + 1) / 2, 0), 1)
            return Aesthetics(score: score, isUtility: observation.isUtility)
        } catch {
            return Aesthetics(score: 0.5, isUtility: false)
        }
    }

    /// Opaque feature print; kept only long enough to compare with the next sample.
    struct FeaturePrint {
        fileprivate let observation: FeaturePrintObservation
    }

    static func featurePrint(of image: CGImage) async -> FeaturePrint? {
        do {
            // VERIFY: `GenerateImageFeaturePrintRequest().perform(on:)` returns `FeaturePrintObservation`.
            let request = GenerateImageFeaturePrintRequest()
            return FeaturePrint(observation: try await request.perform(on: image))
        } catch {
            return nil
        }
    }

    static func distance(_ a: FeaturePrint, _ b: FeaturePrint) -> Double {
        // VERIFY: `FeaturePrintObservation.distance(to:)` throws and returns Float.
        guard let d = try? a.observation.distance(to: b.observation) else { return 0 }
        return Double(d)
    }
}
#endif
