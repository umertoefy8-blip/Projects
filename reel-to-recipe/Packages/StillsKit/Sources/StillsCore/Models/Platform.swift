import Foundation

/// The social platform a recipe video came from.
public enum Platform: String, Codable, Sendable, CaseIterable, Hashable {
    case tiktok
    case instagram
    case youtube
    case facebook
    case pinterest
    case other

    /// Human-readable name shown in the UI ("TikTok", "Reels", "Shorts" are surface names;
    /// this is the platform's own name).
    public var displayName: String {
        switch self {
        case .tiktok: "TikTok"
        case .instagram: "Instagram"
        case .youtube: "YouTube"
        case .facebook: "Facebook"
        case .pinterest: "Pinterest"
        case .other: "Video"
        }
    }
}
