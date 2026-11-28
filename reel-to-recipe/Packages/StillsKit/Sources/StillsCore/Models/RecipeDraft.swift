import Foundation

/// Where an ingredient (or its amount) was found.
public enum IngredientSource: String, Codable, Sendable, CaseIterable, Hashable {
    /// Written in the post caption.
    case caption
    /// Said out loud in the video.
    case speech
    /// Shown as on-screen text in the video.
    case onScreen = "on_screen"
    /// Visible in the video but never named or measured.
    case seen
    /// Not present anywhere; filled in from typical recipes.
    case inferred

    /// Short label shown on the Check-the-recipe screen.
    public var label: String {
        switch self {
        case .caption: "Caption"
        case .speech: "Said"
        case .onScreen: "On screen"
        case .seen: "Seen only"
        case .inferred: "Guessed"
        }
    }
}

/// One ingredient line as produced by a recipe writer, before it is stored.
public struct IngredientDraft: Codable, Sendable, Equatable, Hashable {
    /// Numeric amount for the recipe's base `servings`, if one is known.
    public var quantity: Double?
    /// The amount as phrased in the source when it is not a clean number ("a big spoonful").
    public var quantityText: String?
    /// Normalised unit key, e.g. "g", "kg", "ml", "l", "tsp", "tbsp", "cup", "oz", "lb",
    /// "clove", "pinch", or nil for countable items ("2 spring onions").
    public var unit: String?
    /// Ingredient name, lower case unless a proper noun ("wheat noodles").
    public var name: String
    /// Preparation note ("minced", "whites and greens separated").
    public var note: String?
    /// Optional group heading ("Sauce", "To serve").
    public var group: String?
    public var source: IngredientSource
    /// 0...1 confidence that name and amount are right.
    public var confidence: Double
    /// Seconds into the video where the evidence for this ingredient appears.
    public var evidenceTime: Double?

    public init(
        quantity: Double? = nil,
        quantityText: String? = nil,
        unit: String? = nil,
        name: String,
        note: String? = nil,
        group: String? = nil,
        source: IngredientSource = .caption,
        confidence: Double = 1,
        evidenceTime: Double? = nil
    ) {
        self.quantity = quantity
        self.quantityText = quantityText
        self.unit = unit
        self.name = name
        self.note = note
        self.group = group
        self.source = source
        self.confidence = confidence
        self.evidenceTime = evidenceTime
    }

    enum CodingKeys: String, CodingKey {
        case quantity, unit, name, note, group, source, confidence
        case quantityText = "quantity_text"
        case evidenceTime = "evidence_time"
    }

    /// Lenient decoding: missing `source` means `.inferred`, missing `confidence` means 0.5.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        quantity = try c.decodeIfPresent(Double.self, forKey: .quantity)
        quantityText = try c.decodeIfPresent(String.self, forKey: .quantityText)
        unit = try c.decodeIfPresent(String.self, forKey: .unit)
        name = try c.decode(String.self, forKey: .name)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        group = try c.decodeIfPresent(String.self, forKey: .group)
        source = (try? c.decodeIfPresent(IngredientSource.self, forKey: .source)) ?? .inferred
        confidence = try c.decodeIfPresent(Double.self, forKey: .confidence) ?? 0.5
        evidenceTime = try c.decodeIfPresent(Double.self, forKey: .evidenceTime)
    }

    /// Whether the Check-the-recipe screen should ask the person to confirm this line.
    public var needsReview: Bool {
        source == .inferred || source == .seen || confidence < 0.6
    }
}

/// One step as produced by a recipe writer.
public struct StepDraft: Codable, Sendable, Equatable, Hashable {
    public var text: String
    /// Seconds into the video where this step starts / ends, when known.
    public var startTime: Double?
    public var endTime: Double?
    /// A timer the step calls for ("boil for 4 minutes" → 240).
    public var timerSeconds: Int?
    /// Indices into `RecipeDraft.ingredients` used in this step.
    public var ingredientIndices: [Int]
    /// ID of the `FrameCandidate` chosen as this step's photo.
    public var frameID: String?

