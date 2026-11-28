import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif
import Testing
@testable import StillsCore

private func fixture(_ name: String) throws -> Data {
    let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"))
    return try Data(contentsOf: url)
}

private final class Recorder: @unchecked Sendable {
    private let lock = NSLock()
    private var _requests: [URLRequest] = []
    var requests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return _requests }
    func add(_ r: URLRequest) { lock.lock(); _requests.append(r); lock.unlock() }
}

private struct StubHTTP: HTTPClient {
    var status = 200
    var body = Data()
    var finalURL: URL?
    var fail = false
    let recorder = Recorder()
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        recorder.add(request)
        if fail { throw URLError(.notConnectedToInternet) }
        let response = HTTPURLResponse(url: finalURL ?? request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (body, response)
    }
}

@Suite("URLExtractor")
struct IngestionURLExtractorTests {
    @Test func findsURLInText() {
        let url = URLExtractor.firstURL(in: "Best pasta ever! https://www.tiktok.com/@a/video/123?x=1 #yum")
        #expect(url?.absoluteString == "https://www.tiktok.com/@a/video/123?x=1")
    }
    @Test func trimsTrailingPunctuation() {
        #expect(URLExtractor.firstURL(in: "(see https://youtu.be/abc123).")?.absoluteString == "https://youtu.be/abc123")
        #expect(URLExtractor.firstURL(in: "\"https://example.com/a\"")?.absoluteString == "https://example.com/a")
        #expect(URLExtractor.firstURL(in: "look: https://example.com/a, ok")?.absoluteString == "https://example.com/a")
    }
    @Test func addsSchemeToBareHosts() {
        #expect(URLExtractor.firstURL(in: "go to www.example.com/recipe now")?.absoluteString == "https://www.example.com/recipe")
        #expect(URLExtractor.firstURL(in: "tiktok.com/@a/video/1")?.absoluteString == "https://tiktok.com/@a/video/1")
    }
    @Test func rejectsNonHTTPAndEmpty() {
        #expect(URLExtractor.firstURL(in: "ftp://example.com/x") == nil)
        #expect(URLExtractor.firstURL(in: "no links here") == nil)
        #expect(URLExtractor.firstURL(in: "mail me@example.com") == nil)
        #expect(URLExtractor.firstURL(in: "") == nil)
    }
    @Test func firstOfMany() {
        #expect(URLExtractor.firstURL(in: "http://a.com/1 https://b.com/2")?.absoluteString == "http://a.com/1")
    }
}

@Suite("Platform.detect")
struct IngestionPlatformTests {
    @Test(arguments: [
        ("https://www.tiktok.com/@a/video/1", Platform.tiktok),
        ("https://vm.tiktok.com/ZM123/", .tiktok),
        ("https://vt.tiktok.com/ZS1/", .tiktok),
        ("https://m.tiktok.com/v/1", .tiktok),
        ("https://www.instagram.com/reel/abc/", .instagram),
        ("https://instagr.am/p/abc", .instagram),
        ("https://youtu.be/abc", .youtube),
        ("https://m.youtube.com/shorts/abc", .youtube),
        ("https://music.youtube.com/watch?v=a", .youtube),
        ("https://www.facebook.com/reel/1", .facebook),
        ("https://fb.watch/abc/", .facebook),
        ("https://fb.com/x", .facebook),
        ("https://www.pinterest.com/pin/1", .pinterest),
        ("https://www.pinterest.co.uk/pin/1", .pinterest),
        ("https://pin.it/abc", .pinterest),
        ("https://example.com/", .other),
        ("https://nottiktok.com/", .other),
    ])
    func detects(_ string: String, _ expected: Platform) throws {
        #expect(Platform.detect(from: try #require(URL(string: string))) == expected)
    }
}

