import Foundation

// STUB — owned by the writing agent. Keep the public signatures; replace the bodies.
/// Tries writers in order until one succeeds.
public struct RecipeWriterChain: Sendable {
    public let writers: [any RecipeWriting]

    public init(writers: [any RecipeWriting]) {
        self.writers = writers
    }

    /// The first available writer's draft, and which engine wrote it. Falls through to the next
    /// writer on `.unavailable`, `.refused`, `.invalidOutput` and `.transient`; rethrows
    /// `.noRecipeFound` only when every writer reports it.
    public func write(_ input: ExtractionInput) async throws -> (draft: RecipeDraft, writer: WriterKind) {
        throw RecipeWritingError.unavailable("stub")
    }

    /// cloud (when `backendURL` is set and preference is `.automatic`) → `onDevice` (when given)
    /// → heuristic.
    public static func standard(
        preference: WriterPreference,
        backendURL: URL?,
        onDevice: (any RecipeWriting)?,
        http: any HTTPClient = URLSessionHTTPClient()
    ) -> RecipeWriterChain {
        RecipeWriterChain(writers: [HeuristicRecipeWriter()])
    }
}
