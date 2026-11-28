import Foundation

/// On-device video analysis: transcript, on-screen text and candidate frames.
/// Implemented by `StillsMedia.VideoAnalyzer` (Apple platforms only).
public protocol VideoAnalyzing: Sendable {
    /// Analyse the video at `url`. Candidate frame JPEGs (≈512 px long edge) are written into
    /// `workDirectory` and named by `FrameCandidate.fileName`. `progress` reports the current
    /// stage (`.transcribing`, `.readingText`, `.pickingFrames`) and 0...1 within it.
    func analyze(
        videoAt url: URL,
        workDirectory: URL,
        localeHint: String?,
        progress: @escaping @Sendable (ImportStage, Double) -> Void
    ) async throws -> VideoAnalysis

    /// A single still at `time` seconds as JPEG data, long edge at most `maxDimension` px.
    func extractStill(videoAt url: URL, time: Double, maxDimension: Int) async throws -> Data
}
