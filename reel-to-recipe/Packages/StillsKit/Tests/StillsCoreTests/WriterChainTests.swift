import Foundation
import Testing
@testable import StillsCore

private struct FakeWriter: RecipeWriting {
    var kind: WriterKind
    var available = true
    var result: Result<RecipeDraft, RecipeWritingError>
    func isAvailable() async -> Bool { available }
    func write(_ input: ExtractionInput) async throws -> RecipeDraft { try result.get() }
}

@Suite struct WriterChainTests {
    let input = ExtractionInput(source: SourceInfo(caption: "x"))
    func draft(_ t: String) -> RecipeDraft { RecipeDraft(title: t) }

    @Test func firstSuccessWins() async throws {
        let chain = RecipeWriterChain(writers: [
            FakeWriter(kind: .cloud, result: .failure(.transient("net"))),
            FakeWriter(kind: .onDevice, available: false, result: .success(draft("skipped"))),
            FakeWriter(kind: .heuristic, result: .success(draft("ok"))),
        ])
        let r = try await chain.write(input)
        #expect(r.draft.title == "ok" && r.writer == .heuristic)
    }

    @Test func fallsThroughAllErrorKinds() async throws {
        let chain = RecipeWriterChain(writers: [
            FakeWriter(kind: .cloud, result: .failure(.unavailable("a"))),
            FakeWriter(kind: .cloud, result: .failure(.refused("b"))),
            FakeWriter(kind: .cloud, result: .failure(.invalidOutput("c"))),
            FakeWriter(kind: .onDevice, result: .success(draft("d"))),
        ])
        #expect(try await chain.write(input).writer == .onDevice)
    }

    @Test func noRecipeWinsOverLaterErrors() async {
        let chain = RecipeWriterChain(writers: [
            FakeWriter(kind: .cloud, result: .failure(.noRecipeFound)),
            FakeWriter(kind: .heuristic, result: .failure(.invalidOutput("z"))),
        ])
        await #expect(throws: RecipeWritingError.noRecipeFound) { try await chain.write(input) }
    }

    @Test func lastErrorWhenNoneSaidNoRecipe() async {
        let chain = RecipeWriterChain(writers: [
            FakeWriter(kind: .cloud, result: .failure(.transient("first"))),
            FakeWriter(kind: .heuristic, result: .failure(.refused("last"))),
        ])
        await #expect(throws: RecipeWritingError.refused("last")) { try await chain.write(input) }
    }

    @Test func noAvailableWriter() async {
        let chain = RecipeWriterChain(writers: [FakeWriter(kind: .cloud, available: false, result: .success(draft("x")))])
        await #expect(throws: RecipeWritingError.unavailable("No recipe writer is available")) { try await chain.write(input) }
        await #expect(throws: RecipeWritingError.unavailable("No recipe writer is available")) {
            try await RecipeWriterChain(writers: []).write(input)
        }
    }

    @Test func standardComposition() {
        let url = URL(string: "https://x.test")!
        let onDevice = FakeWriter(kind: .onDevice, result: .failure(.noRecipeFound))
        #expect(RecipeWriterChain.standard(preference: .automatic, backendURL: url, onDevice: onDevice).writers.map(\.kind) == [.cloud, .onDevice, .heuristic])
        #expect(RecipeWriterChain.standard(preference: .onDeviceOnly, backendURL: url, onDevice: onDevice).writers.map(\.kind) == [.onDevice, .heuristic])
        #expect(RecipeWriterChain.standard(preference: .automatic, backendURL: nil, onDevice: nil).writers.map(\.kind) == [.heuristic])
    }
}
