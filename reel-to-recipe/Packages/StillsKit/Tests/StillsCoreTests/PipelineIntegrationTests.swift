import Foundation
import Testing
@testable import StillsCore
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// End-to-end checks across modules that the unit tests cover separately: caption →
/// heuristic writer → post-processor (frames, timers, hero) → wire round trip → display.
@Suite struct PipelineIntegrationTests {
    private func caption() throws -> String {
        let url = try #require(Bundle.module.url(forResource: "caption_chili_oil_noodles", withExtension: "txt", subdirectory: "Fixtures"))
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// One candidate frame every 3 s of a 60 s video, sharper later in each 10 s block.
    private func candidates() -> [FrameCandidate] {
        stride(from: 0.0, through: 57.0, by: 3.0).map { t in
            let metrics = FrameMetrics(sharpness: 0.4 + (t.truncatingRemainder(dividingBy: 10) / 20),
                                       aesthetics: 0.6, textCoverage: 0, sceneIndex: Int(t / 10))
            return FrameCandidate(id: FrameCandidate.id(for: t), time: t, metrics: metrics,
                                  score: FrameSelector.score(metrics), fileName: FrameCandidate.id(for: t) + ".jpg")
        }
    }

    @Test func captionToFinishedRecipe() async throws {
        let input = ExtractionInput(source: SourceInfo(platform: .tiktok, caption: try caption()))
        let draft = try await HeuristicRecipeWriter().write(input)
        let frames = candidates()
        let finished = RecipePostProcessor.finalize(draft, candidates: frames)

        #expect(finished.title.localizedCaseInsensitiveContains("chili oil noodles"))
        #expect(finished.servings == 2)
        #expect(finished.ingredients.count >= 8)
        #expect(finished.steps.count == 4)
        // Timer read from "Boil the noodles for 4 minutes".
        #expect(finished.steps[0].timerSeconds == 240)
        // Every step gets a known frame, and the frames move forward through the video.
        let ids = Set(frames.map(\.id))
        let stepFrames = finished.steps.compactMap(\.frameID)
        #expect(stepFrames.count == finished.steps.count)
        #expect(stepFrames.allSatisfy { ids.contains($0) })
        let times = stepFrames.compactMap { id in frames.first { $0.id == id }?.time }
        #expect(times == times.sorted())
        #expect(finished.heroFrameID.map(ids.contains) == true)
        // Steps reference the ingredients they use.
        #expect(!finished.steps[1].ingredientIndices.isEmpty)
        // Generic hashtags are dropped from tags.
        #expect(!finished.tags.contains("fyp"))
        #expect(finished.tags.count <= 6)
    }

    @Test func finishedRecipeSurvivesTheWireAndFormats() async throws {
        let input = ExtractionInput(source: SourceInfo(platform: .tiktok, caption: try caption()))
        let finished = RecipePostProcessor.finalize(try await HeuristicRecipeWriter().write(input), candidates: candidates())
        let body = ExtractionResponseBody(recipe: finished, model: "heuristic")
        let decoded = try ExtractionWire.decoder.decode(ExtractionResponseBody.self, from: try ExtractionWire.encoder.encode(body))
        #expect(decoded.recipe == finished)

        let noodles = try #require(finished.ingredients.first { $0.name.contains("noodles") })
        #expect(QuantityFormatter.format(quantity: noodles.quantity, unit: noodles.unit) == "200 g")
        // Doubling the servings doubles the amount.
        #expect(QuantityFormatter.format(quantity: noodles.quantity, unit: noodles.unit, scale: 2) == "400 g")
        let vinegar = try #require(finished.ingredients.first { $0.name.contains("vinegar") })
        #expect(QuantityFormatter.format(quantity: vinegar.quantity, unit: vinegar.unit) == "1½ tbsp")
    }

    @Test func chainFallsBackToHeuristicWhenBackendIsDown() async throws {
        struct DownHTTP: HTTPClient {
            func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
                throw URLError(.notConnectedToInternet)
            }
        }
        let chain = RecipeWriterChain.standard(
            preference: .automatic,
            backendURL: URL(string: "https://example.invalid/functions/v1"),
            onDevice: nil,
            http: DownHTTP()
        )
        let (draft, writer) = try await chain.write(ExtractionInput(source: SourceInfo(caption: try caption())))
        #expect(writer == .heuristic)
        #expect(draft.steps.count == 4)
    }

    @Test func noRecipeAnywhereIsReported() async throws {
        let chain = RecipeWriterChain.standard(preference: .onDeviceOnly, backendURL: nil, onDevice: nil)
        await #expect(throws: RecipeWritingError.noRecipeFound) {
            _ = try await chain.write(ExtractionInput(source: SourceInfo(caption: "Best night ever with friends! #fyp")))
        }
    }
}
