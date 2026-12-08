import SwiftUI
import UniformTypeIdentifiers
import QuickLook

struct ConversionRequest: Identifiable {
    let id = UUID()
    let kind: ConversionKind
    var sources: [URL] = []
}
struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @State private var request: ConversionRequest?
    var body: some View {
        TabView(selection: $store.selectedTab) {
            HomeView { kind, urls in request = .init(kind: kind, sources: urls) }.tabItem { Label("转换", systemImage: "arrow.triangle.2.circlepath") }.tag(0)
            LibraryView { url, kind in request = .init(kind: kind, sources: [url]) }.tabItem { Label("文件", systemImage: "folder") }.tag(1)
            QueueView().tabItem { Label("任务", systemImage: "square.stack.3d.up") }.tag(2)
                .badge(store.jobs.filter { [.waiting, .running, .inspecting].contains($0.state) }.count)
            SettingsView().tabItem { Label("设置", systemImage: "slider.horizontal.3") }.tag(3)
        }
        .sheet(item: $request) { request in ConversionFlow(request: request) }
    }
}
struct HomeView: View {
    @EnvironmentObject private var store: AppStore
    var onSelect: (ConversionKind, [URL]) -> Void
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    HStack {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("FORMATFORGE").font(.caption2.weight(.semibold)).tracking(3).foregroundStyle(ForgeStyle.secondary)
                            Text("大酷转格式").font(.largeTitle.bold())
                        }
                        Spacer()
                        Image("BrandIcon").resizable().scaledToFit().frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                    hero
                    VStack(alignment: .leading, spacing: 14) {
                        HStack { Text("开始转换").font(.title3.bold()); Spacer(); Text("全部在设备上完成").font(.caption).foregroundStyle(ForgeStyle.secondary) }
                        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                            ForEach(ConversionKind.allCases) { kind in
                                Button { onSelect(kind, []) } label: {
                                    VStack(alignment: .leading, spacing: 18) {
                                        HStack { Image(systemName: kind.symbol).font(.title2).foregroundStyle(ForgeStyle.color(kind)); Spacer(); Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(ForgeStyle.secondary) }
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(kind.title).font(.headline).foregroundStyle(.white)
                                            Text(kind.subtitle).font(.caption).foregroundStyle(ForgeStyle.secondary).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                                        }
                                    }.padding(18).frame(maxWidth: .infinity, minHeight: 146, alignment: .leading).background(ForgeStyle.surface, in: RoundedRectangle(cornerRadius: 22))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                    Surface {
                        HStack(alignment: .top, spacing: 13) {
                            Image(systemName: "folder.badge.gearshape").font(.title2).foregroundStyle(ForgeStyle.mint)
                            VStack(alignment: .leading, spacing: 6) {
                                Text("你的文件，始终找得到").font(.subheadline.bold())
                                Text("导入与转换结果都在系统“文件”App 中。\n我的 iPhone › 大酷转格式").font(.caption).foregroundStyle(ForgeStyle.secondary).lineSpacing(4)
                            }
                        }
                    }
                    if !store.files.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack { Text("最近文件").font(.title3.bold()); Spacer(); Button("全部") { store.selectedTab = 1 }.font(.caption) }
                            ForEach(Array(store.files.prefix(3))) { file in
                                Button { onSelect(inferKind(file.url), [file.url]) } label: { FileLine(file: file).frame(maxWidth: .infinity, alignment: .leading) }.buttonStyle(.plain)
                            }
                        }
                    }
                    Text("CoolLiangYu  ·  版本 1.1.0").font(.caption2).foregroundStyle(ForgeStyle.secondary).frame(maxWidth: .infinity).padding(.bottom, 12)
                }.padding(22)
            }.background(ForgeStyle.background).toolbar(.hidden, for: .navigationBar)
        }
    }
    private var hero: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("硬件加速优先", systemImage: "bolt.fill").font(.caption.weight(.semibold)).foregroundStyle(ForgeStyle.mint)
                .padding(.horizontal, 12).padding(.vertical, 8).background(ForgeStyle.mint.opacity(0.1), in: Capsule())
            Text("让格式自由，\n让文件随行。").font(.system(size: 34, weight: .bold, design: .rounded)).lineSpacing(3)
            Text("视频、音频、图片，一处转换。\n能用硬件处理的，就交给硬件。").font(.subheadline).foregroundStyle(ForgeStyle.secondary).lineSpacing(5)
            HStack(spacing: 18) {
                Label("离线处理", systemImage: "iphone")
                Label("Files 互通", systemImage: "folder")
                Label("详细参数", systemImage: "slider.horizontal.3")
            }.font(.caption2).foregroundStyle(.white.opacity(0.8))
        }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Color(red: 0.09, green: 0.18, blue: 0.20), ForgeStyle.surface], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 28))
            .overlay(RoundedRectangle(cornerRadius: 28).stroke(ForgeStyle.mint.opacity(0.13), lineWidth: 1))
    }
    private func inferKind(_ url: URL) -> ConversionKind {
        let type = UTType(filenameExtension: url.pathExtension)
        if type?.conforms(to: .image) == true { return .image }
        if type?.conforms(to: .audio) == true { return .audio }
        return .video
    }
}

