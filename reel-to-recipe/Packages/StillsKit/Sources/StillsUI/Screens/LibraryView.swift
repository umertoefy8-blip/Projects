#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import SwiftData
import StillsCore
import StillsData
import StillsImport

enum LibraryFilter: Hashable {
    case all
    case quick
    case tag(String)
}

/// The Recipes tab: header, search, filter chips, importing cards and the recipe grid.
public struct LibraryView: View {
    @Environment(\.importController) private var importController
    @Environment(AppRouter.self) private var router: AppRouter?
    @Query(sort: \Recipe.createdAt, order: .reverse) private var recipes: [Recipe]
    @Query private var jobs: [ImportJob]

    @State private var searchText = ""
    @State private var filter: LibraryFilter = .all
    @State private var showImport = false

    public init() {}

    private let columns = [
        GridItem(.flexible(), spacing: 12, alignment: .top),
        GridItem(.flexible(), spacing: 12, alignment: .top),
    ]

    // MARK: Derived data

    private var ready: [Recipe] { recipes.filter { $0.status == .ready } }
    private var importing: [Recipe] { recipes.filter { $0.status == .importing } }
    private var failed: [Recipe] { recipes.filter { $0.status == .failed } }

    private var popularTags: [String] {
        var counts: [String: (display: String, count: Int)] = [:]
        for recipe in ready {
            for tag in recipe.tags {
                let trimmed = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { continue }
                let key = trimmed.lowercased()
                let existing = counts[key]
                counts[key] = (existing?.display ?? trimmed, (existing?.count ?? 0) + 1)
            }
        }
        let sorted = counts.values.sorted {
            $0.count != $1.count ? $0.count > $1.count : $0.display.localizedCaseInsensitiveCompare($1.display) == .orderedAscending
        }
        return sorted.prefix(3).map { $0.display }
    }

    private var visibleRecipes: [Recipe] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return ready.filter { recipe in
            switch filter {
            case .all:
                break
            case .quick:
                guard let m = recipe.displayMinutes, m < 30 else { return false }
            case .tag(let tag):
                guard recipe.tags.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) else { return false }
            }
            guard !query.isEmpty else { return true }
            if recipe.title.localizedCaseInsensitiveContains(query) { return true }
            if let author = recipe.authorName, author.localizedCaseInsensitiveContains(query) { return true }
            return (recipe.ingredients ?? []).contains { $0.name.localizedCaseInsensitiveContains(query) }
        }
    }

    private func job(for recipe: Recipe) -> ImportJob? {
        jobs.first { $0.recipeID == recipe.id }
    }

    private var subtitle: String {
        var parts = ["\(ready.count) saved"]
        if !importing.isEmpty { parts.append("\(importing.count) importing") }
        return parts.joined(separator: " · ")
    }

    // MARK: Body

    public var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                searchField
                filterRow
                ForEach(importing, id: \.id) { recipe in
                    ImportingCard(recipe: recipe, job: job(for: recipe))
                }
                ForEach(failed, id: \.id) { recipe in
                    FailedCard(recipe: recipe, job: job(for: recipe))
                }
                if ready.isEmpty && importing.isEmpty && failed.isEmpty {
                    emptyState
                } else {
                    recipeGrid
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(StillsColor.ground.ignoresSafeArea())
        .scrollDismissesKeyboard(.interactively)
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showImport) {
            ImportSheet { id in
                router?.show(.processing(id))
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Recipes")
                    .stillsHeading(.largeTitle)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.footnote)
                    .foregroundStyle(StillsColor.secondaryText)
            }
            Spacer()
            Button {
                showImport = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 48, height: 48)
                    .background(Circle().fill(StillsColor.accent))
            }
            .accessibilityLabel("Add a recipe from a video")
            .accessibilityIdentifier("addRecipeButton")
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(StillsColor.secondaryText)
                .accessibilityHidden(true)
            TextField("Search dishes, ingredients, creators", text: $searchText)
                .font(.subheadline)
                .foregroundStyle(StillsColor.ink)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityLabel("Search recipes")
                .accessibilityIdentifier("librarySearch")
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(StillsColor.secondaryText)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .stillsCard(radius: 12)
    }

    private var filterRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip("All", isSelected: filter == .all) { filter = .all }
                FilterChip("Under 30 min", isSelected: filter == .quick) { filter = .quick }
                ForEach(popularTags, id: \.self) { tag in
                    FilterChip(tag.capitalized, isSelected: filter == .tag(tag)) { filter = .tag(tag) }
                }
            }
        }
    }

    private var recipeGrid: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                Text(searchText.isEmpty && filter == .all ? "Recently saved" : "Results")
                    .stillsHeading(.title3)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Text("Newest first")
                    .font(.footnote)
                    .foregroundStyle(StillsColor.secondaryText)
            }
            if visibleRecipes.isEmpty {
                Text("No recipes match.")
                    .font(.subheadline)
                    .foregroundStyle(StillsColor.secondaryText)
                    .padding(.vertical, 24)
                    .frame(maxWidth: .infinity)
            } else {
                LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(visibleRecipes, id: \.id) { recipe in
                        NavigationLink(value: LibraryRoute.recipe(recipe.id)) {
                            RecipeCard(recipe: recipe)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("recipeCard")
                    }
                }
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "fork.knife")
                .font(.system(size: 36))
                .foregroundStyle(StillsColor.accentText)
                .accessibilityHidden(true)
            Text("No recipes yet")
                .stillsHeading(.title3)
            Text("Share a food video from TikTok, Instagram or YouTube, or add one with +")
                .font(.subheadline)
                .foregroundStyle(StillsColor.bodySecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 12)
    }
}

