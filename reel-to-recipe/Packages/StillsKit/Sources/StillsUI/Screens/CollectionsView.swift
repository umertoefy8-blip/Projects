#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import SwiftData
import StillsCore
import StillsData

/// The Collections tab: create, rename and delete collections; open one to see its recipes.
public struct CollectionsView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \RecipeCollection.name) private var collections: [RecipeCollection]

    @State private var showCreate = false
    @State private var newName = ""
    @State private var renameTarget: RecipeCollection?
    @State private var renameText = ""
    @State private var deleteTarget: RecipeCollection?

    public init() {}

    public var body: some View {
        Group {
            if collections.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "rectangle.stack")
                        .font(.system(size: 36))
                        .foregroundStyle(StillsColor.accentText)
                        .accessibilityHidden(true)
                    Text("No collections yet")
                        .stillsHeading(.title3)
                    Text("Group recipes like “Weeknight dinners” or “Baking”.")
                        .font(.subheadline)
                        .foregroundStyle(StillsColor.bodySecondary)
                        .multilineTextAlignment(.center)
                    Button("New collection") { startCreate() }
                        .buttonStyle(PillButtonStyle(filled: true))
                }
                .padding(32)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(collections, id: \.persistentModelID) { collection in
                        NavigationLink {
                            CollectionDetailView(collection: collection)
                        } label: {
                            HStack {
                                Text(collection.name.isEmpty ? "Untitled" : collection.name)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(StillsColor.ink)
                                Spacer()
                                Text("\((collection.recipes ?? []).count)")
                                    .font(.subheadline)
                                    .foregroundStyle(StillsColor.secondaryText)
                            }
                            .frame(minHeight: 44)
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("\(collection.name), \((collection.recipes ?? []).count) recipes")
                        }
                        .listRowBackground(StillsColor.surface)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                deleteTarget = collection
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                            Button {
                                renameText = collection.name
                                renameTarget = collection
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            .tint(StillsColor.secondaryText)
                        }
                        .contextMenu {
                            Button {
                                renameText = collection.name
                                renameTarget = collection
                            } label: {
                                Label("Rename", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                deleteTarget = collection
                            } label: {
                                Label("Delete", systemImage: "trash")
                            }
                        }
                    }
                }
                .scrollContentBackground(.hidden)
            }
        }
        .background(StillsColor.ground.ignoresSafeArea())
        .navigationTitle("Collections")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    startCreate()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("New collection")
                .accessibilityIdentifier("newCollection")
            }
        }
        .alert("New collection", isPresented: $showCreate) {
            TextField("Name", text: $newName)
            Button("Create") { create() }
            Button("Cancel", role: .cancel) {}
        }
        .alert(
            "Rename collection",
            isPresented: Binding(get: { renameTarget != nil }, set: { if !$0 { renameTarget = nil } })
        ) {
            TextField("Name", text: $renameText)
            Button("Save") { rename() }
            Button("Cancel", role: .cancel) { renameTarget = nil }
        }
        .confirmationDialog(
            "Delete this collection?",
            isPresented: Binding(get: { deleteTarget != nil }, set: { if !$0 { deleteTarget = nil } }),
            titleVisibility: .visible
        ) {
            Button("Delete collection", role: .destructive) {
                if let target = deleteTarget {
                    modelContext.delete(target)
                    try? modelContext.save()
                }
                deleteTarget = nil
            }
            Button("Cancel", role: .cancel) { deleteTarget = nil }
        } message: {
            Text("The recipes in it stay in your library.")
        }
    }

    private func startCreate() {
        newName = ""
        showCreate = true
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        modelContext.insert(RecipeCollection(name: name))
        try? modelContext.save()
    }

    private func rename() {
        let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
        if let target = renameTarget, !name.isEmpty {
            target.name = name
            try? modelContext.save()
        }
        renameTarget = nil
    }
}

/// One collection's recipes, with a picker to add and remove recipes.
public struct CollectionDetailView: View {
    @Environment(\.modelContext) private var modelContext
    private let collection: RecipeCollection
    @State private var showPicker = false

    public init(collection: RecipeCollection) {
        self.collection = collection
    }

    private let columns = [
        GridItem(.flexible(), spacing: 12, alignment: .top),
        GridItem(.flexible(), spacing: 12, alignment: .top),
    ]

    private var members: [Recipe] {
        (collection.recipes ?? [])
            .filter { $0.status == .ready }
            .sorted { $0.createdAt > $1.createdAt }
    }

    public var body: some View {
        ScrollView {
            if members.isEmpty {
                VStack(spacing: 12) {
                    Text("Nothing here yet")
                        .stillsHeading(.title3)
                    Text("Add recipes to “\(collection.name)”.")
                        .font(.subheadline)
                        .foregroundStyle(StillsColor.bodySecondary)
                    Button("Add recipes") { showPicker = true }
                        .buttonStyle(PillButtonStyle(filled: true))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
            } else {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(members, id: \.id) { recipe in
                        NavigationLink(value: LibraryRoute.recipe(recipe.id)) {
                            RecipeCard(recipe: recipe)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button(role: .destructive) {
                                remove(recipe)
                            } label: {
                                Label("Remove from collection", systemImage: "minus.circle")
                            }
                        }
                    }
                }
                .padding(20)
            }
        }
        .background(StillsColor.ground.ignoresSafeArea())
        .navigationTitle(collection.name)
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add recipes") { showPicker = true }
                    .accessibilityIdentifier("addRecipesToCollection")
            }
        }
        .sheet(isPresented: $showPicker) {
            CollectionRecipePicker(collection: collection)
        }
    }

    private func remove(_ recipe: Recipe) {
        collection.recipes?.removeAll { $0.persistentModelID == recipe.persistentModelID }
        try? modelContext.save()
    }
}

/// Checklist of every saved recipe; tapping toggles membership.
struct CollectionRecipePicker: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Recipe.title) private var recipes: [Recipe]
    let collection: RecipeCollection

    private func isMember(_ recipe: Recipe) -> Bool {
        (collection.recipes ?? []).contains { $0.persistentModelID == recipe.persistentModelID }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(recipes.filter { $0.status == .ready }, id: \.id) { recipe in
                    let member = isMember(recipe)
                    Button {
                        toggle(recipe, member: member)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: member ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 22))
                                .foregroundStyle(member ? StillsColor.green : StillsColor.secondaryText)
                                .accessibilityHidden(true)
                            Text(recipe.displayTitle)
                                .foregroundStyle(StillsColor.ink)
                            Spacer()
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(member ? .isSelected : [])
                }
            }
            .navigationTitle("Add recipes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func toggle(_ recipe: Recipe, member: Bool) {
        if member {
            collection.recipes?.removeAll { $0.persistentModelID == recipe.persistentModelID }
        } else {
            if collection.recipes == nil { collection.recipes = [] }
            collection.recipes?.append(recipe)
        }
        try? modelContext.save()
    }
}

#Preview("Collections") {
    let container = try! StillsSchema.makeContainer(inMemory: true)
    SampleData.insert(into: container.mainContext)
    return NavigationStack { CollectionsView().libraryRouteDestinations() }
        .modelContainer(container)
}
#endif
