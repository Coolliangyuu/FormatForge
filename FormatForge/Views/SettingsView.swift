import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: AppStore
    @AppStorage("preferHardware") private var preferHardware = true
    @AppStorage("allowSoftwareFallback") private var allowFallback = true
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 16) {
                        Image("BrandIcon").resizable().scaledToFit().frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 16))
                        VStack(alignment: .leading, spacing: 5) {
                            Text("大酷转格式").font(.title3.bold())
                            Text("FormatForge · 1.1.0").font(.subheadline).foregroundStyle(ForgeStyle.secondary)
                            Text("Designed by CoolLiangYu").font(.caption).foregroundStyle(ForgeStyle.mint)
                        }
                    }.padding(.vertical, 8)
                    LabeledContent("目标系统", value: "iOS 27.0 及以上")
                    LabeledContent("Bundle ID") { Text("com.CoolLiangYu.FormatForge").font(.caption).textSelection(.enabled) }
                }
                Section {
                    Toggle("默认优先硬件加速", isOn: $preferHardware)
                    Toggle("默认允许软件回退", isOn: $allowFallback)
                } header: { Text("新任务默认设置") } footer: { Text("优先查询设备硬件能力，再尝试 VideoToolbox。任务中会展示请求的处理路径；硬件编码禁用静默软件回退。部分格式没有硬件编码器。") }
                Section("转换引擎") {
                    Label(store.engineMessage, systemImage: store.capabilities.ready ? "checkmark.shield" : "exclamationmark.triangle")
                    LabeledContent("VideoToolbox", value: store.capabilities.hardwareAcceleration ? "引擎已启用" : "引擎不可用")
                    Button("重新检测引擎") { Task { await store.detectEngine() } }
                    NavigationLink("格式支持一览") { FormatSupportView() }
                }
                Section("文件与隐私") {
                    Label("所有转换在本机完成", systemImage: "iphone")
                    Label("媒体文件不上传服务器", systemImage: "lock.shield")
                    Text("存放位置：文件 › 我的 iPhone › 大酷转格式。支持从 iCloud Drive 与第三方 Files 提供商导入，并通过“另存到 Files”导出。应用内文件库在返回前台或下拉刷新时同步外部改动。").font(.caption).foregroundStyle(ForgeStyle.secondary)
                    Text("长时间任务建议保持应用在前台。进入后台后仅在系统允许的有限时间内继续；后台时间耗尽会取消当前任务，其他任务等待回到前台。").font(.caption).foregroundStyle(ForgeStyle.secondary)
                }
                Section("开源组件") {
                    Link("FFmpeg 项目与许可证", destination: URL(string: "https://ffmpeg.org/legal.html")!)
                    Link("FFmpegKit Swift 适配项目", destination: URL(string: "https://github.com/jaywcjlove/ffmpeg-kit")!)
                    Text("实际编码支持与许可取决于构建的 FFmpeg 组件。完整构建方式、源码来源与许可记录见随附工程文档。").font(.caption).foregroundStyle(ForgeStyle.secondary)
                }
            }.scrollContentBackground(.hidden).background(ForgeStyle.background).navigationTitle("设置")
        }
    }
}
struct FormatSupportView: View {
    @EnvironmentObject private var store: AppStore
    var body: some View {
        List {
            Section { Text(FormatCatalog.inputDescription).font(.subheadline) }
            ForEach([ConversionKind.video, .audio, .image]) { kind in
                Section(kind.title + " · 输出") {
                    ForEach(FormatCatalog.formats(for: kind)) { format in
                        HStack {
                            Text(format.name)
                            Spacer()
                            Text(format.availability(kind: kind, capabilities: store.capabilities) ? "可用" : "缺少组件").font(.caption).foregroundStyle(format.availability(kind: kind, capabilities: store.capabilities) ? ForgeStyle.mint : ForgeStyle.secondary)
                        }
                    }
                }
            }
        }.navigationTitle("格式支持").navigationBarTitleDisplayMode(.inline)
    }
}
