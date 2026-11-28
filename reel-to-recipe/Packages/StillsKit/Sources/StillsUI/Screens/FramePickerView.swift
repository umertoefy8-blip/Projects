#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import SwiftData
import StillsCore
import StillsData
import StillsImport

/// Swap a step's photo (or the cover) for another moment of the video.
public struct FramePickerView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.importController) private var importController

    private let recipe: Recipe
    private let step: RecipeStep?

    @State private var analysis: VideoAnalysis?
    @State private var thumbs: [String: Data] = [:]
    @State private var selected: FrameCandidate?
    @State private var selectedTime: Double = 0
    @State private var previewData: Data?
    @State private var scrubTime: Double = 0
    @State private var suppressScrub = false
    @State private var fetchTask: Task<Void, Never>?
    @State private var isSaving = false
    @State private var loaded = false

    /// Pass `step: nil` to choose the recipe's cover photo.
    public init(recipe: Recipe, step: RecipeStep? = nil) {
        self.recipe = recipe
        self.step = step
    }

    // MARK: Derived

    private var stepNumber: Int? {
        guard let step else { return nil }
        let steps = recipe.sortedSteps
        if let i = steps.firstIndex(where: { $0.persistentModelID == step.persistentModelID }) { return i + 1 }
        return nil
    }

    private var title: String {
        if let n = stepNumber { return "Step \(n) photo" }
        return "Cover photo"
    }

    private var duration: Double {
        recipe.videoDuration ?? analysis?.duration ?? 60
    }

    /// The step's time window (the whole video for the cover).
    private var window: (start: Double, end: Double) {
        if let step {
            let start = step.startTime ?? step.photoTime ?? 0
            let end = max(step.endTime ?? (start + 6), start + 1)
            return (start, end)
        }
        return (0, max(duration, 1))
    }

    private var suggested: FrameCandidate? {
        guard let analysis else { return nil }
        return FrameSelector.best(in: analysis.candidates, from: window.start, to: window.end)
    }

    private var strip: [FrameCandidate] {
        guard let analysis else { return [] }
        let w = window
        let pad = step == nil ? 0.0 : 3.0
        let inRange = analysis.candidates
            .filter { $0.time >= w.start - pad && $0.time <= w.end + pad }
            .sorted { $0.time < $1.time }
        if !inRange.isEmpty { return inRange }
        let mid = (w.start + w.end) / 2
        return Array(analysis.candidates.sorted { abs($0.time - mid) < abs($1.time - mid) }.prefix(8))
            .sorted { $0.time < $1.time }
    }

    private var scrubRange: ClosedRange<Double> {
        let w = window
        let lower = max(0, w.start - 3)
        let upper = max(lower + 1, min(duration, w.end + 3))
        return lower...upper
    }

    private var reason: String {
        guard let selected else { return "Your pick · \(StillsFormat.clock(selectedTime))" }
        if selected.metrics.sharpness < 0.3 { return "Blurry: camera moving" }
        if selected.metrics.textCoverage > 0.15 { return "Text covers the food" }
        return "Sharp · food in view"
    }

    private var windowLabel: String {
        guard let n = stepNumber else { return "Whole video" }
        let w = window
        return "Step \(n) happens \(StillsFormat.clock(w.start))–\(StillsFormat.clock(w.end))"
    }

    private var canSave: Bool {
        previewData != nil && !isSaving && importController != nil
    }

    // MARK: Body

    public var body: some View {
        VStack(spacing: 16) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    preview
                    if !strip.isEmpty || recipe.hasVideo {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(windowLabel)
                                Spacer()
                                Text(reason)
                            }
                            .font(.footnote)
                            .foregroundStyle(StillsColor.secondaryText)
                            filmstrip
                            if recipe.hasVideo { scrubber }
                        }
                    } else if loaded {
                        Text("No frames were kept for this recipe, and its video isn’t available.")
                            .font(.subheadline)
                            .foregroundStyle(StillsColor.bodySecondary)
                    }
                    Text("We pick the sharpest frame where the food is in view and not covered by on-screen text. Drag along the strip to choose any moment yourself.")
                        .font(.footnote)
                        .foregroundStyle(StillsColor.bodySecondary)
                }
                .padding(.bottom, 8)
            }
            Button(isSaving ? "Saving…" : "Use this frame") { useFrame() }
                .buttonStyle(.stillsPrimary)
                .disabled(!canSave)
                .accessibilityIdentifier("useFrame")
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(StillsColor.ground.ignoresSafeArea())
        .task { await load() }
        .onDisappear { fetchTask?.cancel() }
    }

    private var topBar: some View {
        HStack {
            Button("Cancel") { dismiss() }
                .font(.body)
                .foregroundStyle(StillsColor.ink)
                .frame(minWidth: 64, minHeight: 44, alignment: .leading)
            Spacer()
            Text(title)
                .stillsHeading(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Use") { useFrame() }
                .font(.body.weight(.bold))
                .foregroundStyle(StillsColor.accentText)
                .frame(minWidth: 64, minHeight: 44, alignment: .trailing)
                .disabled(!canSave)
        }
    }

    private var preview: some View {
        Color.clear
            .frame(height: 400)
            .overlay { PhotoView(data: previewData, seed: stepNumber ?? 0) }
            .overlay(alignment: .topLeading) {
                Chip(StillsFormat.clock(selectedTime), style: .onPhoto).padding(12)
            }
            .overlay(alignment: .topTrailing) {
                if let selected, let suggested, selected.id == suggested.id {
                    Chip("Suggested", style: .green).padding(12)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Preview of the frame at \(StillsFormat.clock(selectedTime)). \(reason)")
    }

    private var filmstrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(strip) { candidate in
                    let isSelected = selected?.id == candidate.id
                    Button {
                        choose(candidate)
                    } label: {
                        Color.clear
                            .frame(width: 44, height: 64)
                            .overlay { PhotoView(data: thumbs[candidate.id], seed: 0) }
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .padding(3)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(isSelected ? StillsColor.accent : Color.clear, lineWidth: 3)
                            )
                            .frame(minWidth: 44, minHeight: 64)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Frame at \(StillsFormat.clock(candidate.time))" + (candidate.id == suggested?.id ? ", suggested" : ""))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var scrubber: some View {
        VStack(alignment: .leading, spacing: 4) {
            Slider(value: $scrubTime, in: scrubRange)
            .tint(StillsColor.accent)
            .accessibilityLabel("Scrub through the video")
            .accessibilityValue(StillsFormat.clock(scrubTime))
            .onChange(of: scrubTime) { _, newValue in
                scrubTo(newValue)
            }
            HStack {
                Text(StillsFormat.clock(scrubRange.lowerBound))
                Spacer()
                Text(StillsFormat.clock(scrubRange.upperBound))
            }
            .font(.caption)
            .foregroundStyle(StillsColor.secondaryText)
            .accessibilityHidden(true)
        }
    }

    // MARK: Actions

    private func load() async {
        let library = StillsLibrary.shared
        let loadedAnalysis = library?.analysis(for: recipe.id)
        analysis = loadedAnalysis
        if let library, loadedAnalysis != nil {
            var map: [String: Data] = [:]
            for c in strip {
                if let data = library.candidateImage(c, recipeID: recipe.id) { map[c.id] = data }
            }
            thumbs = map
        }
        // Initial selection: the step's current photo if it matches a candidate, else the suggestion.
        let current = step?.photoTime ?? recipe.heroTime
        var initial: FrameCandidate?
        if let current, let nearest = strip.min(by: { abs($0.time - current) < abs($1.time - current) }),
           abs(nearest.time - current) < 0.6 {
            initial = nearest
        }
        initial = initial ?? suggested ?? strip.first
        let initialScrub = min(max(current ?? window.start, scrubRange.lowerBound), scrubRange.upperBound)
        if abs(initialScrub - scrubTime) > 0.0001 {
            suppressScrub = true
            scrubTime = initialScrub
        }
        if let initial {
            selected = initial
            selectedTime = initial.time
            previewData = thumbs[initial.id]
        } else if let current {
            selectedTime = current
            await fetchStill(at: current)
        } else {
            selectedTime = window.start
            if recipe.hasVideo { await fetchStill(at: window.start) }
        }
        loaded = true
    }

    private func choose(_ candidate: FrameCandidate) {
        fetchTask?.cancel()
        selected = candidate
        selectedTime = candidate.time
        previewData = thumbs[candidate.id] ?? previewData
        let target = min(max(candidate.time, scrubRange.lowerBound), scrubRange.upperBound)
        if abs(target - scrubTime) > 0.0001 {
            suppressScrub = true
            scrubTime = target
        }
    }

    private func scrubTo(_ time: Double) {
        // Ignore the programmatic update made when a filmstrip frame is chosen.
        if suppressScrub {
            suppressScrub = false
            return
        }
        fetchTask?.cancel()
        selected = nil
        selectedTime = time
        fetchTask = Task {
            try? await Task.sleep(nanoseconds: 150_000_000)
            if Task.isCancelled { return }
            await fetchStill(at: time)
        }
    }

    private func fetchStill(at time: Double) async {
        guard let controller = importController else { return }
        if let data = await controller.still(for: recipe, at: time, maxDimension: 720), !Task.isCancelled {
            previewData = data
        }
    }

    private func useFrame() {
        guard let controller = importController, !isSaving else { return }
        let time = selectedTime
        isSaving = true
        Task {
            if let step {
                await controller.setStepPhoto(step, time: time)
            } else {
                await controller.setHeroPhoto(recipe, time: time)
            }
            isSaving = false
            dismiss()
        }
    }
}

#Preview("Frame picker") {
    let container = try! StillsSchema.makeContainer(inMemory: true)
    SampleData.insert(into: container.mainContext)
    let recipe = (try? container.mainContext.fetch(FetchDescriptor<Recipe>()))?
        .first(where: { $0.title == "Crispy chili oil noodles" })
    return Group {
        if let recipe { FramePickerView(recipe: recipe, step: recipe.sortedSteps.first) }
    }
    .modelContainer(container)
}
#endif
