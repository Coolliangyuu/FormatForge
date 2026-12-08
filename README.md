# 大酷转格式 · FormatForge

作者：**CoolLiangYu**
软件版本：**1.1.0（Build 3）**
目标系统：**iOS / iPadOS 27.0+**
Bundle ID：**com.CoolLiangYu.FormatForge**

原生 SwiftUI 应用工程。视频转换、视频提取音频、音频转换、图片转换全部在设备上处理。已随工程提供固定版本的 FFmpegKit Swift 适配源码与 XCFramework，不需要用户在手机上下载引擎。

[English](README.en.md)

## 1.1.0 更新

- 在参数页展示源视频码率、分辨率、帧率、HDR 类型、像素格式、时长、音轨码率／采样率／声道／位深；图片展示原始宽高、帧数和大小。
- 目标视频／音频码率默认跟随每个源文件，允许手动修改和恢复。无法读取时使用兼容默认值，估算的视频码率明确标注。
- HDR 提示置顶，HEVC 提供“保留 HDR”开关，SDR 素材时置灰；关闭后转为 BT.709 SDR。视频只编码一次，之后复制视频并合并所选音轨。
- 图片增加独立的分辨率缩放滑块，实时展示导出宽高；有损质量独立控制，默认 100%。
- 导入后自动在列表勾选；导入返回路径和文件库路径使用同一身份，修复同一文件被计为两个的问题。
- 保留 Build 2 的 LiveContainer Swift 运行库依赖修复。公开发布继续暂停，仓库保持私有。

## Build 2 启动修复

Build 1 在 LiveContainer 中报告 `@rpath/libswiftCoreMedia.dylib` 无法加载。Build 2 将 7 个框架的系统 Swift 库引用修正为 `/usr/lib/swift/libswiftCoreMedia.dylib`，同时为主程序及框架补齐系统和相对加载路径。打包会检查全部 9 个 Mach-O 文件，包含采用 universal 单 ARM64 容器的框架，防止漏检递归依赖。

重新导入或替换为新版后，请彻底退出并重新打开 LiveContainer 再启动。仍需真机重测确认；目前仓库保持私有，未发布 Release。

## 当前交付状态

- 已实现应用页面、转换引擎、文件库、队列、取消、重试、预览和导出。
- 25 项核心测试通过，真实媒体转换与取消的 Mac 引擎测试通过。
- 全部应用 Swift 文件通过 Mac Catalyst 环境的类型检查。
- **已在 GitHub Actions 使用 Xcode 27.1 / iOS 27.1 SDK 成功编译并生成 ARM64 iPhoneOS IPA。尚未完成侧载安装和 iPhone 真机测试。**
- 已交付 `DaKu-FormatForge-1.1.0-build3-unsigned.ipa` 和 SHA-256 校验文件。安装前需要侧载工具重新签名应用和所有内嵌框架。包含可重复构建的脚本与手动触发工作流。
- IPA 已检查 ZIP 完整性、云端 SHA-256、iOS ARM64 可执行文件、最低系统版本 27.0、Files 配置、图片资源与 8 个 FFmpeg 框架。验证记录见 `Docs/IPA_BUILD.json`。

## 在 Xcode 中打开

需要支持 Xcode 27 的 Apple 芯片 Mac，以及完整 Xcode 27 / iOS 27 SDK。Intel Mac 可运行兼容的旧版 Xcode，但本工程的 iOS 27 SDK 构建应在配备 Xcode 27 的 Mac 上完成。

1. 打开 `FormatForge.xcodeproj`，选择 `FormatForge` scheme。
2. 若要直接安装到真机，在 Signing & Capabilities 中选择自己的 Apple Team。
3. 选择 iOS 27 设备或模拟器，运行。模拟器的硬件编解码能力不同于真机。
4. 如果 Xcode 要求安装 iOS 平台组件，完成安装后再构建。

工程依赖位于 `Vendor/FFmpegKit`；这是本地 Swift Package。项目生成脚本不依赖 XcodeGen，可用 `python3 Scripts/generate-project.py` 重新生成工程。

## 生成侧载 IPA

在配备 iOS 27 SDK 的 Mac 上执行：

```sh
bash Scripts/build-ipa.sh
```

成功后生成 `Artifacts/DaKu-FormatForge-1.1.0-build3-unsigned.ipa` 及 SHA-256 校验文件。将该 IPA 交给你的侧载工具重新签名并安装。侧载的证书、设备注册与有效期由所用工具和账户决定。

如果本机不具备 Xcode 27，可将整个工程目录作为 GitHub 仓库根目录，保留 `.github` 和 `Vendor`。在 Actions 中手动运行 **Build sideload IPA**，下载构建产物。工作流使用 GitHub 官方的 `xcode-27` Apple 芯片运行环境，不要求提供 Apple 签名证书。工作流已在私有仓库 `Coolliangyuu/FormatForge` 成功运行：
https://github.com/Coolliangyuu/FormatForge/actions/runs/48039855701 。

## 功能

| 功能 | 参数与行为 |
| --- | --- |
| 视频转换 | 容器、视频编码、视频码率、原帧率或 15–120 fps、预设或自定义分辨率、音频编码与音轨、静音、截取时间 |
| 提取音频 | 只映射音轨，忽略视频画面，省去视频解码；支持选择音轨与截取片段 |
| 音频转换 | 有损码率、采样率、声道、PCM 16/24/32 位、无损格式 |
| 图片转换 | 独立分辨率缩放（1–100%）、有损质量（默认 100%）、个人元数据移除、动图／多帧处理；JPEG 透明区域填白 |
| 文件库 | Files 导入、照片选择器导入、多选、预览、分享、另存到 Files、删除、搜索 |
| 队列 | 按顺序转换、实时进度与速度、取消、失败日志、重试、完成记录；重启后保留记录 |

