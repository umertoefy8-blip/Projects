#if canImport(SwiftData) && canImport(SwiftUI)
import Foundation
import SwiftData
import Observation
import StillsCore
import StillsData
import StillsMedia
#if canImport(FoundationModels)
import StillsAI
#endif

/// Errors thrown by the synchronous / user-initiated import entry points.
public enum ImportError: Error, LocalizedError, Equatable {
    case photosAccessDenied
    case noVideoInPhotos
    case couldNotCopyVideo
    case photosExportFailed

    public var errorDescription: String? {
        switch self {
        case .photosAccessDenied: "Allow access to Photos in Settings to import your latest video."
        case .noVideoInPhotos: "There's no video in your Photos library yet."
        case .couldNotCopyVideo: "Couldn't read that video file."
        case .photosExportFailed: "Couldn't get the video from Photos. It may have been deleted or still be downloading from iCloud."
        }
    }
}

/// Plain values of a job, so work can continue off the main actor without touching models.
struct JobSnapshot: Sendable {
    var id: UUID
    var recipeID: UUID
    var workDirectoryName: String
    var sourceURLString: String?
    var sharedText: String?
    var attachNext: Bool
    var collectionName: String?
    var createdAt: Date
    var videoFileName: String?
    var videoIdentifier: String?
}

/// Runs imports: placeholder → caption → video → analysis → writing → finishing, one job at a
/// time, with checkpoints so interrupted jobs resume. Progress is published through the
/// `ImportJob` and `Recipe` rows in the main context.
///
/// Threading: this class and every SwiftData access are on the main actor. Heavy work (analysis,
/// network, file IO, image resizing) runs in nonisolated async functions or detached tasks and
/// only exchanges IDs and plain `Sendable` values with the main actor.
@MainActor
@Observable
public final class ImportCoordinator: ImportControlling {
    @ObservationIgnored let container: ModelContainer
    @ObservationIgnored let library: FrameLibrary
    @ObservationIgnored let inbox: ImportInbox?
    @ObservationIgnored let analyzer: any VideoAnalyzing
    @ObservationIgnored let onDeviceWriter: (any RecipeWriting)?
    @ObservationIgnored let http: any HTTPClient
    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored let background = BackgroundImportTask()

    @ObservationIgnored var queue: [UUID] = []
    @ObservationIgnored var runner: Task<Void, Never>?
    @ObservationIgnored var currentJobID: UUID?
    @ObservationIgnored var currentTask: Task<Void, Never>?
    /// Set when the system expired the background task: stop starting jobs until the app is
    /// active again (`processInbox()` / a new import).
    @ObservationIgnored var suspended = false
    @ObservationIgnored var userInitiatedJobs: Set<UUID> = []
    @ObservationIgnored var started = false
    @ObservationIgnored var exportTasks: [String: Task<URL?, Never>] = [:]
    @ObservationIgnored var lastSave = Date.distantPast

    /// How long a job waits for the video the person is about to save ("attach the next video").
    static let attachWaitSeconds: TimeInterval = 90

    var context: ModelContext { container.mainContext }

    public nonisolated static func defaultOnDeviceWriter() -> (any RecipeWriting)? {
        #if canImport(FoundationModels)
        return OnDeviceRecipeWriter()
        #else
        return nil
        #endif
    }

    public init(
        container: ModelContainer,
        library: FrameLibrary,
        inbox: ImportInbox?,
        analyzer: any VideoAnalyzing = VideoAnalyzer(),
        onDeviceWriter: (any RecipeWriting)? = ImportCoordinator.defaultOnDeviceWriter(),
        http: any HTTPClient = URLSessionHTTPClient(),
        defaults: UserDefaults = .standard
    ) {
        self.container = container
        self.library = library
        self.inbox = inbox
        self.analyzer = analyzer
        self.onDeviceWriter = onDeviceWriter
        self.http = http
        self.defaults = defaults
    }

    /// Call once at launch: resumes interrupted jobs and processes the share-extension inbox.
    /// (The background task handler is registered lazily when the first import starts.)
    public func start() {
        guard !started else { return }
        started = true
        resumeUnfinishedJobs()
        processInbox()
    }

    // MARK: ImportControlling

