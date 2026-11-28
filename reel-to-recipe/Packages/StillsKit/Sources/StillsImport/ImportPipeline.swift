#if canImport(SwiftData) && canImport(SwiftUI)
import Foundation
import SwiftData
import NaturalLanguage
import StillsCore
import StillsData
import StillsMedia

// The stages of one import. Everything here runs on the main actor except the `nonisolated`
// helpers and detached tasks, which exchange only IDs and plain values with it.
extension ImportCoordinator {
    private static let stageOrder: [ImportStage] = [
        .queued, .readingCaption, .gettingVideo, .transcribing, .readingText, .pickingFrames, .writing, .finishing, .done,
    ]

    // MARK: Entry

    func run(jobID: UUID) async {
        guard let snap = snapshot(jobID) else { return }
        let wantsBackground = userInitiatedJobs.remove(jobID) != nil
        if wantsBackground {
            background.begin(title: "Building your recipe", subtitle: "Starting…") { [weak self] in
                self?.expireCurrentWork()
            }
        }
        var success = false
        do {
            try await execute(snap)
            success = true
        } catch {
            if Task.isCancelled || error is CancellationError {
                // Cancelled by the person (rows already deleted) or interrupted by the system:
                // checkpoints stay and the job resumes later.
            } else {
                fail(jobID, error)
            }
        }
        if wantsBackground { background.finish(success: success) }
    }

    private func execute(_ snap: JobSnapshot) async throws {
        let id = snap.id
        let jobDir = try library.jobDirectory(named: snap.workDirectoryName)
        let fm = FileManager.default

        let storedSource: SourceInfo? = Self.readJSON(SourceInfo.self, from: jobDir.appendingPathComponent(ImportCheckpoint.source))
        let storedAnalysis: VideoAnalysis? = Self.readJSON(VideoAnalysis.self, from: jobDir.appendingPathComponent(ImportCheckpoint.analysis))
        let storedDraft: DraftCheckpoint? = Self.readJSON(DraftCheckpoint.self, from: jobDir.appendingPathComponent(ImportCheckpoint.draft))
        var videoName = snap.videoFileName
        if let name = videoName, !fm.fileExists(atPath: jobDir.appendingPathComponent(name).path) { videoName = nil }
        let plan = ImportPlanner.resumePlan(
            hasSource: storedSource != nil, hasVideoFile: videoName != nil,
            hasAnalysis: storedAnalysis != nil, hasDraft: storedDraft != nil
        )

        // 1. Source
        let source: SourceInfo
        if plan.skipSource, let storedSource {
            source = storedSource
        } else {
            setStage(id, .readingCaption)
            source = await loadSource(snap, jobDir: jobDir)
            try Task.checkCancellation()
            try? Self.writeJSON(source, to: jobDir.appendingPathComponent(ImportCheckpoint.source))
            let detail = source.caption?.isEmpty == false ? "Caption from \(source.platform.displayName)" : "No caption found"
            setStage(id, .readingCaption, fraction: 1, detail: detail)
        }
        try Task.checkCancellation()

        // 2. Video
        var videoIdentifier = snap.videoIdentifier
        if !plan.skipVideo {
            setStage(id, .gettingVideo)
            let acquired = try await acquireVideo(snap, jobDir: jobDir)
            videoName = acquired.fileName
            videoIdentifier = acquired.identifier ?? videoIdentifier
            if let job = fetchJob(id) {
                job.videoFileName = videoName
                job.videoLocalIdentifier = videoIdentifier
            }
        }
        let videoDetail: String
        if videoName == nil { videoDetail = "No video, using the link only" }
        else if videoIdentifier != nil { videoDetail = "Video from Photos" }
        else { videoDetail = "Video file ready" }
        setStage(id, .gettingVideo, fraction: 1, detail: videoDetail)
        try Task.checkCancellation()

        // 3. Analysis
        var analysis: VideoAnalysis?
        if let videoName {
            let videoURL = jobDir.appendingPathComponent(videoName)
            if plan.skipAnalysis, let storedAnalysis {
                analysis = storedAnalysis
            } else {
                setStage(id, .transcribing)
                let hint = Self.languageHint(for: source.caption)
                let result = try await analyzer.analyze(
                    videoAt: videoURL, workDirectory: jobDir, localeHint: hint
                ) { [weak self] stage, fraction in
                    Task { @MainActor in self?.applyAnalysisProgress(id, stage: stage, fraction: fraction) }
                }
                try Task.checkCancellation()
                try? Self.writeJSON(result, to: jobDir.appendingPathComponent(ImportCheckpoint.analysis))
                analysis = result
            }
            if let analysis {
                setDetail(id, .transcribing, ImportPlanner.transcribedDetail(analysis))
                setDetail(id, .readingText, ImportPlanner.overlaysDetail(analysis))
                setDetail(id, .pickingFrames, ImportPlanner.framesDetail(analysis))
            }
        }
        try Task.checkCancellation()

        // 4. Writing
        let draft: RecipeDraft
        let writer: WriterKind
        if plan.skipWriting, let storedDraft {
            draft = storedDraft.draft
            writer = storedDraft.writer
        } else {
            setStage(id, .writing)
            let images = await Self.loadCandidateImages(analysis, from: jobDir)
            let input = ExtractionInput(source: source, analysis: analysis, candidateImages: images)
            if input.isEmpty { throw RecipeWritingError.noRecipeFound }
            let result = try await makeWriterChain().write(input)
            try Task.checkCancellation()
            draft = RecipePostProcessor.finalize(result.draft, candidates: analysis?.candidates ?? [])
            writer = result.writer
            try? Self.writeJSON(DraftCheckpoint(draft: draft, writer: writer), to: jobDir.appendingPathComponent(ImportCheckpoint.draft))
        }
        setStage(id, .writing, fraction: 1, detail: ImportPlanner.writerDetail(writer))
        try Task.checkCancellation()

        // 5. Finishing
        setStage(id, .finishing)
        let images = try await Self.buildImages(
            analyzer: analyzer,
            videoURL: videoName.map { jobDir.appendingPathComponent($0) },
            analysis: analysis,
            draft: draft,
            jobDir: jobDir
        )
        try Task.checkCancellation()
        let stepFrames = Set(draft.steps.compactMap { $0.frameID }.filter { images.stillsByFrameID[$0] != nil })
        setDetail(id, .finishing, ImportPlanner.stillsDetail(count: stepFrames.count))

        try await complete(
            snap, jobDir: jobDir, draft: draft, writer: writer, source: source, analysis: analysis,
            images: images, videoName: videoName, videoIdentifier: videoIdentifier
        )
    }

