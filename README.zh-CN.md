# 大酷转格式 · FormatForge

[English](README.md) | **简体中文**

在 iPhone 或 iPad 上转换视频、音频和图片。可以从「文件」或「照片」批量导入，设置转换选项，结果直接在「文件」里查看。所有媒体处理都在设备上完成。

`iOS / iPadOS 27+` · `SwiftUI` · `VideoToolbox / FFmpeg` · `v1.1.0`

<img src="FormatForge/Resources/Assets.xcassets/BrandIcon.imageset/BrandIcon.png" width="104" alt="大酷转格式图标">

## 功能

| 功能 | 支持的操作 |
| --- | --- |
| 视频转换 | 支持 MP4、MOV、MKV、WebM 等格式，可调整编码、码率、分辨率、帧率和截取范围。容器兼容时可以直接换封装。 |
| 音频转换 | 提取视频里的音轨，或转换 MP3、AAC、WAV、FLAC、Opus 等格式，可调整码率、采样率和声道。 |
| 图片转换 | 支持 JPEG、PNG、HEIC、WebP、GIF、TIFF 等格式，可设置有损质量和输出尺寸。 |
| 文件与队列 | 从「文件」或「照片」导入，批量转换并查看进度，支持取消、重试、预览、分享和另存。 |

支持的路径会请求 VideoToolbox 硬件解码，有可用硬件编码器时优先使用。格式可用性由设备上的引擎检测。直接换封装会复制兼容的媒体流，提取音频会跳过视频画面。

## v1.1.0 更新

- 默认使用源视频和音轨码率，并显示原始分辨率、帧率和音频参数。
- HDR 提示移到顶部。HEVC 可保留 HDR 或转换成 BT.709 SDR。
- 图片分别调整分辨率和有损质量。导出宽高实时更新，质量默认 100%。
- 导入文件后自动勾选，修复同一个文件被重复计数的问题。

## 使用方法

1. 下载适用于 iOS / iPadOS 27 及以上的未签名 IPA，导入你的侧载工具。
2. 选择转换类别，从「文件」或「照片」导入素材，设置输出格式后开始转换。
3. 在 **文件 → 我的 iPhone / iPad → 大酷转格式 → 转换完成** 中查看结果。

[GitHub Releases](https://github.com/Coolliangyuu/FormatForge/releases) · [Gitee 发行版 / Releases](https://gitee.com/CoolLiangYu/FormatForge/releases)

如果 LiveContainer 里选好文件后点「打开」没有反应，进入大酷转格式的单独设置，开启 **Fix File Picker** 后重启应用。[LiveContainer 官方说明](https://github.com/LiveContainer/LiveContainer#fix-file-picker--local-notification)

## 从源码构建

需要 Xcode 27 和 iOS 27 SDK。打开 `FormatForge.xcodeproj`，选择 FormatForge scheme；也可运行 `bash Scripts/build-ipa.sh`，未签名 IPA 会输出到 `Artifacts/`。所需 XCFramework 已包含在仓库中。核心和媒体测试分别用 `bash Scripts/test-core.sh`、`bash Scripts/smoke-test.sh` 运行。

Build 3 已完成 ARM64 iPhoneOS 编译、核心测试和媒体转换验证，iPhone 真机侧载和硬件性能仍待实测。[验证记录](Docs/VALIDATION.md)

## 许可

[GNU GPL v3](LICENSE) · [依赖和对应源码 / Dependencies and corresponding source](Docs/DEPENDENCIES.md)

作者 **CoolLiangYu**。
