#if canImport(FoundationModels)
import Foundation
import FoundationModels
import StillsCore

// NOT COMPILED ON LINUX. Written against the iOS 26 FoundationModels SDK. API assumptions are
// marked "API:" in comments.

// MARK: - Generable output types

@Generable
enum GeneratedSource {
    case caption
    case speech
    case onScreen
    case seen
    case inferred

    var ingredientSource: IngredientSource {
        switch self {
        case .caption: .caption
        case .speech: .speech
        case .onScreen: .onScreen
        case .seen: .seen
        case .inferred: .inferred
        }
    }
}

@Generable
struct GeneratedIngredient {
    @Guide(description: "Ingredient name, lower case, singular where natural, without the amount.")
    var name: String

    @Guide(description: "Numeric amount for the stated servings, or nil if no amount is known. Never invent a precise amount.")
    var quantity: Double?

    @Guide(description: "The amount as spoken or written when it is not a clean number, for example 'a big spoonful'. Nil otherwise.")
    var quantityText: String?

    @Guide(description: "One of: g, kg, mg, ml, l, tsp, tbsp, cup, floz, oz, lb, clove, pinch, dash, can, slice, bunch, handful, piece, sprig, stick. Nil for countable items such as eggs.")
    var unit: String?

    @Guide(description: "Preparation note such as 'minced' or 'whites only'. Nil if none.")
    var note: String?

    @Guide(description: "Where the ingredient was found: caption, speech, onScreen, seen or inferred.")
    var source: GeneratedSource

    @Guide(description: "Confidence from 0 to 1 that the name and amount are right. At most 0.5 when the amount is estimated.")
    var confidence: Double

    @Guide(description: "Seconds into the video where the evidence appears, if known.")
    var evidenceSeconds: Double?
}

@Generable
struct GeneratedStep {
    @Guide(description: "One short imperative instruction, for example 'Boil the noodles for 4 minutes.'")
    var text: String

    @Guide(description: "Start of the step in seconds, from the transcript timestamps, if known.")
    var startSeconds: Double?

    @Guide(description: "End of the step in seconds, from the transcript timestamps, if known.")
    var endSeconds: Double?

    @Guide(description: "Zero-based positions in the ingredients list of the ingredients used in this step.")
    var ingredientNumbers: [Int]
}

@Generable
struct GeneratedRecipe {
    @Guide(description: "Short recipe title in the language of the source.")
    var title: String

    @Guide(description: "Number of servings the quantities are written for.")
    var servings: Int?

    @Guide(description: "Preparation time in minutes, only if the source implies it.")
    var prepMinutes: Int?

    @Guide(description: "Cooking time in minutes, only if the source implies it.")
    var cookMinutes: Int?

    @Guide(description: "Every ingredient used, in order of first use.")
    var ingredients: [GeneratedIngredient]

    @Guide(description: "The cooking steps in order.")
    var steps: [GeneratedStep]

    @Guide(description: "At most 6 short lowercase tags such as cuisine, meal type or main ingredient.")
    var tags: [String]

    @Guide(description: "Creator tips worth keeping. Empty if none.")
    var notes: [String]
}

// MARK: - Writer

/// Apple's on-device model (Apple Intelligence) writing the recipe. No data leaves the phone.
public struct OnDeviceRecipeWriter: RecipeWriting {
    public init() {}

    public var kind: WriterKind { .onDevice }

