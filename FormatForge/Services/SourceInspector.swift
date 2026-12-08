import Foundation

struct SourceInspection: Identifiable, Sendable {
    let url: URL
    var media: MediaSummary?
    var image: ImageSummary?
    var error: String?
    var id: String { FileIdentity.key(url) }
    var name: String { url.lastPathComponent }
}

enum SourceInspector {
    static func inspect(_ url: URL, kind: ConversionKind, runner: FFmpegRunner) async -> SourceInspection {
        if kind == .image {
            let image = await Task.detached(priority: .userInitiated) { ImageConverter.inspect(url) }.value
            if let image { return .init(url: url, image: image) }
        }
        do {
            let media = try await runner.probe(url)
            let image: ImageSummary? = kind == .image && media.width > 0 ? .init(width: media.displayedWidth, height: media.displayedHeight, frames: 1, bytes: media.bytes, format: media.videoCodec.uppercased()) : nil
            return .init(url: url, media: media, image: image)
        } catch { return .init(url: url, error: error.localizedDescription) }
    }
}
