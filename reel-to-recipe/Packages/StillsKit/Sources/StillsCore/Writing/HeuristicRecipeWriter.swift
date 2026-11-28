import Foundation

// STUB — owned by the text agent. Keep the public signatures; replace the bodies.
/// Rule-based last resort: reads ingredient and step lines out of the caption and on-screen text.
public struct HeuristicRecipeWriter: RecipeWriting {
    public init() {}

    public var kind: WriterKind { .heuristic }

    public func isAvailable() async -> Bool { true }

    public func write(_ input: ExtractionInput) async throws -> RecipeDraft {
        throw RecipeWritingError.noRecipeFound
    }
}
