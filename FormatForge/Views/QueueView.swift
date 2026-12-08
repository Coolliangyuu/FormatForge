import SwiftUI
import QuickLook

struct LogItem: Identifiable { let id = UUID(); let text: String }
struct QueueView: View {
    @EnvironmentObject private var store: AppStore
    @State private var log: LogItem?
    @State private var preview: URL?
    @State private var exporting: URL?
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    if store.jobs.isEmpty {
                        ContentUnavailableView("准备好就开始", systemImage: "arrow.triangle.2.circlepath", description: Text("添加转换任务后，进度和输出文件会出现在这里。")).padding(.top, 80)
                    }
                    ForEach(store.jobs.reversed()) { job in jobCard(job) }
                }.padding(20)
            }.background(ForgeStyle.background).navigationTitle("转换任务")
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("清理记录") { store.clearHistory() }.disabled(store.jobs.isEmpty) } }
                .quickLookPreview($preview)
                .sheet(item: $log) { item in NavigationStack { ScrollView { Text(item.text).font(.system(.caption, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding() }.navigationTitle("任务日志").toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { log = nil } } } } }
                .sheet(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } })) { if let exporting { ExportPicker(urls: [exporting]) { self.exporting = nil } } }
        }
    }
    private func jobCard(_ job: ConversionJob) -> some View {
        Surface {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    Image(systemName: job.kind.symbol).font(.title3).foregroundStyle(ForgeStyle.color(job.kind)).frame(width: 42, height: 42).background(ForgeStyle.color(job.kind).opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                    VStack(alignment: .leading, spacing: 5) {
                        Text(job.name).font(.subheadline.bold()).lineLimit(2)
                        Text("\(job.kind.title) → \((try? FormatCatalog.find(job.options.formatID, kind: job.kind).name) ?? job.options.formatID.uppercased())").font(.caption).foregroundStyle(ForgeStyle.secondary)
                    }
                    Spacer()
                    Image(systemName: stateSymbol(job.state)).foregroundStyle(job.state == .failed ? .orange : ForgeStyle.mint)
                }
                if job.state == .running {
                    if job.kind == .image || job.progress == 0 { ProgressView().frame(maxWidth: .infinity, alignment: .leading) }
                    else { ProgressView(value: job.progress).tint(ForgeStyle.mint) }
                    HStack {
                        Text("\(Int(job.progress * 100))%")
                        Spacer()
                        if job.speed > 0 { Text(String(format: "%.1f×", job.speed)).monospacedDigit() }
                    }.font(.caption).foregroundStyle(ForgeStyle.mint)
                } else if job.state == .inspecting { ProgressView() }
                Text(job.message).font(.caption).foregroundStyle(job.state == .failed ? .orange : ForgeStyle.secondary).fixedSize(horizontal: false, vertical: true)
                if job.state != .waiting { Text(job.processing).font(.caption2).foregroundStyle(ForgeStyle.secondary).fixedSize(horizontal: false, vertical: true) }
                HStack(spacing: 18) {
                    if [.waiting, .running, .inspecting].contains(job.state) { Button("取消", role: .destructive) { store.cancel(job) } }
                    if [.failed, .cancelled].contains(job.state) { Button("重试", systemImage: "arrow.clockwise") { store.retry(job) } }
                    if !job.errorLog.isEmpty { Button("日志", systemImage: "doc.text.magnifyingglass") { log = .init(text: job.errorLog) } }
                    if let path = job.outputRelativePath, let url = try? store.library.resolve(path), FileManager.default.fileExists(atPath: url.path) {
                        Button("预览", systemImage: "play.circle") { preview = url }
                        ShareLink(item: url) { Image(systemName: "square.and.arrow.up") }
                        Button("存到 Files", systemImage: "folder") { exporting = url }
                    }
                }.font(.caption.weight(.semibold)).buttonStyle(.borderless)
            }
        }
    }
    private func stateSymbol(_ state: JobState) -> String {
        switch state { case .completed: return "checkmark.circle.fill"; case .failed: return "exclamationmark.circle.fill"; case .cancelled: return "xmark.circle"; case .waiting: return "clock"; case .inspecting: return "magnifyingglass"; case .running: return "bolt.circle.fill" }
    }
}
