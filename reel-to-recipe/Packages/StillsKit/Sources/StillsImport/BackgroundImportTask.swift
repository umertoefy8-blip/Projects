#if canImport(SwiftData)
import Foundation
import StillsCore
#if canImport(BackgroundTasks) && os(iOS)
import BackgroundTasks
#endif

/// Wraps a running import in an iOS 26 `BGContinuedProcessingTask` so it can carry on after the
/// person leaves the app. Entirely best effort: every failure here is swallowed and the import
/// keeps running in-process. Used only from the main actor.
@MainActor
final class BackgroundImportTask {
    private let identifier: String?
    private var registered = false
    /// True between `begin` and `finish`.
    private var active = false
    private var onExpire: (@MainActor () -> Void)?
    private var lastTitle = ""
    private var lastSubtitle = ""
    private var lastProgress = 0.0

    #if canImport(BackgroundTasks) && os(iOS)
    private var task: BGContinuedProcessingTask?
    #endif

    init() {
        identifier = Bundle.main.bundleIdentifier.map { $0 + AppConstants.importTaskSuffix }
    }

    /// Ask the system to continue this import in the background. `onExpire` must cancel the work
    /// (checkpoints stay on disk, so the job resumes next launch).
    func begin(title: String, subtitle: String, onExpire: @escaping @MainActor () -> Void) {
        #if canImport(BackgroundTasks) && os(iOS)
        self.onExpire = onExpire
        active = true
        lastTitle = title
        lastSubtitle = subtitle
        lastProgress = 0
        guard let identifier else { return }
        registerIfNeeded(identifier)
        guard registered else { return }
        // VERIFY: BGContinuedProcessingTaskRequest(identifier:title:subtitle:) (iOS 26) and its
        // `strategy` property with `.queue` / `.fail`.
        let request = BGContinuedProcessingTaskRequest(identifier: identifier, title: title, subtitle: subtitle)
        request.strategy = .queue
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Not allowed right now (e.g. not in the foreground): carry on in-process.
        }
        #endif
    }

    /// Mirror the job's progress into the system progress UI.
    func update(progress: Double, subtitle: String? = nil) {
        lastProgress = progress
        if let subtitle { lastSubtitle = subtitle }
        #if canImport(BackgroundTasks) && os(iOS)
        apply(to: task)
        #endif
    }

    /// The import ended (success, failure, or cancelled).
    func finish(success: Bool) {
        guard active else { return }
        active = false
        onExpire = nil
        #if canImport(BackgroundTasks) && os(iOS)
        if let task {
            task.progress.completedUnitCount = success ? task.progress.totalUnitCount : task.progress.completedUnitCount
            task.setTaskCompleted(success: success)
            self.task = nil
        } else if let identifier, registered {
            // The system never started it: withdraw the pending request.
            BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifier)
        }
        #endif
    }

    #if canImport(BackgroundTasks) && os(iOS)
    private func registerIfNeeded(_ identifier: String) {
        guard !registered else { return }
        // VERIFY: continued-processing launch handlers may be registered lazily (right before the
        // first submit, as in Apple's sample), not only before launch finishes. The identifier must
        // match BGTaskSchedulerPermittedIdentifiers in Info.plist ("$(PRODUCT_BUNDLE_IDENTIFIER).import").
        registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { [weak self] bgTask in
            guard let continued = bgTask as? BGContinuedProcessingTask else {
                bgTask.setTaskCompleted(success: false)
                return
            }
            nonisolated(unsafe) let box = continued
            Task { @MainActor in self?.adopt(box) }
        }
    }

    private func adopt(_ continued: BGContinuedProcessingTask) {
        guard active else {
            continued.setTaskCompleted(success: true)
            return
        }
        task = continued
        continued.expirationHandler = { [weak self] in
            Task { @MainActor in self?.expired() }
        }
        apply(to: continued)
    }

    private func expired() {
        let handler = onExpire
        let current = task
        task = nil
        active = false
        onExpire = nil
        handler?()
        current?.setTaskCompleted(success: false)
    }

    private func apply(to task: BGContinuedProcessingTask?) {
        guard let task else { return }
        task.progress.totalUnitCount = 100
        task.progress.completedUnitCount = Int64((lastProgress * 100).rounded())
        // VERIFY: updateTitle(_:subtitle:) exists on BGContinuedProcessingTask.
        task.updateTitle(lastTitle, subtitle: lastSubtitle)
    }
    #endif
}
#endif
