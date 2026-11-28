import Foundation

/// A stretch of transcribed speech with its time range in the video (seconds).
public struct TranscriptSegment: Codable, Sendable, Equatable, Hashable {
    public var start: Double
    public var end: Double
    public var text: String

    public init(start: Double, end: Double, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

/// One raw OCR result from a single sampled frame, before merging.
public struct TextObservation: Codable, Sendable, Equatable, Hashable {
    /// Seconds into the video of the frame this text was read from.
    public var time: Double
    public var text: String
    /// Fraction (0...1) of the frame's area covered by this text's bounding box.
    public var coverage: Double

    public init(time: Double, text: String, coverage: Double) {
        self.time = time
        self.text = text
        self.coverage = coverage
    }
}

/// On-screen text that stays visible over a time range (merged from per-frame OCR).
public struct TextOverlay: Codable, Sendable, Equatable, Hashable {
    public var start: Double
    public var end: Double
    public var text: String
    /// Largest fraction of the frame the text covered while visible.
    public var coverage: Double

    public init(start: Double, end: Double, text: String, coverage: Double) {
        self.start = start
        self.end = end
        self.text = text
        self.coverage = coverage
    }
}

/// Image-quality measurements for one sampled frame, all normalised to 0...1.
public struct FrameMetrics: Codable, Sendable, Equatable, Hashable {
    /// Higher is sharper (normalised Laplacian variance).
    public var sharpness: Double
    /// Higher looks better (Vision aesthetics overall score mapped from -1...1 to 0...1).
    public var aesthetics: Double
    /// Fraction of the frame covered by on-screen text.
    public var textCoverage: Double
    /// Vision flags screenshots, documents and other "utility" images.
    public var isUtility: Bool
    /// Index of the visual scene (shot) the frame belongs to, from feature-print distances.
    public var sceneIndex: Int

    public init(sharpness: Double, aesthetics: Double, textCoverage: Double, isUtility: Bool = false, sceneIndex: Int = 0) {
        self.sharpness = sharpness
        self.aesthetics = aesthetics
        self.textCoverage = textCoverage
        self.isUtility = isUtility
        self.sceneIndex = sceneIndex
    }
}

/// A frame that could become a step photo or the cover photo.
public struct FrameCandidate: Codable, Sendable, Equatable, Hashable, Identifiable {
    /// Stable ID within one import, e.g. "f0125" for 12.5 s.
    public var id: String
    /// Seconds into the video.
    public var time: Double
    public var metrics: FrameMetrics
    /// Combined quality score from `FrameSelector.score(_:)`.
    public var score: Double
    /// JPEG file name (512 px long edge) inside the import's work directory.
    public var fileName: String

    public init(id: String, time: Double, metrics: FrameMetrics, score: Double, fileName: String) {
        self.id = id
        self.time = time
        self.metrics = metrics
        self.score = score
        self.fileName = fileName
    }

    /// The conventional ID for a frame at `time` seconds.
    public static func id(for time: Double) -> String {
        String(format: "f%05d", Int((time * 10).rounded()))
    }
}

/// Everything learned from a video file on device.
public struct VideoAnalysis: Codable, Sendable, Equatable, Hashable {
    public var duration: Double
    public var transcript: [TranscriptSegment]
    public var overlays: [TextOverlay]
    /// Shortlisted frames (≈24), best first within each scene, sorted by time.
    public var candidates: [FrameCandidate]
    /// Locale identifier used for speech recognition, e.g. "en-US".
    public var localeIdentifier: String?

    public init(
        duration: Double,
        transcript: [TranscriptSegment] = [],
        overlays: [TextOverlay] = [],
        candidates: [FrameCandidate] = [],
        localeIdentifier: String? = nil
    ) {
        self.duration = duration
        self.transcript = transcript
        self.overlays = overlays
        self.candidates = candidates
        self.localeIdentifier = localeIdentifier
    }
}
