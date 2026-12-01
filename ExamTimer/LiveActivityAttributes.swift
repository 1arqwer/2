import Foundation
import ActivityKit

struct TimerActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var startedAt: Date
        var elapsedMs: Int64
        var isPaused: Bool
        var segmentLabel: String
        var segmentCount: Int
        var limitMs: Int64
        var title: String
    }

    var sessionID: String
}
