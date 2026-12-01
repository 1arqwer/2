import SwiftUI

struct HistoryScreen: View {
    @EnvironmentObject private var store: Store
    @State private var selected: Record?

    private var totalMs: Int64 {
        store.records.reduce(0) { $0 + $1.totalMs }
    }

    private var segCount: Int {
        store.records.reduce(0) { $0 + $1.segs.count }
    }

    private var avgMs: Int64 {
        guard segCount > 0 else { return 0 }
        return totalMs / Int64(segCount)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                summary
                recordsSection
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .sheet(item: $selected) { record in
            RecordDetail(record: record)
                .environmentObject(store)
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("累计专注")
                .font(.ui(11))
                .foregroundStyle(C.muted)

            Text(store.records.isEmpty ? "还没有记录" : Fmt.words(totalMs))
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(store.records.isEmpty ? C.muted : C.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text("\(store.records.count) 次练习 · \(segCount) 段" +
                 (segCount > 0 ? " · 平均每段 \(Fmt.seg(avgMs))" : ""))
                .font(.ui(11))
                .foregroundStyle(C.sub)

            Rectangle().fill(C.lineSoft).frame(height: 1)
                .padding(.top, 2)

            HStack {
                Text("近 14 天")
                    .font(.ui(10))
                    .foregroundStyle(C.muted)
                Spacer()
            }

            chart
        }
        .padding(16)
        .background(C.surface)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(C.lineSoft, lineWidth: 1)
        )
    }

    private var daily: [(Int64, Date)] {
        var result: [(Int64, Date)] = []
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        for back in stride(from: 13, through: 0, by: -1) {
            let day = cal.date(byAdding: .day, value: -back, to: today) ?? today
            var ms: Int64 = 0
            for r in store.records {
                if cal.isDate(r.dateValue, inSameDayAs: day) {
                    ms += r.totalMs
                }
            }
            result.append((ms, day))
        }
        return result
    }

    private var chart: some View {
        let data = daily
        var maxMs: Int64 = 0
        for item in data { maxMs = max(maxMs, item.0) }
        let hasAny = maxMs > 0

        return GeometryReader { geo in
            let gap: CGFloat = 4
            let barWidth = max(4, (geo.size.width - gap * 13) / 14)
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(0..<14, id: \.self) { i in
                    VStack(spacing: 4) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(barColor(index: i, value: data[i].0, hasAny: hasAny))
                            .frame(width: barWidth,
                                   height: hasAny ? max(2, CGFloat(Double(data[i].0) / Double(maxMs)) * 44) : 2)
                        Text(Fmt.dayNumber(data[i].1))
                            .font(.system(size: 7))
                            .foregroundStyle(i == 13 ? C.accent : C.muted)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(height: 62)
    }

    private func barColor(index: Int, value: Int64, hasAny: Bool) -> Color {
        if !hasAny || value == 0 { return C.lineSoft }
        return index == 13 ? C.accent : C.accent.opacity(0.55)
    }

    private func dayLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "d"
        return f.string(from: date)
    }

    private var recordsSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text("练习记录")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(C.text)
                Spacer()
                Text("\(store.records.count) 次")
                    .font(.ui(11))
                    .foregroundStyle(C.muted)
            }

            if store.records.isEmpty {
                VStack(spacing: 5) {
                    Text("还没有练习记录")
                        .font(.ui(14, .semibold))
                        .foregroundStyle(C.sub)
                    Text("结束一次计时并保存后，会在这里看到统计与明细")
                        .font(.ui(11))
                        .foregroundStyle(C.muted)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 34)
                .background(C.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(C.lineSoft, lineWidth: 1)
                )
            } else {
                ForEach(store.records) { record in
                    Button {
                        selected = record
                    } label: {
                        recordRow(record)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(role: .destructive) {
                            store.deleteRecord(record)
                        } label: {
                            Label("删除这条记录", systemImage: "trash")
                        }
                    }
                }
            }
        }
    }

    private func recordRow(_ record: Record) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                Text(record.title)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(C.text)
                    .lineLimit(1)
                Text(Fmt.dateLabel(record.date))
                    .font(.ui(10))
                    .foregroundStyle(C.muted)
                Text("\(record.segs.count) 段 · 总 \(Fmt.clock(record.totalMs)) · 平均 \(Fmt.seg(record.avgMs))")
                    .font(.ui(10))
                    .foregroundStyle(C.sub)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 4) {
                Text("总 \(Fmt.clock(record.totalMs))")
                    .font(.num(14, .semibold))
                    .foregroundStyle(C.text)
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(C.muted)
            }
        }
        .padding(13)
        .background(C.surface)
        .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .stroke(C.lineSoft, lineWidth: 1)
        )
    }
}

struct RecordDetail: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    let record: Record

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(record.title)
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(C.text)
                        Text(Fmt.dateLabel(record.date))
                            .font(.ui(11))
                            .foregroundStyle(C.muted)

                        HStack(spacing: 0) {
                            detailStat("总时长", Fmt.clock(record.totalMs))
                            Rectangle().fill(C.lineSoft).frame(width: 1, height: 28)
                            detailStat("分段", "\(record.segs.count)")
                            Rectangle().fill(C.lineSoft).frame(width: 1, height: 28)
                            detailStat("平均", Fmt.seg(record.avgMs))
                        }
                        .padding(.vertical, 10)
                        .background(C.field)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()

                    VStack(spacing: 6) {
                        ForEach(record.segs.indices, id: \.self) { i in
                            let seg = record.segs[i]
                            HStack(spacing: 10) {
                                Text("#\(i + 1)")
                                    .font(.num(10, .bold))
                                    .foregroundStyle(C.muted)
                                    .frame(width: 30, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(seg.label)
                                        .font(.ui(13))
                                        .foregroundStyle(C.text)
                                    if let parts = seg.parts, !parts.isEmpty {
                                        Text("由 \(parts.count) 段合并")
                                            .font(.ui(9))
                                            .foregroundStyle(C.muted)
                                    }
                                }
                                Spacer()
                                Text(Fmt.seg(seg.ms))
                                    .font(.num(13))
                                    .foregroundStyle(C.text)
                            }
                            .padding(12)
                            .background(C.surface)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .stroke(C.lineSoft, lineWidth: 1)
                            )
                        }
                    }
                }
                .padding(16)
            }
            .background(C.bg.ignoresSafeArea())
            .navigationTitle("记录详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button(role: .destructive) {
                        store.deleteRecord(record)
                        dismiss()
                    } label: {
                        Image(systemName: "trash")
                    }
                }
            }
        }
        .preferredColorScheme(store.theme.scheme)
    }

    private func detailStat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.num(14, .semibold))
                .foregroundStyle(C.text)
                .lineLimit(1)
            Text(label)
                .font(.ui(9))
                .foregroundStyle(C.muted)
        }
        .frame(maxWidth: .infinity)
    }
}
