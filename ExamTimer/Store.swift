import Foundation
import SwiftUI
import AudioToolbox
import UIKit
import UserNotifications

@MainActor
final class Store: ObservableObject {
    enum Mode {
        case idle, running, paused, review
    }

    @Published var mode: Mode = .idle
    @Published var records: [Record] = []
    @Published var segments: [Segment] = []
    @Published var sessionTitle: String = ""
    @Published var limitMs: Int64 = 0
    @Published var toast: String?
    @Published var restoredDraft = false

    @Published var theme: ThemeMode = .system {
        didSet { saveSettings() }
    }
    @Published var soundOn: Bool = true {
        didSet { saveSettings(); syncTick() }
    }
    @Published var hapticsOn: Bool = true {
        didSet { saveSettings() }
    }
    @Published var tickOn: Bool = false {
        didSet { saveSettings(); syncTick() }
    }
    @Published var tickVariant: TickVariant = .wooden {
        didSet { saveSettings(); syncTick() }
    }
    @Published var customTickName: String? {
        didSet { saveSettings() }
    }
    @Published var useCustomTick: Bool = false {
        didSet { saveSettings(); syncTick() }
    }

    @Published var tagline: String = "追风赶月莫停留，平芜尽处是春山" {
        didSet { saveSettings() }
    }

    @Published var immersiveAuto: Bool = true {
        didSet { saveSettings() }
    }

    @Published var presetLimits: [Int64] = [0, 1_800_000, 3_600_000, 7_200_000] {
        didSet { saveSettings() }
    }

    @Published var examAlertOn: Bool = false {
        didSet { saveSettings(); rescheduleExamAlerts() }
    }
    @Published var examAlert15: Bool = false {
        didSet { saveSettings(); rescheduleExamAlerts() }
    }
    @Published var examAlert10: Bool = false {
        didSet { saveSettings(); rescheduleExamAlerts() }
    }
    @Published var examAlert5: Bool = false {
        didSet { saveSettings(); rescheduleExamAlerts() }
    }
    @Published var examAlertIntervalOn: Bool = false {
        didSet { saveSettings(); rescheduleExamAlerts() }
    }
    @Published var examAlertIntervalMinutes: Int = 30 {
        didSet { saveSettings(); rescheduleExamAlerts() }
    }

    @Published private(set) var lifetimeMs: Int64 = 0

    @Published private(set) var now = Date()

    private var baseMs: Int64 = 0
    private var runStart: Date?
    private var lastBoundaryMs: Int64 = 0
    private var limitFired = false
    private var liveID = ""

    private let recordsURL: URL
    private let settingsURL: URL
    private let draftURL: URL
    private let statsURL: URL
    private var countedIDs: Set<String> = []
    private var examAlertIDs: [String] = []

    private struct SettingsData: Codable {
        var theme: String?
        var soundOn: Bool?
        var hapticsOn: Bool?
        var limitMs: Int64?
        var tickOn: Bool?
        var tickVariant: String?
        var customTickName: String?
        var useCustomTick: Bool?
        var tagline: String?
        var presetLimits: [Int64]?
        var immersiveAuto: Bool?
        var examAlertOn: Bool?
        var examAlert15: Bool?
        var examAlert10: Bool?
        var examAlert5: Bool?
        var examAlertIntervalOn: Bool?
        var examAlertIntervalMinutes: Int?
    }

    private struct StatsData: Codable {
        var lifetimeMs: Int64
        var countedIDs: [String]
    }

