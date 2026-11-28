#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import SwiftData
import UIKit
import UserNotifications
import AudioToolbox
import Observation
import StillsCore
import StillsData
import StillsImport

/// Countdown timers for cook mode. They keep running while the person moves between steps and
/// schedule a local notification so they also ring when the app is in the background.
@MainActor @Observable
final class CookTimerCenter {
    struct Item: Identifiable, Equatable {
        let id: UUID
        let stepIndex: Int
        let label: String
        let total: Int
        let endDate: Date
        var finished: Bool
    }

    private(set) var items: [Item] = []
    /// Updated by the ticker so views showing countdowns refresh.
    private(set) var now = Date()
    private var ticker: Task<Void, Never>?

    func remaining(_ item: Item) -> Int {
        item.finished ? 0 : max(0, Int(item.endDate.timeIntervalSince(now).rounded(.up)))
    }

    func isRunning(step: Int) -> Bool {
        items.contains { $0.stepIndex == step && !$0.finished }
    }

    func start(seconds: Int, stepIndex: Int, recipeTitle: String) {
        guard seconds > 0 else { return }
        let item = Item(
            id: UUID(),
            stepIndex: stepIndex,
            label: "Step \(stepIndex + 1)",
            total: seconds,
            endDate: Date().addingTimeInterval(TimeInterval(seconds)),
            finished: false
        )
        now = Date()
        items.append(item)
        scheduleNotification(for: item, recipeTitle: recipeTitle)
        startTicker()
    }

    func cancel(_ id: UUID) {
        items.removeAll { $0.id == id }
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }

    func cancelAll() {
        let ids = items.map { $0.id.uuidString }
        items.removeAll()
        ticker?.cancel()
        ticker = nil
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ids)
    }

    private func startTicker() {
        guard ticker == nil else { return }
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self else { return }
                self.tick()
                if !self.items.contains(where: { !$0.finished }) {
                    self.ticker = nil
                    return
                }
            }
        }
    }

    private func tick() {
        now = Date()
        var ringing = false
        for index in items.indices where !items[index].finished && items[index].endDate <= now {
            items[index].finished = true
            ringing = true
        }
        if ringing {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            AudioServicesPlaySystemSound(1005)
        }
    }

    private func scheduleNotification(for item: Item, recipeTitle: String) {
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = "Timer done"
            content.body = "\(item.label) · \(recipeTitle)"
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(max(1, item.total)), repeats: false)
            let request = UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: trigger)
            center.add(request)
        }
    }
}

private struct ClipTarget: Identifiable {
    let id = UUID()
    let start: Double
    let end: Double?
}

private struct StepPhotoTarget: Identifiable {
    let id = UUID()
    let step: RecipeStep
}

