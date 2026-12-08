import Foundation

struct OutputFormat: Identifiable {
    let id: String
    let name: String
    let ext: String
    let muxer: String
    let codecs: [String]
    let audioDefault: String
    let imageUTI: String?
    let note: String
    init(_ id: String, _ name: String, _ ext: String? = nil, _ muxer: String, _ codecs: [String] = [], _ audio: String = "", uti: String? = nil, note: String = "") {
        self.id = id; self.name = name; self.ext = ext ?? id; self.muxer = muxer
        self.codecs = codecs; self.audioDefault = audio; self.imageUTI = uti; self.note = note
    }
    func availability(kind: ConversionKind, capabilities: EngineCapabilities) -> Bool {
        if kind == .image, let uti = imageUTI, capabilities.imageDestinations.contains(uti) { return true }
        guard capabilities.ready, capabilities.muxers.contains(muxer) else { return false }
        if kind == .image { return codecs.contains(where: capabilities.hasEncoder) }
        if kind.isAudio { return CommandBuilder.audioCandidates(audioDefault).contains(where: capabilities.hasEncoder) }
        return codecs.contains { !CommandBuilder.videoCandidates($0, hardware: true).filter(capabilities.hasEncoder).isEmpty || !CommandBuilder.videoCandidates($0, hardware: false).filter(capabilities.hasEncoder).isEmpty }
    }
}

