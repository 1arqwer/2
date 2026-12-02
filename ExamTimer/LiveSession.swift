import Foundation
import UserNotifications

struct LivePart: Codable, Hashable {
    var label: String
    var ms: Int64
}

struct LiveSegment: Codable, Hashable {
    var label: String
    var ms: Int64
    var parts: [LivePart]?
}

struct LiveSession: Codable {
    var id: String
    var segments: [LiveSegment]
    var title: String
    var limitMs: Int64
    var baseMs: Int64
    var isPaused: Bool
    var startedAt: Date?
    var lastBoundaryMs: Int64
    var savedAt: Date

    var elapsedMs: Int64 {
        var value = baseMs
        if let start = startedAt, !isPaused {
            value += Int64(max(0, Date().timeIntervalSince(start)) * 1000)
        }
        return max(0, value)
    }

    var contentState: TimerActivityAttributes.ContentState {
        let elapsed = elapsedMs
        let start = Date().addingTimeInterval(-Double(elapsed) / 1000)
        return TimerActivityAttributes.ContentState(
            startedAt: start,
            elapsedMs: elapsed,
            isPaused: isPaused,
            segmentLabel: "第 \(segments.count + 1) 题",
            segmentCount: segments.count,
            limitMs: limitMs,
            title: title.isEmpty ? "备考计时" : title
        )
    }
}

struct PendingReview: Codable {
    var segments: [LiveSegment]
    var title: String
    var limitMs: Int64
    var savedAt: Date
}

enum LiveSessionStore {
    private static var dir: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    private static var liveURL: URL {
        dir.appendingPathComponent("live-session.json")
    }

    private static var pendingURL: URL {
        dir.appendingPathComponent("pending-review.json")
    }

    static func load() -> LiveSession? {
        guard let data = try? Data(contentsOf: liveURL) else { return nil }
        return try? JSONDecoder().decode(LiveSession.self, from: data)
    }

    static func save(_ session: LiveSession) {
        guard let data = try? JSONEncoder().encode(session) else { return }
        try? data.write(to: liveURL, options: .atomic)
    }

    static func clear() {
        try? FileManager.default.removeItem(at: liveURL)
    }

    static func loadPending() -> PendingReview? {
        guard let data = try? Data(contentsOf: pendingURL) else { return nil }
        return try? JSONDecoder().decode(PendingReview.self, from: data)
    }

    static func savePending(_ review: PendingReview) {
        guard let data = try? JSONEncoder().encode(review) else { return }
        try? data.write(to: pendingURL, options: .atomic)
    }

    static func clearPending() {
        try? FileManager.default.removeItem(at: pendingURL)
    }
}

enum LiveNotifier {
    private static let id = "exam.limit"

    static func schedule(after seconds: TimeInterval) {
        cancel()
        guard seconds > 0.5 else { return }
        let content = UNMutableNotificationContent()
        content.title = "备考计时"
        content.body = "设定的时长到了，休息一下，或者再记一段。"
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        )
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [id])
    }
}

enum LiveFmt {
    static func clock(_ ms: Int64) -> String {
        let total = max(0, ms / 1000)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 { return String(format: "%d:%02d:%02d", h, m, s) }
        return String(format: "%02d:%02d", m, s)
    }
}

extension Notification.Name {
    static let examLivePaused = Notification.Name("ExamTimerLivePaused")
    static let examLiveResumed = Notification.Name("ExamTimerLiveResumed")
    static let examLiveEnded = Notification.Name("ExamTimerLiveEnded")
    static let examLiveMarked = Notification.Name("ExamTimerLiveMarked")
}
