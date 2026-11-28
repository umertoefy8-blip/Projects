#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import SwiftData
import StillsCore
import StillsData
import StillsImport

/// The recipe screen: hero, credit, ingredients with a servings scaler, and steps with photos.
public struct RecipeView: View {
    private let recipeID: UUID

    public init(recipeID: UUID) {
        self.recipeID = recipeID
    }

    public var body: some View {
        RecipeLookup(id: recipeID) { recipe in
            RecipeContent(recipe: recipe)
        }
    }
}

private struct PhotoTarget: Identifiable {
    let id = UUID()
    /// nil means the cover photo.
    let step: RecipeStep?
}

private struct CookStart: Identifiable {
    let id = UUID()
    let index: Int
}

struct RecipeContent: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.unitSystem) private var unitSystemRaw = UnitSystem.metric.rawValue

    let recipe: Recipe

    @State private var servings: Int
    @State private var checked: Set<Int> = []
    @State private var cookStart: CookStart?
    @State private var showVideo = false
    @State private var showEdit = false
    @State private var photoTarget: PhotoTarget?
    @State private var hasCandidates = false

    init(recipe: Recipe) {
        self.recipe = recipe
        _servings = State(initialValue: max(1, recipe.servings))
    }

    private var system: UnitSystem { UnitSystem(rawValue: unitSystemRaw) ?? .metric }
    private var scale: Double { Double(servings) / Double(max(1, recipe.servings)) }
    private var canPickFrames: Bool { recipe.hasVideo || hasCandidates }

    private var systemBinding: Binding<UnitSystem> {
        Binding(
            get: { system },
            set: { unitSystemRaw = $0.rawValue }
        )
    }

    var body: some View {
        let steps = recipe.sortedSteps
        let ingredients = recipe.sortedIngredients
        ZStack(alignment: .top) {
            ScrollView {
                VStack(spacing: 0) {
                    hero
                    VStack(alignment: .leading, spacing: 16) {
                        titleBlock
                        reviewBanner
                        statTiles(steps: steps.count, ingredients: ingredients.count)
                        Button("Start cooking") { cookStart = CookStart(index: 0) }
                            .buttonStyle(.stillsPrimary)
                            .disabled(steps.isEmpty)
                            .accessibilityIdentifier("startCooking")
                        if !recipe.tags.isEmpty {
                            FlowLayout(spacing: 8) {
                                ForEach(recipe.tags, id: \.self) { tag in
                                    Chip(tag.capitalized)
                                }
                            }
                        }
                        ingredientsSection(ingredients)
                        stepsSection(steps, ingredients: ingredients)
                        notesSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 20)
                    .padding(.bottom, 40)
                }
            }
            .ignoresSafeArea(edges: .top)
            topButtons
        }
        .background(StillsColor.ground.ignoresSafeArea())
        .toolbar(.hidden, for: .navigationBar)
        .task {
            hasCandidates = StillsLibrary.shared?.analysis(for: recipe.id) != nil
        }
        .onChange(of: recipe.servings) { _, newValue in
            servings = max(1, newValue)
        }
        .fullScreenCover(item: $cookStart) { start in
            CookModeView(recipe: recipe, servings: servings, startIndex: start.index)
        }
        .sheet(isPresented: $showVideo) {
            ClipPlayerView(recipe: recipe, start: 0)
        }
        .sheet(isPresented: $showEdit) {
            RecipeEditView(recipe: recipe) {
                showEdit = false
                dismiss()
            }
        }
        .sheet(item: $photoTarget) { target in
            FramePickerView(recipe: recipe, step: target.step)
        }
    }

    // MARK: Hero

    private var hero: some View {
        Color.clear
            .frame(height: 360)
            .overlay {
                PhotoView(data: recipe.heroImageData ?? recipe.thumbnailData, seed: placeholderSeed(recipe.id))
            }
            .overlay(alignment: .bottomTrailing) {
                if recipe.hasVideo {
                    Button {
                        showVideo = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "play.fill").accessibilityHidden(true)
                            Text(recipe.videoDuration.map { "Play video · \(StillsFormat.clock($0))" } ?? "Play video")
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .background(Capsule().fill(StillsColor.photoOverlay))
                    }
                    .padding(8)
                    .accessibilityIdentifier("playVideo")
                }
            }
            .overlay(alignment: .bottomLeading) {
                if canPickFrames {
                    Button {
                        photoTarget = PhotoTarget(step: nil)
                    } label: {
                        Text("Change cover")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.white)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(StillsColor.photoOverlay))
                    }
                    .padding(8)
                }
            }
            .clipped()
    }

    private var topButtons: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left").font(.system(size: 17, weight: .semibold))
            }
            .buttonStyle(RoundIconButtonStyle(background: StillsColor.photoOverlay, foreground: .white))
            .accessibilityLabel("Back to recipes")
            .accessibilityIdentifier("recipeBack")
            Spacer()
            ShareLink(
                item: RecipeText.plain(recipe, servings: servings, system: system),
                subject: Text(recipe.displayTitle)
            ) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(StillsColor.photoOverlay))
                    .contentShape(Circle())
            }
            .accessibilityLabel("Share recipe")
            Button {
                showEdit = true
            } label: {
                Image(systemName: "pencil").font(.system(size: 17, weight: .semibold))
            }
            .buttonStyle(RoundIconButtonStyle(background: StillsColor.photoOverlay, foreground: .white))
            .accessibilityLabel("Edit recipe")
            .accessibilityIdentifier("editRecipe")
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    // MARK: Title block

    private var creditText: AttributedString {
        var result = AttributedString("From ")
        let who: String
        if let author = recipe.authorLabel {
            who = "\(author) on \(recipe.platform.displayName)"
        } else {
            who = recipe.platform.displayName
        }
        var link = AttributedString(who)
        if let url = recipe.sourceURL {
            link.link = url
        }
        link.font = .subheadline.weight(.semibold)
        result.append(link)
        let saved = recipe.createdAt.formatted(.dateTime.day().month(.abbreviated))
        result.append(AttributedString(" · saved \(saved)"))
        return result
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(recipe.displayTitle)
                .stillsHeading(.title)
                .accessibilityAddTraits(.isHeader)
            Text(creditText)
                .font(.subheadline)
                .foregroundStyle(StillsColor.secondaryText)
                .tint(StillsColor.accentText)
        }
    }

    @ViewBuilder
    private var reviewBanner: some View {
        let flagged = recipe.ingredientsNeedingReview.count
        if recipe.needsReview && flagged > 0 {
            NavigationLink(value: LibraryRoute.review(recipe.id)) {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle")
                        .accessibilityHidden(true)
                    Text("\(flagged) \(flagged == 1 ? "amount needs" : "amounts need") a check")
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Text("Review")
                        .font(.subheadline.weight(.bold))
                }
                .foregroundStyle(StillsColor.warningText)
                .padding(12)
                .frame(minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(StillsColor.warningBackground))
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("reviewBannerLink")
        }
    }

    private func statTiles(steps: Int, ingredients: Int) -> some View {
        HStack(spacing: 8) {
            statTile(value: recipe.displayMinutes.map(StillsFormat.minutes) ?? "–", label: "total")
            statTile(value: "\(steps)", label: "steps")
            statTile(value: "\(ingredients)", label: "ingredients")
        }
    }

    private func statTile(value: String, label: String) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.headline.weight(.bold))
                .minimumScaleFactor(0.7)
                .lineLimit(1)
            Text(label)
                .font(.caption)
                .foregroundStyle(StillsColor.secondaryText)
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .stillsCard(radius: 14)
        .accessibilityElement(children: .combine)
    }

    // MARK: Ingredients

    private var servingsLabel: String {
        servings == 1 ? "1 serving" : "\(servings) servings"
    }

    private func ingredientsSection(_ ingredients: [Ingredient]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    Text("Ingredients").stillsHeading(.title2).accessibilityAddTraits(.isHeader)
                    Spacer()
                    servingsStepper
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text("Ingredients").stillsHeading(.title2).accessibilityAddTraits(.isHeader)
                    servingsStepper
                }
            }
            .padding(.top, 8)

            Picker("Units", selection: systemBinding) {
                ForEach(UnitSystem.allCases, id: \.self) { s in
                    Text(s.title).tag(s)
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("unitPicker")

            VStack(spacing: 0) {
                ForEach(ingredients, id: \.persistentModelID) { ing in
                    ingredientRow(ing)
                }
            }
        }
    }

    private var servingsStepper: some View {
        HStack(spacing: 4) {
            Button {
                servings = max(1, servings - 1)
            } label: {
                Image(systemName: "minus").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(StillsColor.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .accessibilityLabel("Fewer servings")
            .accessibilityIdentifier("lessServings")
            Text(servingsLabel)
                .font(.subheadline.weight(.semibold))
                .frame(minWidth: 76)
                .multilineTextAlignment(.center)
            Button {
                servings = min(48, servings + 1)
            } label: {
                Image(systemName: "plus").font(.system(size: 15, weight: .bold))
                    .foregroundStyle(StillsColor.ink)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .accessibilityLabel("More servings")
            .accessibilityIdentifier("moreServings")
        }
        .padding(.horizontal, 2)
        .background(Capsule().fill(StillsColor.surface))
        .overlay(Capsule().stroke(StillsColor.border, lineWidth: 1))
    }

    private func ingredientRow(_ ing: Ingredient) -> some View {
        let isChecked = checked.contains(ing.order)
        return VStack(spacing: 0) {
            Button {
                if isChecked { checked.remove(ing.order) } else { checked.insert(ing.order) }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                        .font(.system(size: 20))
                        .foregroundStyle(isChecked ? StillsColor.green : StillsColor.secondaryText)
                        .accessibilityHidden(true)
                    Text(ingredientAmount(ing, scale: scale, system: system))
                        .font(.subheadline.weight(.semibold))
                        .frame(minWidth: 72, alignment: .leading)
                    Text(ingredientTitle(ing))
                        .font(.subheadline)
                        .strikethrough(isChecked)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .foregroundStyle(isChecked ? StillsColor.secondaryText : StillsColor.ink)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isChecked ? "checked" : "not checked")
            .accessibilityAddTraits(.isToggle)
            Rectangle().fill(StillsColor.divider).frame(height: 1)
        }
    }

    // MARK: Steps

    private func stepsSection(_ steps: [RecipeStep], ingredients: [Ingredient]) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Steps")
                .stillsHeading(.title2)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 16)
            ForEach(Array(steps.enumerated()), id: \.element.persistentModelID) { index, step in
                stepRow(index: index, step: step, ingredients: ingredients)
            }
        }
    }

    private func stepRow(index: Int, step: RecipeStep, ingredients: [Ingredient]) -> some View {
        let uses = ingredients.filter { step.ingredientOrders.contains($0.order) }.map { $0.name }
        let stamp = step.photoTime ?? step.startTime
        return HStack(alignment: .top, spacing: 14) {
            Color.clear
                .frame(width: 120, height: 150)
                .overlay { PhotoView(data: step.photoData, seed: index + 1) }
                .overlay(alignment: .bottomLeading) {
                    if let stamp {
                        Chip(StillsFormat.clock(stamp), style: .onPhoto).padding(6)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 6) {
                Text("STEP \(index + 1)")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(StillsColor.accentText)
                Text(step.text)
                    .font(.subheadline)
                    .foregroundStyle(StillsColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                if !uses.isEmpty {
                    Text("Uses " + uses.joined(separator: " · "))
                        .font(.footnote)
                        .foregroundStyle(StillsColor.secondaryText)
                }
                if let seconds = step.timerSeconds, seconds > 0 {
                    Button {
                        cookStart = CookStart(index: index)
                    } label: {
                        Label("\(StillsFormat.timerTitle(seconds)) timer", systemImage: "timer")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(StillsColor.ink)
                            .padding(.horizontal, 10)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(StillsColor.surface))
                            .overlay(Capsule().stroke(StillsColor.border, lineWidth: 1))
                    }
                    .accessibilityHint("Opens cook mode at this step")
                }
                if canPickFrames {
                    Button("Change photo") {
                        photoTarget = PhotoTarget(step: step)
                    }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(StillsColor.accentText)
                    .frame(minHeight: 44, alignment: .leading)
                    .accessibilityLabel("Change photo for step \(index + 1)")
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Notes

    @ViewBuilder
    private var notesSection: some View {
        if !recipe.notes.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Notes")
                    .font(.subheadline.weight(.bold))
                ForEach(Array(recipe.notes.enumerated()), id: \.offset) { _, note in
                    Text(note)
                        .font(.subheadline)
                        .foregroundStyle(StillsColor.bodySecondary)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(StillsColor.panel))
            .padding(.top, 8)
        }
    }
}

#Preview("Recipe") {
    let container = try! StillsSchema.makeContainer(inMemory: true)
    SampleData.insert(into: container.mainContext)
    let id = (try? container.mainContext.fetch(FetchDescriptor<Recipe>()))?
        .first(where: { $0.title == "Crispy chili oil noodles" })?.id ?? UUID()
    return NavigationStack { RecipeView(recipeID: id).libraryRouteDestinations() }
        .modelContainer(container)
}
#endif
