# 依赖与来源 / Dependencies and Corresponding Source

FormatForge 应用代码和工程打包脚本采用 GNU GPL v3。FFmpegKit Swift 适配层和桥接源码保留各自的上游许可。内嵌原生引擎含 libx264 等 GPL 组件，采用 GPL 构建；其他第三方依赖保留各自许可和署名。

FormatForge application code and project packaging scripts use GNU GPL v3. The FFmpegKit Swift adapter and bridge retain their upstream notices and terms. The native engine is a GPL build that includes libx264. Third-party components retain their respective licenses.

- Swift 适配、构建脚本与 XCFramework / Swift adapter, build scripts and XCFrameworks: [jaywcjlove/ffmpeg-kit @ 0bd85df8](https://github.com/jaywcjlove/ffmpeg-kit/tree/0bd85df8f9693061f6f979414662baaf876a3e20)
- FFmpeg native build: [arthenica/FFmpeg n6.0](https://github.com/arthenica/FFmpeg/tree/n6.0)
- Native dependency revisions: [source manifest](FFmpeg-UPSTREAM-SOURCES.tsv) and [upstream build pins](../Vendor/FFmpegKit/scripts/source.sh)
- Notices shipped with the IPA: [ThirdPartyNotices.txt](../FormatForge/Resources/ThirdPartyNotices.txt)

## 获取源码 / Get the source

每版 Release 都提供 `DaKu-FormatForge-iOS-版本-Source.zip` 和 `FormatForge-FFmpeg-Corresponding-Source.tar.gz`。前者包含本版应用、桥接代码、构建与打包脚本；后者包含固定版本的原生引擎和依赖源码、原始许可及随包二进制记录的配置参数。源文件可与 IPA 一起直接下载。

Each Release includes a versioned FormatForge project ZIP and `FormatForge-FFmpeg-Corresponding-Source.tar.gz`. The ZIP contains the application and bridge source plus build and packaging scripts. The tarball contains pinned native engine and dependency sources, their notices, and the configuration recorded in the distributed binaries.

## 本地改动 / Downstream changes

- FFmpegKit 桥接代码遵守原生日志级别，并保留 FFprobe 的 JSON 输出片段。见 [CFFmpegBridge.c](../Vendor/FFmpegKit/Sources/CFFmpegBridge/CFFmpegBridge.c)。
- The packaging script normalizes framework runtime paths for hosted sideloading and checks each ARM64 binary. See [normalize-ios-runtime.py](../Scripts/normalize-ios-runtime.py).
- 如需从原生依赖源码重建，使用 `Vendor/FFmpegKit` 中的 Apple 平台构建脚本和源码固定记录。FormatForge 的 IPA 从仓库附带的 XCFramework 构建，未验证逐字节重现第三方二进制。
- To rebuild the native dependencies, use the Apple build scripts and source pins in `Vendor/FFmpegKit`. The IPA was built with the vendored XCFrameworks. Bit-for-bit native dependency reproduction has not been verified.
