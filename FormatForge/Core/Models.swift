import Foundation

enum ConversionKind: String, CaseIterable, Codable, Identifiable {
    case video, extractAudio, audio, image
    var id: String { rawValue }
    var title: String {
        switch self { case .video: return "视频转换"; case .extractAudio: return "提取音频"; case .audio: return "音频转换"; case .image: return "图片转换" }
    }
    var subtitle: String {
        switch self {
        case .video: return "换格式，也能精细调节画质"
        case .extractAudio: return "把视频里的声音单独留下"
        case .audio: return "无损收藏，或轻巧分享"
        case .image: return "更通用的格式，更合适的大小"
        }
    }
    var symbol: String {
        switch self { case .video: return "video.fill"; case .extractAudio: return "waveform.path"; case .audio: return "headphones"; case .image: return "photo.on.rectangle.angled" }
    }
    var isAudio: Bool { self == .audio || self == .extractAudio }
}

struct MediaSummary: Codable, Sendable {
    struct AudioTrack: Codable, Identifiable, Sendable {
        var ordinal: Int
        var codec: String
        var language: String
        var channels: Int
        var bitrate: Int64 = 0
        var sampleRate: Int = 0
        var bitDepth: Int = 0
        var bitrateEstimated = false
        var id: Int { ordinal }
        var label: String { "音轨 \(ordinal + 1) · \(language) · \(codec.uppercased()) · \(channels) 声道" }
    }
    var duration: Double = 0
    var bytes: Int64 = 0
    var containerBitrate: Int64 = 0
    var videoBitrate: Int64 = 0
    var videoBitrateEstimated = false
    var rotation = 0
    var dolbyVision = false
    var videoCodec: String = ""
    var width: Int = 0
    var height: Int = 0
    var fps: Double = 0
    var audioTracks: [AudioTrack] = []
    var colorTransfer: String = ""
    var colorPrimaries: String = ""
    var colorSpace: String = ""
    var pixelFormat: String = ""
    var hasVideo: Bool { !videoCodec.isEmpty }
    var isHDR: Bool { dolbyVision || ["smpte2084", "arib-std-b67"].contains(colorTransfer) }
    var displayedWidth: Int { abs(rotation) % 180 == 90 ? height : width }
    var displayedHeight: Int { abs(rotation) % 180 == 90 ? width : height }
    var hdrDescription: String { dolbyVision ? "Dolby Vision / HDR" : (colorTransfer == "arib-std-b67" ? "HLG / HDR" : "PQ / HDR10") }
}

struct ConversionOptions: Codable, Equatable {
    var formatID: String
    var videoCodec: String
    var videoBitrateKbps = 0
    var fps = "原始"
    var resolution = "原始"
    var customWidth = 1920
    var customHeight = 1080
    var audioCodec = "自动"
    var audioBitrateKbps = 0
    var sampleRate = 0
    var channels = 0
    var pcmBits = 16
    var audioTrack = 0
    var mute = false
    var remux = false
    var preferHardware = true
    var allowSoftwareFallback = true
    var startSeconds: Double = 0
    var endSeconds: Double = 0
    var stripMetadata = true
    var imageQuality: Double = 1.0
    var imageScale: Double? = nil
    var preserveHDR: Bool? = nil
    var keepsHDR: Bool { preserveHDR ?? true }
    var imageMaxEdge = 0
    var preserveAnimation = true
    static func defaults(for kind: ConversionKind) -> Self {
        switch kind {
        case .video: return .init(formatID: "mp4", videoCodec: "h264")
        case .audio, .extractAudio: return .init(formatID: "mp3", videoCodec: "")
        case .image: return .init(formatID: "jpeg", videoCodec: "")
        }
    }
}

struct EngineCapabilities: Sendable {
    var encoders: Set<String> = []
    var muxers: Set<String> = []
    var hardwareAcceleration = false
    var imageDestinations: Set<String> = []
    var ready = false
    func hasEncoder(_ name: String) -> Bool { encoders.contains(name) }
    static func parseList(_ text: String, encoders: Bool) -> Set<String> {
        Set(text.split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let columns = line.split(whereSeparator: \.isWhitespace)
            guard columns.count >= 2, !line.contains(" = ") else { return nil }
            let flags = String(columns[0])
            if encoders {
                guard flags.count == 6, ["V", "A", "S"].contains(String(flags.prefix(1))) else { return nil }
            } else {
                guard flags == "E" || flags == "DE" else { return nil }
            }
            return String(columns[1])
        }.flatMap { $0.split(separator: ",").map(String.init) })
    }
}

