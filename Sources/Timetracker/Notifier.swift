import AppKit
import TimetrackerCore
import UserNotifications

/// Focus end: notification + sound. Break end: notification.
/// User notifications need a real .app bundle; when run unbundled (`swift run`) only the sound plays.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    private let center: UNUserNotificationCenter?

    override init() {
        let bundled = Bundle.main.bundleURL.pathExtension == "app" && Bundle.main.bundleIdentifier != nil
        center = bundled ? UNUserNotificationCenter.current() : nil
        super.init()
        center?.delegate = self
        center?.requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func handle(_ event: TrackerEvent, durations: Durations) {
        switch event {
        case .focusCompleted(let next):
            NSSound(named: "Glass")?.play()
            let minutes = Int((durations.length(of: next) ?? 0) / 60)
            let kind = next == .longBreak ? "long break" : "break"
            post(title: "Focus complete",
                 body: minutes > 0 ? "Pomodoro done. Enjoy a \(minutes)-minute \(kind)." : "Pomodoro done. Time for a \(kind).")
        case .breakCompleted:
            post(title: "Break over", body: "Start the next Pomodoro when you're ready.")
        }
    }

    private func post(title: String, body: String) {
        guard let center else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        center.add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }

    // Show banners even while the popover is open (the app counts as active then).
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list])
    }
}
