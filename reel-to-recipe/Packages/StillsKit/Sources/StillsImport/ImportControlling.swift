#if canImport(SwiftUI)
import Foundation
import SwiftUI
import StillsCore
import StillsData

/// What the UI can ask the import pipeline to do. Implemented by `ImportCoordinator`.
/// Progress is observed through SwiftData (`ImportJob` and the placeholder `Recipe`), not
/// through this protocol.
@MainActor
public protocol ImportControlling: AnyObject {
    /// Start importing from a pasted or shared link. Returns the placeholder recipe's ID.
    @discardableResult
    func importLink(_ url: URL, attachNextSavedVideo: Bool, collectionName: String?) -> UUID

    /// Start importing a video file the person picked (from Files or PhotosPicker).
    /// The file is copied; the caller may delete the original afterwards.
    @discardableResult
    func importVideo(at fileURL: URL, photosLocalIdentifier: String?, sourceURL: URL?) throws -> UUID

    /// Import the most recently added video in Photos. Asks for Photos access if needed.
    @discardableResult
    func importLatestSavedVideo() async throws -> UUID

    /// The most recent video in Photos, for the "Latest video in Photos" row
    /// (nil without Photos access or when there is none).
    func latestSavedVideoInfo() async -> SavedVideoInfo?

    /// Pick up requests written by the share extension.
    func processInbox()

    /// Re-run a failed import.
    func retry(recipeID: UUID)

    /// Stop an import and delete its placeholder recipe.
    func cancel(recipeID: UUID)

    /// A playable URL for the recipe's video (exports from Photos if needed).
    func videoURL(for recipe: Recipe) async -> URL?

    /// A still from the recipe's video at `time`, as JPEG (for the frame picker strip).
    func still(for recipe: Recipe, at time: Double, maxDimension: Int) async -> Data?

    /// Replace a step's photo with the frame at `time`.
    func setStepPhoto(_ step: RecipeStep, time: Double) async

    /// Replace the recipe's cover photo with the frame at `time`.
    func setHeroPhoto(_ recipe: Recipe, time: Double) async
}

/// Summary of a video in Photos, for the import sheet.
public struct SavedVideoInfo: Sendable, Equatable {
    public var localIdentifier: String
    public var creationDate: Date?
    public var duration: Double
    public var thumbnailJPEG: Data?

    public init(localIdentifier: String, creationDate: Date?, duration: Double, thumbnailJPEG: Data?) {
        self.localIdentifier = localIdentifier
        self.creationDate = creationDate
        self.duration = duration
        self.thumbnailJPEG = thumbnailJPEG
    }
}

private struct ImportControllerKey: EnvironmentKey {
    static let defaultValue: (any ImportControlling)? = nil
}

public extension EnvironmentValues {
    /// The app's import controller; nil in previews unless injected.
    var importController: (any ImportControlling)? {
        get { self[ImportControllerKey.self] }
        set { self[ImportControllerKey.self] = newValue }
    }
}
#endif
