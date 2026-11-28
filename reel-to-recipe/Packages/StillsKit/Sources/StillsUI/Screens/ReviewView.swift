#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import SwiftData
import StillsCore
import StillsData
import StillsImport

/// "Check the recipe": confirm amounts that weren't said out loud.
public struct ReviewView: View {
    private let recipeID: UUID

    public init(recipeID: UUID) {
        self.recipeID = recipeID
    }

    public var body: some View {
        RecipeLookup(id: recipeID) { recipe in
            ReviewContent(recipe: recipe)
        }
    }
}

private struct EditTarget: Identifiable {
    let id = UUID()
    let ingredient: Ingredient
}

private struct WatchTarget: Identifiable {
    let id = UUID()
    let start: Double
    let end: Double
}

struct ReviewContent: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppRouter.self) private var router: AppRouter?
    @AppStorage(SettingsKey.unitSystem) private var unitSystemRaw = UnitSystem.metric.rawValue

    let recipe: Recipe

    @State private var watching: WatchTarget?
    @State private var editing: EditTarget?

    private var system: UnitSystem { UnitSystem(rawValue: unitSystemRaw) ?? .metric }

    var body: some View {
        let ingredients = recipe.sortedIngredients
        let flagged = recipe.ingredientsNeedingReview.count
        let total = ingredients.count
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                topBar
                banner(flagged: flagged, total: total)
                HStack(alignment: .firstTextBaseline) {
                    Text("Ingredients")
                        .stillsHeading(.title3)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Text("Serves \(recipe.servings)")
                        .font(.footnote)
                        .foregroundStyle(StillsColor.secondaryText)
                }
                VStack(spacing: 8) {
                    ForEach(ingredients, id: \.persistentModelID) { ing in
                        if ing.needsReview && !ing.isConfirmed {
                            flaggedRow(ing)
                        } else {
                            normalRow(ing)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .background(StillsColor.ground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { saveBar }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $watching) { target in
            ClipPlayerView(recipe: recipe, start: target.start, end: target.end)
        }
        .sheet(item: $editing) { target in
            EditAmountSheet(ingredient: target.ingredient)
        }
    }

    // MARK: Pieces

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(StillsColor.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Back")
            Spacer()
            Text("Check the recipe")
                .stillsHeading(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Save", action: save)
                .font(.headline.weight(.bold))
                .foregroundStyle(StillsColor.accentText)
                .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
        }
        .padding(.leading, -10)
    }

    private func banner(flagged: Int, total: Int) -> some View {
        let confirmed = total - flagged
        let ok = flagged == 0
        let rest: String
        if ok {
            rest = "Everything looks good."
        } else if flagged == 1 {
            rest = "One amount wasn’t said out loud — check it before saving."
        } else {
            rest = "\(flagged) amounts weren’t said out loud — check them before saving."
        }
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: ok ? "checkmark.circle" : "exclamationmark.triangle")
                .font(.system(size: 18, weight: .semibold))
                .padding(.top, 1)
                .accessibilityHidden(true)
            Text("**\(confirmed) of \(total) ingredients confirmed.** \(rest)")
                .font(.subheadline)
            Spacer(minLength: 0)
        }
        .foregroundStyle(ok ? StillsColor.greenText : StillsColor.warningText)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(ok ? StillsColor.greenBackground : StillsColor.warningBackground)
        )
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("reviewBanner")
    }

    private func amount(_ ing: Ingredient) -> String {
        QuantityFormatter.format(
            quantity: ing.quantity,
            unit: ing.unit,
            quantityText: ing.quantityText,
            scale: 1,
            system: system
        )
    }

    private func itemLabel(_ ing: Ingredient) -> String {
        if let note = ing.note, !note.isEmpty { return "\(ing.name), \(note)" }
        return ing.name
    }

    private func normalRow(_ ing: Ingredient) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(amount(ing))
                    .font(.subheadline.weight(.semibold))
                    .frame(minWidth: 64, alignment: .leading)
                Text(itemLabel(ing))
                    .font(.subheadline)
                    .foregroundStyle(StillsColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SourceBadge(ing.source)
            }
            .frame(minHeight: 40)
            .padding(.bottom, 8)
            Rectangle().fill(StillsColor.divider).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private func reason(_ ing: Ingredient) -> String {
        let when = ing.evidenceTime.map { " at \(StillsFormat.clock($0))" } ?? ""
        switch ing.source {
        case .inferred:
            return "Not clearly said or shown\(when). The amount is a guess from typical recipes."
        case .seen:
            return "Seen in the video\(when) but never named. The amount is estimated."
        default:
            return "We weren’t sure about this one\(when). Check the amount."
        }
    }

    private func flaggedRow(_ ing: Ingredient) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(amount(ing))
                    .font(.subheadline.weight(.semibold))
                    .frame(minWidth: 64, alignment: .leading)
                Text(itemLabel(ing))
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, alignment: .leading)
                SourceBadge(ing.source)
            }
            .foregroundStyle(StillsColor.ink)
            Text(reason(ing))
                .font(.footnote)
                .foregroundStyle(StillsColor.warningText)
            HStack(spacing: 8) {
                if recipe.hasVideo, let t = ing.evidenceTime {
                    Button {
                        watching = WatchTarget(start: max(0, t - 3), end: t + 4)
                    } label: {
                        Label("Watch \(StillsFormat.clock(t))", systemImage: "play.fill")
                            .labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityLabel("Watch \(ing.name) at \(StillsFormat.clock(t))")
                }
                Button("Edit amount") { editing = EditTarget(ingredient: ing) }
                    .buttonStyle(PillButtonStyle())
                    .accessibilityLabel("Edit amount of \(ing.name)")
                Button("Looks right") {
                    ing.isConfirmed = true
                    recipe.updatedAt = Date()
                }
                .buttonStyle(PillButtonStyle(filled: true))
                .accessibilityLabel("\(ing.name) looks right")
            }
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stillsCard(radius: 14, fill: StillsColor.warningRow, stroke: StillsColor.warningBorder)
        .accessibilityElement(children: .contain)
    }

    private var saveBar: some View {
        VStack(spacing: 8) {
            let steps = recipe.steps?.count ?? 0
            Text(recipe.hasVideo
                 ? "\(steps) steps, each with a photo from the video"
                 : "\(steps) steps")
                .font(.footnote)
                .foregroundStyle(StillsColor.secondaryText)
            Button("Save recipe", action: save)
                .buttonStyle(.stillsPrimary)
                .accessibilityIdentifier("saveRecipeButton")
        }
        .padding(.horizontal, 20)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .background(StillsColor.ground)
        .overlay(alignment: .top) { Rectangle().fill(StillsColor.border).frame(height: 1) }
    }

    private func save() {
        recipe.needsReview = false
        recipe.updatedAt = Date()
        try? modelContext.save()
        if let router {
            router.replaceAll(with: .recipe(recipe.id))
        } else {
            dismiss()
        }
    }
}

