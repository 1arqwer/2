import SwiftUI
import UniformTypeIdentifiers

struct SettingsScreen: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter = false
    @State private var importKind: ImportKind = .records
    @State private var showClear = false
    @State private var showResetLifetime = false
    @State private var showAddPreset = false
    @State private var presetMinutes = ""
    @State private var message: String?
    @State private var exportURL: URL?

    private enum ImportKind {
        case records, sound
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    appearance
                    timing
                    feedback
                    dataSection
                    about
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .background(C.bg.ignoresSafeArea())
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear { exportURL = store.makeExportFile() }
            .onChange(of: store.records.count) { _, _ in
                exportURL = store.makeExportFile()
            }
            .fileImporter(isPresented: $showFileImporter,
                          allowedContentTypes: importKind == .records ? [.json] : [.audio]) { result in
                handleImport(result)
            }
            .confirmationDialog("清空所有记录？", isPresented: $showClear, titleVisibility: .visible) {
                Button("清空", role: .destructive) {
                    store.clearRecords()
                    exportURL = store.makeExportFile()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("清空后无法恢复，建议先导出备份。")
            }
            .confirmationDialog("重置累计专注？", isPresented: $showResetLifetime, titleVisibility: .visible) {
                Button("重置为 0", role: .destructive) {
                    store.resetLifetime()
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("只清空“累计专注”，不会删除练习记录。")
            }
            .alert("添加常用时长", isPresented: $showAddPreset) {
                TextField("分钟，例如 45", text: $presetMinutes)
                    .keyboardType(.numberPad)
                Button("添加") {
                    if let minutes = Int(presetMinutes) {
                        _ = store.addPreset(minutes: minutes)
                    }
                    presetMinutes = ""
                }
                Button("取消", role: .cancel) {
                    presetMinutes = ""
                }
            } message: {
                Text("输入 1–600 分钟，最多 10 个常用时长。")
            }
            .alert("提示", isPresented: Binding(
                get: { message != nil },
                set: { if !$0 { message = nil } }
            )) {
                Button("好") { message = nil }
            } message: {
                Text(message ?? "")
            }
        }
        .preferredColorScheme(store.theme.scheme)
    }

    private var appearance: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("外观")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(C.text)

            Picker("主题", selection: Binding(
                get: { store.theme },
                set: { store.setTheme($0) }
            )) {
                ForEach(ThemeMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            VStack(alignment: .leading, spacing: 4) {
                Text("副标题文案")
                    .font(.ui(11))
                    .foregroundStyle(C.muted)
                TextField("追风赶月莫停留，平芜尽处是春山",
                          text: Binding(
                            get: { store.tagline },
                            set: { store.tagline = String($0.prefix(30)) }
                          ))
                    .font(.ui(13))
                    .textFieldStyle(.roundedBorder)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var timing: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("计时")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(C.text)

            Text("常用时长")
                .font(.ui(11))
                .foregroundStyle(C.muted)

            ForEach(store.presetLimits, id: \.self) { ms in
                HStack {
                    Text(presetLabel(ms))
                        .font(.ui(13))
                        .foregroundStyle(C.text)
                    Spacer()
                    if ms != 0 {
                        Button {
                            store.removePreset(ms)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 18))
                                .foregroundStyle(C.danger)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Button {
                showAddPreset = true
            } label: {
                Label("添加常用时长", systemImage: "plus.circle")
                    .font(.ui(12))
                    .foregroundStyle(C.accent)
            }
            .buttonStyle(.plain)

            Rectangle().fill(C.lineSoft).frame(height: 1)

            Toggle(isOn: $store.immersiveAuto) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("横屏自动沉浸").font(.ui(13)).foregroundStyle(C.text)
                    Text("计时中旋转到横屏时，自动进入沉浸界面").font(.ui(10)).foregroundStyle(C.muted)
                }
            }
            .tint(C.accent)

            Toggle(isOn: $store.examAlertOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("考场提醒").font(.ui(13)).foregroundStyle(C.text)
                    Text("限时计时中，在剩余时间发出轻提示").font(.ui(10)).foregroundStyle(C.muted)
                }
            }
            .tint(C.accent)

            if store.examAlertOn {
                Toggle("剩余 15 分钟提醒", isOn: $store.examAlert15).font(.ui(12)).tint(C.accent)
                Toggle("剩余 10 分钟提醒", isOn: $store.examAlert10).font(.ui(12)).tint(C.accent)
                Toggle("剩余 5 分钟提醒", isOn: $store.examAlert5).font(.ui(12)).tint(C.accent)
                Toggle("每隔一段时间提醒", isOn: $store.examAlertIntervalOn).font(.ui(12)).tint(C.accent)

                if store.examAlertIntervalOn {
                    Stepper("每 \(store.examAlertIntervalMinutes) 分钟",
                            value: $store.examAlertIntervalMinutes,
                            in: 1...120)
                        .font(.ui(12))
                        .foregroundStyle(C.text)
                }

                Text("使用单独的轻提示音；允许通知后，锁屏和后台也会响。")
                    .font(.ui(10))
                    .foregroundStyle(C.muted)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func presetLabel(_ ms: Int64) -> String {
        if ms == 0 { return "不限时" }
        let minutes = ms / 60_000
        if minutes % 60 == 0 { return "\(minutes / 60) 小时" }
        return "\(minutes) 分钟"
    }

    private var feedback: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("反馈")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(C.text)

            Toggle(isOn: $store.soundOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("记段提示音").font(.ui(13)).foregroundStyle(C.text)
                    Text("每记一段播放一次轻提示").font(.ui(10)).foregroundStyle(C.muted)
                }
            }
            .tint(C.accent)

            Toggle(isOn: $store.hapticsOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("触感反馈").font(.ui(13)).foregroundStyle(C.text)
                    Text("记段时轻轻震动").font(.ui(10)).foregroundStyle(C.muted)
                }
            }
            .tint(C.accent)

            Toggle(isOn: $store.tickOn) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("背景音").font(.ui(13)).foregroundStyle(C.text)
                    Text("机械时钟滴答，计时中、锁屏和后台都播放").font(.ui(10)).foregroundStyle(C.muted)
                }
            }
            .tint(C.accent)

            if store.tickOn {
                Text("音色")
                    .font(.ui(11))
                    .foregroundStyle(C.muted)

                ForEach(TickVariant.allCases) { variant in
                    HStack(spacing: 10) {
                        Button {
                            store.previewTick(variant)
                        } label: {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(C.accent)
                        }
                        .buttonStyle(.plain)

                        Button {
                            store.setTickVariant(variant)
                        } label: {
                            Text(variant.label)
                                .font(.ui(13))
                                .foregroundStyle(C.text)
                            Spacer()
                            if !store.useCustomTick && store.tickVariant == variant {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(C.accent)
                            } else {
                                Image(systemName: "circle")
                                    .font(.system(size: 18))
                                    .foregroundStyle(C.line)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 2)
                }

                if let name = store.customTickName {
                    HStack(spacing: 10) {
                        Button {
                            store.previewCustomTick()
                        } label: {
                            Image(systemName: "play.circle.fill")
                                .font(.system(size: 20))
                                .foregroundStyle(C.accent)
                        }
                        .buttonStyle(.plain)

                        Button {
                            store.selectCustomTick()
                        } label: {
                            Text("自定义：\(name)")
                                .font(.ui(13))
                                .foregroundStyle(C.text)
                                .lineLimit(1)
                            Spacer()
                            if store.useCustomTick {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(C.accent)
                            } else {
                                Image(systemName: "circle")
                                    .font(.system(size: 18))
                                    .foregroundStyle(C.line)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 2)

                    Button {
                        store.removeCustomTick()
                    } label: {
                        Text("删除自定义背景音")
                            .font(.ui(11))
                            .foregroundStyle(C.danger)
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    importKind = .sound
                    showFileImporter = true
                } label: {
                    Label("导入自定义背景音", systemImage: "square.and.arrow.down")
                        .font(.ui(12))
                        .foregroundStyle(C.accent)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("数据")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(C.text)

            Button {
                importKind = .records
                showFileImporter = true
            } label: {
                HStack {
                    Image(systemName: "square.and.arrow.down")
                    Text("导入 records.json")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(C.muted)
                }
                .font(.ui(13))
                .foregroundStyle(C.text)
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)

            Rectangle().fill(C.lineSoft).frame(height: 1)

            if let url = exportURL {
                ShareLink(item: url) {
                    HStack {
                        Image(systemName: "square.and.arrow.up")
                        Text("导出记录备份")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(C.muted)
                    }
                    .font(.ui(13))
                    .foregroundStyle(C.text)
                    .padding(.vertical, 4)
                }
            } else {
                Text("导出准备中")
                    .font(.ui(12))
                    .foregroundStyle(C.muted)
            }

            Rectangle().fill(C.lineSoft).frame(height: 1)

            Button {
                showClear = true
            } label: {
                HStack {
                    Image(systemName: "trash")
                    Text("清空所有记录")
                    Spacer()
                }
                .font(.ui(13))
                .foregroundStyle(C.danger)
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)

            Button {
                showResetLifetime = true
            } label: {
                HStack {
                    Image(systemName: "arrow.counterclockwise")
                    Text("重置累计专注")
                    Spacer()
                }
                .font(.ui(13))
                .foregroundStyle(C.danger)
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var about: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("关于")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(C.text)
            Text("备考计时 1.0")
                .font(.ui(12))
                .foregroundStyle(C.sub)
            Text("数据只保存在这台 iPhone 上，不会上传。免费签名版每 7 天需要续签一次；建议定期导出备份。")
                .font(.ui(10))
                .foregroundStyle(C.muted)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func handleImport(_ result: Result<URL, Error>) {
        switch result {
        case .success(let url):
            switch importKind {
            case .records:
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let count = try store.importRecords(data)
                    exportURL = store.makeExportFile()
                    message = count > 0 ? "已导入 \(count) 条记录" : "没有新增记录（可能已存在）"
                } catch {
                    message = "导入失败：文件不是有效的 records.json"
                }
            case .sound:
                do {
                    try store.importCustomTick(from: url)
                    message = "已导入背景音：\(url.lastPathComponent)"
                } catch {
                    message = "导入背景音失败：\(error.localizedDescription)"
                }
            }
        case .failure:
            message = "没有选择文件"
        }
    }
}
