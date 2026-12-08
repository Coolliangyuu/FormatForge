import Foundation
import AVFoundation
import VideoToolbox
import CoreGraphics
import CoreImage

/// Native decoding retains 10-bit HDR. Core Image scales/orients the frame and
/// tone maps in a color-managed floating-point workspace before the 8-bit encode.
enum HDRToneMapper {
    static func convert(input: URL, output: URL, options: ConversionOptions, media: MediaSummary, requireHardware: Bool, progress: @escaping @Sendable (Double) -> Void) async throws {
        try Task.checkCancellation()
        let asset = AVURLAsset(url: input)
        guard let track = try await asset.loadTracks(withMediaType: .video).first else { throw ForgeError.message("系统无法读取 HDR 视频轨道，请使用可被系统解码的 H.264／HEVC 文件。") }
        let duration = try await asset.load(.duration)
        let natural = try await track.load(.naturalSize)
        let transform = try await track.load(.preferredTransform)
        let rect = CGRect(origin: .zero, size: natural).applying(transform)
        let source = CGSize(width: abs(rect.width), height: abs(rect.height))
        guard source.width > 0, source.height > 0, duration.seconds.isFinite, duration.seconds > 0 else { throw ForgeError.message("HDR 视频的尺寸或时长无效。") }
        let target = outputSize(source: source, options: options)
        let rate = options.fps == "原始" ? max(media.fps, 1) : (Double(options.fps) ?? max(media.fps, 1))
        let fps = media.fps > 0 || options.fps != "原始" ? rate : 30
        let frameDuration = CMTime(seconds: 1 / fps, preferredTimescale: 600_000)
        let hlg = media.colorTransfer == "arib-std-b67"
        let scale = min(target.width / source.width, target.height / source.height)
        let fit = transform.concatenating(CGAffineTransform(translationX: -rect.minX, y: -rect.minY))
            .concatenating(CGAffineTransform(scaleX: scale, y: scale))
            .concatenating(CGAffineTransform(translationX: (target.width - source.width * scale) / 2, y: (target.height - source.height * scale) / 2))
        // AV track transforms use top-left coordinates; Core Image uses bottom-left.
        let ciTransform = CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: natural.height)
            .concatenating(fit)
            .concatenating(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: 0, ty: target.height))
        let reader = try AVAssetReader(asset: asset)
        let readerOutput = AVAssetReaderTrackOutput(track: track, outputSettings: [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr10BiPlanarVideoRange])
        readerOutput.alwaysCopiesSampleData = false
        guard reader.canAdd(readerOutput) else { throw ForgeError.message("系统无法为此 HDR 素材创建 SDR 色调映射管线。") }
        reader.add(readerOutput)
        let start = CMTime(seconds: options.startSeconds, preferredTimescale: 60_000)
        let end = options.endSeconds > 0 ? min(options.endSeconds, duration.seconds) : duration.seconds
        guard end > options.startSeconds else { throw ForgeError.message("HDR 视频截取范围无效。") }
        reader.timeRange = CMTimeRange(start: start, duration: CMTime(seconds: end - options.startSeconds, preferredTimescale: 60_000))
        let writer = try AVAssetWriter(outputURL: output, fileType: .mov)
        let color: [String: Any] = [AVVideoColorPrimariesKey: AVVideoColorPrimaries_ITU_R_709_2, AVVideoTransferFunctionKey: AVVideoTransferFunction_ITU_R_709_2, AVVideoYCbCrMatrixKey: AVVideoYCbCrMatrix_ITU_R_709_2]
        var settings: [String: Any] = [AVVideoCodecKey: options.videoCodec == "hevc" ? AVVideoCodecType.hevc : AVVideoCodecType.h264, AVVideoWidthKey: Int(target.width), AVVideoHeightKey: Int(target.height), AVVideoColorPropertiesKey: color, AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: CommandBuilder.resolvedVideoBitrate(options, media: media) * 1000, AVVideoExpectedSourceFrameRateKey: fps]]
        // AVAssetWriter chooses the system VideoToolbox implementation on iOS.
        // The explicit encoder-specification API is only available on macOS.
        #if os(macOS)
        if requireHardware {
            settings[AVVideoEncoderSpecificationKey] = [kVTVideoEncoderSpecification_EnableHardwareAcceleratedVideoEncoder as String: true, kVTVideoEncoderSpecification_RequireHardwareAcceleratedVideoEncoder as String: true]
        }
        #endif
        let writerInput = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        writerInput.expectsMediaDataInRealTime = false
        guard writer.canAdd(writerInput) else { throw ForgeError.message("系统编码器不支持当前 HDR 转 SDR 输出参数。") }
        writer.add(writerInput)
        guard let sourceColor = CGColorSpace(name: hlg ? CGColorSpace.itur_2100_HLG : CGColorSpace.itur_2100_PQ),
              let targetColor = CGColorSpace(name: CGColorSpace.itur_709) else { throw ForgeError.message("系统无法创建 HDR 色彩空间。") }
        var pool: CVPixelBufferPool?
        let attributes: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: Int(target.width), kCVPixelBufferHeightKey as String: Int(target.height), kCVPixelBufferIOSurfacePropertiesKey as String: [:], kCVPixelBufferMetalCompatibilityKey as String: true]
        guard CVPixelBufferPoolCreate(nil, nil, attributes as CFDictionary, &pool) == kCVReturnSuccess, let pool else { throw ForgeError.message("无法创建 SDR 画面缓冲区。") }
        let pipeline = ToneMapPipeline(reader: reader, output: readerOutput, writer: writer, input: writerInput, pool: pool, sourceColor: sourceColor, targetColor: targetColor, start: start, length: end - options.startSeconds, frameDuration: frameDuration, transform: ciTransform, progress: progress)
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in pipeline.start(continuation) }
            try Task.checkCancellation()
        }, onCancel: { pipeline.cancel() })
    }
    private static func outputSize(source: CGSize, options: ConversionOptions) -> CGSize {
        if options.resolution == "自定义" { return CGSize(width: options.customWidth, height: options.customHeight) }
        var ratio = 1.0
        if let shortEdge = Double(options.resolution.replacingOccurrences(of: "p", with: "")) {
            let landscape = source.width >= source.height
            let box = CGSize(width: landscape ? shortEdge * 16 / 9 : shortEdge, height: landscape ? shortEdge : shortEdge * 16 / 9)
            ratio = min(1, min(box.width / source.width, box.height / source.height))
        }
        return CGSize(width: max(2, Int(source.width * ratio) / 2 * 2), height: max(2, Int(source.height * ratio) / 2 * 2))
    }
}

