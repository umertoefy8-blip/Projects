import Foundation

/// Everything a recipe writer gets to work from.
public struct ExtractionInput: Sendable, Equatable {
    public var source: SourceInfo
    /// Present when the person supplied the video; nil for link-only imports.
    public var analysis: VideoAnalysis?
    /// JPEG bytes (≈512 px long edge) for `analysis.candidates`, keyed by frame ID. Writers
    /// that cannot take images ignore this.
    public var candidateImages: [String: Data]

    public init(source: SourceInfo, analysis: VideoAnalysis? = nil, candidateImages: [String: Data] = [:]) {
        self.source = source
        self.analysis = analysis
        self.candidateImages = candidateImages
    }

    /// True when there is nothing to write a recipe from.
    public var isEmpty: Bool {
        let caption = source.caption?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let hasSpeech = !(analysis?.transcript.isEmpty ?? true)
        let hasText = !(analysis?.overlays.isEmpty ?? true)
        return caption.isEmpty && !hasSpeech && !hasText
    }
}

public enum RecipeWritingError: Error, Equatable, Sendable {
    /// The engine cannot run here (no backend configured, Apple Intelligence off, …).
    case unavailable(String)
    /// The input had no recipe in it.
    case noRecipeFound
    /// The engine declined the request (safety refusal, guardrail).
    case refused(String)
    /// The engine's output could not be understood.
    case invalidOutput(String)
    /// Network or server failure; worth retrying later.
    case transient(String)
}

/// A recipe-writing engine: Claude via the backend, Apple's on-device model, or the
/// heuristic caption parser.
public protocol RecipeWriting: Sendable {
    var kind: WriterKind { get }
    /// Whether this engine can run right now.
    func isAvailable() async -> Bool
    /// Turn the input into a structured recipe. Throws `RecipeWritingError`.
    func write(_ input: ExtractionInput) async throws -> RecipeDraft
}
