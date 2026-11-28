import Foundation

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
        var sawNoRecipe = false
        var lastError: RecipeWritingError?
        for writer in writers {
            guard await writer.isAvailable() else { continue }
            do {
                let draft = try await writer.write(input)
                return (draft, writer.kind)
            } catch RecipeWritingError.noRecipeFound {
                sawNoRecipe = true
            } catch let error as RecipeWritingError {
                lastError = error
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                lastError = .invalidOutput(error.localizedDescription)
            }
        }
        if sawNoRecipe { throw RecipeWritingError.noRecipeFound }
        throw lastError ?? RecipeWritingError.unavailable("No recipe writer is available")
    }

    /// cloud (when `backendURL` is set and preference is `.automatic`) → `onDevice` (when given)
    /// → heuristic.
    public static func standard(
        preference: WriterPreference,
        backendURL: URL?,
        onDevice: (any RecipeWriting)?,
        http: any HTTPClient = URLSessionHTTPClient()
    ) -> RecipeWriterChain {
        var writers: [any RecipeWriting] = []
        if preference == .automatic, let backendURL {
            writers.append(BackendRecipeWriter(baseURL: backendURL, http: http))
        }
        if let onDevice { writers.append(onDevice) }
        writers.append(HeuristicRecipeWriter())
        return RecipeWriterChain(writers: writers)
    }
}
