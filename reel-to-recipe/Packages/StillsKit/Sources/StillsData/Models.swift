#if canImport(SwiftData)
import Foundation
import SwiftData
import StillsCore

/// Lifecycle of a recipe row: a placeholder card exists while its import runs.
public enum RecipeStatus: String, Codable, Sendable, CaseIterable {
    case importing
    case ready
    case failed
}

// All models follow CloudKit's rules (every property optional or defaulted, optional
// relationships with inverses, no unique constraints) so iCloud sync can be switched on later.

@Model
public final class Recipe {
    public var id: UUID = UUID()
    public var title: String = ""
    public var summary: String?
    /// Servings the stored quantities are written for.
    public var servings: Int = 2
    public var prepMinutes: Int?
    public var cookMinutes: Int?
    public var totalMinutes: Int?
    public var tags: [String] = []
    public var notes: [String] = []
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var isFavorite: Bool = false
    public var statusRaw: String = RecipeStatus.importing.rawValue
    /// `WriterKind.rawValue` of the engine that wrote it.
    public var writerRaw: String?
    /// True until the person has been through Check-the-recipe.
    public var needsReview: Bool = true

    // Source
    public var platformRaw: String = Platform.other.rawValue
    public var sourceURLString: String?
    public var authorName: String?
    public var caption: String?
    public var thumbnailURLString: String?

    // Video (for "watch this step" and the frame picker)
    /// `PHAsset.localIdentifier` when the video came from Photos.
    public var videoLocalIdentifier: String?
    /// File name inside `FrameLibrary.videosDirectory` when the video was copied in.
    public var videoFileName: String?
    public var videoDuration: Double?

    /// Cover photo, ≈1080 px JPEG.
    @Attribute(.externalStorage) public var heroImageData: Data?
    /// Small cover for the library grid, ≈400 px JPEG.
    @Attribute(.externalStorage) public var thumbnailData: Data?
    public var heroTime: Double?

    @Relationship(deleteRule: .cascade, inverse: \Ingredient.recipe)
    public var ingredients: [Ingredient]? = []

    @Relationship(deleteRule: .cascade, inverse: \RecipeStep.recipe)
    public var steps: [RecipeStep]? = []

    @Relationship(inverse: \RecipeCollection.recipes)
    public var collections: [RecipeCollection]? = []

    public init(title: String = "", status: RecipeStatus = .importing) {
        self.title = title
        self.statusRaw = status.rawValue
    }

    public var status: RecipeStatus {
        get { RecipeStatus(rawValue: statusRaw) ?? .ready }
        set { statusRaw = newValue.rawValue }
    }

    public var platform: Platform {
        get { Platform(rawValue: platformRaw) ?? .other }
        set { platformRaw = newValue.rawValue }
    }

    public var writer: WriterKind? {
        get { writerRaw.flatMap(WriterKind.init(rawValue:)) }
        set { writerRaw = newValue?.rawValue }
    }

    public var sourceURL: URL? { sourceURLString.flatMap(URL.init(string:)) }

    public var sortedIngredients: [Ingredient] {
        (ingredients ?? []).sorted { $0.order < $1.order }
    }

    public var sortedSteps: [RecipeStep] {
        (steps ?? []).sorted { $0.order < $1.order }
    }

    /// Ingredients still waiting for the person to confirm them.
    public var ingredientsNeedingReview: [Ingredient] {
        sortedIngredients.filter { $0.needsReview && !$0.isConfirmed }
    }

    public var hasVideo: Bool { videoLocalIdentifier != nil || videoFileName != nil }
}

@Model
public final class Ingredient {
    public var order: Int = 0
    /// Amount for `recipe.servings`.
    public var quantity: Double?
    public var quantityText: String?
    public var unit: String?
    public var name: String = ""
    public var note: String?
    public var group: String?
    public var sourceRaw: String = IngredientSource.caption.rawValue
    public var confidence: Double = 1
    public var evidenceTime: Double?
    /// Set when the person taps "Looks right" or edits the line.
    public var isConfirmed: Bool = false
    public var recipe: Recipe?

    public init(order: Int = 0, name: String = "") {
        self.order = order
        self.name = name
    }

    public var source: IngredientSource {
        get { IngredientSource(rawValue: sourceRaw) ?? .caption }
        set { sourceRaw = newValue.rawValue }
    }

    public var needsReview: Bool {
        source == .inferred || source == .seen || confidence < 0.6
    }
}

@Model
public final class RecipeStep {
    public var order: Int = 0
    public var text: String = ""
    public var startTime: Double?
    public var endTime: Double?
    public var timerSeconds: Int?
    /// Orders (`Ingredient.order`) of the ingredients this step uses.
    public var ingredientOrders: [Int] = []
    /// Video time of the chosen photo.
    public var photoTime: Double?
    /// Step photo, ≈1080 px JPEG.
    @Attribute(.externalStorage) public var photoData: Data?
    public var recipe: Recipe?

    public init(order: Int = 0, text: String = "") {
        self.order = order
        self.text = text
    }
}

@Model
public final class RecipeCollection {
    public var name: String = ""
    public var createdAt: Date = Date()
    public var recipes: [Recipe]? = []

    public init(name: String = "") {
        self.name = name
    }
}

/// Progress of one import. Local only; never synced.
@Model
public final class ImportJob {
    public var id: UUID = UUID()
    public var createdAt: Date = Date()
    public var updatedAt: Date = Date()
    public var stageRaw: String = ImportStage.queued.rawValue
    /// 0...1 overall progress.
    public var progress: Double = 0
    /// One-line detail for the current stage ("212 words transcribed").
    public var detail: String?
    public var errorMessage: String?
    public var sourceURLString: String?
    public var sharedText: String?
    /// File name of the job's video inside its work directory, once known.
    public var videoFileName: String?
    public var videoLocalIdentifier: String?
    /// Folder name under `FrameLibrary.jobsDirectory` holding checkpoints and frames.
    public var workDirectoryName: String = ""
    /// The placeholder `Recipe.id` this job fills in.
    public var recipeID: UUID?
    public var attachNextSavedVideo: Bool = false
    public var collectionName: String?
    /// Short per-stage results shown under each stage title, keyed by `ImportStage.rawValue`.
    public var stageDetails: [String: String] = [:]

    public init() {}

    public var stage: ImportStage {
        get { ImportStage(rawValue: stageRaw) ?? .queued }
        set { stageRaw = newValue.rawValue }
    }

    public var isFinished: Bool { stage == .done || stage == .failed }
}

/// The schema and container used by the app, the previews and the tests.
public enum StillsSchema {
    public static let models: [any PersistentModel.Type] = [
        Recipe.self, Ingredient.self, RecipeStep.self, RecipeCollection.self, ImportJob.self,
    ]

    /// The app's on-disk container. iCloud sync is off in v1.
    public static func makeContainer(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(models)
        let config = ModelConfiguration(
            "Stills",
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [config])
    }
}
#endif
