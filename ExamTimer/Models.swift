import Foundation

struct Part: Codable, Hashable {
    var label: String
    var ms: Int64
}

struct Segment: Codable, Hashable, Identifiable {
    var id: UUID = UUID()
    var label: String
    var ms: Int64
    var parts: [Part]? = nil

    enum CodingKeys: String, CodingKey {
        case label, ms, parts
    }

    init(label: String, ms: Int64, parts: [Part]? = nil) {
        self.label = label
        self.ms = ms
        self.parts = parts
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        ms = try c.decodeIfPresent(Int64.self, forKey: .ms) ?? 0
        parts = try c.decodeIfPresent([Part].self, forKey: .parts)
        id = UUID()
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(label, forKey: .label)
        try c.encode(ms, forKey: .ms)
        try c.encodeIfPresent(parts, forKey: .parts)
    }
}

struct Record: Codable, Identifiable, Hashable {
    var id: String
    var date: String
    var title: String
    var segs: [Segment]
    var totalMs: Int64
    var avgMs: Int64
    var fastestMs: Int64
    var slowestMs: Int64

    enum CodingKeys: String, CodingKey {
        case id, date, title, segs, totalMs, avgMs, fastestMs, slowestMs
    }

    init(id: String = UUID().uuidString, date: String, title: String, segs: [Segment]) {
        self.id = id
        self.date = date
        self.title = title
        self.segs = segs
        self.totalMs = segs.reduce(0) { $0 + $1.ms }
        self.avgMs = segs.isEmpty ? 0 : totalMs / Int64(segs.count)
        self.fastestMs = segs.map(\.ms).min() ?? 0
        self.slowestMs = segs.map(\.ms).max() ?? 0
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        date = try c.decodeIfPresent(String.self, forKey: .date) ?? Fmt.nowString()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? "练习"
        segs = try c.decodeIfPresent([Segment].self, forKey: .segs) ?? []
        totalMs = try c.decodeIfPresent(Int64.self, forKey: .totalMs) ?? segs.reduce(0) { $0 + $1.ms }
        avgMs = try c.decodeIfPresent(Int64.self, forKey: .avgMs)
            ?? (segs.isEmpty ? 0 : totalMs / Int64(segs.count))
        fastestMs = try c.decodeIfPresent(Int64.self, forKey: .fastestMs)
            ?? (segs.map(\.ms).min() ?? 0)
        slowestMs = try c.decodeIfPresent(Int64.self, forKey: .slowestMs)
            ?? (segs.map(\.ms).max() ?? 0)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(date, forKey: .date)
        try c.encode(title, forKey: .title)
        try c.encode(segs, forKey: .segs)
        try c.encode(totalMs, forKey: .totalMs)
        try c.encode(avgMs, forKey: .avgMs)
        try c.encode(fastestMs, forKey: .fastestMs)
        try c.encode(slowestMs, forKey: .slowestMs)
    }

    var dateValue: Date { Fmt.parse(date) }
    var segCount: Int { segs.count }
}

enum Fmt {
    private static let parseFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static let outputFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static let shortFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 HH:mm"
        return f
    }()

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "HH:mm"
        return f
    }()

    private static let dayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "d"
        return f
    }()

    static func nowString() -> String { outputFormatter.string(from: Date()) }
    static func shortNow() -> String { shortFormatter.string(from: Date()) }
    static func parse(_ s: String) -> Date { parseFormatter.date(from: s) ?? Date() }

    static func clock(_ ms: Int64) -> String {
        let total = max(0, ms / 1000)
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    static func seg(_ ms: Int64) -> String {
        if ms < 60_000 {
            return String(format: "%.1fs", Double(ms) / 1000.0)
        }
        return clock(ms)
    }

    static func words(_ ms: Int64) -> String {
        let total = max(0, ms / 1000)
        let h = total / 3600
        let m = (total % 3600) / 60
        if h > 0 {
            return "\(h) 小时 \(String(format: "%02d", m)) 分"
        }
        if m > 0 { return "\(m) 分" }
        return "\(total) 秒"
    }

    static func dateLabel(_ s: String) -> String {
        let d = parse(s)
        let cal = Calendar.current
        if cal.isDateInToday(d) { return "今天 " + timeFormatter.string(from: d) }
        if cal.isDateInYesterday(d) { return "昨天 " + timeFormatter.string(from: d) }
        return shortFormatter.string(from: d)
    }

    static func dayNumber(_ date: Date) -> String {
        dayFormatter.string(from: date)
    }
}
