import Foundation
import ActivityKit

enum LiveActivityManager {
    static func start(_ state: TimerActivityAttributes.ContentState, sessionID: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        Task {
            await endAll()
            let content = ActivityContent(state: state,
                                          staleDate: Date().addingTimeInterval(3600))
            do {
                _ = try Activity.request(
                    attributes: TimerActivityAttributes(sessionID: sessionID),
                    content: content,
                    pushType: nil
                )
            } catch {
                // Live Activities can be disabled by the user or unavailable.
            }
        }
    }

    static func update(_ state: TimerActivityAttributes.ContentState) {
        Task {
            for activity in Activity<TimerActivityAttributes>.activities {
                await activity.update(using: state)
            }
        }
    }

    static func end() {
        Task { await endAll() }
    }

    private static func endAll() async {
        for activity in Activity<TimerActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
