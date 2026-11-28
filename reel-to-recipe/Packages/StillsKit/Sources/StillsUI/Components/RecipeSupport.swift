#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import StillsCore
import StillsData

/// Shared on-disk library (frames, videos); nil if Application Support is unavailable.
enum StillsLibrary {
    static let shared: FrameLibrary? = try? FrameLibrary.default()
}

/// Amount text for an ingredient at a servings scale ("1½ tbsp", "200 g", "2").
func ingredientAmount(_ ing: Ingredient, scale: Double, system: UnitSystem) -> String {
    QuantityFormatter.format(
        quantity: ing.quantity,
        unit: ing.unit,
        quantityText: ing.quantityText,
        scale: scale,
        system: system
    )
}

/// Name with its preparation note ("garlic, minced").
func ingredientTitle(_ ing: Ingredient) -> String {
    if let note = ing.note, !note.isEmpty { return "\(ing.name), \(note)" }
    return ing.name
}

/// "200 g wheat noodles" style single line.
func ingredientLine(_ ing: Ingredient, scale: Double, system: UnitSystem) -> String {
    let amount = ingredientAmount(ing, scale: scale, system: system)
    return amount.isEmpty ? ingredientTitle(ing) : "\(amount) \(ingredientTitle(ing))"
}

/// Plain-text version of a recipe for the share sheet.
enum RecipeText {
    static func plain(_ recipe: Recipe, servings: Int, system: UnitSystem) -> String {
        let scale = Double(servings) / Double(max(1, recipe.servings))
        var lines: [String] = [recipe.displayTitle]
        var credit = ""
        if let a = recipe.authorLabel { credit = "From \(a) on \(recipe.platform.displayName)" }
        if let url = recipe.sourceURL { credit += (credit.isEmpty ? "" : " — ") + url.absoluteString }
        if !credit.isEmpty { lines.append(credit) }
        lines.append("")
        var serves = "Serves \(servings)"
        if let m = recipe.displayMinutes { serves += " · \(StillsFormat.minutes(m))" }
        lines.append(serves)
        lines.append("")
        lines.append("Ingredients")
        for ing in recipe.sortedIngredients {
            lines.append("- " + ingredientLine(ing, scale: scale, system: system))
        }
        lines.append("")
        lines.append("Steps")
        for (i, step) in recipe.sortedSteps.enumerated() {
            lines.append("\(i + 1). \(step.text)")
        }
        if !recipe.notes.isEmpty {
            lines.append("")
            lines.append("Notes")
            lines.append(contentsOf: recipe.notes)
        }
        return lines.joined(separator: "\n")
    }
}

/// Wrapping row layout for tags and chips.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var usedWidth: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                y += rowHeight + spacing
                x = 0
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            usedWidth = max(usedWidth, x - spacing)
        }
        return CGSize(width: usedWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                y += rowHeight + spacing
                x = bounds.minX
                rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
#endif
