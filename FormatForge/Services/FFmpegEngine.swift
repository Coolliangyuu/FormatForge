import Foundation
import ffmpegkit
import VideoToolbox
import CoreMedia
import ImageIO

struct FFmpegResult: Sendable {
    var success: Bool
    var cancelled: Bool
    var log: String
}

actor FFmpegRunner {
    private var sessions: [UUID: FFmpegSession] = [:]
    init() {
        FFmpegKitConfig.setSessionHistorySize(8)
        FFmpegKitConfig.setLogRedirectionStrategy(.neverPrintLogs)
    }
    func execute(_ arguments: [String], progress: @escaping @Sendable (Double, Double) -> Void = { _, _ in }) async throws -> FFmpegResult {
        try Task.checkCancellation()
        let token = UUID()
        return try await withTaskCancellationHandler(operation: {
            let result: FFmpegResult = await withCheckedContinuation { continuation in
                let session = FFmpegKit.executeWithArgumentsAsync(arguments, withCompleteCallback: { completed in
                    let result = FFmpegResult(success: ReturnCode.isSuccess(completed.getReturnCode()), cancelled: ReturnCode.isCancel(completed.getReturnCode()), log: completed.getOutput())
                    continuation.resume(returning: result)
                    Task { self.remove(token) }
                }, withLogCallback: { _ in }, withStatisticsCallback: { statistics in
                    progress(statistics.getTime() / 1000.0, statistics.getSpeed())
                })
                sessions[token] = session
            }
            try Task.checkCancellation()
            return result
        }, onCancel: { Task { await self.cancel(token) } })
    }
    private func cancel(_ token: UUID) { sessions[token]?.cancel() }
    private func remove(_ token: UUID) { sessions.removeValue(forKey: token) }
    func probe(_ url: URL) async throws -> MediaSummary {
        try Task.checkCancellation()
        // Run FFprobe on its own queue so storage/UI work never waits on a blocking C call.
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let session = FFprobeKit.executeWithArguments(["-protocol_whitelist", "file,pipe,crypto,data", "-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", url.path])
                // FFprobe writes JSON as AV_LOG_STDERR fragments. Other log levels may be
                // interleaved by the embedded runtime, so getOutput() is not a JSON stream.
                let json = session.getAllLogs().filter { $0.getLevel() == Level.avLogStdErr.rawValue }.map { $0.getMessage() }.joined()
                guard ReturnCode.isSuccess(session.getReturnCode()), let data = json.data(using: .utf8) else {
                    continuation.resume(throwing: ForgeError.message("无法读取此媒体。文件可能损坏、受保护，或当前引擎不支持其编码。")); return
                }
                continuation.resume(returning: data)
            }
        }
        try Task.checkCancellation()
        return try MediaProbeParser.parse(data)
    }
    func capabilities() async throws -> EngineCapabilities {
        let encoders = try await execute(["-hide_banner", "-loglevel", "info", "-encoders"])
        let muxers = try await execute(["-hide_banner", "-loglevel", "info", "-muxers"])
        let hw = try await execute(["-hide_banner", "-loglevel", "info", "-hwaccels"])
        var result = EngineCapabilities()
        result.encoders = EngineCapabilities.parseList(encoders.log, encoders: true)
        result.muxers = EngineCapabilities.parseList(muxers.log, encoders: false)
        result.hardwareAcceleration = hw.log.contains("videotoolbox")
        result.imageDestinations = Set(CGImageDestinationCopyTypeIdentifiers() as! [String])
        result.ready = encoders.success && muxers.success && !result.encoders.isEmpty && !result.muxers.isEmpty
        return result
    }
}

enum HardwareSupport {
    static func canDecode(_ codec: String) -> Bool {
        let types: [String: CMVideoCodecType] = ["h264": kCMVideoCodecType_H264, "hevc": kCMVideoCodecType_HEVC, "mpeg4": kCMVideoCodecType_MPEG4Video, "vp9": 0x76703039, "av1": 0x61763031, "prores": kCMVideoCodecType_AppleProRes422]
        guard let type = types[codec] else { return false }
        return VTIsHardwareDecodeSupported(type)
    }
    static func canEncode(_ codec: String) -> Bool {
        let types: [String: CMVideoCodecType] = ["h264": kCMVideoCodecType_H264, "hevc": kCMVideoCodecType_HEVC, "prores": kCMVideoCodecType_AppleProRes422]
        guard let type = types[codec] else { return false }
        var list: CFArray?
        guard VTCopyVideoEncoderList(nil, &list) == noErr,
              let encoders = list as? [[CFString: Any]] else { return false }
        return encoders.contains { entry in
            (entry[kVTVideoEncoderList_CodecType] as? NSNumber)?.uint32Value == type &&
            (entry[kVTVideoEncoderList_IsHardwareAccelerated] as? Bool == true)
        }
    }
    static func paths(media: MediaSummary, options: ConversionOptions, capabilities: EngineCapabilities) throws -> [ProcessingPath] {
        let decode = options.preferHardware && capabilities.hardwareAcceleration && canDecode(media.videoCodec)
        let encode = options.preferHardware && canEncode(options.videoCodec) && CommandBuilder.videoCandidates(options.videoCodec, hardware: true).contains(where: capabilities.hasEncoder)
        let software = CommandBuilder.videoCandidates(options.videoCodec, hardware: false).contains(where: capabilities.hasEncoder)
        guard encode || software || options.remux else { throw ForgeError.message("此设备与引擎没有可用的目标视频编码器。") }
        var paths = [ProcessingPath(hardwareDecode: decode, hardwareEncode: encode)]
        if options.allowSoftwareFallback {
            if decode { paths.append(.init(hardwareDecode: false, hardwareEncode: encode)) }
            if encode && software {
                if decode { paths.append(.init(hardwareDecode: true, hardwareEncode: false)) }
                paths.append(.init(hardwareDecode: false, hardwareEncode: false))
            }
        }
        return paths
    }
    static func isHardwareFailure(_ log: String) -> Bool {
        let lower = log.lowercased()
        return ["videotoolbox", "hardware accelerator", "hwaccel", "device setup", "hardware decoding"].contains(where: lower.contains)
    }
    static func decodeConfirmed(_ log: String) -> Bool {
        let lower = log.lowercased()
        return lower.contains("format videotoolbox") || lower.contains("using hwaccel videotoolbox") || lower.contains("videotoolbox_vld chosen")
    }
}
