import Foundation

/// JSON body POSTed to the backend's `/extract-recipe` endpoint (snake_case keys).
public struct ExtractionRequestBody: Codable, Sendable, Equatable {
    public struct Frame: Codable, Sendable, Equatable {
        public var id: String
        public var time: Double
        /// Base64-encoded JPEG.
        public var jpegBase64: String

        public init(id: String, time: Double, jpegBase64: String) {
            self.id = id
            self.time = time
            self.jpegBase64 = jpegBase64
        }

        enum CodingKeys: String, CodingKey {
            case id, time
            case jpegBase64 = "jpeg_base64"
        }
    }

    /// Wire-format version; the backend rejects versions it does not know.
    public var version: Int
    public var source: SourceInfo
    public var duration: Double?
    public var transcript: [TranscriptSegment]
    public var overlays: [TextOverlay]
    public var frames: [Frame]
    public var localeIdentifier: String?

    public init(
        version: Int = 1,
        source: SourceInfo,
        duration: Double? = nil,
        transcript: [TranscriptSegment] = [],
        overlays: [TextOverlay] = [],
        frames: [Frame] = [],
        localeIdentifier: String? = nil
    ) {
        self.version = version
        self.source = source
        self.duration = duration
        self.transcript = transcript
        self.overlays = overlays
        self.frames = frames
        self.localeIdentifier = localeIdentifier
    }

    enum CodingKeys: String, CodingKey {
        case version, source, duration, transcript, overlays, frames
        case localeIdentifier = "locale_identifier"
    }
}

/// JSON returned by the backend: exactly one of `recipe` or `error` is set.
public struct ExtractionResponseBody: Codable, Sendable, Equatable {
    public struct ErrorInfo: Codable, Sendable, Equatable {
        /// One of: "bad_request", "no_recipe", "refused", "rate_limited", "upstream", "unauthorized".
        public var code: String
        public var message: String

        public init(code: String, message: String) {
            self.code = code
            self.message = message
        }
    }

    public var recipe: RecipeDraft?
    public var error: ErrorInfo?
    /// Which model wrote the recipe (for diagnostics).
    public var model: String?

    public init(recipe: RecipeDraft? = nil, error: ErrorInfo? = nil, model: String? = nil) {
        self.recipe = recipe
        self.error = error
        self.model = model
    }
}

/// Shared JSON coders for the backend wire format. Wire types declare snake_case
/// `CodingKeys` themselves, so no key strategy is used.
public enum ExtractionWire {
    public static var encoder: JSONEncoder {
        let e = JSONEncoder()
        e.outputFormatting = [.sortedKeys]
        return e
    }

    public static var decoder: JSONDecoder {
        JSONDecoder()
    }
}