/// An in-progress import: stage title and progress, opens Processing.
struct ImportingCard: View {
    let recipe: Recipe
    let job: ImportJob?

    private var progress: Double { job?.progress ?? 0 }
    private var stageTitle: String { (job?.stage ?? .queued).title }

    var body: some View {
        NavigationLink(value: LibraryRoute.processing(recipe.id)) {
            HStack(spacing: 12) {
                PhotoView(data: recipe.thumbnailData, seed: placeholderSeed(recipe.id))
                    .frame(width: 56, height: 70)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                VStack(alignment: .leading, spacing: 4) {
                    Text("IMPORTING")
                        .font(.caption.weight(.semibold))
                        .tracking(0.3)
                        .foregroundStyle(StillsColor.accentText)
                    Text(recipe.displayTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(StillsColor.ink)
                        .multilineTextAlignment(.leading)
                    Text("\(stageTitle) · \(Int((progress * 100).rounded()))%")
                        .font(.footnote)
                        .foregroundStyle(StillsColor.secondaryText)
                    StillsProgressBar(value: progress)
                }
                Spacer(minLength: 0)
            }
            .padding(10)
            .stillsCard()
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Importing \(recipe.displayTitle). \(stageTitle), \(Int((progress * 100).rounded())) percent")
        .accessibilityHint("Shows progress")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("importingCard")
    }
}

/// A failed import with Retry and Delete.
struct FailedCard: View {
    @Environment(\.importController) private var importController
    let recipe: Recipe
    let job: ImportJob?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("COULDN'T IMPORT")
                .font(.caption.weight(.semibold))
                .tracking(0.3)
                .foregroundStyle(StillsColor.warningText)
            Text(recipe.displayTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(StillsColor.ink)
            Text(job?.errorMessage ?? "Something went wrong while building this recipe.")
                .font(.footnote)
                .foregroundStyle(StillsColor.warningText)
            HStack(spacing: 8) {
                Button("Retry") { importController?.retry(recipeID: recipe.id) }
                    .buttonStyle(PillButtonStyle(filled: true))
                Button("Delete") { importController?.cancel(recipeID: recipe.id) }
                    .buttonStyle(PillButtonStyle())
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stillsCard(fill: StillsColor.warningRow, stroke: StillsColor.warningBorder)
        .accessibilityElement(children: .contain)
    }
}

#Preview("Library") {
    let container = try! StillsSchema.makeContainer(inMemory: true)
    SampleData.insert(into: container.mainContext)
    return NavigationStack { LibraryView().libraryRouteDestinations() }
        .modelContainer(container)
}
#endif
