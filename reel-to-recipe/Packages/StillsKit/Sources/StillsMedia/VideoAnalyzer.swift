#if canImport(AVFoundation)
import Foundation
import AVFoundation
import CoreGraphics
import StillsCore

/// Checkpoint record for one sampled frame (samples.json).
struct SampleRecord: Codable, Sendable {
    var time: Double
    var fileName: String
    var sharpness: Double
    var aesthetics: Double
    var isUtility: Bool
    /// Feature-print distance to the previous sample (0 for the first).
    var distance: Double
    /// nil when this sample was not OCR'd.
    var ocr: [TextObservation]?
}

public enum VideoAnalyzerError: Error, Sendable {
    case noVideoTrack
    case unreadableVideo
}

public final class VideoAnalyzer: VideoAnalyzing, @unchecked Sendable {
    private let sampleFPS: Double
    private let ocrEvery: Int
    private let maxSamples: Int
    private let maxCandidates: Int

    public init(sampleFPS: Double = 2, ocrEvery: Int = 2, maxSamples: Int = 600, maxCandidates: Int = 24) {
        self.sampleFPS = sampleFPS
        self.ocrEvery = max(ocrEvery, 1)
        self.maxSamples = maxSamples
        self.maxCandidates = maxCandidates
    }

    // MARK: - VideoAnalyzing

    public func analyze(
        videoAt url: URL,
        workDirectory: URL,
        localeHint: String?,
        progress: @escaping @Sendable (ImportStage, Double) -> Void
    ) async throws -> VideoAnalysis {
        let fm = FileManager.default
        try fm.createDirectory(at: workDirectory, withIntermediateDirectories: true)

        let asset = AVURLAsset(url: url)
        let cmDuration = try await asset.load(.duration)
        let duration = cmDuration.seconds.isFinite ? max(cmDuration.seconds, 0) : 0
        let videoTracks = try await asset.loadTracks(withMediaType: .video)
        guard !videoTracks.isEmpty else { throw VideoAnalyzerError.noVideoTrack }
        try Task.checkCancellation()

        // 1. Transcript (checkpointed).
        let transcriptURL = workDirectory.appendingPathComponent("transcript.json")
        var transcript: [TranscriptSegment] = []
        var localeIdentifier: String?
        progress(.transcribing, 0)
        if let saved = Self.load(TranscriptCheckpoint.self, from: transcriptURL) {
            transcript = saved.segments
            localeIdentifier = saved.localeIdentifier
        } else {
            let output = await SpeechTranscription.transcribe(
                asset: asset, workDirectory: workDirectory, localeHint: localeHint, duration: duration,
                progress: { progress(.transcribing, $0) }
            )
            transcript = output.segments
            localeIdentifier = output.localeIdentifier
            try Task.checkCancellation()
            Self.save(TranscriptCheckpoint(segments: transcript, localeIdentifier: localeIdentifier), to: transcriptURL)
        }
        progress(.transcribing, 1)

        // 2. Frame sampling (checkpointed).
        let samplesDir = workDirectory.appendingPathComponent("samples", isDirectory: true)
        let samplesURL = workDirectory.appendingPathComponent("samples.json")
        let times = SamplingPlan.times(duration: duration, sampleFPS: sampleFPS, maxSamples: maxSamples)
        let fps = SamplingPlan.effectiveFPS(duration: duration, sampleFPS: sampleFPS, maxSamples: maxSamples)

        var records: [SampleRecord]
        if let saved = Self.load([SampleRecord].self, from: samplesURL), !saved.isEmpty,
           saved.allSatisfy({ fm.fileExists(atPath: samplesDir.appendingPathComponent($0.fileName).path) }) {
            records = saved
        } else {
            try? fm.removeItem(at: samplesDir)
            try fm.createDirectory(at: samplesDir, withIntermediateDirectories: true)
            progress(.readingText, 0)
            records = try await sample(asset: asset, times: times, samplesDir: samplesDir) { progress(.readingText, $0) }
            try Task.checkCancellation()
            Self.save(records, to: samplesURL)
        }
        progress(.readingText, 1)

        // 3. Overlays.
        progress(.pickingFrames, 0)
        let observations = records.flatMap { $0.ocr ?? [] }
        let overlays = OverlayMerger.merge(observations, sampleInterval: SamplingPlan.ocrInterval(fps: fps, ocrEvery: ocrEvery))

        // 4. Candidates.
        let scenes = SceneSegmenter.sceneIndices(distances: records.map(\.distance))
        let coverages = SamplingPlan.fillNearest(records.map { record -> Double? in
            guard let ocr = record.ocr else { return nil }
            return min(ocr.reduce(0) { $0 + $1.coverage }, 1)
        })
        var seen = Set<String>()
        var all: [FrameCandidate] = []
        for (i, record) in records.enumerated() {
            let id = FrameCandidate.id(for: record.time)
            guard seen.insert(id).inserted else { continue }
            let metrics = FrameMetrics(
                sharpness: record.sharpness, aesthetics: record.aesthetics,
                textCoverage: coverages[i], isUtility: record.isUtility, sceneIndex: scenes[i]
            )
            all.append(FrameCandidate(id: id, time: record.time, metrics: metrics, score: FrameSelector.score(metrics), fileName: "\(id).jpg"))
        }
        let shortlist = FrameSelector.shortlist(all, maxCount: maxCandidates)
        progress(.pickingFrames, 0.5)

        let sampleFileByID: [String: String] = Dictionary(
            records.map { (FrameCandidate.id(for: $0.time), $0.fileName) }, uniquingKeysWith: { first, _ in first }
        )
        var finalCandidates: [FrameCandidate] = []
        for candidate in shortlist {
            try Task.checkCancellation()
            guard let sampleName = sampleFileByID[candidate.id] else { continue }
            let source = samplesDir.appendingPathComponent(sampleName)
            let destination = workDirectory.appendingPathComponent(candidate.fileName)
            try? fm.removeItem(at: destination)
            do {
                try fm.copyItem(at: source, to: destination)
                finalCandidates.append(candidate)
            } catch {
                continue
            }
        }
        try? fm.removeItem(at: samplesDir)
        progress(.pickingFrames, 1)

        return VideoAnalysis(
            duration: duration, transcript: transcript, overlays: overlays,
            candidates: finalCandidates, localeIdentifier: localeIdentifier
        )
    }

