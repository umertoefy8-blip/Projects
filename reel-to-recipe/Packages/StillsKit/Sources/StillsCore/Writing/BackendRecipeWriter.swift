import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Claude through the Stills backend (`POST {baseURL}/extract-recipe`).
public struct BackendRecipeWriter: RecipeWriting {
    private let baseURL: URL
    private let http: any HTTPClient
    private let maxFrames: Int
    private let clientToken: (@Sendable () async -> String?)?

    /// Total transcript characters sent to the backend.
    static let transcriptBudget = 12_000

    /// - Parameters:
    ///   - baseURL: e.g. https://<project>.supabase.co/functions/v1
    ///   - clientToken: optional bearer token (App Attest / anon key) sent as `Authorization`.
    public init(
        baseURL: URL,
        http: any HTTPClient = URLSessionHTTPClient(),
        maxFrames: Int = 24,
        clientToken: (@Sendable () async -> String?)? = nil
    ) {
        self.baseURL = baseURL
        self.http = http
        self.maxFrames = maxFrames
        self.clientToken = clientToken
    }

    public var kind: WriterKind { .cloud }

    public func isAvailable() async -> Bool { true }

    public func write(_ input: ExtractionInput) async throws -> RecipeDraft {
        let body = makeRequestBody(for: input)
        var request = URLRequest(url: baseURL.appendingPathComponent(AppConstants.extractPath))
        request.httpMethod = "POST"
        request.timeoutInterval = 120
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = await clientToken?(), !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        do {
            request.httpBody = try ExtractionWire.encoder.encode(body)
        } catch {
            throw RecipeWritingError.invalidOutput("Could not encode the request: \(error.localizedDescription)")
        }

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await http.send(request)
        } catch let error as RecipeWritingError {
            throw error
        } catch {
            throw RecipeWritingError.transient(error.localizedDescription)
        }

        let status = response.statusCode
        let parsed = try? ExtractionWire.decoder.decode(ExtractionResponseBody.self, from: data)
        if (200..<300).contains(status) {
            guard let parsed else {
                throw RecipeWritingError.invalidOutput("The server's reply was not a valid recipe response.")
            }
            if let recipe = parsed.recipe { return recipe }
            if let error = parsed.error { throw Self.map(error, status: status) }
            throw RecipeWritingError.invalidOutput("The server's reply had neither a recipe nor an error.")
        }
        if let error = parsed?.error { throw Self.map(error, status: status) }
        if status >= 500 || status == 429 {
            throw RecipeWritingError.transient("The server returned status \(status).")
        }
        throw RecipeWritingError.unavailable("The server returned status \(status).")
    }

    /// The request body that `write` sends (exposed for tests).
    public func makeRequestBody(for input: ExtractionInput) -> ExtractionRequestBody {
        guard let analysis = input.analysis else {
            return ExtractionRequestBody(source: input.source)
        }
        var withImages = analysis.candidates.filter { input.candidateImages[$0.id] != nil }
        if withImages.count > maxFrames {
            withImages = FrameSelector.shortlist(withImages, maxCount: maxFrames)
        }
        withImages.sort { $0.time < $1.time }
        let frames = withImages.compactMap { c -> ExtractionRequestBody.Frame? in
            guard let data = input.candidateImages[c.id] else { return nil }
            return .init(id: c.id, time: c.time, jpegBase64: data.base64EncodedString())
        }
        return ExtractionRequestBody(
            source: input.source,
            duration: analysis.duration,
            transcript: Self.capTranscript(analysis.transcript, maxCharacters: Self.transcriptBudget),
            overlays: analysis.overlays,
            frames: frames,
            localeIdentifier: analysis.localeIdentifier
        )
    }

    /// Keeps segments from the start and the end, dropping the middle, within `maxCharacters`.
    static func capTranscript(_ segments: [TranscriptSegment], maxCharacters: Int) -> [TranscriptSegment] {
        func cost(_ s: TranscriptSegment) -> Int { s.text.count + 8 }
        if segments.reduce(0, { $0 + cost($1) }) <= maxCharacters { return segments }
        var head: [TranscriptSegment] = [], tail: [TranscriptSegment] = []
        var used = 0
        var lo = 0, hi = segments.count - 1
        var takeHead = true
        while lo <= hi {
            let seg = takeHead ? segments[lo] : segments[hi]
            if used + cost(seg) > maxCharacters { break }
            used += cost(seg)
            if takeHead { head.append(seg); lo += 1 } else { tail.insert(seg, at: 0); hi -= 1 }
            takeHead.toggle()
        }
        return head + tail
    }

    private static func map(_ error: ExtractionResponseBody.ErrorInfo, status: Int) -> RecipeWritingError {
        switch error.code {
        case "no_recipe": return .noRecipeFound
        case "refused": return .refused(error.message)
        case "rate_limited", "upstream": return .transient(error.message)
        case "unauthorized", "bad_request": return .unavailable(error.message)
        default:
            return status >= 500 || status == 429 ? .transient(error.message) : .unavailable(error.message)
        }
    }
}
