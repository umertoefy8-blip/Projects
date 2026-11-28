#if canImport(UIKit)
import Foundation
import StillsCore
import UniformTypeIdentifiers

/// State behind the share sheet: what arrived, preview metadata and the Save action.
@MainActor
final class ShareModel: ObservableObject {
    enum LoadState { case loading, ready, empty }

    @Published var loadState: LoadState = .loading
    @Published var url: URL?
    @Published var sharedText: String?
    @Published var videoTempURL: URL?
    @Published var preview: SourceInfo?
    @Published var attachNext: Bool
    @Published var collectionName = ""
    @Published var errorMessage: String?

    let appGroup: String?
    private let inbox: ImportInbox?

    init() {
        let group = Bundle.main.infoDictionary?[InfoPlistKey.appGroupIdentifier] as? String
        appGroup = group
        inbox = ImportInbox.appGroupInbox()
        let stored = group.flatMap { UserDefaults(suiteName: $0)?.object(forKey: SettingsKey.attachNextSavedVideo) as? Bool }
        attachNext = stored ?? true
        if inbox == nil {
            errorMessage = "Stills isn't set up to receive shares yet. Open the Stills app and try again."
        }
    }

    var canSave: Bool { inbox != nil && loadState == .ready }

    func setAttachNext(_ value: Bool) {
        attachNext = value
        if let appGroup { UserDefaults(suiteName: appGroup)?.set(value, forKey: SettingsKey.attachNextSavedVideo) }
    }

    // MARK: Loading

    func load(from items: [NSExtensionItem]) async {
        let providers = items.flatMap { $0.attachments ?? [] }
        let movieTypes: [UTType] = [.movie, .mpeg4Movie, .quickTimeMovie]

        if let p = providers.first(where: { p in movieTypes.contains { p.hasItemConformingToTypeIdentifier($0.identifier) } }),
           let type = movieTypes.first(where: { p.hasItemConformingToTypeIdentifier($0.identifier) }) {
            videoTempURL = await Self.copyMovie(from: p, type: type)
        }
        // Also pick up a link/text alongside the video when present.
        if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.url.identifier) }),
           let u = await Self.loadURL(from: p), u.scheme?.hasPrefix("http") == true {
            url = u
        }
        if let p = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) }),
           let text = await Self.loadText(from: p), !text.isEmpty {
            sharedText = text
            if url == nil { url = URLExtractor.firstURL(in: text) }
        }
        if videoTempURL == nil && url == nil && sharedText == nil {
            loadState = .empty
            return
        }
        loadState = .ready
        if let url { await fetchPreview(for: url) }
    }

    private func fetchPreview(for url: URL) async {
        let client = OEmbedClient()
        let info: SourceInfo? = await withTaskGroup(of: SourceInfo?.self) { group in
            group.addTask { try? await client.fetch(for: url) }
            group.addTask {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
        if let info, info.caption != nil || info.authorName != nil || info.thumbnailURL != nil {
            preview = info
        }
    }

    private static func copyMovie(from provider: NSItemProvider, type: UTType) async -> URL? {
        await withCheckedContinuation { cont in
            _ = provider.loadFileRepresentation(forTypeIdentifier: type.identifier) { url, _ in
                guard let url else { cont.resume(returning: nil); return }
                // The file is deleted when this closure returns: copy it first.
                let dest = FileManager.default.temporaryDirectory
                    .appendingPathComponent(UUID().uuidString)
                    .appendingPathExtension(url.pathExtension.isEmpty ? "mov" : url.pathExtension)
                do {
                    try FileManager.default.copyItem(at: url, to: dest)
                    cont.resume(returning: dest)
                } catch {
                    cont.resume(returning: nil)
                }
            }
        }
    }

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { cont in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                if let u = item as? URL { cont.resume(returning: u) }
                else if let s = item as? String { cont.resume(returning: URLExtractor.firstURL(in: s)) }
                else { cont.resume(returning: nil) }
            }
        }
    }

    private static func loadText(from provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { cont in
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                if let s = item as? String { cont.resume(returning: s) }
                else if let u = item as? URL { cont.resume(returning: u.absoluteString) }
                else { cont.resume(returning: nil) }
            }
        }
    }

    // MARK: Save

    /// Returns true when the request was stored.
    func save() -> Bool {
        guard let inbox else { return false }
        let name = collectionName.trimmingCharacters(in: .whitespacesAndNewlines)
        let request = ImportRequest(
            url: url,
            sharedText: sharedText,
            attachNextSavedVideo: attachNext,
            collectionName: name.isEmpty ? nil : name
        )
        do {
            try inbox.enqueue(request, videoAt: videoTempURL)
            cleanupTemp()
            return true
        } catch {
            errorMessage = "Couldn't save this. Please try again."
            return false
        }
    }

    func cleanupTemp() {
        if let videoTempURL { try? FileManager.default.removeItem(at: videoTempURL) }
        videoTempURL = nil
    }
}
#endif
