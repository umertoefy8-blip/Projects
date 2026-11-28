import Foundation

/// File-based queue in the App Group container: the share extension enqueues, the app drains.
public struct ImportInbox: Sendable {
    public let directory: URL

    public init(directory: URL) {
        self.directory = directory
    }

    private static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.sortedKeys]
        return e
    }

    private static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    private func jsonURL(_ id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).json")
    }

    /// Store a request (and copy its video, if any, into the inbox). Returns the stored request
    /// with `videoFileName` set when a video was copied.
    @discardableResult
    public func enqueue(_ request: ImportRequest, videoAt videoURL: URL? = nil) throws -> ImportRequest {
        let fm = FileManager.default
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        var stored = request
        var copiedVideo: URL?
        if let videoURL {
            let ext = videoURL.pathExtension
            let name = ext.isEmpty ? request.id.uuidString : "\(request.id.uuidString).\(ext)"
            let dest = directory.appendingPathComponent(name)
            if fm.fileExists(atPath: dest.path) { try fm.removeItem(at: dest) }
            try fm.copyItem(at: videoURL, to: dest)
            copiedVideo = dest
            stored.videoFileName = name
        }
        do {
            let data = try Self.makeEncoder().encode(stored)
            try data.write(to: jsonURL(request.id), options: .atomic)
        } catch {
            if let copiedVideo { try? fm.removeItem(at: copiedVideo) }
            throw error
        }
        return stored
    }

    /// Waiting requests, oldest first.
    public func pending() -> [ImportRequest] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: nil)) ?? []
        let decoder = Self.makeDecoder()
        let requests = files
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { url -> ImportRequest? in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(ImportRequest.self, from: data)
            }
        return requests.sorted {
            $0.createdAt != $1.createdAt ? $0.createdAt < $1.createdAt : $0.id.uuidString < $1.id.uuidString
        }
    }

    /// Location of a request's copied video, if it has one.
    public func videoURL(for request: ImportRequest) -> URL? {
        guard let name = request.videoFileName, !name.isEmpty else { return nil }
        let url = directory.appendingPathComponent((name as NSString).lastPathComponent)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// Delete a request and its video.
    public func remove(_ id: UUID) {
        let fm = FileManager.default
        let json = jsonURL(id)
        if let data = try? Data(contentsOf: json),
           let request = try? Self.makeDecoder().decode(ImportRequest.self, from: data),
           let video = videoURL(for: request) {
            try? fm.removeItem(at: video)
        }
        try? fm.removeItem(at: json)
        // Also sweep any stray `<uuid>.<ext>` files left behind.
        if let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            for f in files where f.deletingPathExtension().lastPathComponent == id.uuidString {
                try? fm.removeItem(at: f)
            }
        }
    }

    #if canImport(Darwin)
    /// The inbox inside the App Group named by `StillsAppGroupIdentifier` in `bundle`'s Info.plist.
    public static func appGroupInbox(bundle: Bundle = .main) -> ImportInbox? {
        guard let group = bundle.infoDictionary?[InfoPlistKey.appGroupIdentifier] as? String,
              !group.isEmpty,
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
        else { return nil }
        let dir = container.appendingPathComponent("Inbox", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            return nil
        }
        return ImportInbox(directory: dir)
    }
    #endif
}