struct LibraryView: View {
    @EnvironmentObject private var store: AppStore
    var onConvert: (URL, ConversionKind) -> Void
    @State private var importing = false
    @State private var search = ""
    @State private var preview: URL?
    @State private var exporting: URL?
    @State private var deleting: LibraryFile?
    var visible: [LibraryFile] { store.files.filter { search.isEmpty || $0.name.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Label("系统“文件” › 我的 iPhone › 大酷转格式", systemImage: "folder.badge.checkmark").font(.caption).foregroundStyle(ForgeStyle.secondary)
                }
                Section {
                    if visible.isEmpty { ContentUnavailableView("还没有文件", systemImage: "folder", description: Text("从 Files 或照片导入，转换后的文件也会出现在这里。")) }
                    ForEach(visible) { file in
                        Button { preview = file.url } label: { FileLine(file: file) }.buttonStyle(.plain)
                            .contextMenu {
                                ForEach(ConversionKind.allCases) { kind in Button(kind.title, systemImage: kind.symbol) { onConvert(file.url, kind) } }
                                Button("预览", systemImage: "eye") { preview = file.url }
                                ShareLink(item: file.url) { Label("分享", systemImage: "square.and.arrow.up") }
                                Button("另存到 Files", systemImage: "folder.badge.plus") { exporting = file.url }
                                Button("删除", systemImage: "trash", role: .destructive) { deleting = file }
                            }
                            .swipeActions { Button("删除", role: .destructive) { deleting = file } }
                    }
                } header: { Text("\(visible.count) 个文件 · 长按可转换与分享") }
            }.scrollContentBackground(.hidden).background(ForgeStyle.background)
                .navigationTitle("文件").searchable(text: $search, prompt: "搜索名称或格式")
                .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { importing = true } label: { Image(systemName: "plus") }.accessibilityLabel("导入文件") } }
                .refreshable { store.refreshFiles() }
                .fileImporter(isPresented: $importing, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
                    switch result { case .success(let urls): Task { _ = await store.importFiles(urls) }; case .failure(let error): store.errorMessage = error.localizedDescription }
                }
                .quickLookPreview($preview)
                .sheet(isPresented: Binding(get: { exporting != nil }, set: { if !$0 { exporting = nil } })) { if let exporting { ExportPicker(urls: [exporting]) { self.exporting = nil } } }
                .confirmationDialog("删除此文件？", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
                    Button("删除文件", role: .destructive) { if let deleting { store.delete(deleting) }; deleting = nil }
                } message: { Text("文件也会从系统 Files 的应用目录中删除。此操作无法在应用内撤销。") }
        }
    }
}