    public init(
        text: String,
        startTime: Double? = nil,
        endTime: Double? = nil,
        timerSeconds: Int? = nil,
        ingredientIndices: [Int] = [],
        frameID: String? = nil
    ) {
        self.text = text
        self.startTime = startTime
        self.endTime = endTime
        self.timerSeconds = timerSeconds
        self.ingredientIndices = ingredientIndices
        self.frameID = frameID
    }

    enum CodingKeys: String, CodingKey {
        case text
        case startTime = "start_time"
        case endTime = "end_time"
        case timerSeconds = "timer_seconds"
        case ingredientIndices = "ingredient_indices"
        case frameID = "frame_id"
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        text = try c.decode(String.self, forKey: .text)
        startTime = try c.decodeIfPresent(Double.self, forKey: .startTime)
        endTime = try c.decodeIfPresent(Double.self, forKey: .endTime)
        timerSeconds = try c.decodeIfPresent(Int.self, forKey: .timerSeconds)
        ingredientIndices = try c.decodeIfPresent([Int].self, forKey: .ingredientIndices) ?? []
        frameID = try c.decodeIfPresent(String.self, forKey: .frameID)
    }
}

/// The structured recipe every writer (cloud, on-device, heuristic) returns.
/// This is also the JSON shape the backend returns (snake_case keys on the wire).
public struct RecipeDraft: Codable, Sendable, Equatable, Hashable {
    public var title: String
    public var summary: String?
    /// Number of servings the quantities are written for.
    public var servings: Int?
    public var prepMinutes: Int?
    public var cookMinutes: Int?
    public var totalMinutes: Int?
    public var ingredients: [IngredientDraft]
    public var steps: [StepDraft]
    public var tags: [String]
    /// Creator tips or notes worth keeping ("add noodle water if dry").
    public var notes: [String]
    /// ID of the `FrameCandidate` to use as the recipe's cover photo.
    public var heroFrameID: String?
    /// BCP-47 language of the recipe text, e.g. "en".
    public var language: String?

    public init(
        title: String,
        summary: String? = nil,
        servings: Int? = nil,
        prepMinutes: Int? = nil,
        cookMinutes: Int? = nil,
        totalMinutes: Int? = nil,
        ingredients: [IngredientDraft] = [],
        steps: [StepDraft] = [],
        tags: [String] = [],
        notes: [String] = [],
        heroFrameID: String? = nil,
        language: String? = nil
    ) {
        self.title = title
        self.summary = summary
        self.servings = servings
        self.prepMinutes = prepMinutes
        self.cookMinutes = cookMinutes
        self.totalMinutes = totalMinutes
        self.ingredients = ingredients
        self.steps = steps
        self.tags = tags
        self.notes = notes
        self.heroFrameID = heroFrameID
        self.language = language
    }

    enum CodingKeys: String, CodingKey {
        case title, summary, servings, ingredients, steps, tags, notes, language
        case prepMinutes = "prep_minutes"
        case cookMinutes = "cook_minutes"
        case totalMinutes = "total_minutes"
        case heroFrameID = "hero_frame_id"
    }

    /// Lenient decoding: missing arrays decode as empty.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = try c.decode(String.self, forKey: .title)
        summary = try c.decodeIfPresent(String.self, forKey: .summary)
        servings = try c.decodeIfPresent(Int.self, forKey: .servings)
        prepMinutes = try c.decodeIfPresent(Int.self, forKey: .prepMinutes)
        cookMinutes = try c.decodeIfPresent(Int.self, forKey: .cookMinutes)
        totalMinutes = try c.decodeIfPresent(Int.self, forKey: .totalMinutes)
        ingredients = try c.decodeIfPresent([IngredientDraft].self, forKey: .ingredients) ?? []
        steps = try c.decodeIfPresent([StepDraft].self, forKey: .steps) ?? []
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        notes = try c.decodeIfPresent([String].self, forKey: .notes) ?? []
        heroFrameID = try c.decodeIfPresent(String.self, forKey: .heroFrameID)
        language = try c.decodeIfPresent(String.self, forKey: .language)
    }
}
