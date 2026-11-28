#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import SwiftData
import StillsCore
import StillsData

private struct IngredientEdit: Identifiable {
    let id = UUID()
    var original: Ingredient?
    var quantityText: String
    var unit: String
    var name: String
    var note: String
}

private struct StepEdit: Identifiable {
    let id = UUID()
    var original: RecipeStep?
    var text: String
}

/// Edit title, servings, ingredient lines and step texts; delete the recipe.
/// Works on a draft copy and only touches the recipe when "Save" is tapped.
public struct RecipeEditView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    private let recipe: Recipe
    private let onDeleted: () -> Void

    @State private var title: String
    @State private var servings: Int
    @State private var ingredients: [IngredientEdit]
    @State private var steps: [StepEdit]
    @State private var confirmDelete = false
    @State private var deleted = false

    /// `onDeleted` runs after the recipe and its files were removed.
    public init(recipe: Recipe, onDeleted: @escaping () -> Void = {}) {
        self.recipe = recipe
        self.onDeleted = onDeleted
        _title = State(initialValue: recipe.title)
        _servings = State(initialValue: max(1, recipe.servings))
        _ingredients = State(initialValue: recipe.sortedIngredients.map { ing in
            IngredientEdit(
                original: ing,
                quantityText: ing.quantity.map { QuantityFormatter.fractionString($0) } ?? (ing.quantityText ?? ""),
                unit: ing.unit ?? "",
                name: ing.name,
                note: ing.note ?? ""
            )
        })
        _steps = State(initialValue: recipe.sortedSteps.map { StepEdit(original: $0, text: $0.text) })
    }

    public var body: some View {
        NavigationStack {
            if deleted {
                Color.clear
            } else {
                form
            }
        }
    }

    private var form: some View {
        Form {
            Section("Title") {
                TextField("Recipe title", text: $title)
                    .accessibilityIdentifier("editTitle")
                Stepper(value: $servings, in: 1...48) {
                    Text(servings == 1 ? "Serves 1" : "Serves \(servings)")
                }
            }

            Section {
                ForEach($ingredients) { $row in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            TextField("Amount", text: $row.quantityText)
                                .keyboardType(.numbersAndPunctuation)
                                .frame(maxWidth: 90)
                            TextField("Unit", text: $row.unit)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .frame(maxWidth: 90)
                        }
                        TextField("Ingredient", text: $row.name)
                        TextField("Note (optional)", text: $row.note)
                            .font(.footnote)
                            .foregroundStyle(StillsColor.secondaryText)
                    }
                    .padding(.vertical, 2)
                }
                .onDelete { ingredients.remove(atOffsets: $0) }
                Button {
                    ingredients.append(IngredientEdit(original: nil, quantityText: "", unit: "", name: "", note: ""))
                } label: {
                    Label("Add ingredient", systemImage: "plus.circle")
                }
            } header: {
                Text("Ingredients")
            } footer: {
                Text("Swipe a line to delete it.")
            }

            Section {
                ForEach($steps) { $row in
                    TextField("Step", text: $row.text, axis: .vertical)
                        .lineLimit(1...8)
                }
                .onDelete { steps.remove(atOffsets: $0) }
                Button {
                    steps.append(StepEdit(original: nil, text: ""))
                } label: {
                    Label("Add step", systemImage: "plus.circle")
                }
            } header: {
                Text("Steps")
            } footer: {
                Text("Swipe a step to delete it.")
            }

            Section {
                Button("Delete recipe", role: .destructive) {
                    confirmDelete = true
                }
                .accessibilityIdentifier("deleteRecipe")
            }
        }
        .navigationTitle("Edit recipe")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityIdentifier("saveEdit")
            }
        }
        .confirmationDialog(
            "Delete this recipe?",
            isPresented: $confirmDelete,
            titleVisibility: .visible
        ) {
            Button("Delete recipe", role: .destructive) { deleteRecipe() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The recipe, its photos and its saved video copy are removed from this iPhone.")
        }
    }

    // MARK: Actions

    private func save() {
        recipe.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        recipe.servings = max(1, servings)

        // Ingredients: update kept rows, create new ones, delete removed ones, and remap the
        // order numbers that steps refer to.
        let existing = recipe.sortedIngredients
        let keptIDs = Set(ingredients.compactMap { $0.original?.persistentModelID })
        var orderMap: [Int: Int] = [:]
        for ing in existing where !keptIDs.contains(ing.persistentModelID) {
            modelContext.delete(ing)
        }
        var newOrder = 0
        for row in ingredients {
            let name = row.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if name.isEmpty && row.original == nil { continue }
            let target: Ingredient
            if let original = row.original {
                orderMap[original.order] = newOrder
                target = original
            } else {
                target = Ingredient(order: newOrder, name: name)
                target.source = .caption
                target.confidence = 1
                target.isConfirmed = true
                modelContext.insert(target)
                target.recipe = recipe
            }
            apply(row, to: target, name: name)
            target.order = newOrder
            newOrder += 1
        }

        // Steps.
        let keptSteps = Set(steps.compactMap { $0.original?.persistentModelID })
        for step in recipe.sortedSteps where !keptSteps.contains(step.persistentModelID) {
            modelContext.delete(step)
        }
        var stepOrder = 0
        for row in steps {
            let text = row.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if text.isEmpty && row.original == nil { continue }
            let target: RecipeStep
            if let original = row.original {
                target = original
            } else {
                target = RecipeStep(order: stepOrder, text: text)
                modelContext.insert(target)
                target.recipe = recipe
            }
            target.text = text
            target.order = stepOrder
            target.ingredientOrders = target.ingredientOrders.compactMap { orderMap[$0] }
            stepOrder += 1
        }

        recipe.updatedAt = Date()
        try? modelContext.save()
        dismiss()
    }

    private func apply(_ row: IngredientEdit, to target: Ingredient, name: String) {
        let text = row.quantityText.trimmingCharacters(in: .whitespacesAndNewlines)
        let original = row.original
        let originalText = original?.quantity.map { QuantityFormatter.fractionString($0) } ?? (original?.quantityText ?? "")
        if text != originalText || original == nil {
            if text.isEmpty {
                target.quantity = nil
                target.quantityText = nil
            } else if let value = EditAmountSheet.parseQuantity(text) {
                target.quantity = value
                target.quantityText = nil
            } else {
                target.quantity = nil
                target.quantityText = text
            }
            if original != nil { target.isConfirmed = true }
        }
        let unit = row.unit.trimmingCharacters(in: .whitespacesAndNewlines)
        target.unit = unit.isEmpty ? nil : (UnitCatalog.normalize(unit) ?? unit)
        if !name.isEmpty { target.name = name }
        let note = row.note.trimmingCharacters(in: .whitespacesAndNewlines)
        target.note = note.isEmpty ? nil : note
    }

    private func deleteRecipe() {
        let id = recipe.id
        let video = recipe.videoFileName
        deleted = true
        modelContext.delete(recipe)
        try? modelContext.save()
        StillsLibrary.shared?.removeFiles(for: id, videoFileName: video)
        onDeleted()
    }
}

#Preview("Edit recipe") {
    let container = try! StillsSchema.makeContainer(inMemory: true)
    SampleData.insert(into: container.mainContext)
    let recipe = (try? container.mainContext.fetch(FetchDescriptor<Recipe>()))?
        .first(where: { $0.title == "Crispy chili oil noodles" })
    return Group {
        if let recipe { RecipeEditView(recipe: recipe) }
    }
    .modelContainer(container)
}
#endif
