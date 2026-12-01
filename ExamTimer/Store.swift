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

    @Published private(set) var now = Date()

    private var baseMs: Int64 = 0
    private var runStart: Date?
    private var lastBoundaryMs: Int64 = 0
    private var limitFired = false

    private let recordsURL: URL
    private let settingsURL: URL
    private let draftURL: URL

    private struct SettingsData: Codable {
        var theme: String?
        var soundOn: Bool?
        var hapticsOn: Bool?
        var limitMs: Int64?
        var tickOn: Bool?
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

    // MARK: - Timer actions

    func start() {
        guard mode == .idle else { return }
        clearDraft()
        restoredDraft = false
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
        syncTick()
        feedback()
    }

    func pause() {
        guard mode == .running, let s = runStart else { return }
        now = Date()
        baseMs += Int64(max(0, now.timeIntervalSince(s)) * 1000)
        runStart = nil
        mode = .paused
        UIApplication.shared.isIdleTimerDisabled = false
        SoundPlayer.shared.setTick(false)
        Notifier.cancel()
    }

    func resume() {
        guard mode == .paused else { return }
        now = Date()
        runStart = now
        mode = .running
        UIApplication.shared.isIdleTimerDisabled = true
        scheduleLimit()
        syncTick()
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
        if soundOn { SoundPlayer.shared.playMark() }
        feedback()
    }

    func undo() {
        guard !segments.isEmpty else { return }
        now = Date()
        let removed = segments.removeLast()
        lastBoundaryMs = max(0, elapsedMs - removed.ms)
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
        Notifier.cancel()
        clearDraft()
        SoundPlayer.shared.setTick(false)
        if soundOn { SoundPlayer.shared.playEnd() }
        UIApplication.shared.isIdleTimerDisabled = false
        mode = .review
        if sessionTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            sessionTitle = "练习 \(Fmt.shortNow())"
        }
    }

    func saveReview() {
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
        if mode == .running { checkLimit() }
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
        restoredDraft = false
        SoundPlayer.shared.setTick(false)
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
        limitMs = max(0, s.limitMs ?? 0)
    }

    private func saveSettings() {
        let s = SettingsData(theme: theme.rawValue,
                             soundOn: soundOn,
                             hapticsOn: hapticsOn,
                             limitMs: limitMs,
                             tickOn: tickOn)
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
        SoundPlayer.shared.setTick(soundOn && tickOn && mode == .running)
    }

    func stopTick() {
        SoundPlayer.shared.setTick(false)
    }

    func flash(_ text: String) {
        toast = text
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if toast == text { toast = nil }
        }
    }
}
