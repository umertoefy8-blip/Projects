#if canImport(SwiftData)
import Foundation
import UserNotifications

/// "Your recipe is ready" local notifications. Permission is requested lazily, once, when the
/// first import starts.
enum ImportNotifier {
    private static let askedKey = "stills.didRequestNotificationPermission"

    static func requestPermissionIfNeeded(defaults: UserDefaults) {
        guard !defaults.bool(forKey: askedKey) else { return }
        defaults.set(true, forKey: askedKey)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func postRecipeReady(recipeID: UUID, title: String) {
        let content = UNMutableNotificationContent()
        content.title = "Your recipe is ready"
        content.body = title
        content.sound = .default
        // VERIFY: `userInfo` key is for the app's tap handling; nothing reads it yet.
        content.userInfo = ["recipeID": recipeID.uuidString]
        let request = UNNotificationRequest(identifier: "stills.ready.\(recipeID.uuidString)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request) { _ in }
    }
}
#endif
