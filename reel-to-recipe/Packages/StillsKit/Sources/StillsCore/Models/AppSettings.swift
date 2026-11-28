import Foundation

/// Which engines the app may use to write recipes.
public enum WriterPreference: String, Codable, Sendable, CaseIterable, Hashable {
    /// Cloud (if a backend is configured) → on-device → heuristic.
    case automatic
    /// Never send anything off the phone: on-device → heuristic.
    case onDeviceOnly

    public var title: String {
        switch self {
        case .automatic: "Best available"
        case .onDeviceOnly: "On this iPhone only"
        }
    }
}

/// Metric or US customary units for display.
public enum UnitSystem: String, Codable, Sendable, CaseIterable, Hashable {
    case metric
    case us

    public var title: String {
        switch self {
        case .metric: "Metric"
        case .us: "US"
        }
    }
}

/// `UserDefaults` / `@AppStorage` keys and Info.plist keys shared by the app and extension.
public enum SettingsKey {
    /// Backend base URL string, e.g. "https://<project>.supabase.co/functions/v1".
    public static let backendURL = "stills.backendURL"
    /// `WriterPreference.rawValue`.
    public static let writerPreference = "stills.writerPreference"
    /// `UnitSystem.rawValue`.
    public static let unitSystem = "stills.unitSystem"
    /// Bool: default for "Attach the next video I save" in the share sheet.
    public static let attachNextSavedVideo = "stills.attachNextSavedVideo"
}

public enum InfoPlistKey {
    /// App Group identifier shared by the app and share extension.
    public static let appGroupIdentifier = "StillsAppGroupIdentifier"
    /// Optional default backend URL baked in at build time.
    public static let defaultBackendURL = "StillsBackendURL"
}

public enum AppConstants {
    /// Suffix appended to the app's bundle identifier for the import background task.
    public static let importTaskSuffix = ".import"
    /// Path of the extraction endpoint relative to the backend base URL.
    public static let extractPath = "extract-recipe"
}