    public func extractStill(videoAt url: URL, time: Double, maxDimension: Int) async throws -> Data {
        let asset = AVURLAsset(url: url)
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let limit = CGFloat(max(maxDimension, 1))
        generator.maximumSize = CGSize(width: limit, height: limit)
        let cmTime = CMTime(seconds: max(time, 0), preferredTimescale: 600)
        let (image, _) = try await generator.image(at: cmTime)
        return try ImageUtilities.jpegData(from: image, quality: 0.85)
    }

    // MARK: - Sampling

    private func sample(
        asset: AVURLAsset,
        times: [Double],
        samplesDir: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> [SampleRecord] {
        guard !times.isEmpty else { return [] }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 720, height: 720)
        let tolerance = CMTime(seconds: 0.25, preferredTimescale: 600)
        generator.requestedTimeToleranceBefore = tolerance
        generator.requestedTimeToleranceAfter = tolerance

        let requested = times.map { CMTime(seconds: $0, preferredTimescale: 600) }
        var records: [SampleRecord] = []
        var previousPrint: VisionScoring.FeaturePrint?
        var handled = 0

        // VERIFY: `AVAssetImageGenerator.images(for:)` yields results that are either
        // `.success(requestedTime:image:actualTime:)` or `.failure(requestedTime:error:)`.
        for try await result in generator.images(for: requested) {
            try Task.checkCancellation()
            handled += 1
            defer { progress(Double(handled) / Double(times.count)) }
            guard case .success(let requestedTime, let image, _) = result else { continue }

            let time = (requestedTime.seconds * 1000).rounded() / 1000
            let index = records.count
            let fileName = String(format: "s%05d.jpg", index)

            // Thumbnail JPEG (512 px).
            guard let thumb = ImageUtilities.downscaled(image, maxDimension: 512),
                  let data = try? ImageUtilities.jpegData(from: thumb, quality: 0.8) else { continue }
            try data.write(to: samplesDir.appendingPathComponent(fileName), options: .atomic)

            // Metrics.
            let sharpness = ImageUtilities.sharpness(of: image)
            let aesthetics = await VisionScoring.aesthetics(of: image)
            let print = await VisionScoring.featurePrint(of: image)
            var distance = 0.0
            if let print, let previous = previousPrint {
                distance = VisionScoring.distance(previous, print)
            }
            if let print { previousPrint = print }

            var ocr: [TextObservation]?
            if index % ocrEvery == 0 {
                ocr = await VisionScoring.recognizeText(in: image, at: time)
            }

            records.append(SampleRecord(
                time: time, fileName: fileName, sharpness: sharpness,
                aesthetics: aesthetics.score, isUtility: aesthetics.isUtility,
                distance: distance, ocr: ocr
            ))
        }
        return records
    }

    // MARK: - Checkpoint IO

    private struct TranscriptCheckpoint: Codable {
        var segments: [TranscriptSegment]
        var localeIdentifier: String?
    }

    private static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    private static func save<T: Encodable>(_ value: T, to url: URL) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
#endif
