import SwiftUI
import PhotosUI

struct ConversionFlow: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let request: ConversionRequest
    @State private var selected: Set<URL>
    @State private var options: ConversionOptions
    @State private var showingOptions: Bool
    @State private var showingImporter = false
    @State private var photos: [PhotosPickerItem] = []
    @State private var loadingPhotos = false
    init(request: ConversionRequest) {
        self.request = request
        _selected = State(initialValue: Set(request.sources))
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
                    OptionsEditor(kind: request.kind, options: $options, sourceCount: selected.count)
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
                        Button { store.enqueue(Array(selected).sorted { $0.path < $1.path }, kind: request.kind, options: options); dismiss() } label: {
                            Label("开始转换 · \(selected.count) 个文件", systemImage: "arrow.triangle.2.circlepath")
                        }.buttonStyle(PrimaryButton()).disabled(!canSubmit)
                    } else {
                        Button("下一步 · 已选 \(selected.count) 个") { showingOptions = true }.buttonStyle(PrimaryButton()).disabled(selected.isEmpty || loadingPhotos || store.importing)
                    }
                }.padding(.horizontal, 22).padding(.top, 12).padding(.bottom, 10).background(ForgeStyle.background)
            }
            .fileImporter(isPresented: $showingImporter, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
                switch result {
                case .success(let urls): Task { let imported = await store.importFiles(urls); selected.formUnion(imported) }
                case .failure(let error): store.errorMessage = error.localizedDescription
                }
            }
            .onChange(of: photos) { _, items in
                Task {
                    loadingPhotos = true
                    defer { loadingPhotos = false; photos = [] }
                    for item in items {
                        do {
                            guard let media = try await item.loadTransferable(type: PickedMedia.self) else { throw ForgeError.message("照片资源无法读取，请确认原件已下载。") }
                            defer { try? FileManager.default.removeItem(at: media.url.deletingLastPathComponent()) }
                            let imported = await store.importFiles([media.url]); selected.formUnion(imported)
                        } catch { store.errorMessage = error.localizedDescription }
                    }
                }
            }
        }
    }
    private var canSubmit: Bool {
        guard !selected.isEmpty, let format = try? FormatCatalog.find(options.formatID, kind: request.kind) else { return false }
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
                        if selected.contains(file.url) { selected.remove(file.url) } else { selected.insert(file.url) }
                    } label: {
                        HStack { FileLine(file: file); Spacer(); Image(systemName: selected.contains(file.url) ? "checkmark.circle.fill" : "circle").foregroundStyle(selected.contains(file.url) ? ForgeStyle.mint : ForgeStyle.secondary) }
                    }.buttonStyle(.plain)
                }
            }
        }.scrollContentBackground(.hidden).background(ForgeStyle.background)
    }
}

