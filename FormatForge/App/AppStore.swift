import SwiftUI
import UIKit
import ImageIO

@MainActor
final class AppStore: ObservableObject {
    @Published var files: [LibraryFile] = []
    @Published var jobs: [ConversionJob] = []
    @Published var capabilities = EngineCapabilities()
    @Published var errorMessage: String?
    @Published var engineMessage = "正在检测转换引擎…"
    @Published var selectedTab = 0
    @Published var importing = false
    let library = FileLibrary()
    let runner = FFmpegRunner()
    private var worker: Task<Void, Never>?
    private var foreground = true
    private var stateURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("conversion-jobs.json")
    }
    init() {
        do { try library.prepare() } catch { errorMessage = error.localizedDescription }
        if let data = try? Data(contentsOf: stateURL), var restored = try? JSONDecoder().decode([ConversionJob].self, from: data) {
            for index in restored.indices where [.running, .inspecting].contains(restored[index].state) {
                restored[index].state = .failed
                restored[index].message = "上次转换被系统中断，可点击重试。"
                restored[index].progress = 0
            }
            jobs = restored
        }
        refreshFiles()
        Task { await detectEngine() }
    }
    func detectEngine() async {
        do {
            capabilities = try await runner.capabilities()
            engineMessage = capabilities.ready ? "转换引擎就绪 · \(capabilities.encoders.count) 个编码器" : "转换引擎未就绪；系统图片转换仍可使用"
        } catch { engineMessage = "引擎检测失败：\(error.localizedDescription)" }
        // Native image conversion remains usable if a binary engine is unavailable.
        capabilities.imageDestinations = Set(CGImageDestinationCopyTypeIdentifiers() as! [String])
        startNext()
    }
    func refreshFiles() { files = library.list() }
    func importFiles(_ urls: [URL]) async -> [URL] {
        importing = true
        defer { importing = false; refreshFiles() }
        var results: [URL] = []
        for url in urls {
            do {
                let library = self.library
                let imported = try await Task.detached(priority: .userInitiated) { try library.importFile(url) }.value
                results.append(imported)
            } catch { errorMessage = "\(url.lastPathComponent)：\(error.localizedDescription)" }
        }
        return results
    }
    func enqueue(_ urls: [URL], kind: ConversionKind, options: ConversionOptions) {
        do {
            for url in urls { jobs.append(.init(sourceRelativePath: try library.relative(url), kind: kind, options: options)) }
            save(); selectedTab = 2; startNext()
        } catch { errorMessage = error.localizedDescription }
    }
    func cancel(_ job: ConversionJob) {
        if [.running, .inspecting].contains(job.state) { worker?.cancel() }
        else { update(job.id) { $0.state = .cancelled; $0.message = "已取消" }; save() }
    }
    func retry(_ job: ConversionJob) {
        guard [.failed, .cancelled].contains(job.state) else { return }
        update(job.id) { $0.state = .waiting; $0.progress = 0; $0.errorLog = ""; $0.message = "等待重试" }
        save(); startNext()
    }
    func clearHistory() {
        jobs.removeAll { [.completed, .cancelled, .failed].contains($0.state) }; save()
    }
    func delete(_ file: LibraryFile) {
        guard !jobs.contains(where: { [.waiting, .running, .inspecting].contains($0.state) && (try? library.resolve($0.sourceRelativePath)) == file.url }) else { errorMessage = "此文件正在队列中，请先取消相关任务。"; return }
        do { try library.delete(file.url); refreshFiles() } catch { errorMessage = error.localizedDescription }
    }
    func setForeground(_ active: Bool) { foreground = active; if active { refreshFiles(); startNext() } }
    private func startNext() {
        guard foreground, worker == nil, let job = jobs.first(where: { $0.state == .waiting }) else { return }
        worker = Task {
            await process(job)
            worker = nil
            startNext()
        }
    }
    private func process(_ job: ConversionJob) async {
        let backgroundID = UIApplication.shared.beginBackgroundTask(withName: "FormatForge Conversion") { [weak self] in
            Task { @MainActor in self?.worker?.cancel() }
        }
        defer { if backgroundID != .invalid { UIApplication.shared.endBackgroundTask(backgroundID) }; save(); refreshFiles() }
        let temp = library.staging.appendingPathComponent(job.id.uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        do {
            update(job.id) { $0.state = .inspecting; $0.message = "检测媒体与硬件能力…" }
            save()
            let source = try library.resolve(job.sourceRelativePath)
            guard FileManager.default.fileExists(atPath: source.path) else { throw ForgeError.message("源文件已被移动或删除，请重新导入。") }
            let format = try FormatCatalog.find(job.options.formatID, kind: job.kind)
            try FileManager.default.createDirectory(at: temp, withIntermediateDirectories: true)
            // Coordinated snapshot protects an active conversion from edits made through Files.
            let snapshot = temp.appendingPathComponent("source").appendingPathExtension(source.pathExtension)
            let copyTask = Task.detached(priority: .userInitiated) {
                try Task.checkCancellation()
                var coordinationError: NSError?
                var copyError: Error?
                NSFileCoordinator().coordinate(readingItemAt: source, options: .withoutChanges, error: &coordinationError) { readable in
                    do { try FileManager.default.copyItem(at: readable, to: snapshot) } catch { copyError = error }
                }
                if let error = coordinationError ?? copyError as NSError? { throw error }
            }
            try await withTaskCancellationHandler(operation: { try await copyTask.value }, onCancel: { copyTask.cancel() })
            try Task.checkCancellation()
            let output = temp.appendingPathComponent("result").appendingPathExtension(format.ext)
            if job.kind == .image && ImageConverter.canHandle(input: snapshot, format: format) {
                update(job.id) { $0.state = .running; $0.processing = "系统 ImageIO 编解码"; $0.message = "正在转换图片…" }
                let imageTask = Task.detached(priority: .userInitiated) { try ImageConverter.convert(input: snapshot, output: output, format: format, options: job.options) }
                try await withTaskCancellationHandler(operation: { try await imageTask.value }, onCancel: { imageTask.cancel() })
            } else {
                guard capabilities.ready else { throw ForgeError.message("转换引擎未就绪，请在设置中重新检测或检查依赖是否完整。") }
                let media = try await runner.probe(snapshot)
                try CommandBuilder.validate(job.options, kind: job.kind, media: media)
                if job.kind == .image && job.options.preserveAnimation && !["gif", "webp", "tiff"].contains(format.id),
                   let imageSource = CGImageSourceCreateWithURL(snapshot as CFURL, nil), CGImageSourceGetCount(imageSource) > 1 {
                    throw ForgeError.message("目标格式不保留多帧，请关闭“保留动图／多帧”后导出第一帧。")
                }
                if CommandBuilder.needsToneMapping(options: job.options, media: media, kind: job.kind) {
                    update(job.id) { $0.state = .running; $0.processing = "系统 HDR→SDR 色调映射"; $0.message = "正在转换 HDR…" }
                    let processing = try await HDRVideoConverter.convert(input: snapshot, output: output, workspace: temp, options: job.options, media: media, capabilities: capabilities, runner: runner) { [weak self] progress, message in
                        Task { @MainActor in self?.update(job.id) { if $0.state == .running { $0.progress = progress; $0.message = message } } }
                    }
                    update(job.id) { $0.processing = processing }
                } else {
                    let paths = job.kind == .video && !job.options.remux ? try HardwareSupport.paths(media: media, options: job.options, capabilities: capabilities) : [.init(hardwareDecode: false, hardwareEncode: false)]
                    var success = false
                    var lastLog = ""
                    var attempted: [String] = []
                    for (index, path) in paths.enumerated() {
                        try Task.checkCancellation()
                        try? FileManager.default.removeItem(at: output)
                        let arguments = try CommandBuilder.build(input: snapshot, output: output, kind: job.kind, options: job.options, media: media, capabilities: capabilities, path: path)
                        let description = job.options.remux ? "直接复制音视频流 · 无需解码" : (job.kind == .extractAudio ? "只处理音轨 · 无需视频解码" : path.label)
                        attempted.append(description)
                        update(job.id) { $0.state = .running; $0.progress = 0; $0.processing = description; $0.message = index == 0 ? "正在转换…" : "硬件路径不可用，正在切换处理方式…" }
                        let duration = job.options.endSeconds > 0 ? min(job.options.endSeconds, media.duration > 0 ? media.duration : job.options.endSeconds) - job.options.startSeconds : media.duration - job.options.startSeconds
                        let result = try await runner.execute(arguments) { [weak self] seconds, speed in
                            Task { @MainActor in
                                self?.update(job.id) { value in
                                    value.progress = duration > 0 ? min(0.99, max(0, seconds / duration)) : 0
                                    value.speed = speed
                                }
                            }
                        }
                        lastLog = result.log
                        if result.cancelled { throw CancellationError() }
                        if result.success {
                            success = true
                            update(job.id) {
                                if path.hardwareDecode && !HardwareSupport.decodeConfirmed(result.log) {
                                    $0.processing = "已请求 VideoToolbox 解码（日志未确认） · \(path.hardwareEncode ? "硬件编码" : "软件编码")"
                                }
                                if index > 0 { $0.message = "已完成，使用兼容处理路径" }
                            }
                            break
                        }
                        if !HardwareSupport.isHardwareFailure(result.log) { break }
                    }
                    guard success else {
                        update(job.id) { $0.errorLog = "尝试路径：\n" + attempted.joined(separator: "\n") + "\n\n" + String(lastLog.suffix(24_000)) }
                        throw ForgeError.message("转换失败。素材编码、输出容器或参数可能不兼容，请查看任务日志后调整。")
                    }
                }
            }
            try Task.checkCancellation()
            let size = try output.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
            guard size > 0 else { throw ForgeError.message("输出文件为空，未保存为完成结果。") }
            let finalURL = library.uniqueURL(in: library.exports, stem: source.deletingPathExtension().lastPathComponent + "_converted", ext: format.ext)
            try FileManager.default.moveItem(at: output, to: finalURL)
            let relative = try library.relative(finalURL)
            update(job.id) { $0.state = .completed; $0.progress = 1; $0.outputRelativePath = relative; $0.message = "已保存到 文件 › 我的 iPhone › 大酷转格式 › 转换完成" }
        } catch is CancellationError {
            update(job.id) { $0.state = .cancelled; $0.message = "已取消；未完成文件已清理" }
        } catch {
            update(job.id) { $0.state = .failed; $0.message = error.localizedDescription; if $0.errorLog.isEmpty { $0.errorLog = error.localizedDescription } }
        }
    }
    private func update(_ id: UUID, _ body: (inout ConversionJob) -> Void) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }; body(&jobs[index])
    }
    private func save() {
        do { try JSONEncoder().encode(jobs).write(to: stateURL, options: .atomic) }
        catch { errorMessage = "无法保存任务记录：\(error.localizedDescription)" }
    }
}
