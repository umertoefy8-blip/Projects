#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import SwiftData
import StillsCore
import StillsData
import StillsImport

/// "Building the recipe": staged progress for one import.
public struct ProcessingView: View {
    private let recipeID: UUID

    public init(recipeID: UUID) {
        self.recipeID = recipeID
    }

    public var body: some View {
        RecipeLookup(id: recipeID) { recipe in
            ProcessingContent(recipe: recipe)
        }
    }
}

struct ProcessingContent: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.importController) private var importController
    @Environment(AppRouter.self) private var router: AppRouter?
    @Query private var jobs: [ImportJob]
    let recipe: Recipe

    private var job: ImportJob? { jobs.first { $0.recipeID == recipe.id } }

    private var stage: ImportStage {
        if let job { return job.stage }
        return recipe.status == .ready ? .done : (recipe.status == .failed ? .failed : .queued)
    }

    private var isDone: Bool { stage == .done || recipe.status == .ready }
    private var isFailed: Bool { stage == .failed && !isDone }
    private var progress: Double { isDone ? 1 : (job?.progress ?? 0) }
    private var percentLabel: String { isDone ? "Ready" : "\(Int((progress * 100).rounded()))%" }

    private func status(of s: ImportStage) -> StageStatus {
        if isDone { return .done }
        let visible = ImportStage.visibleStages
        if isFailed {
            return job?.stageDetails[s.rawValue] != nil ? .done : .pending
        }
        guard let activeIndex = visible.firstIndex(of: stage), let idx = visible.firstIndex(of: s) else {
            return .pending
        }
        if idx < activeIndex { return .done }
        return idx == activeIndex ? .active : .pending
    }

    private func detail(for s: ImportStage, status: StageStatus) -> String? {
        if status == .pending { return nil }
        if let d = job?.stageDetails[s.rawValue], !d.isEmpty { return d }
        if status == .active { return job?.detail }
        return nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                topBar
                headerCard
                StillsProgressBar(value: progress, height: 8)
                VStack(spacing: 4) {
                    ForEach(ImportStage.visibleStages, id: \.self) { s in
                        let st = status(of: s)
                        StageRow(
                            title: st == .done ? s.doneTitle : s.title,
                            detail: detail(for: s, status: st),
                            status: st
                        )
                    }
                }
                if isFailed {
                    failureBox
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
        }
        .background(StillsColor.ground.ignoresSafeArea())
        .safeAreaInset(edge: .bottom) { footer }
        .toolbar(.hidden, for: .navigationBar)
    }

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
            .accessibilityLabel("Back to recipes")
            Spacer()
            Text(percentLabel)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(StillsColor.secondaryText)
                .accessibilityLabel(isDone ? "Ready" : "\(Int((progress * 100).rounded())) percent complete")
        }
        .padding(.leading, -10)
    }

    private var headerCard: some View {
        HStack(spacing: 14) {
            PhotoView(data: recipe.thumbnailData, seed: placeholderSeed(recipe.id))
                .frame(width: 64, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.displayTitle)
                    .stillsHeading(.title2)
                    .accessibilityAddTraits(.isHeader)
                Text(sourceLine)
                    .font(.footnote)
                    .foregroundStyle(StillsColor.secondaryText)
            }
        }
    }

    private var sourceLine: String {
        var parts: [String] = []
        if let a = recipe.authorLabel { parts.append(a) }
        parts.append(recipe.platform.displayName)
        if let d = recipe.videoDuration { parts.append(StillsFormat.clock(d)) }
        return parts.joined(separator: " · ")
    }

    private var failureBox: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(job?.errorMessage ?? "Something went wrong while building this recipe.")
                .font(.subheadline)
                .foregroundStyle(StillsColor.warningText)
            Button("Try again") {
                importController?.retry(recipeID: recipe.id)
            }
            .buttonStyle(PillButtonStyle(filled: true))
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .stillsCard(fill: StillsColor.warningRow, stroke: StillsColor.warningBorder)
        .accessibilityElement(children: .contain)
    }

    private var footer: some View {
        VStack(spacing: 12) {
            Text("Listening, reading on-screen text and picking photos all happen on this iPhone. You can leave — progress continues and we’ll let you know when it’s ready.")
                .font(.footnote)
                .foregroundStyle(StillsColor.bodySecondary)
            if isDone {
                Button("Review the recipe") {
                    if let router {
                        router.show(.review(recipe.id))
                    } else {
                        dismiss()
                    }
                }
                .buttonStyle(.stillsPrimary)
                .accessibilityIdentifier("reviewRecipeButton")
            } else {
                Button("Keep going in the background") { dismiss() }
                    .buttonStyle(.stillsSecondary)
                if isFailed {
                    Button("Delete this import", role: .destructive) {
                        importController?.cancel(recipeID: recipe.id)
                        dismiss()
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(StillsColor.ground)
    }
}

#Preview("Processing") {
    let container = try! StillsSchema.makeContainer(inMemory: true)
    SampleData.insert(into: container.mainContext)
    let id = (try? container.mainContext.fetch(FetchDescriptor<Recipe>()))?
        .first(where: { $0.status == .importing })?.id ?? UUID()
    return NavigationStack { ProcessingView(recipeID: id) }
        .modelContainer(container)
}
#endif
