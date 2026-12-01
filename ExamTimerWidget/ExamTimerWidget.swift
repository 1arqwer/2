import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

@main
struct ExamTimerWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: TimerActivityAttributes.self) { context in
            LockScreenView(state: context.state)
                .activityBackgroundTint(LiveTheme.bg)
                .activitySystemActionForegroundColor(LiveTheme.accent)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label("备考计时", systemImage: "timer")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(LiveTheme.sub)
                }

                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(state: context.state)
                        .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(LiveTheme.text)
                }

                DynamicIslandExpandedRegion(.center) {
                    Text(context.state.segmentLabel)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(LiveTheme.text)
                }

                DynamicIslandExpandedRegion(.bottom) {
                    HStack(spacing: 8) {
                        if context.state.limitMs > 0 {
                            ProgressView(value: progress(context.state))
                                .tint(LiveTheme.accent)
                        }
                        Spacer(minLength: 0)
                        Button(intent: TogglePauseIntent()) {
                            Image(systemName: context.state.isPaused ? "play.fill" : "pause.fill")
                                .font(.system(size: 13, weight: .semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(LiveTheme.accent)

                        Button(intent: EndTimerIntent()) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 12, weight: .semibold))
                        }
                        .buttonStyle(.bordered)
                        .tint(LiveTheme.danger)
                    }
                }
            } compactLeading: {
                Image(systemName: "timer")
                    .foregroundStyle(LiveTheme.accent)
            } compactTrailing: {
                TimerText(state: context.state)
                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(LiveTheme.text)
            } minimal: {
                Image(systemName: "timer")
                    .foregroundStyle(LiveTheme.accent)
            }
            .keylineTint(LiveTheme.accent)
        }
    }

    private func progress(_ state: TimerActivityAttributes.ContentState) -> Double {
        guard state.limitMs > 0 else { return 0 }
        return min(1, max(0, Double(state.elapsedMs) / Double(state.limitMs)))
    }
}

private struct TimerText: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        if state.isPaused {
            Text(LiveFmt.clock(state.elapsedMs))
        } else {
            Text(state.startedAt, style: .timer)
        }
    }
}

private struct LockScreenView: View {
    let state: TimerActivityAttributes.ContentState

    var body: some View {
        VStack(spacing: 11) {
            HStack(spacing: 8) {
                Text(state.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LiveTheme.text)
                    .lineLimit(1)

                Spacer(minLength: 6)

                Text(state.isPaused ? "已暂停" : "进行中")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(state.isPaused ? LiveTheme.warn : LiveTheme.accent)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TimerText(state: state)
                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(LiveTheme.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Spacer(minLength: 8)

                VStack(alignment: .trailing, spacing: 3) {
                    Text(state.segmentLabel)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(LiveTheme.text)
                    Text("\(state.segmentCount) 段")
                        .font(.system(size: 9))
                        .foregroundStyle(LiveTheme.sub)
                }
            }

            if state.limitMs > 0 {
                ProgressView(value: progress)
                    .tint(LiveTheme.accent)
            }

            Button(intent: MarkTimerIntent()) {
                Label("记一段", systemImage: "plus.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.borderedProminent)
            .tint(LiveTheme.accent)

            HStack(spacing: 8) {
                Button(intent: TogglePauseIntent()) {
                    Label(state.isPaused ? "继续" : "暂停",
                          systemImage: state.isPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.borderedProminent)
                .tint(LiveTheme.accent)

                Button(intent: EndTimerIntent()) {
                    Label("结束", systemImage: "stop.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .frame(maxWidth: .infinity, minHeight: 32)
                }
                .buttonStyle(.bordered)
                .tint(LiveTheme.danger)
            }
        }
        .padding(14)
    }

    private var progress: Double {
        guard state.limitMs > 0 else { return 0 }
        return min(1, max(0, Double(state.elapsedMs) / Double(state.limitMs)))
    }
}

private enum LiveTheme {
    static let bg = Color(red: 0.06, green: 0.09, blue: 0.075)
    static let text = Color.white
    static let sub = Color.white.opacity(0.62)
    static let accent = Color(red: 0.18, green: 0.76, blue: 0.58)
    static let danger = Color(red: 0.90, green: 0.40, blue: 0.36)
    static let warn = Color(red: 0.95, green: 0.72, blue: 0.35)
}