目录结构：

```text
文件 App › 我的 iPhone / 我的 iPad › 大酷转格式
├── 导入文件
└── 转换完成
```

应用开启 `UIFileSharingEnabled` 和 `LSSupportsOpeningDocumentsInPlace`。用户可直接通过 Files 添加、移动或删除目录中的文件。回到应用前台或下拉文件库可刷新。通过文件选择器从 iCloud Drive、第三方文件提供商导入时，应用协调读取并复制一份到上述本地目录；转换结果也可另存到任意 Files 支持的位置。此版本没有应用级自动 iCloud 同步。

转换使用协调读取的临时快照，结果先写入隐藏暂存目录，成功后才移入“转换完成”。取消或失败会清理不完整输出。同名结果自动追加序号。应用不覆盖原始文件。

## 硬件优先

默认查询实际设备的 VideoToolbox 能力，并优先请求硬件解码。H.264、HEVC，以及设备和引擎共同支持的 ProRes 输出优先硬件编码；编码参数使用 `-allow_sw 0`，阻止编码器静默转用软件。

硬件路径失败时，保留可以工作的硬件部分，依次尝试兼容路径；只有实际存在对应软件编码器时才尝试软件编码。可以关闭回退。任务显示实际尝试路径；解码日志没有明确确认时，会标注“已请求 VideoToolbox 解码（日志未确认）”，不会把请求当作性能实测。

视频提取音频直接跳过视频流，不需要解码视频。仅换封装复制媒体流，也不需要编解码，这是适用时最快且不损画质的方式。视频缩放仍使用软件滤镜；没有宣称整个流程零拷贝或所有格式都支持硬件。

HDR 转 SDR 由 AVFoundation 保留高位深解码，再通过 Core Image 在浮点色彩空间完成映射并输出 BT.709，原生编码后由 FFmpeg 复制视频并处理音轨。iOS 由系统选择编解码实现，可用时使用硬件；任务中标为“系统编码”，不把它当作已测得的硬件确认。常规视频路径继续明确请求 VideoToolbox 并记录确认情况。

## LiveContainer 文件选择器

如果 Files 勾选后点击“打开”没有回调，在 LiveContainer 中进入此应用的单独设置，启用 **Fix File Picker**，然后重新启动应用。也可在 Files 分享文件到 LiveContainer，再选择大酷转格式。参见 [LiveContainer 官方说明](https://github.com/LiveContainer/LiveContainer#fix-file-picker--local-notification)。导入后的重复选择问题由本版应用代码修复；宿主文件选择器的回调由上述宿主选项修复。

## 格式覆盖

提供 **50 个输出配置**，包含不同容器、编码及无损选项；部分配置共享扩展名。实际可用输出由系统 ImageIO 和引擎运行时检测决定，缺失组件的格式会标注不可用。

- 视频：MP4、MOV、MKV、WebM、AVI、M4V、MPEG、TS、M2TS、FLV、WMV、OGV、3GP、3G2。
- 音频：MP3、M4A/AAC、裸 AAC、WAV、FLAC、M4A/ALAC、AIFF、OGG/Vorbis、Opus、WMA、AC3、EAC3、CAF、AU、MP2、WavPack、AMR-NB、AMR-WB。
- 图片：JPEG、PNG、HEIC、WebP、TIFF、BMP、GIF、AVIF、JPEG 2000、JPEG XL、TGA、ICO、EXR、PBM、PGM、PPM、PAM、QOI。

输入通过文件实际内容检测，除上述常见格式外，包含引擎可解码的 VOB、MXF、APE、DTS、部分 RAW 等。部分编码只有解码能力。AV1／JPEG XL／AMR-WB 等输出需要对应系统或引擎编码组件，当前二进制不保证具备；运行时列表会如实显示。

## 使用边界

- 不转换 DRM 保护内容；MIDI 需要音源渲染，此版未提供该功能。此版针对独立本地媒体文件，不加载网络播放列表。
- HDR 视频可用 HEVC 保留 10 位色彩，或关闭“保留 HDR”通过系统色调映射转为 SDR；H.264 输出会转 SDR。HDR 素材的其他目标编码暂不可选。系统必须能解码源视频；必要时先无损整理为 MOV。Dolby Vision 动态元数据不保证保留。
- 默认只转换第一路视频和选中的一路音轨；输出不包含字幕或附件。
- 动图保留取决于目标格式；GIF/TIFF 由系统处理，WebP 由 FFmpeg 处理。其他目标遇到系统识别的多帧输入会提示关闭多帧；关闭后只取第一帧。
- 长时间任务建议保持前台。后台仅使用系统允许的有限执行时间；时间耗尽会取消当前任务，其他任务等待回到前台。
- 设备无法满足的帧率、分辨率或采样参数会报错；不承诺任意参数在所有设备上成功。
- 删除文件会同步影响 Files 中对应的文件，应用内没有回收站。

## 验证

```sh
bash Scripts/test-core.sh
bash Scripts/smoke-test.sh
```

更多测试细节见 `Docs/VALIDATION.md`。图标及生成提示词见 `Docs/ICON_DESIGN.md`。依赖版本、二进制许可和本地修改见 `Docs/DEPENDENCIES.md`。
