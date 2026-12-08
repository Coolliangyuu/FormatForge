import Foundation
import ffmpegkit
import ImageIO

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
