import SwiftUI

struct TimerScreen: View {
    @EnvironmentObject private var store: Store
    var onImmersive: (() -> Void)? = nil
    @State private var showCustom = false
    @State private var customText = ""

    private func presetLabel(_ ms: Int64) -> String {
        if ms == 0 { return "不限时" }
        let minutes = ms / 60_000
        if minutes % 60 == 0 { return "\(minutes / 60) 小时" }
        return "\(minutes) 分钟"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if store.restoredDraft {
                    HStack(spacing: 8) {
                        Image(systemName: "clock.arrow.circlepath")
                            .font(.system(size: 13, weight: .medium))
                        Text("已恢复上次未完成的计时")
                            .font(.ui(11))
                        Spacer()
                        Button("知道了") { store.restoredDraft = false }
                            .font(.ui(11, .semibold))
                    }
                    .foregroundStyle(C.accent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(C.accentSoft)
                    .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                }
                ring
                limitChips
                controls
                if store.isActive {
                    immersiveEntry
                }
                stats
                segmentSection
                Text("数据保存在本机 · 可在设置里导入电脑记录")
                    .font(.ui(10))
                    .foregroundStyle(C.muted)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showCustom) {
            customSheet
        }
    }

    private var ring: some View {
        ZStack {
            Circle()
                .stroke(C.lineSoft, lineWidth: 12)

            if store.limitMs > 0 {
                Circle()
                    .trim(from: 0, to: store.progress)
                    .stroke(C.accent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }

            VStack(spacing: 6) {
                Text(store.limitLabel)
                    .font(.ui(10, .medium))
                    .foregroundStyle(C.sub)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(C.field)
                    .clipShape(Capsule())

                Text(Fmt.clock(store.elapsedMs))
                    .font(.num(56, .bold))
                    .foregroundStyle(C.text)
                    .minimumScaleFactor(0.62)
                    .lineLimit(1)

                Text(subtitle)
                    .font(.ui(12))
                    .foregroundStyle(C.sub)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
            }
            .padding(.horizontal, 36)
        }
        .frame(width: 276, height: 276)
        .padding(.top, 4)
    }

    private var subtitle: String {
        switch store.mode {
        case .idle:
            return "一题一段，记录你的节奏"
        case .running:
            return "第 \(store.segments.count + 1) 题 · 本段 \(Fmt.seg(store.currentSegMs))"
        case .paused:
            return "已暂停 · 点继续接着计时"
        case .review:
            return ""
        }
    }

    private var limitChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(store.presetLimits, id: \.self) { ms in
                    chip(ms: ms, label: presetLabel(ms))
                }
                if store.limitMs > 0 && !store.presetLimits.contains(store.limitMs) {
                    chip(ms: store.limitMs, label: store.limitLabel)
                }
                Button {
                    customText = store.limitMs > 0 ? "\(store.limitMs / 60_000)" : ""
                    showCustom = true
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(C.sub)
                        .frame(width: 34, height: 32)
                        .background(C.surface)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(C.lineSoft, lineWidth: 1))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("自定义时长")
            }
            .padding(.vertical, 2)
        }
    }

    private func chip(ms: Int64, label: String) -> some View {
        let selected = store.limitMs == ms
        return Button {
            store.setLimit(ms)
        } label: {
            Text(label)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? C.accent : C.sub)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(selected ? C.accentSoft : C.surface)
                .clipShape(Capsule())
                .overlay(
                    Capsule().stroke(selected ? C.accent.opacity(0.25) : C.lineSoft, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var controls: some View {
        if store.mode == .idle {
            Button {
                store.start()
            } label: {
                VStack(spacing: 3) {
                    Text("开始计时")
                    Text("开始后可以随时记一段")
                        .font(.ui(10))
                        .opacity(0.78)
                }
            }
            .buttonStyle(PrimaryButtonStyle())
        } else {
            HStack(spacing: 9) {
                if store.mode == .running {
                    Button {
                        store.mark()
                    } label: {
                        VStack(spacing: 3) {
                            Text("记一段")
                            Text("第 \(store.segments.count + 1) 题")
                                .font(.ui(10))
                                .opacity(0.78)
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                } else {
                    Button {
                        store.resume()
                    } label: {
                        VStack(spacing: 3) {
                            Text("继续计时")
                            Text("接着上一段")
                                .font(.ui(10))
                                .opacity(0.78)
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle())
                }

                iconButton(store.mode == .running ? "pause.fill" : "play.fill",
                           store.mode == .running ? "暂停" : "继续") {
                    if store.mode == .running { store.pause() } else { store.resume() }
                }

                iconButton("arrow.uturn.backward", "撤销") {
                    store.undo()
                }

                iconButton("stop.fill", "结束") {
                    store.end()
                }
            }
        }
    }

    private var immersiveEntry: some View {
        Button {
            onImmersive?()
        } label: {
            HStack(spacing: 7) {
                Image(systemName: "rectangle.landscape")
                    .font(.system(size: 12, weight: .semibold))
                Text("进入沉浸横屏")
                    .font(.ui(12, .medium))
                Image(systemName: "arrow.up.left.and.arrow.down.right")
                    .font(.system(size: 9, weight: .semibold))
                    .opacity(0.5)
            }
            .foregroundStyle(C.sub)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(C.surface)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(C.lineSoft, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("进入沉浸横屏")
    }

    private func iconButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .medium))
                Text(label)
                    .font(.ui(9))
            }
            .foregroundStyle(C.sub)
            .frame(width: 54, height: 60)
            .background(C.surface)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(C.lineSoft, lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }

    private var displaySegments: [Segment] { store.visibleSegments }

    private var stats: some View {
        HStack(spacing: 0) {
            statCell("分段", "\(displaySegments.count)")
            divider
            statCell("平均每段", displaySegments.isEmpty ? "—" : Fmt.seg(displaySegments.reduce(0) { $0 + $1.ms } / Int64(displaySegments.count)))
            divider
            statCell("最快", displaySegments.isEmpty ? "—" : Fmt.seg(displaySegments.map(\.ms).min() ?? 0))
        }
        .padding(.vertical, 13)
        .background(C.surface)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(C.lineSoft, lineWidth: 1)
        )
    }

    private var divider: some View {
        Rectangle().fill(C.lineSoft).frame(width: 1, height: 28)
    }

    private func statCell(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.num(16, .semibold))
                .foregroundStyle(C.text)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(label)
                .font(.ui(9))
                .foregroundStyle(C.muted)
        }
        .frame(maxWidth: .infinity)
    }

    private var segmentSection: some View {
        VStack(spacing: 9) {
            HStack {
                Text("分段")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(C.text)
                Spacer()
                Text("\(displaySegments.count) 段")
                    .font(.ui(11))
                    .foregroundStyle(C.muted)
            }

            if displaySegments.isEmpty {
                VStack(spacing: 5) {
                    Text("还没有分段")
                        .font(.ui(14, .semibold))
                        .foregroundStyle(C.sub)
                    Text(store.mode == .idle ? "开始计时后，点「记一段」记录一题" : "点「记一段」记录第一段")
                        .font(.ui(11))
                        .foregroundStyle(C.muted)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 28)
                .background(C.surface)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(C.lineSoft, lineWidth: 1)
                )
            } else {
                VStack(spacing: 6) {
                    ForEach(displaySegments.indices, id: \.self) { i in
                        segmentRow(index: i, seg: displaySegments[i], current: false)
                    }
                    if store.mode == .running || store.mode == .paused {
                        currentRow
                    }
                }
            }
        }
    }

    private func segmentRow(index: Int, seg: Segment, current: Bool) -> some View {
        HStack(spacing: 10) {
            Text("#\(index + 1)")
                .font(.num(10, .bold))
                .foregroundStyle(current ? C.accent : C.muted)
                .frame(width: 30, alignment: .leading)

            VStack(alignment: .leading, spacing: 2) {
                Text(seg.label)
                    .font(.ui(13))
                    .foregroundStyle(C.text)
                    .lineLimit(1)
                if let parts = seg.parts, !parts.isEmpty {
                    Text("由 \(parts.count) 段合并")
                        .font(.ui(9))
                        .foregroundStyle(C.muted)
                }
            }

            Spacer(minLength: 8)

            Text(Fmt.seg(seg.ms))
                .font(.num(13))
                .foregroundStyle(current ? C.accent : C.text)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(current ? C.accentSoft : C.surface)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(current ? C.accent.opacity(0.22) : C.lineSoft, lineWidth: 1)
        )
    }

    private var currentRow: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(C.accent)
                .frame(width: 6, height: 6)
                .padding(.leading, 8)

            VStack(alignment: .leading, spacing: 2) {
                Text("第 \(store.segments.count + 1) 题 · 进行中")
                    .font(.ui(13, .medium))
                    .foregroundStyle(C.accent)
                Text("正在计时")
                    .font(.ui(9))
                    .foregroundStyle(C.muted)
            }

            Spacer()

            Text(Fmt.seg(store.currentSegMs))
                .font(.num(13))
                .foregroundStyle(C.accent)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .background(C.accentSoft)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(C.accent.opacity(0.25), lineWidth: 1)
        )
    }

    private var customSheet: some View {
        NavigationStack {
            Form {
                Section("自定义时长") {
                    HStack {
                        TextField("分钟", text: $customText)
                            .keyboardType(.numberPad)
                        Text("分钟")
                            .foregroundStyle(C.muted)
                    }
                }
            }
            .navigationTitle("自定义")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { showCustom = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("确定") {
                        if let m = Int(customText), m > 0 {
                            store.setLimit(Int64(m) * 60_000)
                            showCustom = false
                        } else {
                            store.flash("请输入大于 0 的分钟数")
                        }
                    }
                }
            }
        }
        .presentationDetents([.height(220)])
    }
}
