#if canImport(AVFoundation)
import Foundation
import AVFoundation
import Speech
import StillsCore

/// Audio → transcript using the iOS 26 SpeechAnalyzer / SpeechTranscriber.
/// Never throws for speech problems: any failure yields an empty transcript.
enum SpeechTranscription {
    struct Output {
        var segments: [TranscriptSegment]
        var localeIdentifier: String?
    }

    static func transcribe(
        asset: AVURLAsset,
        workDirectory: URL,
        localeHint: String?,
        duration: Double,
        progress: @escaping @Sendable (Double) -> Void
    ) async -> Output {
        do {
            return try await run(asset: asset, workDirectory: workDirectory, localeHint: localeHint, duration: duration, progress: progress)
        } catch {
            return Output(segments: [], localeIdentifier: nil)
        }
    }

    private static func run(
        asset: AVURLAsset,
        workDirectory: URL,
        localeHint: String?,
        duration: Double,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> Output {
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard !audioTracks.isEmpty else { return Output(segments: [], localeIdentifier: nil) }
        try Task.checkCancellation()

        guard let locale = await resolveLocale(hint: localeHint) else {
            return Output(segments: [], localeIdentifier: nil)
        }

        // 1. Export the audio to .m4a.
        let audioURL = workDirectory.appendingPathComponent("audio.m4a")
        try? FileManager.default.removeItem(at: audioURL)
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            return Output(segments: [], localeIdentifier: nil)
        }
        try await session.export(to: audioURL, as: .m4a)
        defer { try? FileManager.default.removeItem(at: audioURL) }
        try Task.checkCancellation()

        // 2. Transcriber + models.
        let transcriber = SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: [],
            attributeOptions: [.audioTimeRange]
        )
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
        try Task.checkCancellation()

        // 3. Collect results while the analyzer runs.
        let collector = Task<[TranscriptSegment], Error> {
            var segments: [TranscriptSegment] = []
            for try await result in transcriber.results {
                guard result.isFinal else { continue }
                if let segment = segment(from: result) {
                    segments.append(segment)
                    if duration > 0 { progress(min(segment.end / duration, 1)) }
                }
            }
            return segments
        }

        let analyzer = SpeechAnalyzer(modules: [transcriber])
        do {
            let file = try AVAudioFile(forReading: audioURL)
            let lastTime = try await analyzer.analyzeSequence(from: file)
            if let lastTime {
                try await analyzer.finalizeAndFinish(through: lastTime)
            } else {
                await analyzer.cancelAndFinishNow()
            }
        } catch {
            collector.cancel()
            await analyzer.cancelAndFinishNow()
            throw error
        }
        let segments = try await collector.value
        progress(1)
        return Output(segments: TranscriptMerger.merge(segments), localeIdentifier: locale.identifier)
    }

    private static func resolveLocale(hint: String?) async -> Locale? {
        // VERIFY: `SpeechTranscriber.supportedLocale(equivalentTo:)` is async, returns Locale?.
        if let hint, !hint.isEmpty,
           let supported = await SpeechTranscriber.supportedLocale(equivalentTo: Locale(identifier: hint)) {
            return supported
        }
        return await SpeechTranscriber.supportedLocale(equivalentTo: Locale.current)
    }

    private static func segment(from result: SpeechTranscriber.Result) -> TranscriptSegment? {
        let text = String(result.text.characters).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        var start = Double.greatestFiniteMagnitude
        var end = 0.0
        // VERIFY: attribute key for run time ranges (`AttributeScopes.SpeechAttributes.TimeRangeAttribute`).
        for run in result.text.runs {
            if let range = run[AttributeScopes.SpeechAttributes.TimeRangeAttribute.self] {
                let s = range.start.seconds
                let e = range.end.seconds
                if s.isFinite { start = min(start, s) }
                if e.isFinite { end = max(end, e) }
            }
        }
        if start == Double.greatestFiniteMagnitude {
            // VERIFY: `SpeechTranscriber.Result.range` (CMTimeRange) as a fallback.
            let r = result.range
            start = r.start.seconds.isFinite ? r.start.seconds : 0
            end = r.end.seconds.isFinite ? r.end.seconds : start
        }
        return TranscriptSegment(start: start, end: max(end, start), text: text)
    }
}
#endif