    private struct DraftData: Codable {
        var baseMs: Int64
        var lastBoundaryMs: Int64
        var segments: [Segment]
        var sessionTitle: String
        var limitMs: Int64
        var savedAt: Date
    }

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        recordsURL = docs.appendingPathComponent("records.json")
        settingsURL = docs.appendingPathComponent("settings.json")
        draftURL = docs.appendingPathComponent("draft.json")
        statsURL = docs.appendingPathComponent("stats.json")
        loadSettings()
        loadRecords()
        loadStats()
        loadDraft()
        restoreLiveActivity()
        installLiveAudioObservers()
    }

    private func installLiveAudioObservers() {
        let center = NotificationCenter.default
        center.addObserver(forName: .examLivePaused, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
                self?.stopTick()
                self?.cancelExamAlerts()
                if let self, self.soundOn { SoundPlayer.shared.playMark() }
            }
        }
        center.addObserver(forName: .examLiveResumed, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
                self?.rescheduleExamAlerts()
                if let self, self.soundOn { SoundPlayer.shared.playStart() }
            }
        }
        center.addObserver(forName: .examLiveMarked, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                if let self, self.soundOn { SoundPlayer.shared.playMark() }
            }
        }
        center.addObserver(forName: .examLiveEnded, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.stopTick()
                self?.cancelExamAlerts()
                SoundPlayer.shared.stopAll()
                if let self, self.soundOn { SoundPlayer.shared.playEnd() }
            }
        }
    }

    // MARK: - Derived

    var elapsedMs: Int64 {
        var e = baseMs
        if let s = runStart {
            e += Int64(max(0, now.timeIntervalSince(s)) * 1000)
        }
        return max(0, e)
    }

    var currentSegMs: Int64 { max(0, elapsedMs - lastBoundaryMs) }

    var visibleSegments: [Segment] { mode == .idle ? [] : segments }

    var nextLabel: String { "第 \(segments.count + 1) 题" }

    var avgSegMs: Int64 {
        guard !segments.isEmpty else { return 0 }
        return segments.reduce(0) { $0 + $1.ms } / Int64(segments.count)
    }

    var fastestSegMs: Int64 { segments.map(\.ms).min() ?? 0 }

    var progress: Double {
        guard limitMs > 0 else { return 0 }
        return min(1, max(0, Double(elapsedMs) / Double(limitMs)))
    }

    var limitLabel: String {
        if limitMs <= 0 { return "不限时" }
        let minutes = limitMs / 60_000
        if minutes > 0 && limitMs % 60_000 == 0 { return "\(minutes) 分钟" }
        return Fmt.clock(limitMs)
    }

    var isActive: Bool { mode == .running || mode == .paused }

    var effectiveMs: Int64 { records.reduce(0) { $0 + $1.totalMs } }

    private var soundsDirectory: URL {
        recordsURL.deletingLastPathComponent().appendingPathComponent("BackgroundSounds", isDirectory: true)
    }

    private var customTickURL: URL? {
        guard let name = customTickName, !name.isEmpty else { return nil }
        let url = soundsDirectory.appendingPathComponent(name)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    // MARK: - Timer actions

    func start() {
        guard mode == .idle else { return }
        clearDraft()
        LiveSessionStore.clear()
        LiveSessionStore.clearPending()
        restoredDraft = false
        liveID = UUID().uuidString
        segments = []
        sessionTitle = ""
        baseMs = 0
        lastBoundaryMs = 0
        limitFired = false
        now = Date()
        runStart = now
        mode = .running
        UIApplication.shared.isIdleTimerDisabled = true
        Notifier.request()
        scheduleLimit()
        rescheduleExamAlerts()
        saveLive()
        if let live = LiveSessionStore.load() {
            LiveActivityManager.start(live.contentState, sessionID: liveID)
        }
        syncTick()
        if soundOn { SoundPlayer.shared.playStart() }
        feedback()
    }

    func pause() {
        guard mode == .running, let s = runStart else { return }
        now = Date()
        baseMs += Int64(max(0, now.timeIntervalSince(s)) * 1000)
        runStart = nil
        mode = .paused
        UIApplication.shared.isIdleTimerDisabled = false
        SoundPlayer.shared.setTick(on: false, variant: tickVariant, customURL: nil)
        Notifier.cancel()
        cancelExamAlerts()
        updateLive()
    }

    func resume() {
        guard mode == .paused else { return }
        now = Date()
        runStart = now
        mode = .running
        UIApplication.shared.isIdleTimerDisabled = true
        scheduleLimit()
        rescheduleExamAlerts()
        updateLive()
        syncTick()
        if soundOn { SoundPlayer.shared.playStart() }
        feedback()
    }

    func mark() {
        guard mode == .running else { return }
        now = Date()
        let e = elapsedMs
        let ms = e - lastBoundaryMs
        guard ms > 0 else { return }
        segments.append(Segment(label: nextLabel, ms: ms))
        lastBoundaryMs = e
        updateLive()
        if soundOn { SoundPlayer.shared.playMark() }
        feedback()
    }

    func undo() {
        guard !segments.isEmpty else { return }
        now = Date()
        let removed = segments.removeLast()
        lastBoundaryMs = max(0, elapsedMs - removed.ms)
        updateLive()
    }

    func end() {
        guard mode == .running || mode == .paused else { return }
        now = Date()
        if mode == .running, let s = runStart {
            baseMs += Int64(max(0, now.timeIntervalSince(s)) * 1000)
            runStart = nil
        }
        let e = baseMs
        if e > lastBoundaryMs {
            segments.append(Segment(label: nextLabel, ms: e - lastBoundaryMs))
        }
        if sessionTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sessionTitle = "练习 \(Fmt.shortNow())"
        }
        let pending = PendingReview(segments: toLive(segments),
                                    title: sessionTitle,
                                    limitMs: limitMs,
                                    savedAt: Date())
        LiveSessionStore.savePending(pending)
        LiveSessionStore.clear()
        LiveActivityManager.end()
        liveID = ""
        Notifier.cancel()
        cancelExamAlerts()
        clearDraft()
        SoundPlayer.shared.setTick(on: false, variant: tickVariant, customURL: nil)
        if soundOn { SoundPlayer.shared.playEnd() }
        UIApplication.shared.isIdleTimerDisabled = false
        mode = .review
    }

    func saveReview() {
        LiveSessionStore.clearPending()
        LiveActivityManager.end()
        guard !segments.isEmpty else {
            mode = .idle
            scheduleSessionReset()
            return
        }
        let title = sessionTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let record = Record(date: Fmt.nowString(),
                            title: title.isEmpty ? "练习 \(Fmt.shortNow())" : title,
                            segs: segments)
        records.insert(record, at: 0)
        lifetimeMs += record.totalMs
        countedIDs.insert(record.id)
        saveStats()
        saveRecords()
        mode = .idle
        flash("已保存到记录")
        scheduleSessionReset()
    }

    func discardReview() {
        LiveSessionStore.clearPending()
        LiveActivityManager.end()
        mode = .idle
        flash("已放弃本次分段")
        scheduleSessionReset()
    }

    private func scheduleSessionReset() {
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 500_000_000)
            guard let self, self.mode == .idle else { return }
            self.resetSession()
        }
    }

    func setLimit(_ ms: Int64) {
        limitMs = max(0, ms)
        limitFired = false
        if mode == .running {
            scheduleLimit()
            rescheduleExamAlerts()
            if limitMs > 0 && elapsedMs >= limitMs {
                checkLimit()
            }
        } else {
            Notifier.cancel()
            cancelExamAlerts()
        }
        saveSettings()
    }

    func setTheme(_ mode: ThemeMode) {
        theme = mode
    }

    func refresh() {
        now = Date()
        if let pending = LiveSessionStore.loadPending() {
            adoptPending(pending)
            syncTick()
            return
        }
        if mode == .running || mode == .paused, let live = LiveSessionStore.load() {
            adoptLive(live)
        }
        if mode == .running { checkLimit() }
        syncTick()
        if mode == .running || mode == .paused {
            updateLive()
        }
    }

    func tick() {
        guard mode == .running else { return }
        now = Date()
        checkLimit()
    }

    // MARK: - Records

    func deleteRecord(_ record: Record) {
        records.removeAll { $0.id == record.id }
        saveRecords()
    }

    func clearRecords() {
        records = []
        saveRecords()
        flash("记录已清空")
    }

    func deleteRecords(_ ids: Set<String>) {
        guard !ids.isEmpty else { return }
        records.removeAll { ids.contains($0.id) }
        saveRecords()
        flash("已删除 \(ids.count) 条记录")
    }

    func resetLifetime() {
        lifetimeMs = 0
        countedIDs = Set(records.map(\.id))
        saveStats()
        flash("累计专注已重置")
    }

    @discardableResult
    func addPreset(minutes: Int) -> Bool {
        guard minutes > 0, minutes <= 600 else {
            flash("请输入 1–600 分钟")
            return false
        }
        let ms = Int64(minutes) * 60_000
        guard !presetLimits.contains(ms) else {
            flash("这个时长已经存在")
            return false
        }
        guard presetLimits.count < 10 else {
            flash("最多 10 个常用时长")
            return false
        }
        presetLimits.append(ms)
        presetLimits.sort { $0 < $1 }
        return true
    }

    func removePreset(_ ms: Int64) {
        guard ms != 0 else {
            flash("不限时不能删除")
            return
        }
        presetLimits.removeAll { $0 == ms }
    }

    func importRecords(_ data: Data) throws -> Int {
        let list = try JSONDecoder().decode([Record].self, from: data)
        var known = Set(records.map(\.id))
        var added = 0
        for r in list where !known.contains(r.id) {
            records.append(r)
            known.insert(r.id)
            added += 1
            if !countedIDs.contains(r.id) {
                lifetimeMs += r.totalMs
                countedIDs.insert(r.id)
            }
        }
        records.sort { $0.date > $1.date }
        saveRecords()
        if added > 0 { saveStats() }
        return added
    }

    func makeExportFile() -> URL? {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(records)
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("备考计时-记录.json")
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: - Live Activity

    private func saveLive() {
        guard mode == .running || mode == .paused else { return }
        if liveID.isEmpty { liveID = UUID().uuidString }
        let live = LiveSession(id: liveID,
                               segments: toLive(segments),
                               title: sessionTitle,
                               limitMs: limitMs,
                               baseMs: baseMs,
                               isPaused: mode == .paused,
                               startedAt: runStart,
                               lastBoundaryMs: lastBoundaryMs,
                               savedAt: Date())
        LiveSessionStore.save(live)
    }

    private func updateLive() {
        guard mode == .running || mode == .paused else { return }
        saveLive()
        guard let live = LiveSessionStore.load() else { return }
        LiveActivityManager.update(live.contentState, sessionID: live.id)
    }

    private func restoreLiveActivity() {
        if let pending = LiveSessionStore.loadPending() {
            adoptPending(pending)
            return
        }
        guard let live = LiveSessionStore.load() else { return }
        adoptLive(live)
        clearDraft()
        restoredDraft = true
    }

    private func adoptPending(_ pending: PendingReview) {
        segments = fromLive(pending.segments)
        sessionTitle = pending.title.isEmpty ? "练习 \(Fmt.shortNow())" : pending.title
        limitMs = pending.limitMs
        baseMs = 0
        runStart = nil
        lastBoundaryMs = 0
        mode = .review
        now = Date()
        LiveSessionStore.clearPending()
        clearDraft()
        LiveActivityManager.end()
    }

    private func adoptLive(_ live: LiveSession) {
        liveID = live.id
        segments = fromLive(live.segments)
        sessionTitle = live.title
        limitMs = live.limitMs
        baseMs = live.baseMs
        let running = !live.isPaused && live.startedAt != nil
        runStart = running ? live.startedAt : nil
        lastBoundaryMs = live.lastBoundaryMs
        mode = running ? .running : .paused
        limitFired = false
        now = Date()
    }

    private func toLive(_ list: [Segment]) -> [LiveSegment] {
        list.map { segment in
            LiveSegment(label: segment.label,
                        ms: segment.ms,
                        parts: segment.parts?.map { LivePart(label: $0.label, ms: $0.ms) })
        }
    }

    private func fromLive(_ list: [LiveSegment]) -> [Segment] {
        list.map { segment in
            Segment(label: segment.label,
                    ms: segment.ms,
                    parts: segment.parts?.map { Part(label: $0.label, ms: $0.ms) })
        }
    }

    // MARK: - Timing

    private func checkLimit() {
        guard limitMs > 0, !limitFired, elapsedMs >= limitMs else { return }
        limitFired = true
        cancelExamAlerts()
        pause()
        if soundOn { SoundPlayer.shared.playEnd() }
        feedback()
        flash("已到设定时长")
    }

    private func scheduleLimit() {
        guard limitMs > 0 else {
            Notifier.cancel()
            return
        }
        let remaining = Double(limitMs - elapsedMs) / 1000.0
        if remaining > 0.5 {
            Notifier.schedule(after: remaining)
        } else {
            Notifier.cancel()
        }
    }

    func rescheduleExamAlerts() {
        cancelExamAlerts()
        guard examAlertOn, limitMs > 0, mode == .running else { return }

        let remainingMs = limitMs - elapsedMs
        guard remainingMs > 2_000 else { return }

        let center = UNUserNotificationCenter.current()
        var index = 0

        func schedule(after seconds: Double, body: String) {
            guard seconds > 1 else { return }
            let content = UNMutableNotificationContent()
            content.title = "考场提醒"
            content.body = body
            content.sound = UNNotificationSound(named: UNNotificationSoundName("exam_alert.wav"))
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
            let id = "exam.examalert.\(index)"
            index += 1
            center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
            examAlertIDs.append(id)
        }

        let marks: [(Bool, Int)] = [(examAlert15, 15), (examAlert10, 10), (examAlert5, 5)]
        for (enabled, minutes) in marks where enabled {
            let target = Int64(minutes) * 60_000
            guard limitMs > target else { continue }
            let delay = Double(remainingMs - target) / 1000
            schedule(after: delay, body: "还剩 \(minutes) 分钟")
        }

        if examAlertIntervalOn {
            let intervalMs = Int64(max(1, examAlertIntervalMinutes)) * 60_000
            var next = (elapsedMs / intervalMs + 1) * intervalMs
            var count = 0
            while next < limitMs - 30_000 && count < 30 {
                let delay = Double(next - elapsedMs) / 1000
                schedule(after: delay, body: "已计时 \(next / 60_000) 分钟")
                next += intervalMs
                count += 1
            }
        }
    }

    func cancelExamAlerts() {
        guard !examAlertIDs.isEmpty else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: examAlertIDs)
        center.removeDeliveredNotifications(withIdentifiers: examAlertIDs)
        examAlertIDs.removeAll()
    }

    private func resetSession() {
        Notifier.cancel()
        cancelExamAlerts()
        clearDraft()
        LiveSessionStore.clear()
        LiveSessionStore.clearPending()
        LiveActivityManager.end()
        liveID = ""
        restoredDraft = false
        SoundPlayer.shared.setTick(on: false, variant: tickVariant, customURL: nil)
        UIApplication.shared.isIdleTimerDisabled = false
        baseMs = 0
        runStart = nil
        lastBoundaryMs = 0
        segments = []
        sessionTitle = ""
        limitFired = false
        now = Date()
    }

    // MARK: - Persistence

    func saveDraft() {
        guard mode == .running || mode == .paused else { return }
        var base = baseMs
        if mode == .running, let s = runStart {
            base += Int64(max(0, Date().timeIntervalSince(s)) * 1000)
        }
        let d = DraftData(baseMs: max(0, base),
                          lastBoundaryMs: lastBoundaryMs,
                          segments: segments,
                          sessionTitle: sessionTitle,
                          limitMs: limitMs,
                          savedAt: Date())
        guard let data = try? JSONEncoder().encode(d) else { return }
        try? data.write(to: draftURL, options: .atomic)
    }

    private func loadDraft() {
        guard let data = try? Data(contentsOf: draftURL),
              let d = try? JSONDecoder().decode(DraftData.self, from: data) else { return }
        guard Date().timeIntervalSince(d.savedAt) < 7.0 * 24 * 3600 else {
            clearDraft()
            return
        }
        let sum = d.segments.reduce(0) { $0 + $1.ms }
        guard d.baseMs > 0 || sum > 0 || !d.segments.isEmpty else { return }
        baseMs = max(d.baseMs, sum)
        lastBoundaryMs = min(max(0, d.lastBoundaryMs), baseMs)
        segments = d.segments
        sessionTitle = d.sessionTitle
        limitMs = max(0, d.limitMs)
        limitFired = false
        mode = .paused
        now = Date()
        restoredDraft = true
    }

    private func clearDraft() {
        try? FileManager.default.removeItem(at: draftURL)
    }

    private func loadStats() {
        if let data = try? Data(contentsOf: statsURL),
           let s = try? JSONDecoder().decode(StatsData.self, from: data) {
            lifetimeMs = max(0, s.lifetimeMs)
            countedIDs = Set(s.countedIDs)
            return
        }
        lifetimeMs = effectiveMs
        countedIDs = Set(records.map(\.id))
        saveStats()
    }

    private func saveStats() {
        let s = StatsData(lifetimeMs: lifetimeMs, countedIDs: Array(countedIDs))
        guard let data = try? JSONEncoder().encode(s) else { return }
        try? data.write(to: statsURL, options: .atomic)
    }

    private func loadRecords() {
        guard let data = try? Data(contentsOf: recordsURL),
              let list = try? JSONDecoder().decode([Record].self, from: data) else { return }
        records = list.sorted { $0.date > $1.date }
    }

    private func saveRecords() {
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(records)
            try data.write(to: recordsURL, options: .atomic)
        } catch {
            flash("记录保存失败")
        }
    }

    private func loadSettings() {
        guard let data = try? Data(contentsOf: settingsURL),
              let s = try? JSONDecoder().decode(SettingsData.self, from: data) else { return }
        theme = ThemeMode(rawValue: s.theme ?? "") ?? .system
        soundOn = s.soundOn ?? true
        hapticsOn = s.hapticsOn ?? true
        tickOn = s.tickOn ?? false
        tickVariant = TickVariant(rawValue: s.tickVariant ?? "") ?? .wooden
        customTickName = s.customTickName
        useCustomTick = s.useCustomTick ?? false
        if customTickURL == nil { useCustomTick = false }
        let savedTagline = (s.tagline ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        tagline = savedTagline.isEmpty ? "追风赶月莫停留，平芜尽处是春山" : savedTagline
        immersiveAuto = s.immersiveAuto ?? true

        var presets = (s.presetLimits ?? []).filter { $0 >= 0 && $0 <= 36_000_000 }
        if !presets.contains(0) { presets.insert(0, at: 0) }
        presetLimits = Array(Set(presets)).sorted()

        examAlertOn = s.examAlertOn ?? false
        examAlert15 = s.examAlert15 ?? false
        examAlert10 = s.examAlert10 ?? false
        examAlert5 = s.examAlert5 ?? false
        examAlertIntervalOn = s.examAlertIntervalOn ?? false
        examAlertIntervalMinutes = min(120, max(1, s.examAlertIntervalMinutes ?? 30))
        limitMs = max(0, s.limitMs ?? 0)
    }

    private func saveSettings() {
        let s = SettingsData(theme: theme.rawValue,
                             soundOn: soundOn,
                             hapticsOn: hapticsOn,
                             limitMs: limitMs,
                             tickOn: tickOn,
                             tickVariant: tickVariant.rawValue,
                             customTickName: customTickName,
                             useCustomTick: useCustomTick,
                             tagline: tagline,
                             presetLimits: presetLimits,
                             immersiveAuto: immersiveAuto,
                             examAlertOn: examAlertOn,
                             examAlert15: examAlert15,
                             examAlert10: examAlert10,
                             examAlert5: examAlert5,
                             examAlertIntervalOn: examAlertIntervalOn,
                             examAlertIntervalMinutes: examAlertIntervalMinutes)
        guard let data = try? JSONEncoder().encode(s) else { return }
        try? data.write(to: settingsURL, options: .atomic)
    }

    // MARK: - Feedback

    private func feedback() {
        if hapticsOn {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
    }

    func syncTick() {
        SoundPlayer.shared.setTick(
            on: soundOn && tickOn && mode == .running,
            variant: tickVariant,
            customURL: useCustomTick ? customTickURL : nil
        )
    }

    func stopTick() {
        SoundPlayer.shared.setTick(on: false, variant: tickVariant, customURL: nil)
    }

    func setTickVariant(_ variant: TickVariant) {
        useCustomTick = false
        tickVariant = variant
    }

    func previewTick(_ variant: TickVariant) {
        SoundPlayer.shared.playTickSample(variant: variant, customURL: nil)
    }

    func previewCustomTick() {
        guard let url = customTickURL else { return }
        SoundPlayer.shared.playTickSample(variant: tickVariant, customURL: url)
    }

    func selectCustomTick() {
        guard customTickURL != nil else {
            flash("还没有导入自定义背景音")
            return
        }
        useCustomTick = true
    }

    func importCustomTick(from url: URL) throws {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }

        let name = url.lastPathComponent
        guard !name.isEmpty else {
            throw NSError(domain: "ExamTimer", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "文件名无效"])
        }

        try FileManager.default.createDirectory(at: soundsDirectory, withIntermediateDirectories: true)
        let dest = soundsDirectory.appendingPathComponent(name)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: url, to: dest)

        guard SoundPlayer.canPlay(dest) else {
            try? FileManager.default.removeItem(at: dest)
            throw NSError(domain: "ExamTimer", code: 2,
                          userInfo: [NSLocalizedDescriptionKey: "无法读取这个音频文件，请换 mp3 / m4a / wav"])
        }

        customTickName = name
        useCustomTick = true
        SoundPlayer.shared.invalidateCustom()
        syncTick()
    }

    func removeCustomTick() {
        SoundPlayer.shared.invalidateCustom()
        if let name = customTickName {
            try? FileManager.default.removeItem(at: soundsDirectory.appendingPathComponent(name))
        }
        customTickName = nil
        useCustomTick = false
        syncTick()
    }

    func flash(_ text: String) {
        toast = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toast == text { toast = nil }
        }
    }
}