private final class ToneMapPipeline: @unchecked Sendable {
    let reader: AVAssetReader
    let output: AVAssetReaderTrackOutput
    let writer: AVAssetWriter
    let input: AVAssetWriterInput
    let pool: CVPixelBufferPool
    let sourceColor: CGColorSpace
    let targetColor: CGColorSpace
    let context = CIContext(options: [.workingColorSpace: CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!, .cacheIntermediates: false])
    var formatDescription: CMVideoFormatDescription?
    let startTime: CMTime
    let length: Double
    let frameDuration: CMTime
    var frameIndex: Int64 = 0
    let transform: CGAffineTransform
    let frameCount: Int64
    var currentSample: CMSampleBuffer?
    var nextSample: CMSampleBuffer?
    var readerExhausted = false
    let progress: @Sendable (Double) -> Void
    let queue = DispatchQueue(label: "FormatForge.HDRToneMapping", qos: .userInitiated)
    var continuation: CheckedContinuation<Void, Error>?
    var cancelled = false
    var finished = false
    var finishing = false
    var lastProgress: Double = -1
    init(reader: AVAssetReader, output: AVAssetReaderTrackOutput, writer: AVAssetWriter, input: AVAssetWriterInput, pool: CVPixelBufferPool, sourceColor: CGColorSpace, targetColor: CGColorSpace, start: CMTime, length: Double, frameDuration: CMTime, transform: CGAffineTransform, progress: @escaping @Sendable (Double) -> Void) {
        self.reader = reader; self.output = output; self.writer = writer; self.input = input; self.pool = pool; self.sourceColor = sourceColor; self.targetColor = targetColor; startTime = start; self.length = length; self.frameDuration = frameDuration; self.transform = transform; frameCount = max(1, Int64(ceil(length / frameDuration.seconds - 0.000001))); self.progress = progress
    }
    func start(_ continuation: CheckedContinuation<Void, Error>) {
        queue.async {
            self.continuation = continuation
            if self.cancelled { self.finish(.failure(CancellationError())); return }
            guard self.writer.startWriting() else { self.finish(.failure(self.writer.error ?? ForgeError.message("无法启动 SDR 视频编码器。"))); return }
            self.writer.startSession(atSourceTime: self.startTime)
            guard self.reader.startReading() else { self.finish(.failure(ForgeError.message("启动 HDR 解码失败：\(self.reader.error?.localizedDescription ?? "未知错误")"))); return }
            self.input.requestMediaDataWhenReady(on: self.queue) { [weak self] in self?.pump() }
        }
    }
    func cancel() {
        queue.async {
            guard !self.finished else { return }
            self.cancelled = true
            self.reader.cancelReading(); self.writer.cancelWriting()
            if self.continuation != nil { self.finish(.failure(CancellationError())) }
        }
    }
    private func pump() {
        guard !finished, !finishing else { return }
        while input.isReadyForMoreMediaData {
            if cancelled { finish(.failure(CancellationError())); return }
            if frameIndex >= frameCount {
                finishing = true
                input.markAsFinished()
                if reader.status == .reading { reader.cancelReading() }
                currentSample = nil; nextSample = nil
                writer.finishWriting { self.queue.async { self.finish(self.writer.status == .completed ? .success(()) : .failure(self.writer.error ?? ForgeError.message("SDR 编码未完成。"))) } }
                return
            }
            let timestamp = startTime + CMTimeMultiplyByRatio(frameDuration, multiplier: Int32(frameIndex), divisor: 1)
            let sample: CMSampleBuffer
            do { sample = try self.sample(at: timestamp) } catch { finish(.failure(error)); return }
            // Resample by presentation time, then use exact output timestamps
            // so a trim beginning between source frames retains the target CFR.
            var timing = CMSampleTimingInfo(duration: frameDuration, presentationTimeStamp: timestamp, decodeTimeStamp: .invalid)
            var timed: CMSampleBuffer?
            do {
                timed = try autoreleasepool { try toneMap(sample, timing: &timing) }
            } catch { finish(.failure(error)); return }
            guard let timed, input.append(timed) else { finish(.failure(ForgeError.message("SDR 写入失败：\(String(describing: writer.error))"))); return }
            frameIndex += 1
            let value = min(1, Double(frameIndex) / Double(frameCount))
            if value - lastProgress > 0.01 { lastProgress = value; progress(value) }
        }
    }
    private func readFrame() throws -> CMSampleBuffer? {
        let value = autoreleasepool { output.copyNextSampleBuffer() }
        if reader.status == .failed { throw ForgeError.message("HDR 读取失败：\(reader.error?.localizedDescription ?? "未知错误")") }
        if value == nil { readerExhausted = true }
        return value
    }
    private func sample(at time: CMTime) throws -> CMSampleBuffer {
        if currentSample == nil { currentSample = try readFrame() }
        if nextSample == nil && !readerExhausted { nextSample = try readFrame() }
        while let next = nextSample, CMSampleBufferGetPresentationTimeStamp(next) <= time {
            currentSample = next
            nextSample = try readFrame()
        }
        guard let currentSample else { throw ForgeError.message("HDR 视频没有可读取的画面。") }
        return currentSample
    }
    private func toneMap(_ sample: CMSampleBuffer, timing: inout CMSampleTimingInfo) throws -> CMSampleBuffer {
        guard let hdrBuffer = CMSampleBufferGetImageBuffer(sample) else { throw ForgeError.message("HDR 帧没有画面缓冲区。") }
        var buffer: CVPixelBuffer?
        guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &buffer) == kCVReturnSuccess, let buffer else { throw ForgeError.message("SDR 画面内存不足。") }
        // This explicit kernel performs the HDR transfer and tone curve before
        // quantizing to 8-bit. It does not rely on relabeling an HDR sample.
        let image = CIImage(cvPixelBuffer: hdrBuffer, options: [.colorSpace: sourceColor, .toneMapHDRtoSDR: true]).transformed(by: transform)
        let bounds = CGRect(x: 0, y: 0, width: CVPixelBufferGetWidth(buffer), height: CVPixelBufferGetHeight(buffer))
        let composed = image.composited(over: CIImage(color: .black).cropped(to: bounds))
        context.render(composed, to: buffer, bounds: bounds, colorSpace: targetColor)
        CVBufferSetAttachments(buffer, [kCVImageBufferColorPrimariesKey: kCVImageBufferColorPrimaries_ITU_R_709_2, kCVImageBufferTransferFunctionKey: kCVImageBufferTransferFunction_ITU_R_709_2, kCVImageBufferYCbCrMatrixKey: kCVImageBufferYCbCrMatrix_ITU_R_709_2] as CFDictionary, .shouldPropagate)
        if formatDescription == nil {
            guard CMVideoFormatDescriptionCreateForImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescriptionOut: &formatDescription) == noErr else { throw ForgeError.message("无法描述 SDR 画面格式。") }
        }
        var result: CMSampleBuffer?
        guard let formatDescription, CMSampleBufferCreateReadyWithImageBuffer(allocator: kCFAllocatorDefault, imageBuffer: buffer, formatDescription: formatDescription, sampleTiming: &timing, sampleBufferOut: &result) == noErr, let result else { throw ForgeError.message("无法创建 SDR 视频帧。") }
        return result
    }
    private func finish(_ result: Result<Void, Error>) {
        guard !finished else { return }
        finished = true
        currentSample = nil; nextSample = nil
        if case .failure = result { reader.cancelReading(); writer.cancelWriting() }
        continuation?.resume(with: result); continuation = nil
    }
}

