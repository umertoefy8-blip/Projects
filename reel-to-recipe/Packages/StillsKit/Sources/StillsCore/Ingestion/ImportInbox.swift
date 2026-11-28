import Foundation

// STUB — owned by the ingestion agent. Keep the public signature; replace the body.
/// File-based queue in the App Group container: the share extension enqueues, the app drains.
public struct ImportInbox: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    /// Store a request (and copy its video, if any, into the inbox). Returns the stored request
    /// with `videoFileName` set when a video was copied.
    @discardableResult
    public func enqueue(_ request: ImportRequest, videoAt videoURL: URL? = nil) throws -> ImportRequest { request }

    /// Waiting requests, oldest first.
    public func pending() -> [ImportRequest] { [] }

    /// Location of a request's copied video, if it has one.
    public func videoURL(for request: ImportRequest) -> URL? { nil }

    /// Delete a request and its video.
    public func remove(_ id: UUID) {}

    #if canImport(Darwin)
    /// The inbox inside the App Group named by `StillsAppGroupIdentifier` in `bundle`'s Info.plist.
    public static func appGroupInbox(bundle: Bundle = .main) -> ImportInbox? { nil }
    #endif
}
