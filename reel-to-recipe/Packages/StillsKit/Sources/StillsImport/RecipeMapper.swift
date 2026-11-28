#if canImport(SwiftData)
import Foundation
import SwiftData
import StillsCore
import StillsData

/// Plain image results of the finishing stage, ready to be stored on the models.
struct FinishedImages: Sendable {
    /// Step photo JPEG data keyed by `FrameCandidate.id`.
    var stillsByFrameID: [String: Data] = [:]
    /// Video time keyed by `FrameCandidate.id`.
    var timeByFrameID: [String: Double] = [:]
    var heroData: Data?
    var heroTime: Double?
    var thumbnailData: Data?
}

/// Maps a finished `RecipeDraft` into SwiftData models. Main actor only.
@MainActor
enum RecipeMapper {
    static func apply(
        draft: RecipeDraft,
        writer: WriterKind,
        source: SourceInfo,
        images: FinishedImages,
        videoDuration: Double?,
        collectionName: String?,
        to recipe: Recipe,
        in context: ModelContext
    ) {
        let title = draft.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { recipe.title = title }
        recipe.summary = draft.summary
        recipe.servings = max(draft.servings ?? 2, 1)
        recipe.prepMinutes = draft.prepMinutes
        recipe.cookMinutes = draft.cookMinutes
        recipe.totalMinutes = draft.totalMinutes
        recipe.tags = draft.tags
        recipe.notes = draft.notes
        recipe.writer = writer

        recipe.platform = source.platform
        recipe.sourceURLString = source.url?.absoluteString ?? recipe.sourceURLString
        recipe.authorName = source.authorName
        recipe.caption = source.caption
        recipe.thumbnailURLString = source.thumbnailURL?.absoluteString
        if let videoDuration { recipe.videoDuration = videoDuration }

        // Start clean in case a previous attempt left rows behind.
        for old in recipe.ingredients ?? [] { context.delete(old) }
        for old in recipe.steps ?? [] { context.delete(old) }

        var ingredients: [Ingredient] = []
        for (index, d) in draft.ingredients.enumerated() {
            let ingredient = Ingredient(order: index, name: d.name)
            ingredient.quantity = d.quantity
            ingredient.quantityText = d.quantityText
            ingredient.unit = d.unit
            ingredient.note = d.note
            ingredient.group = d.group
            ingredient.source = d.source
            ingredient.confidence = d.confidence
            ingredient.evidenceTime = d.evidenceTime
            context.insert(ingredient)
            ingredient.recipe = recipe
            ingredients.append(ingredient)
        }

        for (index, d) in draft.steps.enumerated() {
            let step = RecipeStep(order: index, text: d.text)
            step.startTime = d.startTime
            step.endTime = d.endTime
            step.timerSeconds = d.timerSeconds
            step.ingredientOrders = d.ingredientIndices.filter { $0 >= 0 && $0 < draft.ingredients.count }
            if let frameID = d.frameID {
                step.photoData = images.stillsByFrameID[frameID]
                step.photoTime = images.timeByFrameID[frameID]
            }
            context.insert(step)
            step.recipe = recipe
        }

        recipe.needsReview = draft.ingredients.contains { $0.needsReview }
        if let hero = images.heroData {
            recipe.heroImageData = hero
            recipe.heroTime = images.heroTime
        }
        if let thumb = images.thumbnailData { recipe.thumbnailData = thumb }
        recipe.status = .ready
        recipe.updatedAt = Date()

        if let name = collectionName?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
            let collection = findOrCreateCollection(named: name, in: context)
            if !(recipe.collections ?? []).contains(where: { $0 === collection }) {
                recipe.collections = (recipe.collections ?? []) + [collection]
            }
        }
    }

    static func findOrCreateCollection(named name: String, in context: ModelContext) -> RecipeCollection {
        var descriptor = FetchDescriptor<RecipeCollection>(predicate: #Predicate { $0.name == name })
        descriptor.fetchLimit = 1
        if let existing = try? context.fetch(descriptor).first { return existing }
        let collection = RecipeCollection(name: name)
        context.insert(collection)
        return collection
    }
}
#endif