    // MARK: Stage 1: source

    private func loadSource(_ snap: JobSnapshot, jobDir: URL) async -> SourceInfo {
        let sharedCaption = ImportPlanner.captionText(fromShared: snap.sharedText)
        var url = snap.sourceURLString.flatMap(URL.init(string:))
        if url == nil, let text = snap.sharedText { url = URLExtractor.firstURL(in: text) }
        guard let url else {
            return SourceInfo(platform: .other, url: nil, caption: sharedCaption)
        }
        let resolved = await LinkResolver(http: http).resolve(url)
        let platform = Platform.detect(from: resolved)
        var info: SourceInfo
        do {
            info = try await OEmbedClient(http: http).fetch(for: resolved)
        } catch {
            info = SourceInfo(platform: platform, url: resolved)
        }
        if info.caption?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true {
            info.caption = sharedCaption
        }
        if info.url == nil { info.url = resolved }

        let coverData: Data?
        if let thumbURL = info.thumbnailURL { coverData = await downloadImage(thumbURL) } else { coverData = nil }
        if let recipe = fetchRecipe(snap.recipeID) {
            if recipe.status == .importing, let title = ImportPlanner.titleFromCaption(info.caption) { recipe.title = title }
            recipe.platform = info.platform == .other ? platform : info.platform
            recipe.sourceURLString = info.url?.absoluteString
            recipe.authorName = info.authorName
            recipe.caption = info.caption
            recipe.thumbnailURLString = info.thumbnailURL?.absoluteString
            if let coverData {
                recipe.thumbnailData = await Task.detached { ImageResizer.jpeg(from: coverData, maxDimension: 400) }.value
                let cover = await Task.detached { ImageResizer.jpeg(from: coverData, maxDimension: 1080) }.value
                if let cover { try? cover.write(to: jobDir.appendingPathComponent(ImportCheckpoint.cover), options: .atomic) }
            }
            save()
        }
        return info
    }

    private func downloadImage(_ url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        guard let (data, response) = try? await http.send(request),
              (200..<300).contains(response.statusCode), !data.isEmpty else { return nil }
        return data
    }

    // MARK: Stage 2: video

