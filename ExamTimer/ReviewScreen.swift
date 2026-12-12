import SwiftUI

struct ReviewScreen: View {
    @EnvironmentObject private var store: Store
    @State private var selected = Set<UUID>()
    @State private var showDiscard = false

    private var totalMs: Int64 {
        store.segments.reduce(0) { $0 + $1.ms }
    }

    private var avgMs: Int64 {
        guard !store.segments.isEmpty else { return 0 }
        return totalMs / Int64(store.segments.count)
    }

    private var fastestMs: Int64 {
        store.segments.map(\.ms).min() ?? 0
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Text("整理本次分段")
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(C.text)
                    Spacer()
                    Text("\(store.segments.count) 段 · \(Fmt.clock(totalMs))")
                        .font(.ui(11))
                        .foregroundStyle(C.muted)
                }
                .padding(.horizontal, 18)

                titleCard
                stats
                segmentList
                actions
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .alert("放弃这次分段？", isPresented: $showDiscard) {
            Button("放弃", role: .destructive) { store.discardReview() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("放弃后这些分段不会保存。")
        }
    }

    private var titleCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("练习标题")
                .font(.ui(10))
                .foregroundStyle(C.muted)
            TextField("给这次练习起个名字（可选）", text: $store.sessionTitle)
                .font(.ui(14))
                .foregroundStyle(C.text)
                .padding(.horizontal, 12)
                .padding(.vertical, 11)
                .background(C.field)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(C.lineSoft, lineWidth: 1)
                )
        }
        .padding(14)
        .background(C.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(C.lineSoft, lineWidth: 1)
        )
    }

    private var stats: some View {
        HStack(spacing: 0) {
            statCell("总时长", Fmt.clock(totalMs))
            Rectangle().fill(C.lineSoft).frame(width: 1, height: 28)
            statCell("平均每段", store.segments.isEmpty ? "—" : Fmt.seg(avgMs))
            Rectangle().fill(C.lineSoft).frame(width: 1, height: 28)
            statCell("最快", store.segments.isEmpty ? "—" : Fmt.seg(fastestMs))
        }
        .padding(.vertical, 13)
        .background(C.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(C.lineSoft, lineWidth: 1)
        )
    }

    private func statCell(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.num(15, .semibold))
                .foregroundStyle(C.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.ui(9))
                .foregroundStyle(C.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private var segmentList: some View {
        VStack(spacing: 6) {
            ForEach(store.segments) { seg in
                let number = (store.segments.firstIndex(where: { $0.id == seg.id }) ?? 0) + 1
                HStack(spacing: 9) {
                    Button {
                        if selected.contains(seg.id) { selected.remove(seg.id) }
                        else { selected.insert(seg.id) }
                    } label: {
                        Image(systemName: selected.contains(seg.id) ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 19))
                            .foregroundStyle(selected.contains(seg.id) ? C.accent : C.line)
                    }
                    .buttonStyle(.plain)

                    Text("#\(number)")
                        .font(.num(10, .bold))
                        .foregroundStyle(C.muted)
                        .frame(width: 28, alignment: .leading)

                    TextField("", text: labelBinding(for: seg.id))
                        .font(.ui(13))
                        .foregroundStyle(C.text)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 9)
                        .background(C.field)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                    Text(Fmt.seg(seg.ms))
                        .font(.num(12))
                        .foregroundStyle(C.text)
                        .frame(width: 52, alignment: .trailing)
                }
                .padding(9)
                .background(selected.contains(seg.id) ? C.accentSoft : C.surface)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(selected.contains(seg.id) ? C.accent.opacity(0.25) : C.lineSoft, lineWidth: 1)
                )
            }
        }
    }

    private func labelBinding(for id: UUID) -> Binding<String> {
        Binding(
            get: { store.segments.first(where: { $0.id == id })?.label ?? "" },
            set: { newValue in
                guard let i = store.segments.firstIndex(where: { $0.id == id }) else { return }
                store.segments[i].label = newValue
            }
        )
    }

    private var actions: some View {
        VStack(spacing: 9) {
            HStack(spacing: 9) {
                Button {
                    mergeSelected()
                } label: {
                    Text("合并选中")
                }
                .buttonStyle(SoftButtonStyle())
                .opacity(selected.count >= 2 ? 1 : 0.45)
                .disabled(selected.count < 2)

                Button {
                    deleteSelected()
                } label: {
                    Text("删除选中")
                        .foregroundStyle(selected.isEmpty ? C.muted : C.danger)
                }
                .buttonStyle(SoftButtonStyle())
                .opacity(selected.isEmpty ? 0.45 : 1)
                .disabled(selected.isEmpty)
            }

            if !selected.isEmpty {
                Text("已选 \(selected.count) 段")
                    .font(.ui(10))
                    .foregroundStyle(C.muted)
            }

            Button {
                store.saveReview()
            } label: {
                VStack(spacing: 3) {
                    Text("保存到记录")
                    Text("保存后可在记录页查看")
                        .font(.ui(10))
                        .opacity(0.78)
                }
            }
            .buttonStyle(PrimaryButtonStyle())

            Button {
                showDiscard = true
            } label: {
                Text("放弃本次")
                    .foregroundStyle(C.muted)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
    }

    private func mergeSelected() {
        let idx = store.segments.indices
            .filter { selected.contains(store.segments[$0].id) }
            .sorted()
        guard idx.count >= 2 else {
            store.flash("勾选至少两段再合并")
            return
        }
        let first = idx[0]
        let last = idx[idx.count - 1]
        var parts: [Part] = []
        var total: Int64 = 0
        for i in idx {
            appendLeafParts(store.segments[i], to: &parts)
            total += store.segments[i].ms
        }
        let merged = Segment(label: "合并第 \(first + 1)-\(last + 1) 题", ms: total, parts: parts)
        for i in idx.reversed() {
            store.segments.remove(at: i)
        }
        store.segments.insert(merged, at: min(first, store.segments.count))
        selected.removeAll()
    }

    private func appendLeafParts(_ segment: Segment, to parts: inout [Part]) {
        if let sub = segment.parts, !sub.isEmpty {
            for p in sub {
                parts.append(Part(label: p.label, ms: p.ms))
            }
        } else {
            parts.append(Part(label: segment.label, ms: segment.ms))
        }
    }

    private func deleteSelected() {
        guard !selected.isEmpty else { return }
        let idx = store.segments.indices
            .filter { selected.contains(store.segments[$0].id) }
            .sorted(by: >)
        for i in idx {
            store.segments.remove(at: i)
        }
        selected.removeAll()
    }
}
