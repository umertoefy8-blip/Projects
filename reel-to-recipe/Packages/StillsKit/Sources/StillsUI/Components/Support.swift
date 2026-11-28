#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import UIKit
import SwiftData
import Observation
import StillsCore
import StillsData

/// Time and label formatting shared by the screens.
public enum StillsFormat {
    /// 74 → "1:14".
    public static func clock(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        return "\(total / 60):" + String(format: "%02d", total % 60)
    }

    /// 25 → "25 min", 65 → "1 h 5 min", 120 → "2 h".
    public static func minutes(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) min" }
        let h = minutes / 60
        let m = minutes % 60
        return m == 0 ? "\(h) h" : "\(h) h \(m) min"
    }

    /// 240 → "4:00".
    public static func countdown(_ seconds: Int) -> String {
        let s = max(0, seconds)
        return "\(s / 60):" + String(format: "%02d", s % 60)
    }

    /// 240 → "4 min", 90 → "1 min 30 s", 45 → "45 s".
    public static func timerTitle(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) s" }
        let m = seconds / 60
        let s = seconds % 60
        return s == 0 ? "\(m) min" : "\(m) min \(s) s"
    }
}

extension Platform {
    /// Surface name used on cards ("Reels", "Shorts") as in the canvas.
    var cardLabel: String {
        switch self {
        case .instagram: "Reels"
        case .youtube: "Shorts"
        default: displayName
        }
    }
}

extension Recipe {
    /// Total minutes, falling back to prep + cook.
    var displayMinutes: Int? {
        if let totalMinutes, totalMinutes > 0 { return totalMinutes }
        let sum = (prepMinutes ?? 0) + (cookMinutes ?? 0)
        return sum > 0 ? sum : nil
    }

    /// "25 min · TikTok"
    var cardSubtitle: String {
        var parts: [String] = []
        if let m = displayMinutes { parts.append(StillsFormat.minutes(m)) }
        parts.append(platform.cardLabel)
        return parts.joined(separator: " · ")
    }

    /// Creator credit, e.g. "@noodlenights_".
    var authorLabel: String? {
        guard let a = authorName?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty else { return nil }
        return a
    }

    var displayTitle: String {
        title.isEmpty ? "New recipe" : title
    }
}

extension ImportStage {
    /// Past-tense title once the stage is complete.
    var doneTitle: String {
        switch self {
        case .gettingVideo: "Got the video"
        case .readingCaption: "Read the caption"
        case .transcribing: "Listened to the audio"
        case .readingText: "Read on-screen text"
        case .pickingFrames: "Picked step photos"
        case .writing: "Wrote the recipe"
        case .finishing: "Saved photos"
        default: title
        }
    }

    /// The stages listed on the Processing screen, in order.
    static let visibleStages: [ImportStage] = [
        .gettingVideo, .readingCaption, .transcribing, .readingText, .pickingFrames, .writing, .finishing,
    ]
}

/// Looks a recipe up by ID so a screen survives the row being deleted underneath it.
public struct RecipeLookup<Content: View>: View {
    @Query private var matches: [Recipe]
    private let content: (Recipe) -> Content

    public init(id: UUID, @ViewBuilder content: @escaping (Recipe) -> Content) {
        _matches = Query(filter: #Predicate<Recipe> { $0.id == id })
        self.content = content
    }

    public var body: some View {
        if let recipe = matches.first {
            content(recipe)
        } else {
            ZStack {
                StillsColor.ground.ignoresSafeArea()
                Text("This recipe is no longer available.")
                    .font(.subheadline)
                    .foregroundStyle(StillsColor.secondaryText)
            }
        }
    }
}

/// Navigation destinations inside the Recipes and Collections stacks.
public enum LibraryRoute: Hashable {
    case recipe(UUID)
    case processing(UUID)
    case review(UUID)
}

/// Holds a navigation stack's path so deep screens (Processing, Review) can replace it.
@MainActor @Observable
public final class AppRouter {
    public var path: [LibraryRoute] = []

    public init() {}

    public func show(_ route: LibraryRoute) {
        path.append(route)
    }

    /// Replace the whole stack with one screen (e.g. Review → Recipe).
    public func replaceAll(with route: LibraryRoute) {
        path = [route]
    }
}

struct RouteDestinations: ViewModifier {
    func body(content: Content) -> some View {
        content.navigationDestination(for: LibraryRoute.self) { route in
            switch route {
            case .recipe(let id): RecipeView(recipeID: id)
            case .processing(let id): ProcessingView(recipeID: id)
            case .review(let id): ReviewView(recipeID: id)
            }
        }
    }
}

extension View {
    func libraryRouteDestinations() -> some View { modifier(RouteDestinations()) }
}

/// Two-line round "dot" used as the warm placeholder plate.
struct PlaceholderPlate: View {
    var seed: Int

    private static let palettes: [(bg: UInt32, plate: UInt32, food: UInt32)] = [
        (0x2B211B, 0xF1ECE4, 0xB8401F),
        (0x3E4A3D, 0xEFEAE2, 0xE58A5A),
        (0x5A3B28, 0xE9C98A, 0xD9543A),
        (0xCDB89C, 0xA8703F, 0x9A6233),
        (0x2F2A26, 0x1C1917, 0xD08A3C),
    ]

    var body: some View {
        let p = Self.palettes[abs(seed) % Self.palettes.count]
        GeometryReader { geo in
            let d = min(geo.size.width, geo.size.height)
            ZStack {
                Color(hex: p.bg)
                Circle().fill(Color(hex: p.plate)).frame(width: d * 0.68, height: d * 0.68)
                Circle().fill(Color(hex: p.food)).frame(width: d * 0.42, height: d * 0.42)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// Shows JPEG data filling its frame, or a warm placeholder. Always hidden from VoiceOver.
public struct PhotoView: View {
    private let data: Data?
    private let seed: Int
    private let contentMode: ContentMode

    public init(data: Data?, seed: Int = 0, contentMode: ContentMode = .fill) {
        self.data = data
        self.seed = seed
        self.contentMode = contentMode
    }

    public var body: some View {
        Color.clear
            .overlay {
                if let data, let image = UIImage(data: data) {
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: contentMode)
                } else {
                    PlaceholderPlate(seed: seed)
                }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// Thin determinate progress bar.
public struct StillsProgressBar: View {
    private let value: Double
    private let height: CGFloat

    public init(value: Double, height: CGFloat = 6) {
        self.value = value
        self.height = height
    }

    public var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(StillsColor.chip)
                Capsule()
                    .fill(StillsColor.accent)
                    .frame(width: max(height, geo.size.width * CGFloat(min(1, max(0, value)))))
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// Seeds a placeholder from a recipe's ID so each looks different but stays stable.
func placeholderSeed(_ id: UUID) -> Int {
    Int(id.uuid.0)
}
#endif
