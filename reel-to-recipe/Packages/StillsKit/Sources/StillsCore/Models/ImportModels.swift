import Foundation

/// A request to import a recipe, written by the share extension (or the app itself) into the
/// shared App Group inbox and picked up by the app.
public struct ImportRequest: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: UUID
    public var createdAt: Date
    /// Link to the post, if one was shared or pasted.
    public var url: URL?
    /// Raw shared text (some apps share "caption + link" as text).
    public var sharedText: String?
    /// File name of a video copied into the inbox directory, if one was shared.
    public var videoFileName: String?
    /// Attach the first video the person saves to Photos after `createdAt`.
    public var attachNextSavedVideo: Bool
    /// Name of the collection to file the recipe in.
    public var collectionName: String?

    public init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        url: URL? = nil,
        sharedText: String? = nil,
        videoFileName: String? = nil,
        attachNextSavedVideo: Bool = false,
        collectionName: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.url = url
        self.sharedText = sharedText
        self.videoFileName = videoFileName
        self.attachNextSavedVideo = attachNextSavedVideo
        self.collectionName = collectionName
    }
}

/// The stages an import moves through; shown on the Building-the-recipe screen.
public enum ImportStage: String, Codable, Sendable, CaseIterable, Hashable {
    case queued
    case gettingVideo
    case readingCaption
    case transcribing
    case readingText
    case pickingFrames
    case writing
    case finishing
    case done
    case failed

    public var title: String {
        switch self {
        case .queued: "Waiting to start"
        case .gettingVideo: "Getting the video"
        case .readingCaption: "Reading the caption"
        case .transcribing: "Listening to the audio"
        case .readingText: "Reading on-screen text"
        case .pickingFrames: "Picking step photos"
        case .writing: "Writing the recipe"
        case .finishing: "Saving photos"
        case .done: "Ready"
        case .failed: "Something went wrong"
        }
    }
}

/// Which engine wrote a recipe.
public enum WriterKind: String, Codable, Sendable, CaseIterable, Hashable {
    /// Claude through the Stills backend.
    case cloud
    /// Apple's on-device Foundation Models.
    case onDevice
    /// Rule-based caption parser (last resort).
    case heuristic
}
