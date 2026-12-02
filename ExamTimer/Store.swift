import Foundation
import SwiftUI
import AudioToolbox
import UIKit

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

    @Published private(set) var now = Date()

    private var baseMs: Int64 = 0
    private var runStart: Date?
    private var lastBoundaryMs: Int64 = 0
    private var limitFired = false
    private var liveID = ""

    private let recordsURL: URL
    private let settingsURL: URL
    private let draftURL: URL

    private struct SettingsData: Codable {
        var theme: String?
        var soundOn: Bool?
        var hapticsOn: Bool?
        var limitMs: Int64?
        var tickOn: Bool?
        var tickVariant: String?
        var customTickName: String?
        var useCustomTick: Bool?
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
        loadSettings()
        loadRecords()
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
            }
        }
        center.addObserver(forName: .examLiveResumed, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.refresh()
            }
        }
        center.addObserver(forName: .examLiveEnded, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.stopTick()
                SoundPlayer.shared.stopAll()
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
        updateLive()
    }

    func resume() {
        guard mode == .paused else { return }
        now = Date()
        runStart = now
        mode = .running
        UIApplication.shared.isIdleTimerDisabled = true
        scheduleLimit()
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
            if limitMs > 0 && elapsedMs >= limitMs {
                checkLimit()
            }
        } else {
            Notifier.cancel()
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

    func importRecords(_ data: Data) throws -> Int {
        let list = try JSONDecoder().decode([Record].self, from: data)
        var known = Set(records.map(\.id))
        var added = 0
        for r in list where !known.contains(r.id) {
            records.append(r)
            known.insert(r.id)
            added += 1
        }
        records.sort { $0.date > $1.date }
        saveRecords()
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
        LiveActivityManager.update(live.contentState)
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

    private func resetSession() {
        Notifier.cancel()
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

    private func loadSettings() {        guard let data = try? Data(contentsOf: settingsURL),
              let s = try? JSONDecoder().decode(SettingsData.self, from: data) else { return }
        theme = ThemeMode(rawValue: s.theme ?? "") ?? .system
        soundOn = s.soundOn ?? true
        hapticsOn = s.hapticsOn ?? true
        tickOn = s.tickOn ?? false
        tickVariant = TickVariant(rawValue: s.tickVariant ?? "") ?? .wooden
        customTickName = s.customTickName
        useCustomTick = s.useCustomTick ?? false
        if customTickURL == nil { useCustomTick = false }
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
                             useCustomTick: useCustomTick)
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