/// One native video encode, followed by an FFmpeg stream-copy mux. Audio comes
/// from the original snapshot so native demuxer limitations do not discard it.
enum HDRVideoConverter {
    static func convert(input: URL, output: URL, workspace: URL, options: ConversionOptions, media: MediaSummary, capabilities: EngineCapabilities, runner: FFmpegRunner, progress: @escaping @Sendable (Double, String) -> Void) async throws -> String {
        try CommandBuilder.validate(options, kind: .video, media: media)
        var readable = input
        let nativeTracks = try? await AVURLAsset(url: input).loadTracks(withMediaType: .video)
        if nativeTracks?.isEmpty != false {
            progress(0, "正在准备系统可读取的 HDR 视频流…")
            readable = workspace.appendingPathComponent("hdr-source.mov")
            let result = try await runner.execute(["-hide_banner", "-nostdin", "-n", "-protocol_whitelist", "file,pipe,crypto,data", "-i", input.path, "-map", "0:V:0", "-c:v", "copy", "-an", "-sn", "-dn", "-map_metadata", "0", "-f", "mov", readable.path])
            guard result.success else { throw ForgeError.message("此 HDR 视频无法无损整理为系统可读取的文件：\(String(result.log.suffix(2000)))") }
        }
        let encoded = workspace.appendingPathComponent("sdr-video.mov")
        let hardware = options.preferHardware && HardwareSupport.canEncode(options.videoCodec)
        if options.preferHardware && !hardware && !options.allowSoftwareFallback { throw ForgeError.message("当前设备没有可用的目标硬件编码器，请允许软件回退或选择其他编码。") }
        var label = "系统解码与 HDR→SDR 色调映射 · 系统编码"
        #if os(macOS)
        label = "系统解码与 HDR→SDR 色调映射 · \(hardware ? "硬件编码" : "系统编码")"
        #endif
        let hardwareAttempt = hardware
        do {
            try await HDRToneMapper.convert(input: readable, output: encoded, options: options, media: media, requireHardware: hardwareAttempt) { value in progress(value * 0.94, "正在将 HDR 转为 SDR…") }
        } catch is CancellationError { throw CancellationError() }
        catch {
            #if os(macOS)
            guard hardwareAttempt && options.allowSoftwareFallback else { throw error }
            try? FileManager.default.removeItem(at: encoded)
            try await HDRToneMapper.convert(input: readable, output: encoded, options: options, media: media, requireHardware: false) { value in progress(value * 0.94, "正在使用系统兼容路径转换 HDR…") }
            label = "系统解码与 HDR→SDR 色调映射 · 系统编码回退"
            #else
            throw error
            #endif
        }
        try Task.checkCancellation()
        let mapped = try await runner.probe(encoded)
        guard mapped.hasVideo, !mapped.isHDR, mapped.pixelFormat == "yuv420p" else { throw ForgeError.message("系统未产生预期的 8 位 SDR 视频，已停止保存。") }
        progress(0.95, "正在合并原文件音轨…")
        let arguments = try CommandBuilder.muxToneMappedVideo(video: encoded, audioSource: input, output: output, options: options, media: media, capabilities: capabilities)
        let result = try await runner.execute(arguments)
        if result.cancelled { throw CancellationError() }
        guard result.success else { throw ForgeError.message("SDR 视频合并音轨失败：\(String(result.log.suffix(4000)))") }
        let final = try await runner.probe(output)
        guard !final.isHDR, final.colorTransfer == "bt709", final.colorPrimaries == "bt709" else { throw ForgeError.message("SDR 输出色彩标记校验失败。") }
        return label
    }
}