/// Cook mode: dark, one step per page, big photo, timers that keep running.
public struct CookModeView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.unitSystem) private var unitSystemRaw = UnitSystem.metric.rawValue

    private let recipe: Recipe
    private let servings: Int

    @State private var index: Int
    @State private var timers = CookTimerCenter()
    @State private var clip: ClipTarget?
    @State private var photoTarget: StepPhotoTarget?
    @State private var showIngredients = false
    @State private var hasCandidates = false

    /// `servings` is the (possibly scaled) serving count shown on the recipe screen.
    public init(recipe: Recipe, servings: Int, startIndex: Int = 0) {
        self.recipe = recipe
        self.servings = servings
        let count = recipe.steps?.count ?? 0
        _index = State(initialValue: min(max(0, startIndex), max(0, count - 1)))
    }

    private var system: UnitSystem { UnitSystem(rawValue: unitSystemRaw) ?? .metric }
    private var scale: Double { Double(servings) / Double(max(1, recipe.servings)) }
    private var canPickFrames: Bool { recipe.hasVideo || hasCandidates }

    public var body: some View {
        let steps = recipe.sortedSteps
        VStack(spacing: 16) {
            topBar(count: steps.count)
            segments(count: steps.count)
            if !timers.items.isEmpty {
                timerRow
            }
            if steps.isEmpty {
                Spacer()
                Text("This recipe has no steps yet.")
                    .font(.title3)
                    .foregroundStyle(StillsColor.cookText)
                Spacer()
            } else {
                TabView(selection: $index) {
                    ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                        stepPage(step, at: i)
                            .tag(i)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
            }
            bottomControls(count: steps.count)
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 12)
        .background(StillsColor.cookBackground.ignoresSafeArea())
        .foregroundStyle(StillsColor.cookText)
        .preferredColorScheme(.dark)
        .task {
            hasCandidates = StillsLibrary.shared?.analysis(for: recipe.id) != nil
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            timers.cancelAll()
        }
        .sheet(item: $clip) { target in
            ClipPlayerView(recipe: recipe, start: target.start, end: target.end)
        }
        .sheet(item: $photoTarget) { target in
            FramePickerView(recipe: recipe, step: target.step)
        }
        .sheet(isPresented: $showIngredients) {
            ingredientsSheet
        }
    }

    // MARK: Chrome

    private func topBar(count: Int) -> some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark").font(.system(size: 16, weight: .bold))
            }
            .buttonStyle(RoundIconButtonStyle(background: StillsColor.cookControl, foreground: StillsColor.cookText))
            .accessibilityLabel("Leave cook mode")
            .accessibilityIdentifier("leaveCookMode")
            Spacer()
            Text("Step \(index + 1) of \(count)")
                .font(.subheadline.weight(.semibold))
            Spacer()
            Button {
                showIngredients = true
            } label: {
                Text("Ingredients")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(StillsColor.cookText)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Capsule().fill(StillsColor.cookControl))
            }
        }
    }

    private func segments(count: Int) -> some View {
        HStack(spacing: 4) {
            ForEach(0..<max(count, 1), id: \.self) { k in
                Capsule()
                    .fill(k <= index ? StillsColor.accent : StillsColor.cookSegmentOff)
                    .frame(height: 4)
            }
        }
        .accessibilityHidden(true)
    }

    private var timerRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(timers.items) { item in
                    timerPill(item)
                }
            }
        }
    }

    private func timerPill(_ item: CookTimerCenter.Item) -> some View {
        let remaining = timers.remaining(item)
        return Button {
            timers.cancel(item.id)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: item.finished ? "bell.fill" : "timer").accessibilityHidden(true)
                Text(item.finished ? "\(item.label) · Done" : "\(item.label) · \(StillsFormat.countdown(remaining))")
                    .monospacedDigit()
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Capsule().fill(item.finished ? StillsColor.accent : StillsColor.green))
        }
        .accessibilityLabel(item.finished
            ? "Timer for \(item.label) is done"
            : "Timer for \(item.label), \(StillsFormat.timerTitle(remaining)) left")
        .accessibilityHint("Double tap to stop this timer")
        .accessibilityAddTraits(.updatesFrequently)
    }

    private func bottomControls(count: Int) -> some View {
        let isLast = index >= count - 1
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button {
                    withAnimation { index = max(0, index - 1) }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(StillsColor.cookText)
                        .frame(width: 64, height: 64)
                        .background(Circle().fill(StillsColor.cookControl))
                        .contentShape(Circle())
                }
                .disabled(index == 0)
                .opacity(index == 0 ? 0.4 : 1)
                .accessibilityLabel("Previous step")
                .accessibilityIdentifier("prevStep")
                Button {
                    if isLast {
                        dismiss()
                    } else {
                        withAnimation { index = min(count - 1, index + 1) }
                    }
                } label: {
                    Text(isLast ? "Done — enjoy" : "Next step")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity, minHeight: 64)
                        .background(Capsule().fill(StillsColor.accent))
                        .contentShape(Capsule())
                }
                .accessibilityLabel(isLast ? "Done, leave cook mode" : "Next step")
                .accessibilityIdentifier("nextStep")
            }
            Text("Screen stays on while you cook · swipe to move between steps")
                .font(.caption)
                .foregroundStyle(StillsColor.cookMuted)
                .multilineTextAlignment(.center)
        }
    }

    // MARK: Step page

    private func stepPage(_ step: RecipeStep, at i: Int) -> some View {
        let uses = recipe.sortedIngredients.filter { step.ingredientOrders.contains($0.order) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Color.clear
                    .frame(height: 300)
                    .overlay { PhotoView(data: step.photoData, seed: i + 1) }
                    .overlay(alignment: .bottomLeading) { watchButton(step) }
                    .overlay(alignment: .bottomTrailing) {
                        if canPickFrames {
                            Button {
                                photoTarget = StepPhotoTarget(step: step)
                            } label: {
                                Image(systemName: "camera")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Color.white)
                                    .frame(width: 44, height: 44)
                                    .background(Circle().fill(Color(hex: 0x14100C, opacity: 0.78)))
                            }
                            .padding(8)
                            .accessibilityLabel("Change this step’s photo")
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))

                Text(step.text)
                    .font(.title.weight(.semibold))
                    .foregroundStyle(StillsColor.cookText)
                    .fixedSize(horizontal: false, vertical: true)

                if !uses.isEmpty {
                    FlowLayout(spacing: 8) {
                        ForEach(uses, id: \.persistentModelID) { ing in
                            Text(ingredientLine(ing, scale: scale, system: system))
                                .font(.subheadline)
                                .foregroundStyle(StillsColor.cookChipText)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(StillsColor.cookControl))
                        }
                    }
                }

                if let seconds = step.timerSeconds, seconds > 0 {
                    let running = timers.isRunning(step: i)
                    Button {
                        timers.start(seconds: seconds, stepIndex: i, recipeTitle: recipe.displayTitle)
                    } label: {
                        Label(
                            running ? "Timer running" : "Start \(StillsFormat.timerTitle(seconds)) timer",
                            systemImage: "timer"
                        )
                        .font(.callout.weight(.semibold))
                        .foregroundStyle(StillsColor.cookText)
                        .padding(.horizontal, 16)
                        .frame(minHeight: 44)
                        .overlay(Capsule().stroke(StillsColor.cookBorder, lineWidth: 1))
                        .contentShape(Capsule())
                    }
                    .disabled(running)
                    .accessibilityIdentifier("startTimer")
                }
            }
            .padding(.bottom, 8)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func watchButton(_ step: RecipeStep) -> some View {
        if recipe.hasVideo, let start = step.startTime {
            let end = step.endTime
            Button {
                clip = ClipTarget(start: start, end: end)
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill").accessibilityHidden(true)
                    Text(watchLabel(start: start, end: end))
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Capsule().fill(Color(hex: 0x14100C, opacity: 0.78)))
            }
            .padding(8)
            .accessibilityIdentifier("watchStep")
        }
    }

    private func watchLabel(start: Double, end: Double?) -> String {
        if let end {
            return "Watch this step · \(StillsFormat.clock(start))–\(StillsFormat.clock(end))"
        }
        return "Watch this step · \(StillsFormat.clock(start))"
    }

    // MARK: Ingredients sheet

    private var ingredientsSheet: some View {
        NavigationStack {
            List {
                ForEach(recipe.sortedIngredients, id: \.persistentModelID) { ing in
                    HStack(spacing: 12) {
                        Text(ingredientAmount(ing, scale: scale, system: system))
                            .font(.body.weight(.semibold))
                            .frame(minWidth: 72, alignment: .leading)
                        Text(ingredientTitle(ing))
                            .font(.body)
                    }
                    .foregroundStyle(StillsColor.cookText)
                    .listRowBackground(StillsColor.cookControl)
                }
            }
            .scrollContentBackground(.hidden)
            .background(StillsColor.cookBackground)
            .navigationTitle(servings == 1 ? "Ingredients · 1 serving" : "Ingredients · \(servings) servings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showIngredients = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .preferredColorScheme(.dark)
    }
}

#Preview("Cook mode") {
    let container = try! StillsSchema.makeContainer(inMemory: true)
    SampleData.insert(into: container.mainContext)
    let recipe = (try? container.mainContext.fetch(FetchDescriptor<Recipe>()))?
        .first(where: { $0.title == "Crispy chili oil noodles" })
    return Group {
        if let recipe { CookModeView(recipe: recipe, servings: recipe.servings) }
    }
    .modelContainer(container)
}
#endif