enum JobState: String, Codable { case waiting, inspecting, running, completed, failed, cancelled }
struct ConversionJob: Identifiable, Codable {
    var id = UUID()
    var sourceRelativePath: String
    var kind: ConversionKind
    var options: ConversionOptions
    var createdAt = Date()
    var state: JobState = .waiting
    var progress: Double = 0
    var speed: Double = 0
    var outputRelativePath: String?
    var message = "等待转换"
    var processing = "等待检测"
    var errorLog = ""
    var name: String { URL(fileURLWithPath: sourceRelativePath).lastPathComponent }
}

enum ForgeError: LocalizedError {
    case message(String)
    var errorDescription: String? { switch self { case .message(let value): return value } }
}

struct MediaProbeParser {
    static func parse(_ data: Data) throws -> MediaSummary {
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ForgeError.message("无法读取媒体信息。") }
        var result = MediaSummary()
        let format = json["format"] as? [String: Any] ?? [:]
        result.duration = number(format["duration"])
        result.bytes = Int64(number(format["size"]))
        result.containerBitrate = Int64(number(format["bit_rate"]))
        for stream in json["streams"] as? [[String: Any]] ?? [] {
            let type = stream["codec_type"] as? String ?? ""
            let codec = stream["codec_name"] as? String ?? ""
            let disposition = stream["disposition"] as? [String: Any] ?? [:]
            if type == "video", (disposition["attached_pic"] as? Int ?? 0) == 0, !result.hasVideo {
                result.videoCodec = codec
                let tags = stream["tags"] as? [String: Any] ?? [:]
                result.videoBitrate = Int64(number(stream["bit_rate"]))
                if result.videoBitrate == 0 { result.videoBitrate = Int64(number(tags["BPS"] ?? tags["BPS-eng"])) }
                let sideData = stream["side_data_list"] as? [[String: Any]] ?? []
                result.rotation = Int(number(sideData.first(where: { $0["rotation"] != nil })?["rotation"] ?? tags["rotate"]))
                result.dolbyVision = sideData.contains { ($0["side_data_type"] as? String ?? "").lowercased().contains("dovi") }
                result.width = stream["width"] as? Int ?? 0
                result.height = stream["height"] as? Int ?? 0
                let rawRate = stream["avg_frame_rate"] as? String ?? "0/1"
                let rate = (rawRate == "0/0" || rawRate == "0/1" ? (stream["r_frame_rate"] as? String ?? "0/1") : rawRate).split(separator: "/").compactMap { Double($0) }
                if rate.count == 2, rate[1] != 0 { result.fps = rate[0] / rate[1] }
                result.colorTransfer = stream["color_transfer"] as? String ?? ""
                result.colorPrimaries = stream["color_primaries"] as? String ?? ""
                result.colorSpace = stream["color_space"] as? String ?? ""
                result.pixelFormat = stream["pix_fmt"] as? String ?? ""
            } else if type == "audio" {
                let tags = stream["tags"] as? [String: Any] ?? [:]
                let rawDepth = Int(number(stream["bits_per_raw_sample"]))
                result.audioTracks.append(.init(ordinal: result.audioTracks.count, codec: codec, language: tags["language"] as? String ?? "未标注", channels: stream["channels"] as? Int ?? 0, bitrate: Int64(number(stream["bit_rate"] ?? tags["BPS"] ?? tags["BPS-eng"])), sampleRate: Int(number(stream["sample_rate"])), bitDepth: rawDepth > 0 ? rawDepth : Int(number(stream["bits_per_sample"]))))
            }
        }
        if result.hasVideo && result.videoBitrate == 0 {
            let total = result.containerBitrate > 0 ? result.containerBitrate : (result.duration > 0 ? Int64(Double(result.bytes) * 8 / result.duration) : 0)
            let audio = result.audioTracks.reduce(Int64(0)) { $0 + $1.bitrate }
            if total > audio { result.videoBitrate = total - audio; result.videoBitrateEstimated = true }
        }
        if !result.hasVideo, result.audioTracks.count == 1, result.audioTracks[0].bitrate == 0 {
            let total = result.containerBitrate > 0 ? result.containerBitrate : (result.duration > 0 ? Int64(Double(result.bytes) * 8 / result.duration) : 0)
            if total > 0 { result.audioTracks[0].bitrate = total; result.audioTracks[0].bitrateEstimated = true }
        }
        return result
    }
    private static func number(_ value: Any?) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        return Double(value as? String ?? "") ?? 0
    }
}
