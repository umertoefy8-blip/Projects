#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import StillsCore
import StillsData

/// Static pill label: tags, step counts, timestamps.
public struct Chip: View {
    public enum Style {
        /// Sand pill, ink text (recipe tags).
        case tag
        /// Dark translucent pill for text over photos.
        case onPhoto
        /// Green pill.
        case green
    }

    private let title: String
    private let systemImage: String?
    private let style: Style

    public init(_ title: String, systemImage: String? = nil, style: Style = .tag) {
        self.title = title
        self.systemImage = systemImage
        self.style = style
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let systemImage {
                Image(systemName: systemImage).accessibilityHidden(true)
            }
            Text(title)
        }
        .font(style == .tag ? Font.footnote.weight(.medium) : Font.caption2.weight(.semibold))
        .foregroundStyle(foreground)
        .padding(.horizontal, style == .tag ? 12 : 8)
        .padding(.vertical, style == .tag ? 6 : 3)
        .background(Capsule().fill(background))
    }

    private var foreground: Color {
        switch style {
        case .tag: StillsColor.ink
        case .onPhoto, .green: .white
        }
    }

    private var background: Color {
        switch style {
        case .tag: StillsColor.chip
        case .onPhoto: StillsColor.photoOverlay
        case .green: StillsColor.green
        }
    }
}

/// Selectable filter chip (Library). 44 pt touch target, 36 pt visual.
public struct FilterChip: View {
    private let title: String
    private let isSelected: Bool
    private let action: () -> Void

    public init(_ title: String, isSelected: Bool, action: @escaping () -> Void) {
        self.title = title
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? Color.white : StillsColor.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(Capsule().fill(isSelected ? StillsColor.ink : StillsColor.surface))
                .overlay(Capsule().stroke(isSelected ? Color.clear : StillsColor.border, lineWidth: 1))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// "Caption", "Said", "On screen", "Seen only", "Guessed".
public struct SourceBadge: View {
    private let source: IngredientSource

    public init(_ source: IngredientSource) {
        self.source = source
    }

    private var isWarning: Bool { source == .inferred || source == .seen }

    public var body: some View {
        Text(source.label)
            .font(.caption2.weight(isWarning ? .bold : .semibold))
            .foregroundStyle(isWarning ? StillsColor.warningText : StillsColor.bodySecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(isWarning ? StillsColor.warningBadge : StillsColor.chip)
            )
            .accessibilityLabel("Source: \(source.label)")
    }
}

/// One row of the Processing stage list.
public enum StageStatus {
    case done, active, pending
}

public struct StageRow<Accessory: View>: View {
    public typealias Status = StageStatus

    private let title: String
    private let detail: String?
    private let status: Status
    private let accessory: Accessory

    public init(title: String, detail: String? = nil, status: Status, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.detail = detail
        self.status = status
        self.accessory = accessory()
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 12) {
            icon
                .frame(width: 28, height: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(status == .pending ? StillsColor.pendingText : StillsColor.ink)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(StillsColor.secondaryText)
                }
                accessory
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let state: String
        switch status {
        case .done: state = "done"
        case .active: state = "in progress"
        case .pending: state = "waiting"
        }
        if let detail, !detail.isEmpty { return "\(title), \(state). \(detail)" }
        return "\(title), \(state)"
    }

    @ViewBuilder
    private var icon: some View {
        switch status {
        case .done:
            Image(systemName: "checkmark")
                .font(.system(size: 13, weight: .heavy))
                .foregroundStyle(Color.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(StillsColor.green))
        case .active:
            ProgressView()
                .progressViewStyle(.circular)
                .tint(StillsColor.accent)
        case .pending:
            Circle()
                .stroke(Color(hex: 0xD9D2C7), lineWidth: 2)
                .frame(width: 20, height: 20)
        }
    }
}

public extension StageRow where Accessory == EmptyView {
    init(title: String, detail: String? = nil, status: Status) {
        self.init(title: title, detail: detail, status: status) { EmptyView() }
    }
}

/// Library grid card: photo, step-count chip, title, "25 min · TikTok".
public struct RecipeCard: View {
    private let recipe: Recipe

    public init(recipe: Recipe) {
        self.recipe = recipe
    }

    public var body: some View {
        let steps = recipe.steps?.count ?? 0
        VStack(alignment: .leading, spacing: 8) {
            Color.clear
                .aspectRatio(0.8, contentMode: .fit)
                .overlay {
                    PhotoView(data: recipe.thumbnailData ?? recipe.heroImageData, seed: placeholderSeed(recipe.id))
                }
                .overlay(alignment: .bottomLeading) {
                    if steps > 0 {
                        Chip("\(steps) \(steps == 1 ? "step" : "steps")", style: .onPhoto)
                            .padding(8)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            Text(recipe.displayTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(StillsColor.ink)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
            Text(recipe.cardSubtitle)
                .font(.footnote)
                .foregroundStyle(StillsColor.secondaryText)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(steps: steps))
    }

    private func accessibilityText(steps: Int) -> String {
        var parts = [recipe.displayTitle]
        if let m = recipe.displayMinutes { parts.append(StillsFormat.minutes(m)) }
        parts.append(recipe.platform.cardLabel)
        if steps > 0 { parts.append("\(steps) steps") }
        return parts.joined(separator: ", ")
    }
}
#endif
