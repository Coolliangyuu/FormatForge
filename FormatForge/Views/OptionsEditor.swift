import SwiftUI

struct OptionsEditor: View {
    @EnvironmentObject private var store: AppStore
    let kind: ConversionKind
    @Binding var options: ConversionOptions
    let sourceCount: Int
    let sources: [SourceInspection]
    let inspecting: Bool
    @State private var inspectedID = ""
    private var source: SourceInspection? { sources.first(where: { $0.id == inspectedID }) ?? sources.first }
    private var media: MediaSummary { source?.media ?? .init() }
    private var audio: MediaSummary.AudioTrack? { media.audioTracks.indices.contains(options.audioTrack) ? media.audioTracks[options.audioTrack] : nil }
    private var hasHDR: Bool { sources.contains { $0.media?.isHDR == true } }
    private var format: OutputFormat? { try? FormatCatalog.find(options.formatID, kind: kind) }
    private var sourceDimensions: String { media.width > 0 ? "\(media.displayedWidth) × \(media.displayedHeight)" : "未提供" }
    var body: some View {
        Form {
            if kind == .video && hasHDR { hdrNotice }
            sourceSection
            Section {
                Label("\(sourceCount) 个文件 · \(kind.title)", systemImage: kind.symbol).foregroundStyle(ForgeStyle.color(kind))
                Picker("输出格式", selection: $options.formatID) {
                    ForEach(FormatCatalog.formats(for: kind)) { f in
                        Text(f.name + (formatAvailable(f) ? "" : " · 当前不可用")).tag(f.id).disabled(!formatAvailable(f))
                    }
                }
                if let format, !format.note.isEmpty { Text(format.note).font(.caption).foregroundStyle(ForgeStyle.secondary) }
            } footer: {
                if hasHDR && !options.remux { Text("HDR 素材可输出 H.264／HEVC；其他编码可在 SDR 素材中使用。") }
            }
            if kind == .video { videoSection }
            if kind.isAudio || (kind == .video && !options.mute && !options.remux) { audioSection }
            if kind == .image { imageSection }
            if kind != .image && !options.remux { trimSection }
            if kind == .video && !options.remux { hardwareSection }
            Section { Toggle("移除个人元数据", isOn: $options.stripMetadata) } footer: {
                Text(kind == .image ? "开启后移除 EXIF／GPS 等元数据；动图播放时间保留。" : "开启后移除可选容器元数据。编码参数与必需的媒体信息仍会写入输出。")
            }
        }.scrollContentBackground(.hidden).background(ForgeStyle.background)
            .onChange(of: options.formatID) { _, _ in
                if let format, kind == .video, !format.codecs.contains(options.videoCodec) {
                    options.videoCodec = hasHDR && format.codecs.contains("hevc") ? "hevc" : (format.codecs.first ?? "h264")
                }
                options.audioCodec = "自动"
            }
    }
    private var hdrNotice: some View {
        Section {
            Label("检测到 HDR 素材", systemImage: "sun.max.trianglebadge.exclamationmark.fill").foregroundStyle(.orange)
            Text(options.remux ? "直接复制原始视频流，保留原有 HDR 信息。" : (options.videoCodec == "hevc" && options.keepsHDR ? "将保留 10 位 HDR。Dolby Vision 动态元数据不保证保留；关闭下方开关可转为 SDR。" : "将通过系统色调映射转换为 BT.709 SDR，再编码输出。此过程会处理实际画面亮度与色彩。"))
                .font(.caption)
            if sources.contains(where: { $0.media?.isHDR == false }) { Text("本批同时包含 SDR 素材；HDR 开关只作用于 HDR 文件。").font(.caption).foregroundStyle(ForgeStyle.secondary) }
        }
    }
    private var sourceSection: some View {
        Section {
            if inspecting { HStack { ProgressView(); Text("正在读取原始参数…") } }
            if sources.count > 1 {
                Picker("查看素材", selection: Binding(get: { source?.id ?? "" }, set: { inspectedID = $0 })) {
                    ForEach(sources) { Text($0.name).tag($0.id) }
                }
            } else if let source { Text(source.name).font(.subheadline).textSelection(.enabled) }
            if let image = source?.image, kind == .image {
                LabeledContent("原始分辨率", value: "\(image.width) × \(image.height) px")
                LabeledContent("帧数", value: "\(image.frames)")
                LabeledContent("原始大小", value: ByteCountFormatter.string(fromByteCount: image.bytes, countStyle: .file))
            } else if source?.media != nil {
                if media.hasVideo {
                    LabeledContent("原始视频", value: "\(media.videoCodec.uppercased()) · \(media.isHDR ? media.hdrDescription : "SDR")")
                    LabeledContent("原始分辨率", value: sourceDimensions + " px")
                    LabeledContent("原始帧率", value: SourceLabels.fps(media.fps))
                    LabeledContent("原始视频码率", value: SourceLabels.bitrate(media.videoBitrate, estimated: media.videoBitrateEstimated))
                    if !media.pixelFormat.isEmpty { LabeledContent("像素格式", value: media.pixelFormat) }
                }
                LabeledContent("时长", value: SourceLabels.duration(media.duration))
                if media.bytes > 0 { LabeledContent("原始大小", value: ByteCountFormatter.string(fromByteCount: media.bytes, countStyle: .file)) }
                ForEach(media.audioTracks) { track in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(track.label).font(.subheadline)
                        Text("\(SourceLabels.bitrate(track.bitrate, estimated: track.bitrateEstimated)) · \(track.sampleRate) Hz" + (track.bitDepth > 0 ? " · \(track.bitDepth) bit" : ""))
                            .font(.caption).foregroundStyle(ForgeStyle.secondary)
                    }
                }
                if media.audioTracks.isEmpty { Text("无音轨").font(.caption).foregroundStyle(ForgeStyle.secondary) }
            }
            if let error = source?.error { Text("原始参数暂无法读取：\(error)").font(.caption).foregroundStyle(.orange) }
        } header: { Text("原始文件参数") } footer: {
            if sources.count > 1 { Text("默认参数逐个跟随各自源文件。上方可切换查看；手动修改的参数应用到本批全部文件。") }
        }
    }
    private func formatAvailable(_ f: OutputFormat) -> Bool {
        f.availability(kind: kind, capabilities: store.capabilities) && (kind != .video || !hasHDR || options.remux || f.codecs.contains(where: { ["h264", "hevc"].contains($0) }))
    }
    private func codecAvailable(_ codec: String) -> Bool {
        if hasHDR && !["h264", "hevc"].contains(codec) { return false }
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
                if options.videoCodec == "hevc" {
                    Toggle("保留 HDR", isOn: Binding(get: { hasHDR && options.keepsHDR }, set: { options.preserveHDR = $0 })).disabled(!hasHDR)
                    Text(hasHDR ? "关闭后将 HDR 转为 SDR。" : "源文件为 SDR，无需转换 HDR。").font(.caption).foregroundStyle(ForgeStyle.secondary)
                }
                LabeledContent("视频码率 · kbps") {
                    TextField("跟随原始", value: Binding(get: { CommandBuilder.resolvedVideoBitrate(options, media: media) }, set: { options.videoBitrateKbps = $0 }), format: .number)
                        .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 110)
                }
                bitrateMode(video: true)
                Picker("帧率 · fps", selection: $options.fps) {
                    Text("原始 · \(SourceLabels.fps(media.fps))").tag("原始")
                    ForEach(["15", "23.976", "24", "25", "29.97", "30", "48", "50", "59.94", "60", "90", "120"], id: \.self) { Text($0).tag($0) }
                }
                Picker("分辨率", selection: $options.resolution) {
                    Text("原始 · \(sourceDimensions)").tag("原始")
                    ForEach(["480p", "720p", "1080p", "1440p", "2160p", "自定义"], id: \.self) { Text($0).tag($0) }
                }
                if options.resolution == "自定义" {
                    LabeledContent("宽 · px") { TextField("1920", value: $options.customWidth, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    LabeledContent("高 · px") { TextField("1080", value: $options.customHeight, format: .number).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                }
            }
            Toggle("移除音轨", isOn: $options.mute)
        } header: { Text("视频参数") } footer: {
            Text(options.remux ? "复制所选媒体流，源编码必须与目标容器兼容。" : "预设分辨率只缩小，保持方向和比例；自定义尺寸保持比例并补黑边。码率影响有损编码的目标质量与体积。")
        }
    }
    @ViewBuilder private func bitrateMode(video: Bool) -> some View {
        let auto = video ? options.videoBitrateKbps == 0 : options.audioBitrateKbps == 0
        if auto { Text("跟随各文件原始码率\(video && media.videoBitrateEstimated ? " · 当前为估算值" : "")").font(.caption).foregroundStyle(ForgeStyle.secondary) }
        else { Button("恢复跟随原始码率") { if video { options.videoBitrateKbps = 0 } else { options.audioBitrateKbps = 0 } }.font(.caption) }
    }
    private var audioSection: some View {
        Section {
            if kind == .video {
                Picker("音频编码", selection: $options.audioCodec) {
                    ForEach(["自动", "aac", "mp3", "opus", "flac", "alac", "ac3", "eac3", "vorbis", "pcm"], id: \.self) { Text($0 == "自动" ? "自动 · 与容器匹配" : $0.uppercased()).tag($0) }
                }
            }
            LabeledContent("有损码率 · kbps") {
                TextField("跟随原始", value: Binding(get: { CommandBuilder.resolvedAudioBitrate(options, media: media, codec: options.audioCodec == "自动" ? (format?.audioDefault ?? "aac") : options.audioCodec) }, set: { options.audioBitrateKbps = $0 }), format: .number)
                    .keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(width: 110)
            }
            bitrateMode(video: false)
            Picker("采样率", selection: $options.sampleRate) {
                Text(audio.map { "原始 · \($0.sampleRate) Hz" } ?? "保持原始").tag(0)
                ForEach([8000, 16000, 22050, 24000, 32000, 44100, 48000, 88200, 96000, 192000], id: \.self) { Text("\($0) Hz").tag($0) }
            }
            Picker("声道", selection: $options.channels) {
                Text(audio.map { "原始 · \($0.channels) 声道" } ?? "保持原始").tag(0)
                Text("单声道").tag(1); Text("立体声").tag(2); Text("5.1 声道").tag(6)
            }
            Picker("PCM 位深", selection: $options.pcmBits) { ForEach([16, 24, 32], id: \.self) { Text("\($0) bit").tag($0) } }
            Stepper("选取音轨：第 \(options.audioTrack + 1) 路", value: $options.audioTrack, in: 0...max(0, media.audioTracks.count - 1))
        } header: { Text("音频参数") } footer: {
            Text("无损格式忽略有损码率。源文件未提供码率时使用兼容默认值；自动码率受目标编码范围限制。PCM 位深作用于 WAV／AIFF／CAF／AU；Opus 固定为 48 kHz。")
        }
    }
    private var imageSection: some View {
        Section {
            HStack { Text("分辨率缩放"); Spacer(); Text("\(Int(((options.imageScale ?? 1) * 100).rounded()))%").foregroundStyle(ForgeStyle.mint) }
            Slider(value: Binding(get: { options.imageScale ?? 1 }, set: { options.imageScale = $0 }), in: 0.01...1, step: 0.01)
            if let image = source?.image {
                let target = image.outputSize(options: options)
                LabeledContent("导出分辨率", value: "\(target.width) × \(target.height) px")
            }
            HStack { Text("有损质量"); Spacer(); Text("\(Int((options.imageQuality * 100).rounded()))%").foregroundStyle(ForgeStyle.mint) }
            Slider(value: $options.imageQuality, in: 0...1, step: 0.01)
            Toggle("保留动图／多帧", isOn: $options.preserveAnimation)
        } header: { Text("图片参数") } footer: {
            Text("缩放改变像素宽高，按原比例缩小；有损质量默认 100%，只影响有损编码的画质和体积。两者独立。批量文件按各自原尺寸计算。GIF／TIFF 支持保留多帧，WebP 由 FFmpeg 处理；JPEG 透明区域填白。")
        }
    }
    private var trimSection: some View {
        Section {
            LabeledContent("开始 · 秒") { TextField("0", value: $options.startSeconds, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
            LabeledContent("结束 · 秒") { TextField("0", value: $options.endSeconds, format: .number).keyboardType(.decimalPad).multilineTextAlignment(.trailing) }
        } header: { Text("片段截取") } footer: { Text("结束填 0 表示直到结尾。参数应用到本批所有文件。") }
    }
    private var hardwareSection: some View {
        Section {
            Toggle("优先硬件解码与编码", isOn: $options.preferHardware)
            Toggle("硬件不可用时回退软件", isOn: $options.allowSoftwareFallback)
        } header: { Text("处理加速") } footer: {
            Text("可用时优先 VideoToolbox。HDR 转 SDR 使用系统解码与色调映射，并优先硬件编码；提取音频不解码视频画面。")
        }
    }
}
