import Foundation

/// Names of the files an import keeps in its work directory so it can resume.
public enum ImportCheckpoint {
    public static let source = "source.json"
    public static let analysis = "analysis.json"
    public static let draft = "draft.json"
    public static let cover = "cover.jpg"
}

/// The finished draft plus the engine that wrote it (`draft.json`).
public struct DraftCheckpoint: Codable, Sendable, Equatable {
    public var draft: RecipeDraft
    public var writer: WriterKind

    public init(draft: RecipeDraft, writer: WriterKind) {
        self.draft = draft
        self.writer = writer
    }
}

/// Which stages a resumed import can skip because their checkpoint exists.
public struct ResumePlan: Sendable, Equatable {
    public var skipSource: Bool
    public var skipVideo: Bool
    public var skipAnalysis: Bool
    public var skipWriting: Bool
}

/// Pure decisions of the import pipeline: progress weighting, stage-detail strings, titles,
/// language hints, error wording and resume points.
public enum ImportPlanner {
    // MARK: Progress

    /// Stages in the order the pipeline runs them, with their share of the overall progress.
    static func weights(hasVideo: Bool) -> [(ImportStage, Double)] {
        if hasVideo {
            return [
                (.readingCaption, 0.05), (.gettingVideo, 0.10), (.transcribing, 0.30),
                (.readingText, 0.20), (.pickingFrames, 0.10), (.writing, 0.15), (.finishing, 0.10),
            ]
        }
        return [
            (.readingCaption, 0.20), (.gettingVideo, 0.05), (.writing, 0.55), (.finishing, 0.20),
        ]
    }

    /// Overall 0...1 progress when `stage` is `fraction` (0...1) complete.
    public static func overallProgress(stage: ImportStage, fraction: Double, hasVideo: Bool) -> Double {
        switch stage {
        case .queued, .failed: return 0
        case .done: return 1
        default: break
        }
        let f = min(max(fraction.isFinite ? fraction : 0, 0), 1)
        let table = weights(hasVideo: hasVideo)
        let order: [ImportStage] = [.readingCaption, .gettingVideo, .transcribing, .readingText, .pickingFrames, .writing, .finishing]
        var done = 0.0
        for s in order {
            let w = table.first(where: { $0.0 == s })?.1 ?? 0
            if s == stage { return min(done + w * f, 1) }
            done += w
        }
        return done
    }

    // MARK: Detail strings

    private static func count(_ n: Int, _ singular: String, _ plural: String) -> String {
        "\(n) \(n == 1 ? singular : plural)"
    }

    public static func wordCount(in transcript: [TranscriptSegment]) -> Int {
        transcript.reduce(0) { $0 + $1.text.split(whereSeparator: { $0.isWhitespace }).count }
    }

    public static func transcribedDetail(_ analysis: VideoAnalysis) -> String {
        let n = wordCount(in: analysis.transcript)
        return n == 0 ? "No speech found" : "\(count(n, "word", "words")) transcribed"
    }

    public static func overlaysDetail(_ analysis: VideoAnalysis) -> String {
        let n = analysis.overlays.count
        return n == 0 ? "No on-screen text" : "\(count(n, "text overlay", "text overlays")) found"
    }

    public static func framesDetail(_ analysis: VideoAnalysis) -> String {
        let n = analysis.candidates.count
        return n == 0 ? "No frames picked" : "\(count(n, "sharp frame", "sharp frames")) picked"
    }

    public static func writerDetail(_ kind: WriterKind) -> String {
        switch kind {
        case .cloud: "Written with Claude"
        case .onDevice: "Written on this iPhone"
        case .heuristic: "Read from the caption"
        }
    }

    public static func stillsDetail(count n: Int) -> String {
        n == 0 ? "Using the cover image" : "\(count(n, "step photo", "step photos")) saved"
    }

    // MARK: Titles and language

    /// First meaningful line of a caption, without links, truncated at a word boundary.
    public static func titleFromCaption(_ caption: String?, maxLength: Int = 60) -> String? {
        guard let caption else { return nil }
        for rawLine in caption.split(whereSeparator: { $0.isNewline }) {
            let words = rawLine.split(whereSeparator: { $0.isWhitespace }).filter {
                !$0.lowercased().hasPrefix("http") && !$0.hasPrefix("#") && !$0.hasPrefix("@")
            }
            let line = words.joined(separator: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if line.isEmpty { continue }
            if line.count <= maxLength { return line }
            var cut = String(line.prefix(maxLength))
            if let space = cut.lastIndex(of: " "), cut.distance(from: cut.startIndex, to: space) > maxLength / 2 {
                cut = String(cut[..<space])
            }
            return cut.trimmingCharacters(in: .whitespaces) + "…"
        }
        return nil
    }

    /// Title for the placeholder: caption's first line, else the link's host, else "New recipe".
    public static func placeholderTitle(caption: String?, url: URL?) -> String {
        if let t = titleFromCaption(caption) { return t }
        if var host = url?.host, !host.isEmpty {
            if host.hasPrefix("www.") { host.removeFirst(4) }
            return host
        }
        return "New recipe"
    }

    /// The caption text with links removed (for shared "caption + link" text).
    public static func captionText(fromShared text: String?) -> String? {
        guard let text else { return nil }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            line.split(separator: " ", omittingEmptySubsequences: true)
                .filter { !$0.lowercased().hasPrefix("http") }
                .joined(separator: " ")
        }
        let joined = lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : joined
    }

    /// Speech-recognition locale hint: nil (use the device locale) when the caption's language
    /// is unknown or already the device language; otherwise the language code.
    public static func localeHint(languageCode: String?, deviceLanguageCode: String?) -> String? {
        guard let code = languageCode?.lowercased(), !code.isEmpty, code != "und" else { return nil }
        let base = code.split(separator: "-").first.map(String.init) ?? code
        if let device = deviceLanguageCode?.lowercased(), device == base { return nil }
        if deviceLanguageCode == nil && base == "en" { return nil }
        return code
    }

    // MARK: Errors

    public static let noRecipeMessage = "Couldn't find a recipe in this video's caption, audio or on-screen text."

    public static func friendlyMessage(for error: Error) -> String {
        if let e = error as? RecipeWritingError {
            switch e {
            case .noRecipeFound: return noRecipeMessage
            case .transient: return "Couldn't reach the recipe writer. Check your connection and try again."
            case .refused: return "The recipe writer declined this video. Try again or add the video itself."
            case .unavailable, .invalidOutput: return "Couldn't write the recipe. Try again in a moment."
            }
        }
        if let e = error as? LocalizedError, let d = e.errorDescription { return d }
        return "Something went wrong while building this recipe. Try again."
    }

    // MARK: Resume

    public static func resumePlan(hasSource: Bool, hasVideoFile: Bool, hasAnalysis: Bool, hasDraft: Bool) -> ResumePlan {
        ResumePlan(
            skipSource: hasSource,
            skipVideo: hasVideoFile,
            skipAnalysis: hasAnalysis && hasVideoFile,
            // A draft is only reusable when the candidate frames it refers to are still there.
            skipWriting: hasDraft && (hasAnalysis || !hasVideoFile)
        )
    }
}
