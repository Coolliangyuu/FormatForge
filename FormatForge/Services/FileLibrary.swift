import Foundation
import UniformTypeIdentifiers

struct LibraryFile: Identifiable, Hashable {
    var url: URL
    var size: Int64
    var modified: Date
    var id: String { FileIdentity.key(url) }
    var name: String { url.lastPathComponent }
    var typeLabel: String { url.pathExtension.uppercased() }
    var symbol: String {
        let type = UTType(filenameExtension: url.pathExtension)
        if type?.conforms(to: .image) == true { return "photo.fill" }
        if type?.conforms(to: .audio) == true { return "waveform" }
        if type?.conforms(to: .movie) == true { return "video.fill" }
        return "doc.fill"
    }
}

struct FileLibrary: Sendable {
    let root: URL
    var imports: URL { root.appendingPathComponent("导入文件", isDirectory: true) }
    var exports: URL { root.appendingPathComponent("转换完成", isDirectory: true) }
    var staging: URL { root.appendingPathComponent(".转换中", isDirectory: true) }
    init(root: URL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]) {
        self.root = FileIdentity.canonicalURL(root)
    }
    func prepare() throws {
        for directory in [imports, exports, staging] { try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true) }
        // Interrupted outputs must never look like completed media in Files.
        for file in try FileManager.default.contentsOfDirectory(at: staging, includingPropertiesForKeys: nil) { try? FileManager.default.removeItem(at: file) }
    }
    func contains(_ url: URL) -> Bool {
        let path = url.standardizedFileURL.resolvingSymlinksInPath().path
        return path.hasPrefix(root.standardizedFileURL.resolvingSymlinksInPath().path + "/")
    }
    func relative(_ url: URL) throws -> String {
        guard contains(url) else { throw ForgeError.message("文件不在应用的文稿目录中。") }
        return String(FileIdentity.key(url).dropFirst(FileIdentity.key(root).count + 1))
    }
    func resolve(_ path: String) throws -> URL {
        let url = root.appendingPathComponent(path).standardizedFileURL
        guard contains(url) else { throw ForgeError.message("文件路径无效。") }
        return url
    }
    func importFile(_ source: URL) throws -> URL {
        if contains(source), !source.path.contains("/Inbox/") { return FileIdentity.canonicalURL(source) }
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        let destination = uniqueURL(in: imports, stem: source.deletingPathExtension().lastPathComponent, ext: source.pathExtension)
        var coordinateError: NSError?
        var copyError: Error?
        NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinateError) { readable in
            do {
                let values = try readable.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
                guard values.isRegularFile == true else { throw ForgeError.message("请选择文件，暂不支持导入文件夹。") }
                try FileManager.default.copyItem(at: readable, to: destination)
            } catch { copyError = error }
        }
        if let error = coordinateError ?? copyError as NSError? { try? FileManager.default.removeItem(at: destination); throw error }
        guard FileManager.default.fileExists(atPath: destination.path) else { throw ForgeError.message("导入未完成，请确认 iCloud 文件已下载。") }
        return destination
    }
    func uniqueURL(in directory: URL, stem: String, ext: String) -> URL {
        let safe = String(stem.replacingOccurrences(of: "/", with: "_").prefix(100))
        var index = 0
        var candidate: URL
        repeat {
            candidate = directory.appendingPathComponent(index == 0 ? safe : "\(safe) (\(index))").appendingPathExtension(ext)
            index += 1
        } while FileManager.default.fileExists(atPath: candidate.path)
        return candidate
    }
    func list() -> [LibraryFile] {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey], options: [.skipsHiddenFiles, .skipsPackageDescendants]) else { return [] }
        return enumerator.compactMap { item -> LibraryFile? in
            guard let url = item as? URL, contains(url), let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey]), values.isRegularFile == true else { return nil }
            return .init(url: url, size: Int64(values.fileSize ?? 0), modified: values.contentModificationDate ?? .distantPast)
        }.sorted { $0.modified > $1.modified }
    }
    func delete(_ url: URL) throws {
        guard contains(url) else { throw ForgeError.message("无法删除此位置的文件。") }
        var coordinationError: NSError?
        var removalError: Error?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordinationError) { coordinated in
            do { try FileManager.default.removeItem(at: coordinated) } catch { removalError = error }
        }
        if let error = coordinationError ?? removalError as NSError? { throw error }
    }
}
