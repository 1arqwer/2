import Foundation
import UserNotifications

enum Notifier {
    private static let id = "exam.limit"

    static func request() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func schedule(after seconds: TimeInterval) {
        cancel()
        guard seconds > 0.5 else { return }
        let content = UNMutableNotificationContent()
        content.title = "备考计时"
        content.body = "设定的时长到了，休息一下，或者再记一段。"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        UNUserNotificationCenter.current().add(request)
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }
}
