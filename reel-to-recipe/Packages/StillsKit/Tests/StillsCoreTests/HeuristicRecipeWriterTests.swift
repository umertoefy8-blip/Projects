import Foundation
import Testing
@testable import StillsCore

@Suite("HeuristicRecipeWriter")
struct HeuristicRecipeWriterTests {
    static func fixture(_ name: String) throws -> String {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "txt", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    static func input(_ caption: String, overlays: [TextOverlay] = []) -> ExtractionInput {
        ExtractionInput(
            source: SourceInfo(platform: .tiktok, caption: caption),
            analysis: overlays.isEmpty ? nil : VideoAnalysis(duration: 30, overlays: overlays)
        )
    }

    let writer = HeuristicRecipeWriter()

    @Test func properties() async {
        #expect(writer.kind == .heuristic)
        #expect(await writer.isAvailable())
    }

    @Test func chiliOilNoodles() async throws {
        let r = try await writer.write(Self.input(Self.fixture("caption_chili_oil_noodles")))
        #expect(r.title == "Garlicky chili oil noodles ready in 15 minutes! Serves 2")
        #expect(r.servings == 2)
        #expect(r.totalMinutes == 15)
        #expect(r.ingredients.count == 9)
        #expect(r.ingredients[0].name == "wheat noodles")
        #expect(r.ingredients[0].quantity == 200)
        #expect(r.ingredients[1].note == "minced")
        #expect(r.ingredients[6].quantity == 1.5)
        #expect(r.ingredients.last?.name == "salt and pepper")
        #expect(r.steps.count == 4)
        #expect(r.steps[0].text == "Boil the noodles for 4 minutes, then drain well.")
        #expect(r.steps[0].timerSeconds == 240)
        #expect(r.steps[0].ingredientIndices == [0])
        #expect(r.steps[2].ingredientIndices.contains(7))  // oil
        #expect(r.steps[3].ingredientIndices.contains(3 + 1)) // soy sauce
        #expect(r.tags == ["chilioil", "noodles", "asianfood", "quickdinner", "garlic", "vegan"])
        #expect(r.ingredients.allSatisfy { $0.source == .caption })
    }

    @Test func titleStripsEmojiAndHashtags() async throws {
        let r = try await writer.write(Self.input("🍜 Spicy noodles 🔥 #noodles\nIngredients:\n- 200g noodles"))
        #expect(r.title == "Spicy noodles")
    }

    @Test func ingredientsOnly() async throws {
        let r = try await writer.write(Self.input(Self.fixture("caption_ingredients_only")))
        #expect(r.title == "Creamy tomato soup")
        #expect(r.ingredients.count == 7)
        #expect(r.steps.isEmpty)
        #expect(r.tags == ["soup", "tomato"])
        #expect(r.ingredients[0].unit == "kg")
        #expect(r.ingredients[5].quantityText == "a pinch")
        let oil = r.ingredients[6]
        #expect(oil.name == "olive oil"); #expect(oil.confidence == 0.6); #expect(oil.quantity == nil)
    }

    @Test func noRecipe() async throws {
        let caption = try Self.fixture("caption_no_recipe")
        await #expect(throws: RecipeWritingError.noRecipeFound) {
            _ = try await writer.write(Self.input(caption))
        }
    }

