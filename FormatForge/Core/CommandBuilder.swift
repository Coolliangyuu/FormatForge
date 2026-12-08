import Foundation

struct ProcessingPath: Equatable, Sendable {
    var hardwareDecode: Bool
    var hardwareEncode: Bool
    var label: String { "\(hardwareDecode ? "VideoToolbox 解码" : "软件解码") · \(hardwareEncode ? "硬件编码" : "软件编码")" }
}

struct CommandBuilder {
    static func videoCandidates(_ codec: String, hardware: Bool) -> [String] {
        if hardware {
            switch codec {
            case "h264": return ["h264_videotoolbox"]
            case "hevc": return ["hevc_videotoolbox"]
            case "prores": return ["prores_videotoolbox"]
            default: return []
            }
        }
        switch codec {
        case "h264": return ["libx264", "libopenh264"]
        case "hevc": return ["libx265"]
        case "vp8": return ["libvpx"]
        case "vp9": return ["libvpx-vp9"]
        case "av1": return ["libsvtav1", "libaom-av1", "librav1e"]
        case "prores": return ["prores_ks", "prores_aw"]
        case "theora": return ["libtheora"]
        case "flv1": return ["flv"]
        default: return [codec]
        }
    }
    static func audioCandidates(_ codec: String) -> [String] {
        switch codec {
        case "mp3": return ["libmp3lame", "libshine"]
        case "opus": return ["libopus"]
        case "vorbis": return ["libvorbis"]
        case "pcm": return ["pcm_s16le"]
        case "pcm_be": return ["pcm_s16be"]
        case "amr_nb": return ["libopencore_amrnb"]
        case "amr_wb": return ["libvo_amrwbenc"]
        default: return [codec]
        }
    }
    static func validate(_ options: ConversionOptions, kind: ConversionKind, media: MediaSummary) throws {
        let format = try FormatCatalog.find(options.formatID, kind: kind)
        guard options.startSeconds.isFinite, options.endSeconds.isFinite, options.startSeconds >= 0,
              options.endSeconds == 0 || options.endSeconds > options.startSeconds else { throw ForgeError.message("结束时间必须大于开始时间；填 0 表示直到结尾。") }
        if media.duration > 0, options.startSeconds >= media.duration { throw ForgeError.message("开始时间已超出素材时长。") }
        if kind == .video {
            guard media.hasVideo else { throw ForgeError.message("此文件没有可转换的视频画面。") }
            guard format.codecs.contains(options.videoCodec) || options.remux else { throw ForgeError.message("所选视频编码与容器不兼容。") }
            guard options.videoBitrateKbps == 0 || (64...200_000).contains(options.videoBitrateKbps) else { throw ForgeError.message("视频码率范围为 64–200000 kbps。") }
            if options.resolution == "自定义" {
                guard (16...8192).contains(options.customWidth), (16...8192).contains(options.customHeight), options.customWidth % 2 == 0, options.customHeight % 2 == 0 else { throw ForgeError.message("自定义分辨率的宽高必须为 16–8192 之间的偶数。") }
            }
            if options.fps != "原始" {
                guard let fps = Double(options.fps), fps.isFinite, (1...240).contains(fps) else { throw ForgeError.message("请选择有效的帧率。") }
            }
            if media.isHDR, !options.remux, !["h264", "hevc"].contains(options.videoCodec) {
                throw ForgeError.message("HDR 素材请选择 H.264／HEVC 输出：HEVC 可保留 HDR，或使用系统色调映射转为 SDR。")
            }
        }
        if kind.isAudio || (kind == .video && !options.mute) {
            if kind.isAudio && media.audioTracks.isEmpty { throw ForgeError.message("此文件没有音轨，无法提取或转换音频。") }
            if !media.audioTracks.isEmpty, !media.audioTracks.indices.contains(options.audioTrack) { throw ForgeError.message("所选音轨已不存在，请重新选择。") }
            guard (options.audioBitrateKbps == 0 || (16...640).contains(options.audioBitrateKbps)), [0, 8000, 16000, 22050, 24000, 32000, 44100, 48000, 88200, 96000, 192000].contains(options.sampleRate), [0, 1, 2, 6].contains(options.channels), [16, 24, 32].contains(options.pcmBits) else { throw ForgeError.message("音频参数超出支持范围。") }
        }
        guard (options.imageScale ?? 1).isFinite, (0.01...1).contains(options.imageScale ?? 1), options.imageQuality.isFinite, (0...1).contains(options.imageQuality), (0...16384).contains(options.imageMaxEdge) else { throw ForgeError.message("图片质量或尺寸无效。") }
    }
    static func build(input: URL, output: URL, kind: ConversionKind, options o: ConversionOptions, media: MediaSummary, capabilities c: EngineCapabilities, path: ProcessingPath) throws -> [String] {
        try validate(o, kind: kind, media: media)
        if needsToneMapping(options: o, media: media, kind: kind) { throw ForgeError.message("HDR 转 SDR 必须先进行系统色调映射，不能仅修改色彩标签。") }
        let f = try FormatCatalog.find(o.formatID, kind: kind)
        var args = ["-hide_banner", "-loglevel", "verbose", "-nostdin", "-n", "-protocol_whitelist", "file,pipe,crypto,data"]
        // No shell or string parsing: filenames remain single arguments, including quotes and spaces.
        if path.hardwareDecode && kind == .video && !o.remux { args += ["-hwaccel", "videotoolbox"] }
        if o.startSeconds > 0 && !o.remux { args += ["-ss", decimal(o.startSeconds)] }
        args += ["-i", input.path]
        if o.endSeconds > 0 && !o.remux { args += ["-t", decimal(o.endSeconds - o.startSeconds)] }
        args += ["-map_metadata", o.stripMetadata ? "-1" : "0", "-sn", "-dn"]
        if kind == .image {
            args += ["-map", "0:v:0", "-an"]
            let encoder = try choose(f.codecs, in: c)
            args += ["-c:v", encoder]
            if !o.preserveAnimation || !["gif", "webp"].contains(f.id) { args += ["-frames:v", "1"] }
            if media.width > 0 && media.height > 0 {
                let target = ImageSummary.outputSize(width: media.displayedWidth, height: media.displayedHeight, scale: o.imageScale ?? 1, maxEdge: o.imageMaxEdge)
                args += ["-vf", "scale=\(target.width):\(target.height)"]
            } else if o.imageMaxEdge > 0 { args += ["-vf", "scale=w='min(\(o.imageMaxEdge),iw)':h='min(\(o.imageMaxEdge),ih)':force_original_aspect_ratio=decrease"] }
            if f.id == "webp" { args += ["-quality", String(Int(o.imageQuality * 100)), "-loop", "0"] }
            if f.id == "jpeg" { args += ["-q:v", String(2 + Int((1 - o.imageQuality) * 28))] }
            if f.muxer == "image2" { args += ["-update", "1"] }
        } else if kind.isAudio {
            args += ["-map", "0:a:\(o.audioTrack)", "-vn"]
            args += try audioArguments(format: f, options: o, media: media, capabilities: c)
        } else {
            args += ["-map", "0:V:0"]
            if !o.mute && !media.audioTracks.isEmpty { args += ["-map", "0:a:\(o.audioTrack)"] }
            if o.remux { args += ["-c", "copy"]; if o.mute { args += ["-an"] } }
            else {
                let encoder = try choose(videoCandidates(o.videoCodec, hardware: path.hardwareEncode), in: c)
                args += ["-c:v", encoder]
                if path.hardwareEncode { args += ["-allow_sw", "0"] }
                if !["ffv1", "prores", "mjpeg"].contains(o.videoCodec) { args += ["-b:v", "\(resolvedVideoBitrate(o, media: media))k"] }
                if o.videoCodec == "prores" { args += ["-profile:v", "2", "-pix_fmt", "yuv422p10le"] }
                else if o.videoCodec == "ffv1" { args += ["-level", "3"] }
                else { args += ["-pix_fmt", media.isHDR ? (path.hardwareEncode ? "p010le" : "yuv420p10le") : "yuv420p"] }
                if o.videoCodec == "hevc", ["mp4", "mov", "m4v"].contains(f.id) { args += ["-tag:v", "hvc1"] }
                if o.videoCodec == "vp9" || o.videoCodec == "vp8" { args += ["-deadline", "good", "-cpu-used", "4"] }
                if encoder == "libaom-av1" { args += ["-cpu-used", "6"] }
                if o.fps != "原始" { args += ["-r", o.fps] }
                let scale: String?
                if o.resolution == "自定义" {
                    scale = "scale=\(o.customWidth):\(o.customHeight):force_original_aspect_ratio=decrease:force_divisible_by=2,pad=\(o.customWidth):\(o.customHeight):(ow-iw)/2:(oh-ih)/2,setsar=1"
                } else if let longEdge = Int(o.resolution.replacingOccurrences(of: "p", with: "")) {
                    // Bounding box retains portrait orientation; downscale only.
                    let edge = longEdge * 16 / 9
                    scale = "scale=w='min(iw,\(media.displayedWidth >= media.displayedHeight ? edge : longEdge))':h='min(ih,\(media.displayedWidth >= media.displayedHeight ? longEdge : edge))':force_original_aspect_ratio=decrease:force_divisible_by=2,setsar=1"
                } else { scale = "scale=trunc(iw/2)*2:trunc(ih/2)*2,setsar=1" }
                if let scale { args += ["-vf", scale] }
                if media.isHDR {
                    for (flag, value) in [("-color_trc", media.colorTransfer), ("-color_primaries", media.colorPrimaries), ("-colorspace", media.colorSpace)] where !value.isEmpty && value != "unknown" { args += [flag, value] }
                }
                if o.mute || media.audioTracks.isEmpty { args += ["-an"] }
                else { args += try audioArguments(format: f, options: o, media: media, capabilities: c) }
            }
        }
        if ["mp4", "mov", "m4v", "m4a", "alac"].contains(f.id) { args += ["-movflags", "+faststart"] }
        if f.id == "m2ts" { args += ["-mpegts_m2ts_mode", "1"] }
        args += ["-f", f.muxer, output.path]
        return args
    }
    private static func audioArguments(format f: OutputFormat, options o: ConversionOptions, media: MediaSummary, capabilities c: EngineCapabilities) throws -> [String] {
        let codec = o.audioCodec == "自动" ? f.audioDefault : o.audioCodec
        // Explicit container matrix prevents unsupported codec/container combinations.
        let allowed: [String]
        switch f.id {
        case "mp4", "mov", "m4v": allowed = ["aac", "alac", "ac3", "eac3"]
        case "mkv": allowed = ["aac", "mp3", "opus", "flac", "ac3"]
        case "webm": allowed = ["opus", "vorbis"]
        case "avi": allowed = ["mp3", "pcm", "ac3"]
        case "ts", "m2ts": allowed = ["aac", "ac3", "mp2"]
        case "mpeg": allowed = ["mp2", "ac3"]
        case "flv": allowed = ["aac", "mp3"]
        case "wmv": allowed = ["wmav2"]
        case "ogv": allowed = ["vorbis", "opus"]
        case "3gp", "3g2": allowed = ["aac"]
        default: allowed = [f.audioDefault]
        }
        guard allowed.contains(codec) else { throw ForgeError.message("当前容器不支持所选音频编码，请选择“自动”。") }
        let encoder: String
        if codec == "pcm" || codec == "pcm_be" { encoder = "pcm_s\(o.pcmBits)\(codec == "pcm_be" ? "be" : "le")"; guard c.hasEncoder(encoder) else { throw ForgeError.message("当前引擎没有所需的 PCM 编码器。") } }
        else { encoder = try choose(audioCandidates(codec), in: c) }
        var args = ["-c:a", encoder]
        if !["pcm", "pcm_be", "flac", "alac", "wavpack"].contains(codec) { args += ["-b:a", "\(resolvedAudioBitrate(o, media: media, codec: codec))k"] }
        if codec == "amr_nb" { args += ["-ar", "8000", "-ac", "1", "-b:a", "12.2k"] }
        else if codec == "amr_wb" { args += ["-ar", "16000", "-ac", "1", "-b:a", "23.85k"] }
        else {
            if o.sampleRate > 0 { args += ["-ar", String(o.sampleRate)] }
            if o.channels > 0 { args += ["-ac", String(o.channels)] }
        }
        if codec == "opus" { args += ["-ar", "48000"] }
        return args
    }
    static func needsToneMapping(options: ConversionOptions, media: MediaSummary, kind: ConversionKind) -> Bool {
        kind == .video && media.isHDR && !options.remux && !(options.videoCodec == "hevc" && options.keepsHDR)
    }
    static func resolvedVideoBitrate(_ options: ConversionOptions, media: MediaSummary) -> Int {
        if options.videoBitrateKbps > 0 { return options.videoBitrateKbps }
        if media.videoBitrate > 0 { return min(200_000, max(64, Int((Double(media.videoBitrate) / 1000).rounded()))) }
        return max(1000, min(50_000, Int(Double(max(media.width, 640) * max(media.height, 480)) * max(media.fps, 24) * 0.1 / 1000)))
    }
    static func resolvedAudioBitrate(_ options: ConversionOptions, media: MediaSummary, codec: String) -> Int {
        if options.audioBitrateKbps > 0 { return options.audioBitrateKbps }
        let source = media.audioTracks.indices.contains(options.audioTrack) ? media.audioTracks[options.audioTrack].bitrate : 0
        let rate = source > 0 ? Int((Double(source) / 1000).rounded()) : 192
        let limit = ["mp3", "wmav2"].contains(codec) ? 320 : (codec == "opus" ? 510 : 640)
        return min(limit, max(16, rate))
    }
    static func muxToneMappedVideo(video: URL, audioSource: URL, output: URL, options o: ConversionOptions, media: MediaSummary, capabilities c: EngineCapabilities) throws -> [String] {
        try validate(o, kind: .video, media: media)
        let format = try FormatCatalog.find(o.formatID, kind: .video)
        var args = ["-hide_banner", "-loglevel", "verbose", "-nostdin", "-n", "-protocol_whitelist", "file,pipe,crypto,data", "-i", video.path]
        if o.startSeconds > 0 { args += ["-ss", decimal(o.startSeconds)] }
        args += ["-protocol_whitelist", "file,pipe,crypto,data", "-i", audioSource.path, "-map", "0:v:0", "-c:v", "copy", "-map_metadata", o.stripMetadata ? "-1" : "1", "-map_metadata:s:v", "-1", "-sn", "-dn"]
        // The native color pipeline already transformed the pixels into BT.709.
        // Some system encoders omit default SDR VUI; make that result explicit
        // in both the bitstream and container without encoding the video again.
        let metadataFilter = o.videoCodec == "hevc" ? "hevc_metadata" : "h264_metadata"
        args += ["-bsf:v", metadataFilter + "=colour_primaries=1:transfer_characteristics=1:matrix_coefficients=1", "-color_primaries", "bt709", "-color_trc", "bt709", "-colorspace", "bt709"]
        if !o.mute && !media.audioTracks.isEmpty {
            args += ["-map", "1:a:\(o.audioTrack)"]
            args += try audioArguments(format: format, options: o, media: media, capabilities: c)
        } else { args += ["-an"] }
        if o.endSeconds > 0 { args += ["-t", decimal(o.endSeconds - o.startSeconds)] }
        args += ["-shortest"]
        if ["mp4", "mov", "m4v"].contains(format.id) { args += ["-movflags", "+faststart"] }
        if o.videoCodec == "hevc", ["mp4", "mov", "m4v"].contains(format.id) { args += ["-tag:v", "hvc1"] }
        if format.id == "m2ts" { args += ["-mpegts_m2ts_mode", "1"] }
        args += ["-f", format.muxer, output.path]
        return args
    }
    static func choose(_ candidates: [String], in capabilities: EngineCapabilities) throws -> String {
        guard let result = candidates.first(where: capabilities.hasEncoder) else { throw ForgeError.message("当前引擎缺少编码器：\(candidates.joined(separator: " / "))。请更换格式或安装完整转换引擎。") }
        return result
    }
    static func decimal(_ value: Double) -> String { String(format: "%.3f", locale: Locale(identifier: "en_US_POSIX"), value) }
}
