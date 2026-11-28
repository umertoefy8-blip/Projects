#if canImport(SwiftData)
import Foundation
import StillsCore

/// File locations for videos, import work directories and per-recipe candidate frames.
///
/// Layout under Application Support/Stills:
/// - `Videos/<recipe-id>.<ext>` — videos copied in from Files (Photos videos are referenced).
/// - `Jobs/<work-dir>/` — an import's checkpoints (`analysis.json`, `draft.json`) and frames.
/// - `Frames/<recipe-id>/` — the shortlisted candidate frames kept for the frame picker,
///   plus `analysis.json`.
public struct FrameLibrary: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// The app's default library in Application Support.
    public static func `default`() throws -> FrameLibrary {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        return FrameLibrary(root: base.appendingPathComponent("Stills", isDirectory: true))
    }

    public var videosDirectory: URL { root.appendingPathComponent("Videos", isDirectory: true) }
    public var jobsDirectory: URL { root.appendingPathComponent("Jobs", isDirectory: true) }
    public var framesDirectory: URL { root.appendingPathComponent("Frames", isDirectory: true) }

    public func jobDirectory(named name: String) throws -> URL {
        try ensure(jobsDirectory.appendingPathComponent(name, isDirectory: true))
    }

    public func framesDirectory(for recipeID: UUID) throws -> URL {
        try ensure(framesDirectory.appendingPathComponent(recipeID.uuidString, isDirectory: true))
    }

    public func videoURL(fileName: String) -> URL {
        videosDirectory.appendingPathComponent(fileName)
    }

    /// Keep a finished import's analysis and candidate frames for the frame picker.
    public func storeCandidates(_ analysis: VideoAnalysis, from jobDir: URL, recipeID: UUID) throws {
        let dest = try framesDirectory(for: recipeID)
        let fm = FileManager.default
        for c in analysis.candidates {
            let src = jobDir.appendingPathComponent(c.fileName)
            let dst = dest.appendingPathComponent(c.fileName)
            if fm.fileExists(atPath: dst.path) { try fm.removeItem(at: dst) }
            if fm.fileExists(atPath: src.path) { try fm.copyItem(at: src, to: dst) }
        }
        let data = try JSONEncoder().encode(analysis)
        try data.write(to: dest.appendingPathComponent("analysis.json"), options: .atomic)
    }

    /// The stored analysis for a recipe, if its video was analysed.
    public func analysis(for recipeID: UUID) -> VideoAnalysis? {
        let url = framesDirectory.appendingPathComponent(recipeID.uuidString, isDirectory: true)
            .appendingPathComponent("analysis.json")
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(VideoAnalysis.self, from: data)
    }

    /// JPEG data of a stored candidate frame.
    public func candidateImage(_ candidate: FrameCandidate, recipeID: UUID) -> Data? {
        let url = framesDirectory.appendingPathComponent(recipeID.uuidString, isDirectory: true)
            .appendingPathComponent(candidate.fileName)
        return try? Data(contentsOf: url)
    }

    /// Remove everything stored for a deleted recipe.
    public func removeFiles(for recipeID: UUID, videoFileName: String?) {
        let fm = FileManager.default
        try? fm.removeItem(at: framesDirectory.appendingPathComponent(recipeID.uuidString, isDirectory: true))
        if let videoFileName { try? fm.removeItem(at: videoURL(fileName: videoFileName)) }
    }

    @discardableResult
    private func ensure(_ url: URL) throws -> URL {
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
}
#endif