    @discardableResult
    public func importLink(_ url: URL, attachNextSavedVideo: Bool, collectionName: String?) -> UUID {
        let ids = insertJob(
            url: url, sharedText: nil, attachNext: attachNextSavedVideo, collectionName: collectionName
        )
        enqueue(ids.job, userInitiated: true)
        return ids.recipe
    }

    @discardableResult
    public func importVideo(at fileURL: URL, photosLocalIdentifier: String?, sourceURL: URL?) throws -> UUID {
        let dirName = UUID().uuidString
        let dir = try library.jobDirectory(named: dirName)
        let name = "video.\(Self.fileExtension(of: fileURL))"
        let scoped = fileURL.startAccessingSecurityScopedResource()
        defer { if scoped { fileURL.stopAccessingSecurityScopedResource() } }
        do {
            try FileManager.default.copyItem(at: fileURL, to: dir.appendingPathComponent(name))
        } catch {
            try? FileManager.default.removeItem(at: dir)
            throw ImportError.couldNotCopyVideo
        }
        let ids = insertJob(
            url: sourceURL, sharedText: nil, workDirectoryName: dirName,
            videoFileName: name, videoIdentifier: photosLocalIdentifier
        )
        enqueue(ids.job, userInitiated: true)
        return ids.recipe
    }

    @discardableResult
    public func importLatestSavedVideo() async throws -> UUID {
        guard await PhotosVideoSource.requestAccess() else { throw ImportError.photosAccessDenied }
        guard let latest = PhotosVideoSource.latestVideo() else { throw ImportError.noVideoInPhotos }
        // The job's video stage exports the asset into its work directory.
        let ids = insertJob(url: nil, sharedText: nil, videoIdentifier: latest.identifier)
        enqueue(ids.job, userInitiated: true)
        return ids.recipe
    }

    public func latestSavedVideoInfo() async -> SavedVideoInfo? {
        guard PhotosVideoSource.isAccessGranted, let latest = PhotosVideoSource.latestVideo() else { return nil }
        let thumb = await PhotosVideoSource.thumbnailJPEG(identifier: latest.identifier, maxDimension: 160)
        return SavedVideoInfo(
            localIdentifier: latest.identifier, creationDate: latest.creationDate,
            duration: latest.duration, thumbnailJPEG: thumb
        )
    }

    public func processInbox() {
        if suspended {
            suspended = false
            kick()
        }
        guard let inbox else { return }
        for request in inbox.pending() {
            let url = request.url ?? request.sharedText.flatMap { URLExtractor.firstURL(in: $0) }
            let dirName = UUID().uuidString
            var videoName: String?
            if request.videoFileName != nil, let source = inbox.videoURL(for: request),
               let dir = try? library.jobDirectory(named: dirName) {
                let name = "video.\(Self.fileExtension(of: source))"
                if (try? FileManager.default.copyItem(at: source, to: dir.appendingPathComponent(name))) != nil {
                    videoName = name
                }
            }
            if url == nil && videoName == nil && !request.attachNextSavedVideo {
                // Nothing to import from.
                try? FileManager.default.removeItem(at: library.jobsDirectory.appendingPathComponent(dirName))
                inbox.remove(request.id)
                continue
            }
            let ids = insertJob(
                url: url, sharedText: request.sharedText, workDirectoryName: dirName,
                videoFileName: videoName, attachNext: request.attachNextSavedVideo,
                collectionName: request.collectionName
            )
            inbox.remove(request.id)
            enqueue(ids.job, userInitiated: true)
        }
    }

    public func retry(recipeID: UUID) {
        guard let recipe = fetchRecipe(recipeID) else { return }
        recipe.status = .importing
        recipe.updatedAt = Date()
        if let job = fetchJob(recipeID: recipeID) {
            job.stage = .queued
            job.progress = 0
            job.detail = nil
            job.errorMessage = nil
            job.stageDetails = [:]
            job.updatedAt = Date()
            save()
            enqueue(job.id, userInitiated: true)
            return
        }
        // No job left: rebuild one from what the recipe remembers.
        let dirName = UUID().uuidString
        var videoName: String?
        if let kept = recipe.videoFileName {
            let source = library.videoURL(fileName: kept)
            if FileManager.default.fileExists(atPath: source.path), let dir = try? library.jobDirectory(named: dirName) {
                let name = "video.\(Self.fileExtension(of: source))"
                if (try? FileManager.default.copyItem(at: source, to: dir.appendingPathComponent(name))) != nil {
                    videoName = name
                }
            }
        }
        let ids = insertJob(
            url: recipe.sourceURL, sharedText: nil, workDirectoryName: dirName,
            videoFileName: videoName, videoIdentifier: recipe.videoLocalIdentifier,
            existingRecipe: recipe
        )
        enqueue(ids.job, userInitiated: true)
    }

