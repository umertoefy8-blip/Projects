import Foundation
import Testing
@testable import StillsCore

@Suite struct ModelCodingTests {
    @Test func recipeDraftRoundTripsWithSnakeCaseKeys() throws {
        let draft = RecipeDraft(
            title: "Crispy chili oil noodles",
            servings: 2,
            totalMinutes: 15,
            ingredients: [
                IngredientDraft(quantity: 200, unit: "g", name: "wheat noodles", source: .caption, confidence: 0.95),
                IngredientDraft(quantity: 1, quantityText: "a big spoonful", unit: "tbsp", name: "chili flakes",
                                source: .inferred, confidence: 0.4, evidenceTime: 14),
            ],
            steps: [StepDraft(text: "Boil the noodles.", startTime: 4, endTime: 11, timerSeconds: 240,
                              ingredientIndices: [0], frameID: "f00060")],
            heroFrameID: "f00520"
        )
        let data = try ExtractionWire.encoder.encode(draft)
        let json = try #require(String(data: data, encoding: .utf8))
        #expect(json.contains("\"hero_frame_id\""))
        #expect(json.contains("\"timer_seconds\""))
        #expect(json.contains("\"quantity_text\""))
        #expect(json.contains("\"on_screen\"") == false)
        let decoded = try ExtractionWire.decoder.decode(RecipeDraft.self, from: data)
        #expect(decoded == draft)
    }

    @Test func lenientDecodingFillsDefaults() throws {
        let json = #"{"title":"Toast","ingredients":[{"name":"bread"}],"steps":[{"text":"Toast it."}]}"#
        let draft = try ExtractionWire.decoder.decode(RecipeDraft.self, from: Data(json.utf8))
        #expect(draft.tags.isEmpty)
        #expect(draft.ingredients[0].source == .inferred)
        #expect(draft.ingredients[0].confidence == 0.5)
        #expect(draft.ingredients[0].needsReview)
        #expect(draft.steps[0].ingredientIndices.isEmpty)
    }

    @Test func frameIDFormat() {
        #expect(FrameCandidate.id(for: 12.5) == "f00125")
        #expect(FrameCandidate.id(for: 0) == "f00000")
    }
}