    private func acquireVideo(_ snap: JobSnapshot, jobDir: URL) async throws -> (fileName: String?, identifier: String?) {
        // A chosen Photos asset (latest video, retry) is exported into the job directory.
        if let identifier = snap.videoIdentifier {
            do {
                let name = try await PhotosVideoSource.export(identifier: identifier, toDirectory: jobDir)
                return (name, identifier)
            } catch {
                if Task.isCancelled { throw CancellationError() }
                throw ImportError.photosExportFailed
            }
        }
        // "Attach the next video I save": the first video created after the job started.
        if snap.attachNext, PhotosVideoSource.isAccessGranted {
            let deadline = Date().addingTimeInterval(Self.attachWaitSeconds)
            while true {
                if let video = PhotosVideoSource.firstVideo(createdAfter: snap.createdAt) {
                    do {
                        let name = try await PhotosVideoSource.export(identifier: video.identifier, toDirectory: jobDir)
                        return (name, video.identifier)
                    } catch {
                        if Task.isCancelled { throw CancellationError() }
                        return (nil, nil)
                    }
                }
                if Date() >= deadline { break }
                setDetail(snap.id, .gettingVideo, "Waiting for the video you save…")
                try await Task.sleep(nanoseconds: 3_000_000_000)
            }
        }
        return (nil, nil)
    }

    // MARK: Stage 3/4 helpers

    private static func languageHint(for caption: String?) -> String? {
        guard let caption, caption.count >= 20 else { return nil }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(caption)
        guard let language = recognizer.dominantLanguage,
              (recognizer.languageHypotheses(withMaximum: 1)[language] ?? 0) > 0.6 else { return nil }
        return ImportPlanner.localeHint(
            languageCode: language.rawValue,
            deviceLanguageCode: Locale.current.language.languageCode?.identifier
        )
    }

    private func applyAnalysisProgress(_ id: UUID, stage: ImportStage, fraction: Double) {
        guard let job = fetchJob(id),
              let current = Self.stageOrder.firstIndex(of: job.stage),
              let incoming = Self.stageOrder.firstIndex(of: stage),
              incoming >= current, incoming <= Self.stageOrder.firstIndex(of: .pickingFrames)! else { return }
        setStage(id, stage, fraction: fraction, throttled: true)
    }

    private func makeWriterChain() -> RecipeWriterChain {
        let preference = defaults.string(forKey: SettingsKey.writerPreference)
            .flatMap(WriterPreference.init(rawValue:)) ?? .automatic
        func url(from string: String?) -> URL? {
            guard let s = string?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
            return URL(string: s)
        }
        let backend = url(from: defaults.string(forKey: SettingsKey.backendURL))
            ?? url(from: Bundle.main.object(forInfoDictionaryKey: InfoPlistKey.defaultBackendURL) as? String)
        return RecipeWriterChain.standard(
            preference: preference, backendURL: backend, onDevice: onDeviceWriter, http: http
        )
    }

    private static func loadCandidateImages(_ analysis: VideoAnalysis?, from dir: URL) async -> [String: Data] {
        guard let candidates = analysis?.candidates, !candidates.isEmpty else { return [:] }
        return await Task.detached {
            var result: [String: Data] = [:]
            for c in candidates {
                if let data = try? Data(contentsOf: dir.appendingPathComponent(c.fileName)) { result[c.id] = data }
            }
            return result
        }.value
    }

    // MARK: Stage 5: still images

    private nonisolated static func buildImages(
        analyzer: any VideoAnalyzing,
        videoURL: URL?,
        analysis: VideoAnalysis?,
        draft: RecipeDraft,
        jobDir: URL
    ) async throws -> FinishedImages {
        var images = FinishedImages()
        let candidates = analysis?.candidates ?? []
        let byID = Dictionary(candidates.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })

        func fullFrame(_ candidate: FrameCandidate) async throws -> Data? {
            if let videoURL {
                do {
                    return try await analyzer.extractStill(videoAt: videoURL, time: candidate.time, maxDimension: 1080)
                } catch is CancellationError {
                    throw CancellationError()
                } catch {
                    // Fall back to the 512 px candidate below.
                }
            }
            return try? Data(contentsOf: jobDir.appendingPathComponent(candidate.fileName))
        }

        var heroCandidate = draft.heroFrameID.flatMap { byID[$0] }
        if heroCandidate == nil { heroCandidate = draft.steps.lazy.compactMap { $0.frameID.flatMap { byID[$0] } }.first }
        if heroCandidate == nil { heroCandidate = candidates.max(by: { $0.score < $1.score }) }

        var wanted: [String] = []
        for step in draft.steps {
            if let f = step.frameID, byID[f] != nil, !wanted.contains(f) { wanted.append(f) }
        }
        if let hero = heroCandidate, !wanted.contains(hero.id) { wanted.append(hero.id) }

