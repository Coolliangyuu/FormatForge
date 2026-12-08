import Foundation
import Testing
@testable import FormatForgeCore

struct Version110Tests {
    @Test func originalRatesRotationAndAudioMetadata() throws {
        let data = Data(#"{"format":{"duration":"10.0","size":"10000000","bit_rate":"8000000"},"streams":[{"codec_type":"video","codec_name":"hevc","width":1920,"height":1080,"avg_frame_rate":"30000/1001","bit_rate":"7654321","side_data_list":[{"rotation":-90},{"side_data_type":"DOVI configuration record"}]},{"codec_type":"audio","codec_name":"aac","channels":2,"bit_rate":"245678","sample_rate":"48000","bits_per_raw_sample":"24"}]}"#.utf8)
        let m = try MediaProbeParser.parse(data)
        #expect(m.videoBitrate == 7_654_321); #expect(!m.videoBitrateEstimated)
        #expect(m.displayedWidth == 1080); #expect(m.displayedHeight == 1920)
        #expect(m.isHDR); #expect(m.dolbyVision)
        #expect(m.audioTracks.first?.sampleRate == 48000)
        #expect(m.audioTracks.first?.bitrate == 245678); #expect(m.audioTracks.first?.bitDepth == 24)
    }
    @Test func bitrateEstimateIsMarked() throws {
        let m = try MediaProbeParser.parse(Data(#"{"format":{"duration":"10","size":"1000000"},"streams":[{"codec_type":"video","codec_name":"h264"},{"codec_type":"audio","codec_name":"aac","bit_rate":"128000"}]}"#.utf8))
        #expect(m.videoBitrate == 672_000); #expect(m.videoBitrateEstimated)
    }
    @Test func defaultBitrateResolvesForEachSourceAndAllowsOverride() {
        var o = ConversionOptions.defaults(for: .video)
        var a = MediaSummary(); a.videoBitrate = 12_345_000
        a.audioTracks = [.init(ordinal: 0, codec: "aac", language: "zho", channels: 2, bitrate: 256_000)]
        var b = a; b.videoBitrate = 3_210_000; b.audioTracks[0].bitrate = 128_000
        #expect(CommandBuilder.resolvedVideoBitrate(o, media: a) == 12345)
        #expect(CommandBuilder.resolvedVideoBitrate(o, media: b) == 3210)
        #expect(CommandBuilder.resolvedAudioBitrate(o, media: a, codec: "aac") == 256)
        #expect(CommandBuilder.resolvedAudioBitrate(o, media: b, codec: "aac") == 128)
        o.videoBitrateKbps = 4000; o.audioBitrateKbps = 192
        #expect(CommandBuilder.resolvedVideoBitrate(o, media: b) == 4000)
        #expect(CommandBuilder.resolvedAudioBitrate(o, media: b, codec: "aac") == 192)
    }
    @Test func legacyQueueOptionsRemainDecodable() throws {
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(ConversionOptions.defaults(for: .image))) as! [String: Any]
        json.removeValue(forKey: "imageScale"); json.removeValue(forKey: "preserveHDR")
        let options = try JSONDecoder().decode(ConversionOptions.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(options.imageScale == nil); #expect(options.keepsHDR)
    }
    @Test func qualityAndResolutionAreIndependent() {
        let source = ImageSummary(width: 4033, height: 3025, frames: 1, bytes: 0, format: "jpeg")
        var o = ConversionOptions.defaults(for: .image)
        #expect(o.imageQuality == 1)
        o.imageScale = 0.5
        #expect(source.outputSize(options: o).width == 2017)
        #expect(source.outputSize(options: o).height == 1513)
        o.imageQuality = 0.1
        #expect(source.outputSize(options: o).width == 2017)
        o.imageScale = 0.01
        #expect(source.outputSize(options: o).width == 40)
    }
    @Test func importAndLibraryAliasesHaveOneSelection() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: root) }
        let file = root.appendingPathComponent("中文 file.mp4")
        try Data([1]).write(to: file)
        let alias = root.appendingPathComponent("alias.mp4")
        try fm.createSymbolicLink(at: alias, withDestinationURL: file)
        var selection = FileSelection([alias])
        #expect(selection.contains(file)); #expect(selection.count == 1)
        selection.select([file]); #expect(selection.count == 1)
        selection.toggle(file); #expect(selection.isEmpty)
        selection.toggle(alias); #expect(selection.count == 1)
    }
    @Test func hdrSDRRoutingAndMuxDoNotReencodeVideo() throws {
        var media = MediaSummary(); media.videoCodec = "hevc"; media.colorTransfer = "arib-std-b67"; media.duration = 10
        media.audioTracks = [.init(ordinal: 0, codec: "aac", language: "zho", channels: 2, bitrate: 192_000)]
        var o = ConversionOptions.defaults(for: .video); o.videoCodec = "hevc"
        #expect(!CommandBuilder.needsToneMapping(options: o, media: media, kind: .video))
        o.preserveHDR = false
        #expect(CommandBuilder.needsToneMapping(options: o, media: media, kind: .video))
        o.videoCodec = "h264"; o.startSeconds = 1; o.endSeconds = 3
        try CommandBuilder.validate(o, kind: .video, media: media)
        let args = try CommandBuilder.muxToneMappedVideo(video: URL(fileURLWithPath: "/sdr.mov"), audioSource: URL(fileURLWithPath: "/hdr.mov"), output: URL(fileURLWithPath: "/output.mp4"), options: o, media: media, capabilities: .init(encoders: ["aac"]))
        #expect(args[args.firstIndex(of: "-c:v")! + 1] == "copy")
        #expect(args.contains("1:a:0")); #expect(!args.contains("-vf"))
        #expect(args[args.firstIndex(of: "-t")! + 1] == "2.000")
        media.colorTransfer = "bt709"
        #expect(!CommandBuilder.needsToneMapping(options: o, media: media, kind: .video))
    }
}