enum FormatCatalog {
    static let videos: [OutputFormat] = [
        .init("mp4", "MP4", nil, "mp4", ["h264", "hevc", "mpeg4", "av1"], "aac"),
        .init("mov", "MOV", nil, "mov", ["h264", "hevc", "prores", "mjpeg"], "aac"),
        .init("mkv", "MKV", nil, "matroska", ["h264", "hevc", "vp9", "av1", "ffv1", "mpeg4"], "aac"),
        .init("webm", "WebM", nil, "webm", ["vp9", "vp8", "av1"], "opus"),
        .init("avi", "AVI", nil, "avi", ["mpeg4", "mjpeg", "ffv1"], "mp3"),
        .init("m4v", "M4V", nil, "ipod", ["h264", "mpeg4"], "aac"),
        .init("mpeg", "MPEG", "mpg", "mpeg", ["mpeg2video", "mpeg1video"], "mp2"),
        .init("ts", "MPEG-TS", nil, "mpegts", ["h264", "hevc", "mpeg2video"], "aac"),
        .init("m2ts", "M2TS", nil, "mpegts", ["h264", "mpeg2video"], "ac3"),
        .init("flv", "FLV", nil, "flv", ["h264", "flv1"], "aac"),
        .init("wmv", "WMV", nil, "asf", ["wmv2"], "wmav2"),
        .init("ogv", "OGV", nil, "ogg", ["theora"], "vorbis"),
        .init("3gp", "3GP", nil, "3gp", ["h264", "mpeg4"], "aac"),
        .init("3g2", "3G2", nil, "3g2", ["h264", "mpeg4"], "aac")
    ]
    static let audios: [OutputFormat] = [
        .init("mp3", "MP3", nil, "mp3", [], "mp3"),
        .init("m4a", "M4A · AAC", nil, "ipod", [], "aac"),
        .init("aac", "AAC", nil, "adts", [], "aac"),
        .init("wav", "WAV · PCM", nil, "wav", [], "pcm"),
        .init("flac", "FLAC · 无损", nil, "flac", [], "flac"),
        .init("alac", "M4A · Apple 无损", "m4a", "ipod", [], "alac"),
        .init("aiff", "AIFF · PCM", "aiff", "aiff", [], "pcm_be"),
        .init("ogg", "OGG · Vorbis", nil, "ogg", [], "vorbis"),
        .init("opus", "Opus", nil, "opus", [], "opus"),
        .init("wma", "WMA", nil, "asf", [], "wmav2"),
        .init("ac3", "AC-3", nil, "ac3", [], "ac3"),
        .init("eac3", "E-AC-3", nil, "eac3", [], "eac3"),
        .init("caf", "CAF · PCM", nil, "caf", [], "pcm"),
        .init("au", "AU · PCM", nil, "au", [], "pcm_be"),
        .init("mp2", "MP2", nil, "mp2", [], "mp2"),
        .init("wv", "WavPack · 无损", nil, "wv", [], "wavpack"),
        .init("amr", "AMR-NB", nil, "amr", [], "amr_nb", note: "固定为 8 kHz、单声道、12.2 kbps"),
        .init("amrwb", "AMR-WB", "amr", "amr", [], "amr_wb", note: "固定为 16 kHz、单声道、23.85 kbps")
    ]
    static let images: [OutputFormat] = [
        .init("jpeg", "JPEG", "jpg", "image2", ["mjpeg"], uti: "public.jpeg"),
        .init("png", "PNG", nil, "image2", ["png"], uti: "public.png"),
        .init("heic", "HEIC", nil, "heif", [], uti: "public.heic"),
        .init("webp", "WebP", nil, "webp", ["libwebp", "libwebp_anim"]),
        .init("tiff", "TIFF", "tiff", "image2", ["tiff"], uti: "public.tiff"),
        .init("bmp", "BMP", nil, "image2", ["bmp"], uti: "com.microsoft.bmp"),
        .init("gif", "GIF · 支持动图", nil, "gif", ["gif"], uti: "com.compuserve.gif"),
        .init("avif", "AVIF", nil, "avif", ["libaom-av1", "libsvtav1", "librav1e"], uti: "public.avif"),
        .init("jp2", "JPEG 2000", nil, "image2", ["jpeg2000"], uti: "public.jpeg-2000"),
        .init("jxl", "JPEG XL", nil, "image2", ["libjxl"], uti: "public.jpeg-xl"),
        .init("tga", "TGA", nil, "image2", ["targa"], uti: "com.truevision.tga-image"),
        .init("ico", "ICO", nil, "ico", ["bmp"], uti: "com.microsoft.ico"),
        .init("exr", "OpenEXR", nil, "image2", ["exr"], uti: "com.ilm.openexr-image"),
        .init("pbm", "PBM", nil, "image2", ["pbm"]),
        .init("pgm", "PGM", nil, "image2", ["pgm"]),
        .init("ppm", "PPM", nil, "image2", ["ppm"]),
        .init("pam", "PAM", nil, "image2", ["pam"]),
        .init("qoi", "QOI", nil, "image2", ["qoi"])
    ]
    static func formats(for kind: ConversionKind) -> [OutputFormat] { kind == .image ? images : (kind.isAudio ? audios : videos) }
    static func find(_ id: String, kind: ConversionKind) throws -> OutputFormat {
        guard let format = formats(for: kind).first(where: { $0.id == id }) else { throw ForgeError.message("请选择有效的输出格式。") }
        return format
    }
    static let videoNames = ["h264":"H.264 · 兼容优先", "hevc":"HEVC / H.265 · 小体积", "mpeg4":"MPEG-4", "vp8":"VP8", "vp9":"VP9", "av1":"AV1", "prores":"Apple ProRes", "mjpeg":"Motion JPEG", "ffv1":"FFV1 · 无损", "mpeg2video":"MPEG-2", "mpeg1video":"MPEG-1", "wmv2":"WMV 8", "flv1":"FLV1", "theora":"Theora"]
    static let inputDescription = "输入由实际文件内容检测：常见视频 MP4、MOV、MKV、AVI、WebM、FLV、WMV、TS、M2TS、MPEG、3GP、M4V、VOB、MXF；音频 MP3、AAC、M4A、WAV、FLAC、ALAC、AIFF、OGG、Opus、WMA、AC3、DTS、APE、WavPack、AMR；图片 JPEG、PNG、HEIC、HEIF、WebP、GIF、TIFF、BMP、AVIF、JPEG 2000、TGA、EXR，以及 ImageIO 可读取的部分相机 RAW。实际支持取决于当前引擎与文件编码。受保护媒体不支持转换；MIDI 不是采样音频，1.1.0 不提供音源渲染。"
}
