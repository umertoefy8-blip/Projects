import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public enum OEmbedError: Error, Equatable, Sendable {
    case unsupportedPlatform
    case notFound
    case badResponse
}

/// Fetches public post metadata (caption, author, cover) from each platform's oEmbed endpoint.
public struct OEmbedClient: Sendable {
    private let http: any HTTPClient

    public init(http: any HTTPClient = URLSessionHTTPClient()) {
        self.http = http
    }

    /// The oEmbed endpoint URL for a post, or nil when the platform has none.
    public static func endpoint(for url: URL, platform: Platform) -> URL? {
        let base: String
        switch platform {
        case .tiktok: base = "https://www.tiktok.com/oembed?url="
        case .youtube: base = "https://www.youtube.com/oembed?format=json&url="
        case .instagram: base = "https://graph.facebook.com/v24.0/instagram_oembed?url="
        case .facebook: base = "https://graph.facebook.com/v24.0/oembed_video?url="
        case .pinterest, .other: return nil
        }
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let encoded = url.absoluteString.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
        return URL(string: base + encoded)
    }

    private struct Payload: Decodable {
        var title: String?
        var authorName: String?
        var authorURL: String?
        var thumbnailURL: String?
        enum CodingKeys: String, CodingKey {
            case title
            case authorName = "author_name"
            case authorURL = "author_url"
            case thumbnailURL = "thumbnail_url"
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            // Tolerate wrong types on individual fields.
            title = try? c.decodeIfPresent(String.self, forKey: .title)
            authorName = try? c.decodeIfPresent(String.self, forKey: .authorName)
            authorURL = try? c.decodeIfPresent(String.self, forKey: .authorURL)
            thumbnailURL = try? c.decodeIfPresent(String.self, forKey: .thumbnailURL)
        }
    }

    /// Metadata for a post URL. The returned `SourceInfo.url` is the URL passed in.
    public func fetch(for url: URL) async throws -> SourceInfo {
        let platform = Platform.detect(from: url)
        guard let endpoint = Self.endpoint(for: url, platform: platform) else {
            throw OEmbedError.unsupportedPlatform
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 8
        request.setValue("Stills/0.1", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let data: Data
        let response: HTTPURLResponse
        do {
            (data, response) = try await http.send(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw OEmbedError.badResponse
        }
        switch response.statusCode {
        case 200..<300: break
        case 400, 404: throw OEmbedError.notFound
        default: throw OEmbedError.badResponse
        }
        guard let payload = try? JSONDecoder().decode(Payload.self, from: data) else {
            throw OEmbedError.badResponse
        }
        func clean(_ s: String?) -> String? {
            guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
        return SourceInfo(
            platform: platform,
            url: url,
            authorName: clean(payload.authorName),
            authorURL: clean(payload.authorURL).flatMap(URL.init(string:)),
            caption: clean(payload.title),
            thumbnailURL: clean(payload.thumbnailURL).flatMap(URL.init(string:))
        )
    }
}