    public func isAvailable() async -> Bool {
        // API: `SystemLanguageModel.default.availability` is an enum with `.available` and
        // `.unavailable(reason)`.
        if case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    /// Total prompt characters (≈4 chars per token; the iOS 26 context is 4 096 tokens
    /// shared by instructions, prompt and output).
    private static let fullBudget = 9_000

    static let onDeviceNotes = """

    Notes for this small model: keep the recipe compact, at most 20 ingredients and 15 steps. \
    If the evidence is cut off with "[…]", work with what you have. Do not repeat text from \
    the evidence verbatim when a short instruction will do.
    """

    public func write(_ input: ExtractionInput) async throws -> RecipeDraft {
        do {
            return try await generate(input, budget: Self.fullBudget)
        } catch let error as LanguageModelSession.GenerationError {
            if case .exceededContextWindowSize = error {
                // Retry once with half the budget.
                do {
                    return try await generate(input, budget: Self.fullBudget / 2)
                } catch let retry as LanguageModelSession.GenerationError {
                    throw Self.map(retry)
                }
            }
            throw Self.map(error)
        }
    }

    private func generate(_ input: ExtractionInput, budget: Int) async throws -> RecipeDraft {
        let prompt = Self.makePrompt(input, budget: budget)
        let session = LanguageModelSession(instructions: RecipePrompt.instructions + Self.onDeviceNotes)
        // API: respond(to:generating:) returns Response<Content>; `.content` is the value.
        let response = try await session.respond(to: prompt, generating: GeneratedRecipe.self)
        let recipe = Self.draft(from: response.content, language: input.analysis?.localeIdentifier)
        if recipe.ingredients.isEmpty && recipe.steps.isEmpty { throw RecipeWritingError.noRecipeFound }
        return recipe
    }

    static func map(_ error: LanguageModelSession.GenerationError) -> RecipeWritingError {
        switch error {
        case .guardrailViolation:
            return .refused("The on-device model declined this content.")
        case .unsupportedLanguageOrLocale:
            return .unavailable("The on-device model does not support this language.")
        case .exceededContextWindowSize:
            return .invalidOutput("The video's text was too long for the on-device model.")
        default:
            return .invalidOutput(error.localizedDescription)
        }
    }

    static func makePrompt(_ input: ExtractionInput, budget: Int) -> String {
        var parts: [String] = []
        var remaining = budget
        let captionLimit = min(4_000, budget / 3)
        if let caption = input.source.caption?.trimmingCharacters(in: .whitespacesAndNewlines), !caption.isEmpty {
            let text = String(caption.prefix(captionLimit))
            parts.append("Caption:\n\(text)")
            remaining -= text.count + 10
        }
        if let analysis = input.analysis {
            let overlayBudget = max(0, min(remaining / 4, 2_000))
            let overlays = RecipePrompt.overlayText(analysis.overlays, maxCharacters: overlayBudget)
            remaining -= overlays.count + 20
            let transcript = RecipePrompt.transcriptText(analysis.transcript, maxCharacters: max(0, remaining - 40))
            if !transcript.isEmpty { parts.append("Transcript (seconds from start):\n\(transcript)") }
            if !overlays.isEmpty { parts.append("Text shown on screen:\n\(overlays)") }
        }
        parts.append("Write the recipe.")
        return parts.joined(separator: "\n\n")
    }

    static func draft(from g: GeneratedRecipe, language: String?) -> RecipeDraft {
        let ingredients = g.ingredients.map { i in
            IngredientDraft(
                quantity: i.quantity,
                quantityText: i.quantityText,
                unit: i.unit,
                name: i.name,
                note: i.note,
                source: i.source.ingredientSource,
                confidence: i.confidence,
                evidenceTime: i.evidenceSeconds
            )
        }
        let steps = g.steps.map { s in
            StepDraft(
                text: s.text,
                startTime: s.startSeconds,
                endTime: s.endSeconds,
                ingredientIndices: s.ingredientNumbers,
                frameID: nil   // the post-processor picks frames
            )
        }
        return RecipeDraft(
            title: g.title,
            servings: g.servings,
            prepMinutes: g.prepMinutes,
            cookMinutes: g.cookMinutes,
            ingredients: ingredients,
            steps: steps,
            tags: g.tags,
            notes: g.notes,
            language: language.flatMap { Locale(identifier: $0).language.languageCode?.identifier }
        )
    }
}
#endif