@Suite("LinkResolver")
struct IngestionLinkResolverTests {
    @Test func youtuBeNoNetwork() async throws {
        let http = StubHTTP(fail: true)
        let out = await LinkResolver(http: http).resolve(try #require(URL(string: "https://youtu.be/abc123?si=xyz")))
        #expect(out.absoluteString == "https://www.youtube.com/watch?v=abc123")
        #expect(http.recorder.requests.isEmpty)
    }
    @Test func youtuBeKeepsTime() async throws {
        let out = await LinkResolver(http: StubHTTP()).resolve(try #require(URL(string: "https://youtu.be/abc123?t=42&si=x")))
        #expect(out.absoluteString == "https://www.youtube.com/watch?v=abc123&t=42")
    }
    @Test func shortsKept() async throws {
        let u = try #require(URL(string: "https://www.youtube.com/shorts/abc123?feature=share"))
        let http = StubHTTP()
        let out = await LinkResolver(http: http).resolve(u)
        #expect(out.absoluteString == "https://www.youtube.com/shorts/abc123")
        #expect(http.recorder.requests.isEmpty)
    }
    @Test func tiktokShortLinkFollowsRedirect() async throws {
        let final = try #require(URL(string: "https://www.tiktok.com/@chef/video/1?_r=1&_t=abc&is_from_webapp=1&sender_device=pc&lang=en"))
        let http = StubHTTP(finalURL: final)
        let out = await LinkResolver(http: http).resolve(try #require(URL(string: "https://vm.tiktok.com/ZM123/")))
        #expect(out.absoluteString == "https://www.tiktok.com/@chef/video/1?lang=en")
        let req = http.recorder.requests[0]
        #expect(req.timeoutInterval == 8)
        #expect(req.value(forHTTPHeaderField: "User-Agent") == "Stills/0.1")
        #expect(req.httpMethod == "GET")
    }
    @Test func tiktokTPathIsShort() async throws {
        let http = StubHTTP()
        _ = await LinkResolver(http: http).resolve(try #require(URL(string: "https://www.tiktok.com/t/ZT123/")))
        #expect(http.recorder.requests.count == 1)
    }
    @Test func failureReturnsInputStripped() async throws {
        let out = await LinkResolver(http: StubHTTP(fail: true)).resolve(try #require(URL(string: "https://pin.it/abc?utm_source=x")))
        #expect(out.absoluteString == "https://pin.it/abc")
    }
    @Test func stripsTrackingKeepsOthers() async throws {
        let u = try #require(URL(string: "https://www.instagram.com/reel/abc/?igsh=1&utm_medium=x&mibextid=y"))
        let out = await LinkResolver(http: StubHTTP()).resolve(u)
        #expect(out.absoluteString == "https://www.instagram.com/reel/abc/")
        let yt = try #require(URL(string: "https://www.youtube.com/watch?v=abc&t=10s&si=q&feature=share"))
        #expect(await LinkResolver(http: StubHTTP()).resolve(yt).absoluteString == "https://www.youtube.com/watch?v=abc&t=10s")
    }
}

@Suite("OEmbedClient")
struct IngestionOEmbedTests {
    @Test func tiktokMapping() async throws {
        let http = StubHTTP(body: try fixture("oembed_tiktok"))
        let post = try #require(URL(string: "https://www.tiktok.com/@chefmaya/video/123"))
        let info = try await OEmbedClient(http: http).fetch(for: post)
        #expect(info.platform == .tiktok)
        #expect(info.url == post)
        #expect(info.authorName == "Chef Maya")
        #expect(info.authorURL?.absoluteString == "https://www.tiktok.com/@chefmaya")
        #expect(info.caption?.hasPrefix("Garlic butter pasta") == true)
        #expect(info.thumbnailURL?.absoluteString == "https://p16.example.com/cover.jpeg")
        let req = http.recorder.requests[0]
        #expect(req.url?.absoluteString == "https://www.tiktok.com/oembed?url=https%3A%2F%2Fwww.tiktok.com%2F%40chefmaya%2Fvideo%2F123")
    }
    @Test func youtubeMappingAndURL() async throws {
        let http = StubHTTP(body: try fixture("oembed_youtube"))
        let post = try #require(URL(string: "https://www.youtube.com/watch?v=abc123"))
        let info = try await OEmbedClient(http: http).fetch(for: post)
        #expect(info.platform == .youtube)
        #expect(info.caption == "One-pan chicken thighs")
        #expect(info.authorName == "Weeknight Kitchen")
        let req = http.recorder.requests[0]
        #expect(req.url?.absoluteString == "https://www.youtube.com/oembed?format=json&url=https%3A%2F%2Fwww.youtube.com%2Fwatch%3Fv%3Dabc123")
    }
    @Test func instagramMinimal() async throws {
        let http = StubHTTP(body: try fixture("oembed_instagram"))
        let post = try #require(URL(string: "https://www.instagram.com/reel/abc/"))
        let info = try await OEmbedClient(http: http).fetch(for: post)
        #expect(info.platform == .instagram)
        #expect(info.authorName == "cook.with.sam")
        #expect(info.caption == nil)
        #expect(info.thumbnailURL == nil)
        #expect(http.recorder.requests.first?.url?.absoluteString ==
            "https://graph.facebook.com/v24.0/instagram_oembed?url=https%3A%2F%2Fwww.instagram.com%2Freel%2Fabc%2F")
    }
    @Test func facebookEndpoint() throws {
        let u = try #require(URL(string: "https://fb.watch/abc/"))
        #expect(OEmbedClient.endpoint(for: u, platform: .facebook)?.absoluteString ==
            "https://graph.facebook.com/v24.0/oembed_video?url=https%3A%2F%2Ffb.watch%2Fabc%2F")
    }
    @Test func unsupported() async throws {
        let client = OEmbedClient(http: StubHTTP())
        await #expect(throws: OEmbedError.unsupportedPlatform) { try await client.fetch(for: URL(string: "https://pin.it/abc")!) }
        await #expect(throws: OEmbedError.unsupportedPlatform) { try await client.fetch(for: URL(string: "https://example.com/")!) }
    }
    @Test func errorCodes() async throws {
        let u = try #require(URL(string: "https://www.tiktok.com/@a/video/1"))
        for code in [400, 404] {
            let c = OEmbedClient(http: StubHTTP(status: code))
            await #expect(throws: OEmbedError.notFound) { try await c.fetch(for: u) }
        }
        for code in [401, 429, 500] {
            let c = OEmbedClient(http: StubHTTP(status: code))
            await #expect(throws: OEmbedError.badResponse) { try await c.fetch(for: u) }
        }
        let bad = OEmbedClient(http: StubHTTP(body: Data("not json".utf8)))
        await #expect(throws: OEmbedError.badResponse) { try await bad.fetch(for: u) }
        let down = OEmbedClient(http: StubHTTP(fail: true))
        await #expect(throws: OEmbedError.badResponse) { try await down.fetch(for: u) }
    }
}

@Suite("ImportInbox")
struct IngestionInboxTests {
    private func makeDir() throws -> URL {
        let d = FileManager.default.temporaryDirectory.appendingPathComponent("inbox-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    @Test func roundTripOrderingAndRemoval() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let inbox = ImportInbox(directory: dir.appendingPathComponent("Inbox"))

        let video = dir.appendingPathComponent("clip.mov")
        try Data([1, 2, 3]).write(to: video)

        let newer = ImportRequest(createdAt: Date(timeIntervalSince1970: 2000), url: URL(string: "https://youtu.be/a"), attachNextSavedVideo: true, collectionName: "Dinner")
        let older = ImportRequest(createdAt: Date(timeIntervalSince1970: 1000), sharedText: "hello")
        let storedNewer = try inbox.enqueue(newer, videoAt: video)
        try inbox.enqueue(older)

        #expect(storedNewer.videoFileName == "\(newer.id.uuidString).mov")
        let pending = inbox.pending()
        #expect(pending.map(\.id) == [older.id, newer.id])
        #expect(pending[1] == storedNewer)
        let copied = try #require(inbox.videoURL(for: pending[1]))
        #expect(try Data(contentsOf: copied) == Data([1, 2, 3]))
        #expect(inbox.videoURL(for: pending[0]) == nil)

        inbox.remove(newer.id)
        #expect(inbox.pending().map(\.id) == [older.id])
        #expect(!FileManager.default.fileExists(atPath: copied.path))
    }

    @Test func skipsUnreadableFiles() throws {
        let dir = try makeDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let inbox = ImportInbox(directory: dir)
        try inbox.enqueue(ImportRequest(sharedText: "ok"))
        try Data("garbage".utf8).write(to: dir.appendingPathComponent("\(UUID().uuidString).json"))
        #expect(inbox.pending().count == 1)
    }

    @Test func emptyOrMissingDirectory() {
        let inbox = ImportInbox(directory: FileManager.default.temporaryDirectory.appendingPathComponent("nope-\(UUID().uuidString)"))
        #expect(inbox.pending().isEmpty)
    }
}
