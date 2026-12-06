import Foundation
import UserNotifications

protocol ReminderScheduling {
    func requestPermission() async -> Bool
    func scheduleDailyReminder(hour: Int, minute: Int) async
    func cancelAll()
}

/// Local notifications only. Text is deliberately neutral so nothing intimate appears on the lock screen.
struct ReminderScheduler: ReminderScheduling {
    static let identifier = "lovequest.daily-reminder"
    static let neutralTitles = [
        "A little time together?",
        "Your daily moment is ready",
        "Time for a pause together",
    ]

    private var center: UNUserNotificationCenter { .current() }

    func requestPermission() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    func scheduleDailyReminder(hour: Int, minute: Int) async {
        center.removePendingNotificationRequests(withIdentifiers: [Self.identifier])
        let content = UNMutableNotificationContent()
        content.title = Self.neutralTitles.randomElement() ?? "LoveQuest"
        content.body = "Open LoveQuest when you're both ready."
        content.sound = .default
        var components = DateComponents()
        components.hour = max(0, min(23, hour))
        components.minute = max(0, min(59, minute))
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: Self.identifier, content: content, trigger: trigger)
        try? await center.add(request)
    }

    func cancelAll() {
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
}
