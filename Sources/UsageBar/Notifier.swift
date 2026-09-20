import Foundation
import UserNotifications

final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Notifier()

    static let thresholdKey = "alertThreshold"
    static let defaultThreshold = 85
    private static let disarmedKey = "alertDisarmed"

    /// Notifications need a real app bundle; `swift run` has none.
    private var available: Bool { Bundle.main.bundleIdentifier != nil }

    func start() {
        guard available else { return }
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        center.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    /// Show the banner even while the dashboard window is frontmost.
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound])
    }

    /// Notifies once when a window crosses the threshold. It re-arms when the window drops back
    /// below it (i.e. after a reset). Nothing is consumed while notifications aren't authorized,
    /// so a crossing that happens before the user answers the permission prompt isn't lost.
    func check(kind: ProviderKind, usage: ProviderUsage) async {
        guard available else { return }
        let threshold = UserDefaults.standard.integer(forKey: Self.thresholdKey)
        let center = UNUserNotificationCenter.current()
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }

        var disarmed = Set(UserDefaults.standard.stringArray(forKey: Self.disarmedKey) ?? [])
        for window in usage.windows {
            let key = "\(kind.rawValue)/\(window.label)"
            if threshold == 0 || window.percent < Double(threshold) {
                disarmed.remove(key)
                continue
            }
            guard disarmed.insert(key).inserted else { continue }

            let content = UNMutableNotificationContent()
            content.title = "\(kind.title) \(window.label) \(Int(window.percent.rounded()))%"
            content.body = window.resetsAt.map { resetText($0, now: Date()) } ?? "사용량이 \(threshold)%를 넘었어요."
            content.sound = .default
            try? await center.add(UNNotificationRequest(identifier: "\(key)-\(Date().timeIntervalSince1970)", content: content, trigger: nil))
        }
        UserDefaults.standard.set(Array(disarmed), forKey: Self.disarmedKey)
    }
}
