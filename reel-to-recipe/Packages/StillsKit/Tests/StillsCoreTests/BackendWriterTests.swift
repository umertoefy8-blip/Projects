import Foundation
import Testing
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
@testable import StillsCore

final class BackendStubHTTP: HTTPClient, @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    let handler: @Sendable (URLRequest) throws -> (Data, Int)
    init(_ handler: @escaping @Sendable (URLRequest) throws -> (Data, Int)) { self.handler = handler }
    var requests: [URLRequest] { lock.withLock { _requests } }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { _requests.append(request) }
        let (data, status) = try handler(request)
        let resp = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (data, resp)
    }
}

struct TransportFailure: Error {}

@Suite struct BackendWriterTests {
    func fixture(_ name: String) throws -> Data {
        let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    func input() -> ExtractionInput {
        let cands = (0..<4).map {
            FrameCandidate(id: "f\($0)", time: Double($0), metrics: FrameMetrics(sharpness: 0.5, aesthetics: 0.5, textCoverage: 0),
                           score: Double($0) / 10, fileName: "f\($0).jpg")
        }
        let analysis = VideoAnalysis(duration: 30,
                                     transcript: [TranscriptSegment(start: 0, end: 1, text: "hi")],
                                     overlays: [TextOverlay(start: 0, end: 1, text: "eggs", coverage: 0.1)],
                                     candidates: cands, localeIdentifier: "en-US")
        return ExtractionInput(source: SourceInfo(platform: .tiktok, caption: "Noodles"),
                               analysis: analysis,
                               candidateImages: ["f0": Data([1]), "f1": Data([2]), "f3": Data([3])])
    }

    let base = URL(string: "https://example.test/functions/v1")!

    @Test func sendsExpectedRequest() async throws {
        let ok = try fixture("backend_success")
        let http = BackendStubHTTP { _ in (ok, 200) }
        let writer = BackendRecipeWriter(baseURL: base, http: http, clientToken: { "tok123" })
        let draft = try await writer.write(input())
        #expect(draft.title == "Chili oil noodles")
        #expect(draft.ingredients.count == 2)
        #expect(draft.steps.first?.timerSeconds == 240)

        let req = try #require(http.requests.first)
        #expect(req.url?.absoluteString == "https://example.test/functions/v1/extract-recipe")
        #expect(req.httpMethod == "POST")
        #expect(req.value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(req.value(forHTTPHeaderField: "Accept") == "application/json")
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer tok123")
        #expect(req.timeoutInterval == 120)
        let bodyData = try #require(req.httpBody)
        let json = try #require(try JSONSerialization.jsonObject(with: bodyData) as? [String: Any])
        #expect(json["locale_identifier"] as? String == "en-US")
        #expect(json["duration"] as? Double == 30)
        let frames = try #require(json["frames"] as? [[String: Any]])
        #expect(frames.map { $0["id"] as? String } == ["f0", "f1", "f3"])
        #expect(frames[0]["jpeg_base64"] as? String == Data([1]).base64EncodedString())
    }

    @Test func noAuthHeaderWithoutToken() async throws {
        let ok = try fixture("backend_success")
        let http = BackendStubHTTP { _ in (ok, 200) }
        _ = try await BackendRecipeWriter(baseURL: base, http: http).write(input())
        #expect(http.requests.first?.value(forHTTPHeaderField: "Authorization") == nil)
    }

    @Test func shortlistsWhenOverMaxFrames() {
        let w = BackendRecipeWriter(baseURL: base, maxFrames: 2)
        let body = w.makeRequestBody(for: input())
        #expect(body.frames.count == 2)
        #expect(body.frames[0].time < body.frames[1].time)
    }

    @Test func capsTranscript() {
        let segs = (0..<2000).map { TranscriptSegment(start: Double($0), end: Double($0) + 1, text: "some spoken words \($0)") }
        let capped = BackendRecipeWriter.capTranscript(segs, maxCharacters: 12_000)
        #expect(capped.count < segs.count)
        #expect(capped.first?.start == 0 && capped.last?.start == 1999)
        #expect(capped.reduce(0) { $0 + $1.text.count + 8 } <= 12_000)
    }

    func expectError(_ status: Int, _ body: Data, _ expected: RecipeWritingError) async {
        let http = BackendStubHTTP { _ in (body, status) }
        do {
            _ = try await BackendRecipeWriter(baseURL: base, http: http).write(input())
            Issue.record("expected \(expected)")
        } catch let e as RecipeWritingError {
            #expect(e == expected)
        } catch {
            Issue.record("unexpected \(error)")
        }
    }

    @Test func errorMapping() async throws {
        await expectError(422, try fixture("backend_no_recipe"), .noRecipeFound)
        await expectError(200, try fixture("backend_no_recipe"), .noRecipeFound)
        await expectError(400, try fixture("backend_refused"), .refused("Declined."))
        await expectError(429, try fixture("backend_rate_limited"), .transient("Slow down."))
        await expectError(401, try fixture("backend_unauthorized"), .unavailable("Bad token."))
        await expectError(502, Data("oops".utf8), .transient("The server returned status 502."))
        await expectError(404, Data("oops".utf8), .unavailable("The server returned status 404."))
        await expectError(200, Data("not json".utf8), .invalidOutput("The server's reply was not a valid recipe response."))
    }

    @Test func transportErrorIsTransient() async {
        let http = BackendStubHTTP { _ in throw TransportFailure() }
        do {
            _ = try await BackendRecipeWriter(baseURL: base, http: http).write(input())
            Issue.record("expected throw")
        } catch let e as RecipeWritingError {
            if case .transient = e {} else { Issue.record("wrong error \(e)") }
        } catch { Issue.record("unexpected \(error)") }
    }

    @Test func alwaysAvailable() async {
        #expect(await BackendRecipeWriter(baseURL: base).isAvailable())
    }
}
