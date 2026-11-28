import Foundation

/// Where a recipe came from. Filled from the shared link (oEmbed metadata) and/or the
/// video file the person picked.
public struct SourceInfo: Codable, Sendable, Equatable, Hashable {
    public var platform: Platform
    /// Canonical URL of the original post, after short-link resolution.
    public var url: URL?
    public var authorName: String?
    public var authorURL: URL?
    /// Post title or caption text. For TikTok oEmbed `title` is the caption.
    public var caption: String?
    public var thumbnailURL: URL?

    public init(
        platform: Platform = .other,
        url: URL? = nil,
        authorName: String? = nil,
        authorURL: URL? = nil,
        caption: String? = nil,
        thumbnailURL: URL? = nil
    ) {
        self.platform = platform
        self.url = url
        self.authorName = authorName
        self.authorURL = authorURL
        self.caption = caption
        self.thumbnailURL = thumbnailURL
    }

    enum CodingKeys: String, CodingKey {
        case platform, url, caption
        case authorName = "author_name"
        case authorURL = "author_url"
        case thumbnailURL = "thumbnail_url"
    }
}