    public func cancel(recipeID: UUID) {
        if let job = fetchJob(recipeID: recipeID) {
            queue.removeAll { $0 == job.id }
            userInitiatedJobs.remove(job.id)
            if currentJobID == job.id { currentTask?.cancel() }
            try? FileManager.default.removeItem(at: library.jobsDirectory.appendingPathComponent(job.workDirectoryName))
            context.delete(job)
        }
        if let recipe = fetchRecipe(recipeID) {
            library.removeFiles(for: recipeID, videoFileName: recipe.videoFileName)
            context.delete(recipe)
        }
        save()
    }

    public func videoURL(for recipe: Recipe) async -> URL? {
        if let name = recipe.videoFileName {
            let url = library.videoURL(fileName: name)
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        guard let identifier = recipe.videoLocalIdentifier else { return nil }
        return await cachedPhotosVideo(identifier)
    }

    public func still(for recipe: Recipe, at time: Double, maxDimension: Int) async -> Data? {
        guard let url = await videoURL(for: recipe) else { return nil }
        return try? await analyzer.extractStill(videoAt: url, time: max(0, time), maxDimension: maxDimension)
    }

    public func setStepPhoto(_ step: RecipeStep, time: Double) async {
        guard let recipe = step.recipe, let data = await still(for: recipe, at: time, maxDimension: 1080) else { return }
        guard step.modelContext != nil else { return }
        step.photoData = data
        step.photoTime = time
        recipe.updatedAt = Date()
        save()
    }

    public func setHeroPhoto(_ recipe: Recipe, time: Double) async {
        guard let data = await still(for: recipe, at: time, maxDimension: 1080) else { return }
        guard recipe.modelContext != nil else { return }
        recipe.heroImageData = data
        recipe.thumbnailData = await Task.detached { ImageResizer.jpeg(from: data, maxDimension: 400) }.value ?? recipe.thumbnailData
        recipe.heroTime = time
        recipe.updatedAt = Date()
        save()
    }

    // MARK: Photos video cache

    private func cachedPhotosVideo(_ identifier: String) async -> URL? {
        if let running = exportTasks[identifier] { return await running.value }
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = caches.appendingPathComponent("StillsVideoCache", isDirectory: true)
            .appendingPathComponent(identifier.replacingOccurrences(of: "/", with: "_"), isDirectory: true)
        if let existing = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil))?
            .first(where: { $0.lastPathComponent.hasPrefix("video.") }) {
            return existing
        }
        let task = Task<URL?, Never> {
            do {
                let name = try await PhotosVideoSource.export(identifier: identifier, toDirectory: dir)
                return dir.appendingPathComponent(name)
            } catch {
                try? FileManager.default.removeItem(at: dir)
                return nil
            }
        }
        exportTasks[identifier] = task
        let url = await task.value
        exportTasks[identifier] = nil
        return url
    }

    // MARK: Job rows

    /// Creates the placeholder recipe and its job; returns their IDs.
    func insertJob(
        url: URL?,
        sharedText: String?,
        workDirectoryName: String = UUID().uuidString,
        videoFileName: String? = nil,
        videoIdentifier: String? = nil,
        attachNext: Bool = false,
        collectionName: String? = nil,
        existingRecipe: Recipe? = nil
    ) -> (job: UUID, recipe: UUID) {
        let caption = ImportPlanner.captionText(fromShared: sharedText)
        let recipe: Recipe
        if let existingRecipe {
            recipe = existingRecipe
        } else {
            recipe = Recipe(title: ImportPlanner.placeholderTitle(caption: caption, url: url), status: .importing)
            recipe.sourceURLString = url?.absoluteString
            recipe.caption = caption
            if let url { recipe.platform = Platform.detect(from: url) }
            context.insert(recipe)
        }
        let job = ImportJob()
        job.recipeID = recipe.id
        job.workDirectoryName = workDirectoryName
        job.sourceURLString = url?.absoluteString
        job.sharedText = sharedText
        job.attachNextSavedVideo = attachNext
        job.collectionName = collectionName
        job.videoFileName = videoFileName
        job.videoLocalIdentifier = videoIdentifier
        context.insert(job)
        save()
        return (job.id, recipe.id)
    }

    func fetchJob(_ id: UUID) -> ImportJob? {
        var descriptor = FetchDescriptor<ImportJob>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func fetchJob(recipeID: UUID) -> ImportJob? {
        let rid: UUID? = recipeID
        var descriptor = FetchDescriptor<ImportJob>(predicate: #Predicate { $0.recipeID == rid })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func fetchRecipe(_ id: UUID) -> Recipe? {
        var descriptor = FetchDescriptor<Recipe>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try? context.fetch(descriptor).first
    }

    func save() {
        lastSave = Date()
        try? context.save()
    }

    func snapshot(_ id: UUID) -> JobSnapshot? {
        guard let job = fetchJob(id), let recipeID = job.recipeID else { return nil }
        return JobSnapshot(
            id: job.id, recipeID: recipeID, workDirectoryName: job.workDirectoryName,
            sourceURLString: job.sourceURLString, sharedText: job.sharedText,
            attachNext: job.attachNextSavedVideo, collectionName: job.collectionName,
            createdAt: job.createdAt, videoFileName: job.videoFileName,
            videoIdentifier: job.videoLocalIdentifier
        )
    }

    static func fileExtension(of url: URL) -> String {
        let ext = url.pathExtension.lowercased()
        return ext.isEmpty ? "mov" : ext
    }

    // MARK: Resume

    private func resumeUnfinishedJobs() {
        let done = ImportStage.done.rawValue
        let failed = ImportStage.failed.rawValue
        let unfinished = FetchDescriptor<ImportJob>(
            predicate: #Predicate { $0.stageRaw != done && $0.stageRaw != failed },
            sortBy: [SortDescriptor(\.createdAt)]
        )
        for job in (try? context.fetch(unfinished)) ?? [] {
            if let recipeID = job.recipeID, fetchRecipe(recipeID) != nil {
                enqueue(job.id, userInitiated: false)
            } else {
                try? FileManager.default.removeItem(at: library.jobsDirectory.appendingPathComponent(job.workDirectoryName))
                context.delete(job)
            }
        }
        // Placeholders with no live job can never finish.
        let importing = RecipeStatus.importing.rawValue
        let stuck = FetchDescriptor<Recipe>(predicate: #Predicate { $0.statusRaw == importing })
        for recipe in (try? context.fetch(stuck)) ?? [] {
            if let job = fetchJob(recipeID: recipe.id), !job.isFinished { continue }
            recipe.status = .failed
        }
        save()
    }

    // MARK: Queue

    func enqueue(_ id: UUID, userInitiated: Bool) {
        if userInitiated {
            userInitiatedJobs.insert(id)
            suspended = false
            ImportNotifier.requestPermissionIfNeeded(defaults: defaults)
        }
        guard currentJobID != id, !queue.contains(id) else { return }
        queue.append(id)
        kick()
    }

    func kick() {
        guard runner == nil, !suspended, !queue.isEmpty else { return }
        runner = Task { [weak self] in
            guard let self else { return }
            await self.drain()
        }
    }

    private func drain() async {
        while !suspended, !queue.isEmpty {
            let id = queue.removeFirst()
            currentJobID = id
            let task = Task { [weak self] in
                guard let self else { return }
                await self.run(jobID: id)
            }
            currentTask = task
            await task.value
            currentTask = nil
            currentJobID = nil
            if suspended, let job = fetchJob(id), !job.isFinished { queue.insert(id, at: 0) }
        }
        runner = nil
    }

    /// The system is taking the background time away: stop; checkpoints stay for the next run.
    func expireCurrentWork() {
        suspended = true
        currentTask?.cancel()
    }
}
#endif
