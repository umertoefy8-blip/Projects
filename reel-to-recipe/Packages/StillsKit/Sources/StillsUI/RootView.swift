#if canImport(SwiftUI) && canImport(UIKit)
import SwiftUI
import SwiftData
import StillsData

/// The app's root: Recipes, Collections and Settings tabs.
public struct RootView: View {
    @State private var libraryRouter = AppRouter()

    public init() {}

    public var body: some View {
        TabView {
            NavigationStack(path: $libraryRouter.path) {
                LibraryView()
                    .libraryRouteDestinations()
            }
            .environment(libraryRouter)
            .tabItem { Label("Recipes", systemImage: "square.grid.2x2") }

            NavigationStack {
                CollectionsView()
                    .libraryRouteDestinations()
            }
            .tabItem { Label("Collections", systemImage: "list.bullet") }

            NavigationStack {
                SettingsView()
            }
            .tabItem { Label("Settings", systemImage: "gearshape") }
        }
        .tint(StillsColor.accentText)
        .preferredColorScheme(.light)
    }
}

#Preview("Root") {
    let container = try! StillsSchema.makeContainer(inMemory: true)
    SampleData.insert(into: container.mainContext)
    return RootView().modelContainer(container)
}
#endif
