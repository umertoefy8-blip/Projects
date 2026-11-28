import Foundation

// STUB — owned by the writing agent. Keep the public signatures; replace the bodies.
/// Claude through the Stills backend (`POST {baseURL}/extract-recipe`).
public struct BackendRecipeWriter: RecipeWriting {
    /// - Parameters:
    ///   - baseURL: e.g. https://<project>.supabase.co/functions/v1
    ///   - clientToken: optional bearer token (App Attest / anon key) sent as `Authorization`.
    public init(
        baseURL: URL,
        http: any HTTPClient = URLSessionHTTPClient(),
        maxFrames: Int = 24,
        clientToken: (@Sendable () async -> String?)? = nil
    ) {}

    public var kind: WriterKind { .cloud }

    public func isAvailable() async -> Bool { false }

    public func write(_ input: ExtractionInput) async throws -> RecipeDraft {
        throw RecipeWritingError.unavailable("stub")
    }

    /// The request body that `write` sends (exposed for tests).
    public func makeRequestBody(for input: ExtractionInput) -> ExtractionRequestBody {
        ExtractionRequestBody(source: input.source)
    }
}
