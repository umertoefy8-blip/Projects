import SwiftUI
import SwiftData
import StillsCore
import StillsData
import StillsImport
import StillsUI

@main
struct StillsApp: App {
    @Environment(\.scenePhase) private var scenePhase

    private let isUITesting: Bool
    private let container: ModelContainer
    private let coordinator: ImportCoordinator

    init() {
        let testing = ProcessInfo.processInfo.arguments.contains("-ui-testing")
        isUITesting = testing

        let container: ModelContainer
        do {
            container = try StillsSchema.makeContainer(inMemory: testing)
        } catch {
            fatalError("Could not open the Stills database: \(error)")
        }

        let library: FrameLibrary
        do {
            library = try FrameLibrary.default()
        } catch {
            fatalError("Could not open the Stills library folder: \(error)")
        }

        let inbox = ImportInbox.appGroupInbox()
            ?? ImportInbox(directory: FileManager.default.temporaryDirectory.appendingPathComponent("StillsInbox", isDirectory: true))

        let coordinator = ImportCoordinator(container: container, library: library, inbox: inbox)

        self.container = container
        self.coordinator = coordinator

        SettingsMirror.syncAttachNextSavedVideo()

        if testing {
            SampleData.insert(into: container.mainContext)
        } else {
            coordinator.start()
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .modelContainer(container)
                .environment(\.importController, coordinator)
                .onOpenURL { url in
                    guard url.scheme?.lowercased() == "stills", !isUITesting else { return }
                    coordinator.processInbox()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active && !isUITesting {
                coordinator.processInbox()
            }
        }
    }
}