/// Sheet for fixing one ingredient's amount.
struct EditAmountSheet: View {
    @Environment(\.dismiss) private var dismiss
    let ingredient: Ingredient

    @State private var quantityText = ""
    @State private var unit = ""
    @State private var name = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Amount, e.g. 1½", text: $quantityText)
                        .keyboardType(.numbersAndPunctuation)
                        .accessibilityIdentifier("amountField")
                    TextField("Unit, e.g. tbsp, g, cloves", text: $unit)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Ingredient", text: $name)
                } footer: {
                    Text("Leave the amount empty for “to taste”.")
                }
            }
            .navigationTitle("Edit amount")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear {
            if let q = ingredient.quantity {
                quantityText = QuantityFormatter.fractionString(q)
            } else {
                quantityText = ingredient.quantityText ?? ""
            }
            unit = ingredient.unit ?? ""
            name = ingredient.name
        }
    }

    private func save() {
        let text = quantityText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
            ingredient.quantity = nil
            ingredient.quantityText = nil
        } else if let value = EditAmountSheet.parseQuantity(text) {
            ingredient.quantity = value
            ingredient.quantityText = nil
        } else {
            ingredient.quantity = nil
            ingredient.quantityText = text
        }
        let u = unit.trimmingCharacters(in: .whitespacesAndNewlines)
        ingredient.unit = u.isEmpty ? nil : (UnitCatalog.normalize(u) ?? u)
        ingredient.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        ingredient.isConfirmed = true
        ingredient.recipe?.updatedAt = Date()
        dismiss()
    }

    /// Parses "2", "1.5", "1,5", "1/2", "1 1/2" and unicode fractions via `QuantityParser`.
    static func parseQuantity(_ text: String) -> Double? {
        if let v = QuantityParser.parse(text).value { return v }
        let normalized = text.replacingOccurrences(of: ",", with: ".")
        if let d = Double(normalized) { return d }
        let parts = normalized.split(separator: " ").map(String.init)
        func fraction(_ s: String) -> Double? {
            let bits = s.split(separator: "/")
            guard bits.count == 2, let n = Double(bits[0]), let d = Double(bits[1]), d != 0 else { return nil }
            return n / d
        }
        if parts.count == 1 { return fraction(parts[0]) }
        if parts.count == 2, let whole = Double(parts[0]), let f = fraction(parts[1]) { return whole + f }
        return nil
    }
}

#Preview("Review") {
    let container = try! StillsSchema.makeContainer(inMemory: true)
    SampleData.insert(into: container.mainContext)
    let id = (try? container.mainContext.fetch(FetchDescriptor<Recipe>()))?
        .first(where: { $0.title == "Crispy chili oil noodles" })?.id ?? UUID()
    return NavigationStack { ReviewView(recipeID: id) }
        .modelContainer(container)
}
#endif
