import SwiftUI
import PhotosUI

struct ConversionFlow: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let request: ConversionRequest
    @State private var selected: FileSelection
    @State private var sourceInspections: [SourceInspection] = []
    @State private var inspecting = false
    @State private var configuredHDRDefault = false
    @State private var options: ConversionOptions
    @State private var showingOptions: Bool
    @State private var showingImporter = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var loadingPhotos = false
    init(request: ConversionRequest) {
        self.request = request
        _selected = State(initialValue: FileSelection(request.sources))
        _showingOptions = State(initialValue: !request.sources.isEmpty)
        var defaults = ConversionOptions.defaults(for: request.kind)
        defaults.preferHardware = UserDefaults.standard.object(forKey: "preferHardware") as? Bool ?? true
        defaults.allowSoftwareFallback = UserDefaults.standard.object(forKey: "allowSoftwareFallback") as? Bool ?? true
        _options = State(initialValue: defaults)
    }
    var body: some View {
        NavigationStack {
            Group {
                if showingOptions {
                    OptionsEditor(kind: request.kind, options: $options, sourceCount: selected.count, sources: sourceInspections, inspecting: inspecting)
                } else { sourceSelection }
            }
            .navigationTitle(showingOptions ? request.kind.title : "选择素材")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                if showingOptions { ToolbarItem(placement: .topBarTrailing) { Button("重选") { showingOptions = false } } }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    if showingOptions {
                        Text("输出保存到 Files 可访问的“转换完成”文件夹").font(.caption2).foregroundStyle(ForgeStyle.secondary)
                        Button { store.enqueue(selected.urls, kind: request.kind, options: options); dismiss() } label: {
                            Label("开始转换 · \(selected.count) 个文件", systemImage: "arrow.triangle.2.circlepath")
                        }.buttonStyle(PrimaryButton()).disabled(!canSubmit)
                    } else {
                        Button("下一步 · 已选 \(selected.count) 个") { showingOptions = true }.buttonStyle(PrimaryButton()).disabled(selected.isEmpty || loadingPhotos || store.importing)
                    }
                }.padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 10).background(ForgeStyle.background)
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls): Task { let imported = await store.importFiles(urls); selected.select(imported) }
                case .failure(let error): store.errorMessage = error.localizedDescription
                }
            }
            .task(id: selected.ids) {
                inspecting = true
                let urls = selected.urls
                var inspected: [SourceInspection] = []
                for url in urls {
                    guard !Task.isCancelled else { return }
                    let detail = await SourceInspector.inspect(url, kind: request.kind, runner: store.runner)
                    guard !Task.isCancelled else { return }
                    inspected.append(detail)
                }
                sourceInspections = inspected
                if request.kind == .video, !configuredHDRDefault, inspected.contains(where: { $0.media?.isHDR == true }) {
                    if let format = try? FormatCatalog.find(options.formatID, kind: .video), format.codecs.contains("hevc") { options.videoCodec = "hevc" }
                    configuredHDRDefault = true
                }
                inspecting = false
            }
            .onChange(of: photos) { _, items in
                Task {
                    loadingPhotos = true
                    defer { loadingPhotos = false; photos = [] }
                    for item in items {
                        do {
                            guard let media = try await item.loadTransferable(type: PickedMedia.self) else { throw ForgeError.message("照片资源无法读取，请确认原件已下载。") }
                            defer { try? FileManager.default.removeItem(at: media.url.deletingLastPathComponent()) }
                            let imported = await store.importFiles([media.url]); selected.select(imported)
                        } catch { store.errorMessage = error.localizedDescription }
                    }
                }
            }
        }
    }
    private var canSubmit: Bool {
        guard !selected.isEmpty, !inspecting, let format = try? FormatCatalog.find(options.formatID, kind: request.kind) else { return false }
        if request.kind == .video && !options.remux && sourceInspections.contains(where: { $0.media?.isHDR == true }) && !["h264", "hevc"].contains(options.videoCodec) { return false }
        return format.availability(kind: request.kind, capabilities: store.capabilities)
    }
    private var sourceSelection: some View {
        List {
            Section {
                Button { showingImporter = true } label: { Label("从系统 Files 导入", systemImage: "folder.badge.plus") }.padding(.vertical, 10)
                if !request.kind.isAudio || request.kind == .extractAudio {
                    PhotosPicker(selection: $photos, maxSelectionCount: 50, matching: request.kind == .image ? .images : .videos, preferredItemEncoding: .current) {
                        Label("从照片图库导入", systemImage: "photo.on.rectangle")
                    }.padding(.vertical, 10)
                }
                if loadingPhotos || store.importing { HStack { ProgressView(); Text("正在导入原始文件…").font(.caption) } }
            } footer: { Text("导入的文件会保存在“文件”App 的大酷转格式目录。原文件不会被修改。") }
            Section("从文件库选择 · 可多选") {
                if store.files.isEmpty { ContentUnavailableView("先添加一些素材", systemImage: request.kind.symbol) }
                ForEach(store.files) { file in
                    Button {
                        selected.toggle(file.url)
                    } label: {
                        HStack { FileLine(file: file); Spacer(); Image(systemName: selected.contains(file.url) ? "checkmark.circle.fill" : "circle").foregroundStyle(selected.contains(file.url) ? ForgeStyle.mint : ForgeStyle.secondary) }
                    }.buttonStyle(.plain)
                }
            }
        }.scrollContentBackground(.hidden).background(ForgeStyle.background)
    }
}
