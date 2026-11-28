#if canImport(SwiftUI) && canImport(UIKit)
import Foundation
import SwiftData
import StillsCore
import StillsData

/// Sample recipes from the design canvas, for previews and UI tests.
public enum SampleData {
    private struct IngredientSpec {
        var quantity: Double?
        var unit: String?
        var name: String
        var note: String?
        var source: IngredientSource
        var confidence: Double
        var evidence: Double?

        init(
            _ quantity: Double?, _ unit: String?, _ name: String, note: String? = nil,
            source: IngredientSource = .caption, confidence: Double = 1, evidence: Double? = nil
        ) {
            self.quantity = quantity
            self.unit = unit
            self.name = name
            self.note = note
            self.source = source
            self.confidence = confidence
            self.evidence = evidence
        }
    }

    private struct StepSpec {
        var text: String
        var start: Double?
        var end: Double?
        var timer: Int?
        var uses: [Int]

        init(_ text: String, _ start: Double? = nil, _ end: Double? = nil, timer: Int? = nil, uses: [Int] = []) {
            self.text = text
            self.start = start
            self.end = end
            self.timer = timer
            self.uses = uses
        }
    }

    @MainActor
    public static func insert(into context: ModelContext) {
        let now = Date()

        add(
            to: context,
            title: "Crispy chili oil noodles",
            author: "@noodlenights_",
            platform: .tiktok,
            minutes: 15,
            servings: 2,
            tags: ["noodles", "spicy", "vegan"],
            notes: ["Creator tip at 0:47: add a splash of noodle water if it looks dry."],
            createdAt: now,
            needsReview: true,
            duration: 58,
            ingredients: [
                IngredientSpec(200, "g", "wheat noodles"),
                IngredientSpec(3, "clove", "garlic", note: "minced", source: .speech),
                IngredientSpec(2, nil, "spring onions", note: "whites and greens split", source: .onScreen),
                IngredientSpec(1, "tbsp", "chili flakes", source: .inferred, confidence: 0.4, evidence: 14),
                IngredientSpec(1, "tsp", "toasted sesame seeds"),
                IngredientSpec(3, "tbsp", "neutral oil"),
                IngredientSpec(2, "tbsp", "soy sauce", source: .speech),
                IngredientSpec(1, "tbsp", "black vinegar", source: .onScreen),
                IngredientSpec(1, "tsp", "sugar", source: .seen, confidence: 0.45, evidence: 33),
                IngredientSpec(1, "tsp", "sesame oil"),
            ],
            steps: [
                StepSpec("Boil the noodles for 3–4 minutes. Drain and rinse briefly under cold water.", 4, 11, timer: 240, uses: [0]),
                StepSpec("In a heatproof bowl, add the garlic, spring onion whites, chili flakes and sesame seeds.", 12, 20, uses: [1, 2, 3, 4]),
                StepSpec("Heat the oil until it just starts to smoke, then pour it over the bowl. It should sizzle hard.", 21, 32, uses: [5]),
                StepSpec("Stir in the soy sauce, black vinegar, sugar and sesame oil.", 33, 40, uses: [6, 7, 8, 9]),
                StepSpec("Add the noodles and toss until every strand is glossy.", 41, 51, uses: [0]),
                StepSpec("Top with the spring onion greens and serve straight away.", 52, 58, uses: [2]),
            ]
        )

        add(
            to: context,
            title: "Lemon garlic butter salmon",
            author: "@weeknightfish",
            platform: .instagram,
            minutes: 20,
            servings: 2,
            tags: ["dinner", "seafood", "quick"],
            notes: [],
            createdAt: now.addingTimeInterval(-86_400),
            needsReview: false,
            duration: 41,
            ingredients: [
                IngredientSpec(2, nil, "salmon fillets"),
                IngredientSpec(3, "tbsp", "butter"),
                IngredientSpec(4, "clove", "garlic", note: "minced"),
                IngredientSpec(1, nil, "lemon", note: "juiced and sliced"),
                IngredientSpec(1, "tbsp", "olive oil"),
                IngredientSpec(nil, nil, "salt and pepper"),
            ],
            steps: [
                StepSpec("Pat the salmon dry and season both sides with salt and pepper.", uses: [0, 5]),
                StepSpec("Sear the fillets in olive oil, skin side down, for 4 minutes.", timer: 240, uses: [0, 4]),
                StepSpec("Flip, add the butter and garlic, and baste for 2 minutes.", timer: 120, uses: [1, 2]),
                StepSpec("Squeeze over the lemon juice and add the lemon slices.", uses: [3]),
                StepSpec("Spoon the pan sauce over the salmon and serve.", uses: [1]),
            ]
        )

        add(
            to: context,
            title: "One-pan gnocchi, burst tomatoes",
            author: "@panfulofdinner",
            platform: .tiktok,
            minutes: 25,
            servings: 3,
            tags: ["dinner", "pasta", "one-pan"],
            notes: [],
            createdAt: now.addingTimeInterval(-2 * 86_400),
            needsReview: false,
            duration: 63,
            ingredients: [
                IngredientSpec(500, "g", "potato gnocchi"),
                IngredientSpec(300, "g", "cherry tomatoes"),
                IngredientSpec(3, "clove", "garlic", note: "sliced"),
                IngredientSpec(2, "tbsp", "olive oil"),
                IngredientSpec(1, "handful", "basil"),
                IngredientSpec(50, "g", "parmesan", note: "grated"),
            ],
            steps: [
                StepSpec("Heat the olive oil in a wide pan over medium-high heat.", uses: [3]),
                StepSpec("Add the gnocchi and fry until golden, about 5 minutes.", timer: 300, uses: [0]),
                StepSpec("Add the garlic and cook for 30 seconds.", timer: 30, uses: [2]),
                StepSpec("Add the tomatoes and let them blister and burst.", uses: [1]),
                StepSpec("Splash in a little water and stir to make a sauce.", uses: []),
                StepSpec("Tear in the basil.", uses: [4]),
                StepSpec("Top with parmesan and serve from the pan.", uses: [5]),
            ]
        )

        add(
            to: context,
            title: "Brown butter miso cookies",
            author: "@crumbclub",
            platform: .youtube,
            minutes: 45,
            servings: 12,
            tags: ["baking", "cookies", "sweet"],
            notes: ["Chill the dough for at least an hour for thicker cookies."],
            createdAt: now.addingTimeInterval(-3 * 86_400),
            needsReview: false,
            duration: 88,
            ingredients: [
                IngredientSpec(170, "g", "butter"),
                IngredientSpec(2, "tbsp", "white miso"),
                IngredientSpec(200, "g", "brown sugar"),
                IngredientSpec(1, nil, "egg"),
                IngredientSpec(250, "g", "plain flour"),
                IngredientSpec(1, "tsp", "baking soda"),
                IngredientSpec(150, "g", "chocolate chunks"),
            ],
            steps: [
                StepSpec("Brown the butter in a saucepan, then let it cool.", uses: [0]),
                StepSpec("Whisk in the miso and brown sugar.", uses: [1, 2]),
                StepSpec("Beat in the egg.", uses: [3]),
                StepSpec("Fold in the flour and baking soda.", uses: [4, 5]),
                StepSpec("Stir through the chocolate chunks.", uses: [6]),
                StepSpec("Chill the dough for one hour.", timer: 3600, uses: []),
                StepSpec("Scoop onto a lined tray.", uses: []),
                StepSpec("Bake at 180 °C for 11 minutes.", timer: 660, uses: []),
            ]
        )

        // An import in progress.
        let placeholder = Recipe(title: "Sheet-pan chicken shawarma", status: .importing)
        placeholder.platform = .tiktok
        placeholder.authorName = "@sheetpansunday"
        placeholder.createdAt = now.addingTimeInterval(-60)
        context.insert(placeholder)

        let job = ImportJob()
        job.recipeID = placeholder.id
        job.stage = .pickingFrames
        job.progress = 0.72
        job.detail = "Comparing 120 frames for sharpness and framing"
        job.stageDetails = [
            ImportStage.gettingVideo.rawValue: "From Photos · 0:58, 1080p",
            ImportStage.readingCaption.rawValue: "10 ingredients listed",
            ImportStage.transcribing.rawValue: "212 words transcribed with timings",
            ImportStage.readingText.rawValue: "14 text overlays found",
        ]
        context.insert(job)

        try? context.save()
    }

