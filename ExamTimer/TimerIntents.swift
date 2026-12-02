import AppIntents
import ActivityKit
import Foundation

struct TogglePauseIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "暂停或继续"
    static var description: IntentDescription? = IntentDescription("暂停或继续当前的备考计时。")

    func perform() async throws -> some IntentResult {
        guard var session = LiveSessionStore.load() else {
            return .result()
        }

        if session.isPaused {
            session.isPaused = false
            session.startedAt = Date()
            if session.limitMs > 0 {
                let remaining = Double(session.limitMs - session.elapsedMs) / 1000
                LiveNotifier.schedule(after: remaining)
            }
        } else {
            session.baseMs = session.elapsedMs
            session.startedAt = nil
            session.isPaused = true
            LiveNotifier.cancel()
        }

        session.savedAt = Date()
        LiveSessionStore.save(session)
        await updateActivities(session)
        NotificationCenter.default.post(
            name: session.isPaused ? .examLivePaused : .examLiveResumed,
            object: nil
        )
        return .result()
    }
}

struct EndTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "结束计时"
    static var description: IntentDescription? = IntentDescription("结束当前计时并进入复盘。")

    func perform() async throws -> some IntentResult {
        guard var session = LiveSessionStore.load() else {
            await endAllActivities()
            return .result()
        }

        let elapsed = session.elapsedMs
        if elapsed > session.lastBoundaryMs {
            session.segments.append(
                LiveSegment(label: "第 \(session.segments.count + 1) 题",
                            ms: elapsed - session.lastBoundaryMs,
                            parts: nil)
            )
        }

        let pending = PendingReview(segments: session.segments,
                                    title: session.title,
                                    limitMs: session.limitMs,
                                    savedAt: Date())
        LiveSessionStore.savePending(pending)
        LiveSessionStore.clear()
        LiveNotifier.cancel()
        NotificationCenter.default.post(name: .examLiveEnded, object: nil)
        await endAllActivities()
        return .result()
    }
}

struct MarkTimerIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "记一段"
    static var description: IntentDescription? = IntentDescription("记录当前这一段并开始新的一段。")

    func perform() async throws -> some IntentResult {
        guard var session = LiveSessionStore.load() else {
            return .result()
        }

        let elapsed = session.elapsedMs
        let ms = elapsed - session.lastBoundaryMs
        guard ms > 0 else { return .result() }

        session.segments.append(
            LiveSegment(label: "第 \(session.segments.count + 1) 题", ms: ms, parts: nil)
        )
        session.lastBoundaryMs = elapsed
        session.savedAt = Date()
        LiveSessionStore.save(session)
        await updateActivities(session)
        NotificationCenter.default.post(name: .examLiveMarked, object: nil)
        return .result()
    }
}

private func updateActivities(_ session: LiveSession) async {
    for activity in Activity<TimerActivityAttributes>.activities {
        await activity.update(using: session.contentState)
    }
}

private func endAllActivities() async {
    for activity in Activity<TimerActivityAttributes>.activities {
        await activity.end(nil, dismissalPolicy: .immediate)
    }
}
