import Foundation
import Testing
@testable import FormatForgeCore

struct ConversionTests {
    let input = URL(fileURLWithPath: "/documents/中文 ' $() spaced.mov")
    let output = URL(fileURLWithPath: "/documents/result.mp4")
    var media: MediaSummary {
        var m = MediaSummary(); m.duration = 120; m.videoCodec = "h264"; m.width = 1920; m.height = 1080
        m.audioTracks = [.init(ordinal: 0, codec: "aac", language: "eng", channels: 2)]
        return m
    }
    var caps: EngineCapabilities {
        .init(encoders: ["h264_videotoolbox", "hevc_videotoolbox", "libx264", "aac", "alac", "libmp3lame", "libopus", "libvorbis", "pcm_s16le", "pcm_s24le", "pcm_s16be", "flac", "mpeg4", "mjpeg", "png", "libvpx-vp9"], muxers: ["mp4", "mov", "matroska", "mp3", "wav", "opus", "ogg", "image2", "ipod", "webm"], hardwareAcceleration: true, imageDestinations: ["public.png"], ready: true)
    }
    func build(_ options: ConversionOptions = .defaults(for: .video), kind: ConversionKind = .video, source: MediaSummary? = nil, path: ProcessingPath = .init(hardwareDecode: true, hardwareEncode: true)) throws -> [String] {
        try CommandBuilder.build(input: input, output: output, kind: kind, options: options, media: source ?? media, capabilities: caps, path: path)
    }
    func value(_ flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }; return arguments[index + 1]
    }
    @Test func hardwareDecodeBeforeInputAndStrictEncode() throws {
        let args = try build()
        #expect(args.firstIndex(of: "-hwaccel")! < args.firstIndex(of: "-i")!)
        #expect(value("-hwaccel", in: args) == "videotoolbox")
        #expect(value("-c:v", in: args) == "h264_videotoolbox")
        #expect(value("-allow_sw", in: args) == "0")
    }
    @Test func extractionSkipsVideoDecoding() throws {
        let args = try build(.defaults(for: .extractAudio), kind: .extractAudio)
        #expect(!args.contains("-hwaccel")); #expect(args.contains("-vn"))
        #expect(value("-c:a", in: args) == "libmp3lame")
    }
    @Test func softwarePathPreservesRequestedCodec() throws {
        let args = try build(path: .init(hardwareDecode: false, hardwareEncode: false))
        #expect(value("-c:v", in: args) == "libx264")
        #expect(!args.contains("-hwaccel")); #expect(!args.contains("-allow_sw"))
    }
    @Test func remuxDoesNotDecodeOrReencode() throws {
        var o = ConversionOptions.defaults(for: .video); o.remux = true
        let args = try build(o)
        #expect(value("-c", in: args) == "copy")
        for flag in ["-hwaccel", "-c:v", "-vf", "-b:v", "-b:a", "-pix_fmt"] { #expect(!args.contains(flag)) }
    }
    @Test func remuxMuteDropsAudio() throws {
        var o = ConversionOptions.defaults(for: .video); o.remux = true; o.mute = true
        let args = try build(o)
        #expect(args.contains("-an")); #expect(!args.contains("0:a:0"))
    }
    @Test func filenameRemainsSingleArgument() throws {
        let args = try build()
        #expect(args.filter { $0 == input.path }.count == 1)
        #expect(value("-i", in: args) == input.path)
        #expect(args.last == output.path)
    }
    @Test func invalidDimensionsRejected() {
        var o = ConversionOptions.defaults(for: .video); o.resolution = "自定义"; o.customWidth = 1919
        #expect(throws: (any Error).self) { try build(o) }
    }
    @Test func invalidTrimRejected() {
        var o = ConversionOptions.defaults(for: .video); o.startSeconds = 20; o.endSeconds = 10
        #expect(throws: (any Error).self) { try build(o) }
        o.startSeconds = .nan
        #expect(throws: (any Error).self) { try build(o) }
    }
    @Test func trimDurationUsesDifference() throws {
        var o = ConversionOptions.defaults(for: .video); o.startSeconds = 10.5; o.endSeconds = 30.25
        let args = try build(o)
        #expect(value("-ss", in: args) == "10.500"); #expect(value("-t", in: args) == "19.750")
    }
    @Test func missingAudioRejected() {
        var m = media; m.audioTracks = []
        #expect(throws: (any Error).self) { try build(.defaults(for: .audio), kind: .audio, source: m) }
    }
    @Test func incompatibleAudioCodecRejected() {
        var o = ConversionOptions.defaults(for: .video); o.audioCodec = "opus"
        #expect(throws: (any Error).self) { try build(o) }
    }
    @Test func hdrNotSilentlyConvertedToEightBit() throws {
        var m = media; m.colorTransfer = "smpte2084"; m.colorPrimaries = "bt2020"; m.colorSpace = "bt2020nc"
        #expect(throws: (any Error).self) { try build(source: m) }
        var o = ConversionOptions.defaults(for: .video); o.videoCodec = "hevc"
        let args = try build(o, source: m)
        #expect(value("-pix_fmt", in: args) == "p010le")
        #expect(value("-color_trc", in: args) == "smpte2084")
    }
    @Test func portraitResolutionKeepsOrientation() throws {
        var m = media; m.width = 2160; m.height = 3840
        var o = ConversionOptions.defaults(for: .video); o.resolution = "1080p"
        let filter = value("-vf", in: try build(o, source: m)) ?? ""
        #expect(filter.contains("min(iw,1080)")); #expect(filter.contains("min(ih,1920)"))
    }
    @Test func pcmBitDepthAppliedAndBitrateOmitted() throws {
        var o = ConversionOptions.defaults(for: .audio); o.formatID = "wav"; o.pcmBits = 24
        let args = try build(o, kind: .audio)
        #expect(value("-c:a", in: args) == "pcm_s24le"); #expect(!args.contains("-b:a"))
    }
    @Test func coverArtIsNotPrimaryVideo() throws {
        let data = Data(#"{"format":{"duration":"12.5"},"streams":[{"codec_type":"video","codec_name":"mjpeg","disposition":{"attached_pic":1}},{"codec_type":"video","codec_name":"hevc","width":1080,"height":1920,"avg_frame_rate":"30000/1001","color_transfer":"arib-std-b67"},{"codec_type":"audio","codec_name":"aac","channels":2,"tags":{"language":"zho"}}]}"#.utf8)
        let m = try MediaProbeParser.parse(data)
        #expect(m.videoCodec == "hevc"); #expect(m.isHDR); #expect(m.audioTracks.first?.language == "zho")
        #expect(abs(m.fps - 29.97003) < 0.001); #expect(m.duration == 12.5)
    }
    @Test func runtimeListsAreParsedWithoutLegends() {
        let encoders = "Encoders:\n V..... = Video\n V....D h264_videotoolbox H.264\n A..... aac AAC\n V..... libx264 H.264"
        #expect(EngineCapabilities.parseList(encoders, encoders: true) == ["h264_videotoolbox", "aac", "libx264"])
        let muxers = " E mp4 MP4\n DE matroska,webm Matroska\n D mov MOV"
        #expect(EngineCapabilities.parseList(muxers, encoders: false) == ["mp4", "matroska", "webm"])
    }
    @Test func availabilityReflectsActualEngine() throws {
        let mp3 = try FormatCatalog.find("mp3", kind: .audio)
        #expect(mp3.availability(kind: .audio, capabilities: caps))
        #expect(!mp3.availability(kind: .audio, capabilities: .init()))
        let png = try FormatCatalog.find("png", kind: .image)
        var nativeOnly = EngineCapabilities(); nativeOnly.imageDestinations = ["public.png"]
        #expect(png.availability(kind: .image, capabilities: nativeOnly))
    }
    @Test func formatIDsUniquePerCategory() {
        for kind in ConversionKind.allCases {
            let ids = FormatCatalog.formats(for: kind).map(\.id)
            #expect(ids.count == Set(ids).count)
        }
    }
}