    @MainActor
    private static func add(
        to context: ModelContext,
        title: String,
        author: String,
        platform: Platform,
        minutes: Int,
        servings: Int,
        tags: [String],
        notes: [String],
        createdAt: Date,
        needsReview: Bool,
        duration: Double,
        ingredients: [IngredientSpec],
        steps: [StepSpec]
    ) {
        let recipe = Recipe(title: title, status: .ready)
        recipe.servings = servings
        recipe.totalMinutes = minutes
        recipe.tags = tags
        recipe.notes = notes
        recipe.createdAt = createdAt
        recipe.updatedAt = createdAt
        recipe.needsReview = needsReview
        recipe.platform = platform
        recipe.authorName = author
        recipe.videoDuration = duration
        let handle = author.hasPrefix("@") ? String(author.dropFirst()) : author
        switch platform {
        case .tiktok:
            recipe.sourceURLString = "https://www.tiktok.com/@\(handle)/video/7300000000000000000"
        case .instagram:
            recipe.sourceURLString = "https://www.instagram.com/reel/\(handle)/"
        case .youtube:
            recipe.sourceURLString = "https://www.youtube.com/shorts/\(handle)"
        default:
            break
        }
        context.insert(recipe)

        for (i, spec) in ingredients.enumerated() {
            let ing = Ingredient(order: i, name: spec.name)
            ing.quantity = spec.quantity
            ing.unit = spec.unit
            ing.note = spec.note
            ing.source = spec.source
            ing.confidence = spec.confidence
            ing.evidenceTime = spec.evidence
            context.insert(ing)
            ing.recipe = recipe
        }

        for (i, spec) in steps.enumerated() {
            let step = RecipeStep(order: i, text: spec.text)
            step.startTime = spec.start
            step.endTime = spec.end
            step.photoTime = spec.start
            step.timerSeconds = spec.timer
            step.ingredientOrders = spec.uses
            context.insert(step)
            step.recipe = recipe
        }
    }
}
#endif
