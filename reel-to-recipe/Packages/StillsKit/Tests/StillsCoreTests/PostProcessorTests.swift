import Foundation
import Testing
@testable import StillsCore

@Suite struct PostProcessorTests {
    func frame(_ t: Double, score: Double) -> FrameCandidate {
        FrameCandidate(id: FrameCandidate.id(for: t), time: t,
                       metrics: FrameMetrics(sharpness: 0.5, aesthetics: 0.5, textCoverage: 0),
                       score: score, fileName: "x.jpg")
    }

    @Test func cleansTextAndIndices() {
        let draft = RecipeDraft(
            title: "  ",
            prepMinutes: 5, cookMinutes: 10,
            ingredients: [
                IngredientDraft(name: "  soy   sauce ", confidence: 3),
                IngredientDraft(name: "   "),
                IngredientDraft(name: "noodles", confidence: -1),
            ],
            steps: [
                StepDraft(text: "  Mix   it ", ingredientIndices: [2, 0, 0, 1, 7, -1]),
                StepDraft(text: "   "),
            ],
            tags: ["Quick", "quick", " Dinner ", "a", "b", "c", "d", "e"]
        )
        let out = RecipePostProcessor.finalize(draft, candidates: [])
        #expect(out.title == "Untitled recipe")
        #expect(out.servings == 2)
        #expect(out.totalMinutes == 15)
        #expect(out.ingredients.map(\.name) == ["soy sauce", "noodles"])
        #expect(out.ingredients.map(\.confidence) == [1, 0])
        #expect(out.steps.count == 1)
        #expect(out.steps[0].text == "Mix it")
        #expect(out.steps[0].ingredientIndices == [0, 1])
        #expect(out.tags == ["quick", "dinner", "a", "b", "c", "d"])
        #expect(out.steps[0].frameID == nil && out.heroFrameID == nil)
    }

    @Test func keepsValidFramesAndFixesInvalid() {
        let cands = [frame(1, score: 0.4), frame(5, score: 0.9), frame(9, score: 0.6)]
        let draft = RecipeDraft(title: "T", servings: 4, steps: [
            StepDraft(text: "A", startTime: 0, endTime: 2, frameID: "f00090"),
            StepDraft(text: "B", startTime: 4, endTime: 6, frameID: "nope"),
            StepDraft(text: "C", startTime: 8, endTime: 10),
        ], heroFrameID: "bad")
        let out = RecipePostProcessor.finalize(draft, candidates: cands)
        #expect(out.servings == 4)
        #expect(out.steps[0].frameID == "f00090")
        #expect(out.steps[1].frameID == "f00050")
        #expect(out.steps[2].frameID == "f00090")
        #expect(out.heroFrameID == "f00090")   // last step's frame score 0.6 >= 0.5
    }

    @Test func untimedStepsSpreadAcrossRangeAndAvoidRepeats() {
        let cands = [frame(0, score: 0.9), frame(2, score: 0.2), frame(10, score: 0.8)]
        let draft = RecipeDraft(title: "T", steps: [StepDraft(text: "A"), StepDraft(text: "B"), StepDraft(text: "C")])
        let out = RecipePostProcessor.finalize(draft, candidates: cands)
        #expect(out.steps.allSatisfy { $0.frameID != nil })
        #expect(out.steps[0].frameID == "f00000")
        // Window 3.33–6.67 holds nothing, nearest is f00020 (1.33 away) vs f00100 (3.33 away).
        #expect(out.steps[1].frameID == "f00020")
        #expect(out.steps[2].frameID == "f00100")
    }

    @Test func heroFallsBackToBestScoreWhenLastStepFrameWeak() {
        let cands = [frame(1, score: 0.3), frame(5, score: 0.9)]
        let draft = RecipeDraft(title: "T", steps: [StepDraft(text: "A", startTime: 0, endTime: 2)])
        let out = RecipePostProcessor.finalize(draft, candidates: cands)
        #expect(out.steps[0].frameID == "f00010")
        #expect(out.heroFrameID == "f00050")
    }
}