    @Test func emptyCaption() async {
        await #expect(throws: RecipeWritingError.noRecipeFound) {
            _ = try await writer.write(Self.input(""))
        }
    }

    @Test func metricUSAndRanges() async throws {
        let r = try await writer.write(Self.input(Self.fixture("caption_metric_us_ranges")))
        #expect(r.title == "Weeknight garlic butter pasta serves 4-6")
        #expect(r.servings == 4)
        #expect(r.ingredients.count == 8)
        #expect(r.ingredients[0].name == "spaghetti"); #expect(r.ingredients[0].unit == "g")
        #expect(r.ingredients[1].quantity == 2)
        #expect(r.ingredients[2].unit == "cup"); #expect(r.ingredients[2].name == "pasta water")
        #expect(r.ingredients[3].quantity == 1.5)
        #expect(r.ingredients[5].unit == "tsp"); #expect(r.ingredients[5].quantity == 0.5)
        #expect(r.ingredients[6].quantityText == "A handful")
        #expect(r.ingredients[7].unit == "lb")
        #expect(r.steps.count == 3)
        #expect(r.steps[0].timerSeconds == 600)
        #expect(r.steps[1].timerSeconds == 60)
        #expect(r.steps[2].timerSeconds == 1800)
        #expect(r.steps[1].ingredientIndices.contains(1)) // garlic
        #expect(r.steps[1].ingredientIndices.contains(4)) // butter
        #expect(r.tags == ["pasta", "garlicbutter", "dinner"])
    }

    @Test func numberedLinesOutsideSection() async throws {
        let caption = """
        Quick eggs
        2 eggs
        1) Crack the eggs into a hot pan
        Step 2: Cook until the whites are set
        3. Eat
        """
        let r = try await writer.write(Self.input(caption))
        #expect(r.ingredients.map(\.name) == ["eggs"])
        #expect(r.steps.map(\.text) == ["Crack the eggs into a hot pan", "Cook until the whites are set"])
        #expect(r.steps[0].ingredientIndices == [0])
    }

    @Test func groupHeadings() async throws {
        let caption = """
        Dumplings
        Ingredients
        For the filling:
        - 300g pork mince
        For the sauce:
        - 2 tbsp soy sauce
        """
        let r = try await writer.write(Self.input(caption))
        #expect(r.ingredients.map(\.group) == ["Filling", "Sauce"])
    }

    @Test func overlaysAddOnScreenIngredients() async throws {
        let overlays = [
            TextOverlay(start: 4.5, end: 6, text: "200g wheat noodles\n1 tbsp sesame oil", coverage: 0.1),
            TextOverlay(start: 9, end: 11, text: "Great with rice!", coverage: 0.05),
        ]
        let r = try await writer.write(Self.input("Easy lunch\n- 200g wheat noodles", overlays: overlays))
        #expect(r.ingredients.count == 2)
        #expect(r.ingredients[0].source == .caption)
        #expect(r.ingredients[1].name == "sesame oil")
        #expect(r.ingredients[1].source == .onScreen)
        #expect(r.ingredients[1].evidenceTime == 4.5)
    }

    @Test func overlaysOnlyRecipe() async throws {
        let overlays = [TextOverlay(start: 1, end: 3, text: "2 cups flour", coverage: 0.1)]
        let r = try await writer.write(Self.input("", overlays: overlays))
        #expect(r.ingredients.count == 1)
        #expect(r.title == "Untitled recipe")
    }

    @Test func tagsCapAndFilter() async throws {
        let tags = "#One #two #FYP #three #four #five #six #seven #eight #Recipe"
        let r = try await writer.write(Self.input("Soup\n- 1 onion\n" + tags))
        #expect(r.tags == ["one", "two", "three", "four", "five", "six"])
    }

    @Test(arguments: [
        ("Serves 4", 4), ("serves 4-6", 4), ("for 2 people", 2), ("Makes 12 cookies", 12), ("Servings: 3", 3),
    ])
    func servings(text: String, n: Int) async throws {
        let r = try await writer.write(Self.input("Dish \(text)\n- 1 egg"))
        #expect(r.servings == n)
    }

    @Test(arguments: [
        ("in 15 minutes", 15), ("15-minute pasta", 15), ("ready in 20 min", 20), ("in 1 hour", 60),
    ])
    func totalMinutes(text: String, n: Int) async throws {
        let r = try await writer.write(Self.input("Dish \(text)\n- 1 egg"))
        #expect(r.totalMinutes == n)
    }

    @Test func longTitleFallsBack() async throws {
        let long = String(repeating: "word ", count: 30)
        let r = try await writer.write(Self.input(long + "\n- 1 egg"))
        #expect(r.title == "Untitled recipe")
    }

    @Test func titleSkipsHashtagsAndHeadings() async throws {
        let r = try await writer.write(Self.input("#fyp #food\nIngredients:\n- 1 egg"))
        #expect(r.title == "Untitled recipe")
        let r2 = try await writer.write(Self.input("#fyp\nhttps://x.co/a\nMy omelette\n- 2 eggs"))
        #expect(r2.title == "My omelette")
    }

    @Test func stepsSectionKeepsShortLines() async throws {
        let r = try await writer.write(Self.input("Eggs\nIngredients\n2 eggs\nSteps\nBoil eggs 8 min\nPeel #fyp\nEat"))
        #expect(r.steps.map(\.text) == ["Boil eggs 8 min", "Peel", "Eat"])
        #expect(r.steps[0].timerSeconds == 480)
    }

    @Test func pluralIngredientMatching() async throws {
        let r = try await writer.write(Self.input("Salsa\nIngredients\n- 3 tomatoes\n- 1 onion\nMethod\nChop the tomato finely and add onions"))
        #expect(r.steps[0].ingredientIndices == [0, 1])
    }
}
