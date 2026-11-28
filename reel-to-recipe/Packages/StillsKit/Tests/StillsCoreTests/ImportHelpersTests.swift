import Foundation
import Testing
@testable import StillsCore

@Suite struct ImportHelpersTests {
    @Test func progressIsMonotonicAndBounded() {
        for hasVideo in [true, false] {
            var last = -1.0
            let stages: [ImportStage] = [.readingCaption, .gettingVideo, .transcribing, .readingText, .pickingFrames, .writing, .finishing]
            for s in stages {
                for f in [0.0, 0.5, 1.0] {
                    let p = ImportPlanner.overallProgress(stage: s, fraction: f, hasVideo: hasVideo)
                    #expect(p >= last - 1e-9 && p <= 1)
                    last = p
                }
            }
            #expect(abs(last - 1) < 1e-9)
            #expect(ImportPlanner.overallProgress(stage: .done, fraction: 0, hasVideo: hasVideo) == 1)
            #expect(ImportPlanner.overallProgress(stage: .queued, fraction: 1, hasVideo: hasVideo) == 0)
        }
    }

    @Test func weightsSumToOne() {
        for v in [true, false] {
            #expect(abs(ImportPlanner.weights(hasVideo: v).map(\.1).reduce(0, +) - 1) < 1e-9)
        }
    }

    @Test func detailStrings() {
        let a = VideoAnalysis(
            duration: 30,
            transcript: [TranscriptSegment(start: 0, end: 1, text: "mix the flour and water")],
            overlays: [TextOverlay(start: 0, end: 1, text: "2 cups", coverage: 0.1)],
            candidates: []
        )
        #expect(ImportPlanner.transcribedDetail(a) == "5 words transcribed")
        #expect(ImportPlanner.overlaysDetail(a) == "1 text overlay found")
        #expect(ImportPlanner.framesDetail(a) == "No frames picked")
        #expect(ImportPlanner.transcribedDetail(VideoAnalysis(duration: 1)) == "No speech found")
    }

    @Test func titles() {
        #expect(ImportPlanner.titleFromCaption("Creamy garlic pasta #pasta\nIngredients:") == "Creamy garlic pasta")
        #expect(ImportPlanner.titleFromCaption("#fyp #food\nBest brownies https://x.co/a") == "Best brownies")
        #expect(ImportPlanner.titleFromCaption("   ") == nil)
        let long = String(repeating: "delicious ", count: 12)
        #expect((ImportPlanner.titleFromCaption(long) ?? "").count <= 61)
        #expect(ImportPlanner.placeholderTitle(caption: nil, url: URL(string: "https://www.tiktok.com/@a/video/1")) == "tiktok.com")
        #expect(ImportPlanner.placeholderTitle(caption: nil, url: nil) == "New recipe")
        #expect(ImportPlanner.captionText(fromShared: "Yummy soup https://vm.tiktok.com/x/") == "Yummy soup")
    }

    @Test func localeHints() {
        #expect(ImportPlanner.localeHint(languageCode: "en", deviceLanguageCode: "en") == nil)
        #expect(ImportPlanner.localeHint(languageCode: "en", deviceLanguageCode: nil) == nil)
        #expect(ImportPlanner.localeHint(languageCode: "es", deviceLanguageCode: "en") == "es")
        #expect(ImportPlanner.localeHint(languageCode: "und", deviceLanguageCode: "en") == nil)
        #expect(ImportPlanner.localeHint(languageCode: nil, deviceLanguageCode: "en") == nil)
    }

    @Test func errorsAndResume() {
        #expect(ImportPlanner.friendlyMessage(for: RecipeWritingError.noRecipeFound) == ImportPlanner.noRecipeMessage)
        let p = ImportPlanner.resumePlan(hasSource: true, hasVideoFile: true, hasAnalysis: false, hasDraft: true)
        #expect(p.skipSource && p.skipVideo && !p.skipAnalysis && !p.skipWriting)
        let q = ImportPlanner.resumePlan(hasSource: true, hasVideoFile: false, hasAnalysis: false, hasDraft: true)
        #expect(q.skipWriting && !q.skipVideo)
    }

    @Test func draftCheckpointRoundTrips() throws {
        let c = DraftCheckpoint(draft: RecipeDraft(title: "T", ingredients: [IngredientDraft(name: "salt")]), writer: .heuristic)
        let back = try JSONDecoder().decode(DraftCheckpoint.self, from: JSONEncoder().encode(c))
        #expect(back == c)
    }
}