        for frameID in wanted {
            try Task.checkCancellation()
            guard let candidate = byID[frameID], let data = try await fullFrame(candidate) else { continue }
            images.stillsByFrameID[frameID] = data
            images.timeByFrameID[frameID] = candidate.time
        }
        if let hero = heroCandidate, let data = images.stillsByFrameID[hero.id] {
            images.heroData = data
            images.heroTime = hero.time
        } else if let cover = try? Data(contentsOf: jobDir.appendingPathComponent(ImportCheckpoint.cover)) {
            // Link-only imports use the oEmbed cover as the hero.
            images.heroData = cover
        }
        if let hero = images.heroData {
            images.thumbnailData = ImageResizer.jpeg(from: hero, maxDimension: 400)
        }
        return images
    }

    // MARK: Completion and failure

    private func complete(
        _ snap: JobSnapshot,
        jobDir: URL,
        draft: RecipeDraft,
        writer: WriterKind,
        source: SourceInfo,
        analysis: VideoAnalysis?,
        images: FinishedImages,
        videoName: String?,
        videoIdentifier: String?
    ) async throws {
        guard fetchRecipe(snap.recipeID) != nil, fetchJob(snap.id) != nil else { throw CancellationError() }
        let library = self.library
        let recipeID = snap.recipeID

        if let analysis {
            await Task.detached { try? library.storeCandidates(analysis, from: jobDir, recipeID: recipeID) }.value
        }
        // Re-fetch: the person may have cancelled while the frames were being copied.
        guard let recipe = fetchRecipe(recipeID), let job = fetchJob(snap.id) else { throw CancellationError() }

        // Keep the video unless it lives in Photos.
        if let videoIdentifier {
            recipe.videoLocalIdentifier = videoIdentifier
            recipe.videoFileName = nil
        } else if let videoName {
            let fm = FileManager.default
            let ext = (videoName as NSString).pathExtension
            let fileName = "\(recipeID.uuidString).\(ext.isEmpty ? "mov" : ext)"
            do {
                try fm.createDirectory(at: library.videosDirectory, withIntermediateDirectories: true)
                let destination = library.videoURL(fileName: fileName)
                try? fm.removeItem(at: destination)
                try fm.moveItem(at: jobDir.appendingPathComponent(videoName), to: destination)
                recipe.videoFileName = fileName
            } catch {
                // The recipe is still complete; it just can't replay the clip.
            }
        }

        RecipeMapper.apply(
            draft: draft, writer: writer, source: source, images: images,
            videoDuration: analysis?.duration, collectionName: snap.collectionName,
            to: recipe, in: context
        )

        job.stage = .done
        job.progress = 1
        job.errorMessage = nil
        job.updatedAt = Date()
        save()
        background.update(progress: 1, subtitle: "Ready")
        try? FileManager.default.removeItem(at: jobDir)
        ImportNotifier.postRecipeReady(recipeID: recipeID, title: recipe.title)
    }

    private func fail(_ id: UUID, _ error: Error) {
        guard let job = fetchJob(id) else { return }
        job.stage = .failed
        job.errorMessage = ImportPlanner.friendlyMessage(for: error)
        job.updatedAt = Date()
        if let recipeID = job.recipeID, let recipe = fetchRecipe(recipeID) { recipe.status = .failed }
        save()
    }

    // MARK: Job progress

    func setStage(_ id: UUID, _ stage: ImportStage, fraction: Double = 0, detail: String? = nil, throttled: Bool = false) {
        guard let job = fetchJob(id) else { return }
        let hasVideo = job.videoFileName != nil || job.videoLocalIdentifier != nil || job.attachNextSavedVideo
        let changed = job.stage != stage || detail != nil
        job.stage = stage
        job.progress = max(job.progress, ImportPlanner.overallProgress(stage: stage, fraction: fraction, hasVideo: hasVideo))
        if let detail {
            var details = job.stageDetails
            details[stage.rawValue] = detail
            job.stageDetails = details
            job.detail = detail
        }
        job.updatedAt = Date()
        background.update(progress: job.progress, subtitle: stage.title)
        if !throttled || changed || Date().timeIntervalSince(lastSave) > 0.5 { save() }
    }

    /// Sets a stage's one-line result without moving the job to that stage.
    func setDetail(_ id: UUID, _ stage: ImportStage, _ detail: String) {
        guard let job = fetchJob(id) else { return }
        var details = job.stageDetails
        details[stage.rawValue] = detail
        job.stageDetails = details
        job.detail = detail
        job.updatedAt = Date()
        save()
    }

    // MARK: JSON

    nonisolated static func readJSON<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    nonisolated static func writeJSON<T: Encodable>(_ value: T, to url: URL) throws {
        try JSONEncoder().encode(value).write(to: url, options: .atomic)
    }
}
#endif
