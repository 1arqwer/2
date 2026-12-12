import SwiftUI

struct HistoryScreen: View {
    @EnvironmentObject private var store: Store
    @State private var selected: Record?
    @State private var selecting = false
    @State private var selectedIDs: Set<String> = []
    @State private var showBatchDelete = false
    @State private var range: ChartRange = .d14

    private enum ChartRange: String, CaseIterable, Identifiable {
        case d14, d30, d90, all

        var id: String { rawValue }

        var label: String {
            switch self {
            case .d14: return "14天"
            case .d30: return "30天"
            case .d90: return "90天"
            case .all: return "全部"
            }
        }
    }

    private struct Bar {
        let label: String
        let ms: Int64
    }

    private var segCount: Int {
        store.records.reduce(0) { $0 + $1.segs.count }
    }

    private var avgMs: Int64 {
        guard segCount > 0 else { return 0 }
        return store.effectiveMs / Int64(segCount)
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
        .safeAreaInset(edge: .bottom) {
            if selecting { selectionBar }
        }
        .sheet(item: $selected) { record in
            RecordDetail(record: record)
                .environmentObject(store)
        }
        .confirmationDialog("删除选中的记录？",
                            isPresented: $showBatchDelete,
                            titleVisibility: .visible) {
            Button("删除 \(selectedIDs.count) 条", role: .destructive) {
                store.deleteRecords(selectedIDs)
                selectedIDs.removeAll()
                selecting = false
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复，累计专注不会减少。")
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("累计专注")
                .font(.ui(11))
                .foregroundStyle(C.muted)

            Text(Fmt.words(store.lifetimeMs))
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(store.lifetimeMs == 0 ? C.muted : C.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            Text("有效专注 \(Fmt.words(store.effectiveMs))")
                .font(.ui(11, .semibold))
                .foregroundStyle(C.sub)

            Text("\(store.records.count) 次练习 · \(segCount) 段" +
                 (segCount > 0 ? " · 平均每段 \(Fmt.seg(avgMs))" : ""))
                .font(.ui(11))
                .foregroundStyle(C.sub)

            Rectangle().fill(C.lineSoft).frame(height: 1)
                .padding(.top, 2)

            HStack {
                Text("专注趋势")
                    .font(.ui(10))
                    .foregroundStyle(C.muted)
                Spacer()
                HStack(spacing: 5) {
                    ForEach(ChartRange.allCases) { item in
                        Button {
                            range = item
                        } label: {
                            Text(item.label)
                                .font(.ui(10, .semibold))
                                .foregroundStyle(range == item ? .white : C.muted)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(range == item ? C.accent : C.field)
                                .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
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

    private var bars: [Bar] {
        switch range {
        case .d14: return dailyBars(days: 14)
        case .d30: return dailyBars(days: 30)
        case .d90: return weeklyBars(weeks: 13)
        case .all: return monthlyBars()
        }
    }

    private func dailyBars(days: Int) -> [Bar] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var result: [Bar] = []
        for back in stride(from: days - 1, through: 0, by: -1) {
            let day = cal.date(byAdding: .day, value: -back, to: today) ?? today
            let ms = store.records.reduce(Int64(0)) { sum, record in
                cal.isDate(record.dateValue, inSameDayAs: day) ? sum + record.totalMs : sum
            }
            result.append(Bar(label: Fmt.dayNumber(day), ms: ms))
        }
        return result
    }

    private func weeklyBars(weeks: Int) -> [Bar] {
        let cal = Calendar.current
        let today = cal.startOfDay(for: Date())
        var result: [Bar] = []
        for back in stride(from: weeks - 1, through: 0, by: -1) {
            let end = cal.date(byAdding: .day, value: -back * 7, to: today) ?? today
            let start = cal.date(byAdding: .day, value: -6, to: end) ?? end
            let ms = store.records.reduce(Int64(0)) { sum, record in
                let d = cal.startOfDay(for: record.dateValue)
                return (d >= start && d <= end) ? sum + record.totalMs : sum
            }
            result.append(Bar(label: monthDay(start), ms: ms))
        }
        return result
    }

    private func monthlyBars() -> [Bar] {
        let cal = Calendar.current
        let now = Date()
        guard let currentMonth = cal.date(from: cal.dateComponents([.year, .month], from: now)) else {
            return []
        }

        var earliest = currentMonth
        for record in store.records {
            if let month = cal.date(from: cal.dateComponents([.year, .month], from: record.dateValue)),
               month < earliest {
                earliest = month
            }
        }

        var months: [Date] = []
        var cursor = earliest
        while cursor <= currentMonth && months.count < 600 {
            months.append(cursor)
            cursor = cal.date(byAdding: .month, value: 1, to: cursor) ?? currentMonth.addingTimeInterval(1)
        }
        if months.count > 36 {
            months = Array(months.suffix(36))
        }
        if months.isEmpty { months = [currentMonth] }

        return months.map { month in
            let ms = store.records.reduce(Int64(0)) { sum, record in
                cal.isDate(record.dateValue, equalTo: month, toGranularity: .month)
                    ? sum + record.totalMs : sum
            }
            return Bar(label: monthLabel(month), ms: ms)
        }
    }

    private func monthDay(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M/d"
        return f.string(from: date)
    }

    private func monthLabel(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月"
        return f.string(from: date)
    }

    private var chart: some View {
        let data = bars
        let maxMs = data.map(\.ms).max() ?? 0
        let hasAny = maxMs > 0
        let count = max(1, data.count)

        return GeometryReader { geo in
            let gap: CGFloat = count > 30 ? 2 : (count > 14 ? 3 : 4)
            let barWidth = max(2, (geo.size.width - gap * CGFloat(count - 1)) / CGFloat(count))
            let labelStep = count > 20 ? max(1, count / 6) : 1

            HStack(alignment: .bottom, spacing: gap) {
                ForEach(0..<data.count, id: \.self) { i in
                    VStack(spacing: 4) {
                        Spacer(minLength: 0)
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(barColor(index: i, value: data[i].ms, hasAny: hasAny))
                            .frame(width: barWidth,
                                   height: hasAny ? max(2, CGFloat(Double(data[i].ms) / Double(maxMs)) * 44) : 2)
                        Text(i % labelStep == 0 || i == data.count - 1 ? data[i].label : "")
                            .font(.system(size: 7))
                            .foregroundStyle(i == data.count - 1 ? C.accent : C.muted)
                            .lineLimit(1)
                    }
                }
            }
        }
        .frame(height: 62)
    }

    private func barColor(index: Int, value: Int64, hasAny: Bool) -> Color {
        if !hasAny || value == 0 { return C.lineSoft }
        return index == bars.count - 1 ? C.accent : C.accent.opacity(0.55)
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

                if !store.records.isEmpty {
                    Button(selecting ? "完成" : "选择") {
                        selecting.toggle()
                        if !selecting { selectedIDs.removeAll() }
                    }
                    .font(.ui(12, .semibold))
                    .foregroundStyle(C.accent)
                    .padding(.leading, 8)
                }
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
                        if selecting {
                            toggleSelection(record)
                        } else {
                            selected = record
                        }
                    } label: {
                        recordRow(record)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if !selecting {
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
    }

    private var selectionBar: some View {
        HStack(spacing: 12) {
            Button("全选") {
                selectedIDs = Set(store.records.map(\.id))
            }
            .font(.ui(12))

            Spacer()
            Text("已选 \(selectedIDs.count) 条")
                .font(.ui(12, .semibold))
                .foregroundStyle(C.sub)
            Spacer()

            Button(role: .destructive) {
                showBatchDelete = true
            } label: {
                Text("删除")
                    .font(.ui(12, .semibold))
            }
            .disabled(selectedIDs.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.ultraThinMaterial)
        .overlay(alignment: .top) {
            Rectangle().fill(C.lineSoft).frame(height: 1)
        }
    }

    private func toggleSelection(_ record: Record) {
        if selectedIDs.contains(record.id) {
            selectedIDs.remove(record.id)
        } else {
            selectedIDs.insert(record.id)
        }
    }

    private func recordRow(_ record: Record) -> some View {
        HStack(spacing: 10) {
            if selecting {
                Image(systemName: selectedIDs.contains(record.id) ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(selectedIDs.contains(record.id) ? C.accent : C.muted)
            }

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
                if !selecting {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(C.muted)
                }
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
    @State private var expandedParts: Set<Int> = []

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
                            let parts = seg.parts ?? []
                            VStack(spacing: 0) {
                                HStack(spacing: 10) {
                                    Text("#\(i + 1)")
                                        .font(.num(10, .bold))
                                        .foregroundStyle(C.muted)
                                        .frame(width: 30, alignment: .leading)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(seg.label)
                                            .font(.ui(13))
                                            .foregroundStyle(C.text)
                                        if !parts.isEmpty {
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

                                if !parts.isEmpty {
                                    Rectangle().fill(C.lineSoft).frame(height: 1)
                                        .padding(.horizontal, 12)

                                    Button {
                                        withAnimation(.easeInOut(duration: 0.18)) {
                                            if expandedParts.contains(i) {
                                                expandedParts.remove(i)
                                            } else {
                                                expandedParts.insert(i)
                                            }
                                        }
                                    } label: {
                                        HStack(spacing: 7) {
                                            Image(systemName: "square.stack.3d.up")
                                                .font(.system(size: 11, weight: .medium))
                                            Text(expandedParts.contains(i) ? "收起合并前明细" : "查看合并前 \(parts.count) 段")
                                                .font(.ui(11, .medium))
                                            Spacer()
                                            Image(systemName: expandedParts.contains(i) ? "chevron.up" : "chevron.down")
                                                .font(.system(size: 10, weight: .semibold))
                                        }
                                        .foregroundStyle(C.accent)
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 9)
                                    }
                                    .buttonStyle(.plain)

                                    if expandedParts.contains(i) {
                                        VStack(spacing: 5) {
                                            ForEach(parts.indices, id: \.self) { j in
                                                let part = parts[j]
                                                HStack(spacing: 8) {
                                                    Circle()
                                                        .fill(C.accent.opacity(0.55))
                                                        .frame(width: 5, height: 5)
                                                    Text(part.label.isEmpty ? "第 \(j + 1) 段" : part.label)
                                                        .font(.ui(11))
                                                        .foregroundStyle(C.sub)
                                                        .lineLimit(1)
                                                    Spacer(minLength: 8)
                                                    Text(Fmt.seg(part.ms))
                                                        .font(.num(11, .medium))
                                                        .foregroundStyle(C.text)
                                                }
                                                .padding(.horizontal, 10)
                                                .padding(.vertical, 6)
                                                .background(C.field)
                                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                            }
                                        }
                                        .padding(.horizontal, 12)
                                        .padding(.bottom, 10)
                                        .transition(.opacity.combined(with: .move(edge: .top)))
                                    }
                                }
                            }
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
