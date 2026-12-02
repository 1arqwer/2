import SwiftUI
import UniformTypeIdentifiers

struct SettingsScreen: View {
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var showFileImporter = false
    @State private var importKind: ImportKind = .records
    @State private var showClear = false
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
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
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
