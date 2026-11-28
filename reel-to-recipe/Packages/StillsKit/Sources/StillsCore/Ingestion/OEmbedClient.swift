import Foundation

// STUB — owned by the ingestion agent. Keep the public signature; replace the body.
public enum OEmbedError: Error, Equatable, Sendable {
    case unsupportedPlatform
    case notFound
    case badResponse
}

/// Fetches public post metadata (caption, author, cover) from each platform's oEmbed endpoint.
public struct OEmbedClient: Sendable {
    public init(http: any HTTPClient = URLSessionHTTPClient()) {}

    /// Metadata for a post URL. The returned `SourceInfo.url` is the URL passed in.
    public func fetch(for url: URL) async throws -> SourceInfo {
        throw OEmbedError.unsupportedPlatform
    }
}
