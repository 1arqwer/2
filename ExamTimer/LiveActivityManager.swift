import Foundation
import ActivityKit

enum LiveActivityManager {
    static func start(_ state: TimerActivityAttributes.ContentState, sessionID: String) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        Task {
            await endAll()
            await requestNew(state, sessionID: sessionID)
        }
    }

    static func update(_ state: TimerActivityAttributes.ContentState, sessionID: String) {
        Task {
            let active = Activity<TimerActivityAttributes>.activities.filter {
                $0.activityState == .active
            }
            if active.isEmpty {
                guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
                await requestNew(state, sessionID: sessionID)
            } else {
                for activity in active {
                    await activity.update(using: state)
                }
            }
        }
    }

    static func end() {
        Task { await endAll() }
    }

    private static func requestNew(_ state: TimerActivityAttributes.ContentState,
                                   sessionID: String) async {
        let content = ActivityContent(state: state,
                                      staleDate: Date().addingTimeInterval(3600))
        for _ in 0..<3 {
            do {
                _ = try Activity.request(
                    attributes: TimerActivityAttributes(sessionID: sessionID),
                    content: content,
                    pushType: nil
                )
                return
            } catch {
                try? await Task.sleep(nanoseconds: 350_000_000)
            }
        }
    }

    private static func endAll() async {
        for activity in Activity<TimerActivityAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
