import Foundation

struct FileIdentity {
    static func canonicalURL(_ url: URL) -> URL { url.standardizedFileURL.resolvingSymlinksInPath() }
    static func key(_ url: URL) -> String { canonicalURL(url).path.precomposedStringWithCanonicalMapping }
}
struct FileSelection {
    private(set) var ids: Set<String> = []
    init(_ urls: [URL] = []) { select(urls) }
    var count: Int { ids.count }
    var isEmpty: Bool { ids.isEmpty }
    var urls: [URL] { ids.sorted().map { URL(fileURLWithPath: $0) } }
    func contains(_ url: URL) -> Bool { ids.contains(FileIdentity.key(url)) }
    mutating func select(_ urls: [URL]) { ids.formUnion(urls.map(FileIdentity.key)) }
    mutating func toggle(_ url: URL) {
        let id = FileIdentity.key(url)
        if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }
    }
}
struct ImageSummary: Sendable {
    var width: Int
    var height: Int
    var frames: Int
    var bytes: Int64
    var format: String
    func outputSize(options: ConversionOptions) -> (width: Int, height: Int) {
        Self.outputSize(width: width, height: height, scale: options.imageScale ?? 1, maxEdge: options.imageMaxEdge)
    }
    static func outputSize(width: Int, height: Int, scale: Double, maxEdge: Int) -> (width: Int, height: Int) {
        guard width > 0 && height > 0 else { return (0, 0) }
        let cap = maxEdge > 0 ? min(Double(maxEdge) / Double(max(width, height)), 1) : 1
        let ratio = min(max(scale.isFinite ? scale : 1, 0.01), 1) * cap
        return (max(1, Int((Double(width) * ratio).rounded())), max(1, Int((Double(height) * ratio).rounded())))
    }
}
enum SourceLabels {
    static func bitrate(_ bps: Int64, estimated: Bool = false) -> String {
        guard bps > 0 else { return "未提供" }
        return "\(estimated ? "约 " : "")\(String(format: "%.0f", Double(bps) / 1000)) kbps"
    }
    static func fps(_ value: Double) -> String { value > 0 ? String(format: "%.3f fps", value) : "未提供" }
    static func duration(_ value: Double) -> String {
        guard value > 0 else { return "未提供" }
        let seconds = Int(value.rounded()); return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
