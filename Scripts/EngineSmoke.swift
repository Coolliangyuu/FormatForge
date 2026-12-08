import Foundation
import ffmpegkit
import ImageIO
import AVFoundation

@main struct EngineSmoke {
    static func main() async {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("FormatForge-Smoke-" + UUID().uuidString, isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            defer { try? FileManager.default.removeItem(at: directory) }
            let runner = FFmpegRunner()
            let caps = try await runner.capabilities()
            guard caps.ready else { throw ForgeError.message("Engine unavailable") }
            print("PASS engine capability discovery (\(caps.encoders.count) encoders, VideoToolbox=\(caps.hardwareAcceleration))")
            let source = directory.appendingPathComponent("测试 ' with spaces.mp4")
            try await expect(runner, ["-hide_banner", "-f", "lavfi", "-i", "testsrc2=size=320x240:rate=24:duration=2", "-f", "lavfi", "-i", "sine=frequency=440:duration=2", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-c:a", "aac", source.path])
            let media = try await runner.probe(source)
            guard media.hasVideo, media.audioTracks.count == 1, abs(media.duration - 2) < 0.5 else { throw ForgeError.message("FFprobe metadata mismatch") }
            print("PASS real video creation and FFprobe JSON decoding")
            for (kind, id) in [(ConversionKind.extractAudio, "mp3"), (.audio, "wav"), (.audio, "flac"), (.audio, "opus"), (.video, "mkv"), (.video, "webm")] {
                var options = ConversionOptions.defaults(for: kind); options.formatID = id
                if id == "webm" { options.videoCodec = "vp9"; options.videoBitrateKbps = 500 }
                if id == "mkv" { options.remux = true }
                if id == "wav" { options.pcmBits = 24 }
                let format = try FormatCatalog.find(id, kind: kind)
                let destination = directory.appendingPathComponent("converted-\(id).\(format.ext)")
                let args = try CommandBuilder.build(input: source, output: destination, kind: kind, options: options, media: media, capabilities: caps, path: .init(hardwareDecode: false, hardwareEncode: false))
                try await expect(runner, args)
                let probe = try await runner.probe(destination)
                guard probe.duration > 0 else { throw ForgeError.message("Output duration invalid") }
                print("PASS actual \(kind.rawValue) → \(id)")
            }
            let png = directory.appendingPathComponent("image.png")
            try await expect(runner, ["-hide_banner", "-i", source.path, "-frames:v", "1", "-update", "1", png.path])
            var imageOptions = ConversionOptions.defaults(for: .image); imageOptions.imageMaxEdge = 160; imageOptions.preserveAnimation = false
            let jpeg = try FormatCatalog.find("jpeg", kind: .image)
            let jpegURL = directory.appendingPathComponent("image.jpg")
            try ImageConverter.convert(input: png, output: jpegURL, format: jpeg, options: imageOptions)
            guard let image = CGImageSourceCreateWithURL(jpegURL as CFURL, nil), let frame = CGImageSourceCreateImageAtIndex(image, 0, nil), frame.width == 160, frame.height == 120 else { throw ForgeError.message("Image dimensions invalid") }
            print("PASS native PNG → JPEG with resize")
            imageOptions.formatID = "webp"
            let webp = try CommandBuilder.build(input: png, output: directory.appendingPathComponent("image.webp"), kind: .image, options: imageOptions, media: .init(), capabilities: caps, path: .init(hardwareDecode: false, hardwareEncode: false))
            try await expect(runner, webp)
            print("PASS FFmpeg PNG → WebP")
            // Verify displayed dimensions match both native and FFmpeg exports,
            // including odd source dimensions and independent quality changes.
            imageOptions.imageMaxEdge = 0; imageOptions.imageScale = 0.37; imageOptions.formatID = "jpeg"
            let scaled = directory.appendingPathComponent("scaled.jpg")
            try ImageConverter.convert(input: png, output: scaled, format: jpeg, options: imageOptions)
            guard let scaledInfo = ImageConverter.inspect(scaled), scaledInfo.width == 118, scaledInfo.height == 89 else { throw ForgeError.message("Percent image resize mismatch") }
            imageOptions.imageQuality = 0.2
            let lowQuality = directory.appendingPathComponent("low-quality.jpg")
            try ImageConverter.convert(input: png, output: lowQuality, format: jpeg, options: imageOptions)
            guard ImageConverter.inspect(lowQuality)?.width == 118, ImageConverter.inspect(lowQuality)?.height == 89 else { throw ForgeError.message("Quality changed image dimensions") }
            print("PASS independent resolution slider and lossy quality preserve exact displayed dimensions")
            imageOptions.formatID = "webp"
            let scaledWebP = directory.appendingPathComponent("scaled.webp")
            let scaledArgs = try CommandBuilder.build(input: png, output: scaledWebP, kind: .image, options: imageOptions, media: try await runner.probe(png), capabilities: caps, path: .init(hardwareDecode: false, hardwareEncode: false))
            try await expect(runner, scaledArgs)
            let webpInfo = try await runner.probe(scaledWebP)
            guard webpInfo.width == 118, webpInfo.height == 89 else { throw ForgeError.message("FFmpeg resize mismatch") }
            print("PASS FFmpeg WebP matches resolution slider dimensions")
            // Neutral ramps detect a true HDR transfer curve, independently of matrix changes.
            for transfer in ["arib-std-b67", "smpte2084"] {
                let hdr = directory.appendingPathComponent("hdr-\(transfer).mov")
                try await expect(runner, ["-hide_banner", "-f", "lavfi", "-i", "nullsrc=size=320x240:rate=24:duration=2,geq=lum='16+219*X/W':cb=128:cr=128", "-f", "lavfi", "-i", "sine=frequency=880:duration=2", "-c:v", "prores_ks", "-profile:v", "2", "-pix_fmt", "yuv422p10le", "-color_trc", transfer, "-color_primaries", "bt2020", "-colorspace", "bt2020nc", "-c:a", "aac", hdr.path])
                let prepared = directory.appendingPathComponent(transfer == "arib-std-b67" ? "hdr-input.mkv" : "hdr-portrait.mov")
                var prepare = ["-hide_banner", "-i", hdr.path, "-c", "copy"]
                if transfer == "smpte2084" { prepare += ["-metadata:s:v:0", "rotate=90"] }
                prepare.append(prepared.path)
                try await expect(runner, prepare)
                let hdrInfo = try await runner.probe(prepared)
                if let track = try await AVURLAsset(url: hdr).loadTracks(withMediaType: .video).first {
                    let descriptions = try await track.load(.formatDescriptions)
                    let expected = transfer == "arib-std-b67" ? kCVImageBufferTransferFunction_ITU_R_2100_HLG : kCVImageBufferTransferFunction_SMPTE_ST_2084_PQ
                    guard descriptions.contains(where: { (CMFormatDescriptionGetExtension($0, extensionKey: kCMFormatDescriptionExtension_TransferFunction) as? String) == expected as String }) else { throw ForgeError.message("Native HDR fixture signaling mismatch") }
                }
                guard hdrInfo.isHDR else { throw ForgeError.message("HDR fixture is not HDR") }
                var hdrOptions = ConversionOptions.defaults(for: .video)
                hdrOptions.startSeconds = 0.5; hdrOptions.endSeconds = 1.5
                hdrOptions.fps = "15"; hdrOptions.resolution = "自定义"; hdrOptions.customWidth = 160; hdrOptions.customHeight = 120
                if transfer == "smpte2084" { hdrOptions.customWidth = 120; hdrOptions.customHeight = 160 }
                hdrOptions.preserveHDR = false; hdrOptions.videoCodec = transfer == "arib-std-b67" ? "hevc" : "h264"
                let sdr = directory.appendingPathComponent("sdr-\(transfer).mp4")
                let workspace = directory.appendingPathComponent("work-\(transfer)")
                try FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)
                _ = try await HDRVideoConverter.convert(input: prepared, output: sdr, workspace: workspace, options: hdrOptions, media: hdrInfo, capabilities: caps, runner: runner, progress: { _, _ in })
                let sdrInfo = try await runner.probe(sdr)
                guard !sdrInfo.isHDR, sdrInfo.colorTransfer == "bt709", sdrInfo.colorPrimaries == "bt709", sdrInfo.width == hdrOptions.customWidth, sdrInfo.height == hdrOptions.customHeight, abs(sdrInfo.fps - 15) < 0.1, abs(sdrInfo.duration - 1) < 0.2, sdrInfo.audioTracks.count == 1 else { throw ForgeError.message("SDR output mismatch: \(sdrInfo)") }
                // Compare decoded RGB against a no-color-conversion scale. A tag-only
                // change would leave the same pixels (within codec quantization).
                let mappedRGB = directory.appendingPathComponent("mapped-\(transfer).rgb")
                let unchangedRGB = directory.appendingPathComponent("unchanged-\(transfer).rgb")
                try await expect(runner, ["-hide_banner", "-i", sdr.path, "-frames:v", "1", "-pix_fmt", "rgb24", "-f", "rawvideo", mappedRGB.path])
                try await expect(runner, ["-hide_banner", "-ss", "0.5", "-i", prepared.path, "-vf", "scale=\(hdrOptions.customWidth):\(hdrOptions.customHeight):out_color_matrix=bt709,setparams=color_primaries=bt709:color_trc=bt709:colorspace=bt709", "-frames:v", "1", "-pix_fmt", "rgb24", "-f", "rawvideo", unchangedRGB.path])
                let mapped = [UInt8](try Data(contentsOf: mappedRGB)); let unchanged = [UInt8](try Data(contentsOf: unchangedRGB))
                guard mapped.count == unchanged.count else { throw ForgeError.message("RGB sizes differ") }
                let difference = zip(mapped, unchanged).reduce(0.0) { $0 + abs(Double($1.0) - Double($1.1)) } / Double(mapped.count)
                if transfer == "smpte2084" {
                    let width = hdrOptions.customWidth, height = hdrOptions.customHeight
                    let row = (0..<width).map { Int(mapped[($0 + width * (height / 2)) * 3]) }
                    let column = (0..<height).map { Int(mapped[((width / 2) + width * $0) * 3]) }
                    guard row.max()! - row.min()! < 10, column.max()! - column.min()! > 50 else { throw ForgeError.message("Portrait transform did not rotate pixels") }
                }
                guard difference > 5 else { throw ForgeError.message("HDR conversion did not measurably transform pixels: \(difference)") }
                print("PASS native \(transfer) → \(hdrOptions.videoCodec) SDR: BT.709, resized, FPS, trimmed audio, pixel change=\(String(format: "%.1f", difference))")
                if transfer == "smpte2084" {
                    var cancelOptions = ConversionOptions.defaults(for: .video)
                    cancelOptions.fps = "60"; cancelOptions.resolution = "自定义"; cancelOptions.customWidth = 1280; cancelOptions.customHeight = 720
                    let cancelTask = Task { try await HDRToneMapper.convert(input: hdr, output: directory.appendingPathComponent("cancel-hdr.mov"), options: cancelOptions, media: hdrInfo, requireHardware: false, progress: { _ in }) }
                    try await Task.sleep(nanoseconds: 20_000_000)
                    cancelTask.cancel()
                    do { try await cancelTask.value; throw ForgeError.message("HDR cancellation did not propagate") }
                    catch is CancellationError { print("PASS native HDR pipeline cancellation") }
                }
            }
            let longJob = Task { try await runner.execute(["-hide_banner", "-re", "-f", "lavfi", "-i", "sine=frequency=440:duration=30", "-c:a", "pcm_s16le", directory.appendingPathComponent("cancel.wav").path]) }
            try await Task.sleep(nanoseconds: 250_000_000)
            longJob.cancel()
            do { _ = try await longJob.value; throw ForgeError.message("Cancellation did not propagate") }
            catch is CancellationError { print("PASS active native conversion cancellation") }
            print("ENGINE SMOKE: ALL CHECKS PASSED")
        } catch { print("ENGINE SMOKE FAILED: \(error)"); exit(1) }
    }
    static func expect(_ runner: FFmpegRunner, _ args: [String]) async throws {
        let result = try await runner.execute(args)
        guard result.success else { throw ForgeError.message(String(result.log.suffix(4000))) }
    }
}