struct OptionsEditor: View {
    @EnvironmentObject private var store: AppStore
    let kind: ConversionKind
    @Binding var options: ConversionOptions
    let sourceCount: Int
    var format: OutputFormat? { try? FormatCatalog.find(options.formatID, kind: kind) }
    var body: some View {
        Form {
            Section {
                Label("\(sourceCount) 个文件 · \(kind.title)", systemImage: kind.symbol).foregroundStyle(ForgeStyle.color(kind))
                Picker("输出格式", selection: $options.formatID) {
                    ForEach(FormatCatalog.formats(for: kind)) { f in
                        Text(f.name + (f.availability(kind: kind, capabilities: store.capabilities) ? "" : " · 当前不可用")).tag(f.id)
                            .disabled(!f.availability(kind: kind, capabilities: store.capabilities))
                    }
                }
                if let format, !format.note.isEmpty { Text(format.note).font(.caption).foregroundStyle(ForgeStyle.secondary) }
            } footer: {
                if let format, !format.availability(kind: kind, capabilities: store.capabilities) { Text("此格式所需的编码器当前不可用，请选择其他格式。") }
            }
            if kind == .video { videoSection }
            if kind.isAudio || (kind == .video && !options.mute && !options.remux) { audioSection }
            if kind == .image { imageSection }
            if kind != .image && !options.remux { trimSection }
            if kind == .video && !options.remux { hardwareSection }
            Section {
                Toggle("移除个人元数据", isOn: $options.stripMetadata)
            } footer: { Text(kind == .image ? "开启后移除 EXIF／GPS 等元数据；动图播放时间保留。" : "开启后移除可选容器元数据。编码参数与必需的媒体信息仍会写入输出。") }
            if kind == .video {
                Section { Text("HDR 素材需选择 HEVC 保留 10 位色彩，或直接换封装。暂不提供 HDR 转 SDR 色调映射，也不保证保留 Dolby Vision 动态元数据。字幕与附件不写入输出，默认只转换第一路视频与所选音轨。").font(.caption).foregroundStyle(ForgeStyle.secondary) }
            }
        }.scrollContentBackground(.hidden).background(ForgeStyle.background)
            .onChange(of: options.formatID) { _, _ in
                if let format, kind == .video, !format.codecs.contains(options.videoCodec) { options.videoCodec = format.codecs.first ?? "h264" }
                options.audioCodec = "自动"
            }
    }
    private func codecAvailable(_ codec: String) -> Bool {
        let c = store.capabilities
        let hardware = options.preferHardware && HardwareSupport.canEncode(codec) && CommandBuilder.videoCandidates(codec, hardware: true).contains(where: c.hasEncoder)
        return hardware || CommandBuilder.videoCandidates(codec, hardware: false).contains(where: c.hasEncoder)
    }
    private var videoSection: some View {
        Section {
            Toggle("免重编码 · 仅更换封装", isOn: $options.remux)
            if !options.remux {
                Picker("视频编码", selection: $options.videoCodec) {
                    ForEach(format?.codecs ?? [], id: \.self) { codec in
                        Text((FormatCatalog.videoNames[codec] ?? codec) + (codecAvailable(codec) ? "" : " · 不可用")).tag(codec).disabled(!codecAvailable(codec))
                    }
                }
                LabeledContent("视频码率 · kbps") { TextField("8000", value: $options.videoBitrateKbps, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 100) }
                Picker("帧率 · fps", selection: $options.fps) {
                    ForEach(["原始", "15", "23.976", "24", "25", "29.97", "30", "48", "50", "59.94", "60", "90", "120"], id: \.self) { Text($0).tag($0) }
                }
                Picker("分辨率", selection: $options.resolution) {
                    ForEach(["原始", "480p", "720p", "1080p", "1440p", "2160p", "自定义"], id: \.self) { Text($0).tag($0) }
                }
                if options.resolution == "自定义" {
                    LabeledContent("宽 · px") { TextField("1920", value: $options.customWidth, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    LabeledContent("高 · px") { TextField("1080", value: $options.customHeight, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                }
            }
            Toggle("移除音轨", isOn: $options.mute)
        } header: { Text("视频参数") } footer: {
            Text(options.remux ? "直接复制所选媒体流，速度最快且不损失画质。源编码必须与目标容器兼容；不兼容时任务会报错。" : "预设分辨率只缩小、不放大，保持方向和比例；自定义尺寸保持比例并补黑边。码率仅作用于有损视频编码。")
        }
    }
    private var audioSection: some View {
        Section {
            if kind == .video {
                Picker("音频编码", selection: $options.audioCodec) {
                    ForEach(["自动", "aac", "mp3", "opus", "flac", "alac", "ac3", "eac3", "vorbis", "pcm"], id: \.self) { Text($0 == "自动" ? "自动 · 与容器匹配" : $0.uppercased()).tag($0) }
                }
            }
            LabeledContent("有损码率 · kbps") { TextField("192", value: $options.audioBitrateKbps, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 100) }
            Picker("采样率", selection: $options.sampleRate) {
                Text("保持原始").tag(0)
                ForEach([8000, 16000, 22050, 24000, 32000, 44100, 48000, 88200, 96000, 192000], id: \.self) { Text("\($0) Hz").tag($0) }
            }
            Picker("声道", selection: $options.channels) { Text("保持原始").tag(0); Text("单声道").tag(1); Text("立体声").tag(2); Text("5.1 声道").tag(6) }
            Picker("PCM 位深", selection: $options.pcmBits) { ForEach([16, 24, 32], id: \.self) { Text("\($0) bit").tag($0) } }
            Stepper("选取音轨：第 \(options.audioTrack + 1) 路", value: $options.audioTrack, in: 0...31)
        } header: { Text("音频参数") } footer: {
            Text("音轨序号从 1 开始，默认第一路。无损格式不使用有损码率；PCM 位深只作用于 WAV／AIFF／CAF／AU。Opus 固定使用 48 kHz。编码器不支持的声道或采样率会报错，请调整后重试。")
        }
    }
    private var imageSection: some View {
        Section {
            HStack { Text("有损质量"); Spacer(); Text("\(Int(options.imageQuality * 100))%").foregroundStyle(ForgeStyle.mint) }
            Slider(value: $options.imageQuality, in: 0.1...1, step: 0.01)
            Picker("最长边", selection: $options.imageMaxEdge) {
                Text("原始尺寸").tag(0)
                ForEach([512, 1024, 2048, 4096, 8192], id: \.self) { Text("\($0) px").tag($0) }
            }
            Toggle("保留动图／多帧", isOn: $options.preserveAnimation)
        } header: { Text("图片参数") } footer: {
            Text("质量只影响有损格式。GIF／TIFF 可由系统保留多帧，WebP 由 FFmpeg 处理；其他格式遇到多帧时会提示。关闭后只输出第一帧。JPEG 的透明区域会填为白色。RAW 转换输出渲染后的图片。")
        }
    }
    private var trimSection: some View {
        Section {
            LabeledContent("开始 · 秒") { TextField("0", value: $options.startSeconds, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            LabeledContent("结束 · 秒") { TextField("0", value: $options.endSeconds, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
        } header: { Text("片段截取") } footer: { Text("结束填 0 表示直到结尾。参数会应用到本批所有文件。") }
    }
    private var hardwareSection: some View {
        Section {
            Toggle("优先硬件解码与编码", isOn: $options.preferHardware)
            Toggle("硬件不可用时回退软件", isOn: $options.allowSoftwareFallback)
        } header: { Text("处理加速") } footer: { Text("根据设备和素材能力选择 VideoToolbox。硬件加速主要用于视频；提取音频会直接忽略视频流，无需解码画面。") }
    }
}
