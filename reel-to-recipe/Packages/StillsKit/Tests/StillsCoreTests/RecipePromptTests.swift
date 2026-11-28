import Foundation
import Testing
@testable import StillsCore

@Suite struct RecipePromptTests {
    @Test func timestamps() {
        #expect(RecipePrompt.timestamp(0) == "0:00")
        #expect(RecipePrompt.timestamp(65.9) == "1:05")
        #expect(RecipePrompt.timestamp(3725) == "62:05")
        #expect(RecipePrompt.timestamp(-3) == "0:00")
    }

    @Test func transcriptLines() {
        let segs = [TranscriptSegment(start: 1, end: 2, text: "Hello"), TranscriptSegment(start: 70, end: 72, text: "Bye")]
        #expect(RecipePrompt.transcriptText(segs, maxCharacters: 1000) == "[0:01] Hello\n[1:10] Bye")
    }

    @Test func transcriptDropsMiddleWhenOverBudget() {
        let segs = (0..<100).map { TranscriptSegment(start: Double($0), end: Double($0) + 1, text: "line number \($0)") }
        let out = RecipePrompt.transcriptText(segs, maxCharacters: 300)
        #expect(out.count <= 300)
        #expect(out.contains("[…]"))
        #expect(out.hasPrefix("[0:00] line number 0"))
        #expect(out.hasSuffix("line number 99"))
        #expect(!out.contains("line number 50"))
    }

    @Test func overlayTextAndInstructions() {
        let o = [TextOverlay(start: 3, end: 6, text: "2 eggs", coverage: 0.1)]
        #expect(RecipePrompt.overlayText(o, maxCharacters: 100) == "[0:03–0:06] 2 eggs")
        for word in ["caption", "speech", "on_screen", "seen", "inferred", "quantity_text", "tbsp"] {
            #expect(RecipePrompt.instructions.contains(word))
        }
    }
}
