# 验证记录

验证日期：2026-12-08。环境：Intel Mac，macOS 26.7.2，Command Line Tools / Swift 6.3.3。本机没有完整 Xcode 或 iOS 27 SDK；随后已在 GitHub Actions 的 Xcode 27.1 环境完成 iOS SDK 构建。

## 已通过

### 核心回归：18/18

运行 `bash Scripts/test-core.sh`，覆盖：

- 硬件解码参数位于输入参数前，硬件编码使用 `-allow_sw 0`。
- 提取音频不解码视频；软件路径维持所选编码。
- 免重编码不包含滤镜、码率或重新编码参数，静音可移除音轨。
- 中文、空格、引号及特殊字符文件名保持单一参数，不经过 shell 拼接。
- 自定义尺寸、截取范围、缺失音轨、容器与音频编码不兼容时拒绝执行。
- HDR 不被静默转换成普通 8 位 H.264，HEVC 输出使用 10 位像素格式和源色彩标记。
- 竖屏缩放、PCM 位深、封面排除、FFprobe 字段解析、运行时能力列表和格式 ID 唯一性。

### 原生引擎真实媒体测试

运行 `bash Scripts/smoke-test.sh`，使用工程内同一套 Swift 引擎代码和 Vendor 本地包，以下项目全部成功：

1. 引擎能力发现：本次 Mac 二进制报告 197 个编码器、包含 VideoToolbox。
2. 创建带 H.264 画面和 AAC 音轨的 2 秒真实 MP4。
3. 解析 FFprobe JSON，并确认视频、音轨及时长。
4. 视频提取 MP3。
5. 音频转换 24 位 PCM WAV、FLAC、Opus。
6. 视频免重编码换封装为 MKV。
7. 转码为 VP9 / Opus WebM。
8. 系统 ImageIO 将 PNG 转为 JPEG，并检查输出缩放为 160×120。
9. FFmpeg 将 PNG 转为 WebP。
10. 取消正在运行的原生转换，并确认 CancellationError 正常传播。

媒体测试使用临时生成的素材，结束时清理，不包含用户私人媒体。

### 代码与资源

- 全部 14 个应用 Swift 文件在 Mac Catalyst 目标、系统现有 SDK 中通过类型检查，包含 SwiftUI、PhotosUI、UIKit 和真实 FFmpegKit Swift 模块。此检查用于发现 Swift/API 类型错误，不能代替 iOS SDK 构建和真机验证。
- Xcode 工程与 Info.plist 通过 `plutil` 检查。
- IPA、核心测试与媒体测试 shell 脚本通过 Bash 语法检查。
- 图标为 1024×1024 PNG，未包含透明通道。

## 云端 iOS 构建已通过

- 仓库：`Coolliangyuu/FormatForge`。
- 构建记录：https://github.com/Coolliangyuu/FormatForge/actions/runs/48037706102
- 源码提交：`d0abd6c409c98ff1f8da08e9ade3fc37800bf825`。
- Xcode 27.1（27A9275）、iOS SDK 27.1、目标 iOS 27.0、ARM64 iPhoneOS Release。
- 云端核心 18 项测试、真实媒体 smoke tests、应用构建及 IPA 产物上传全部成功。
- 下载后检查 ZIP CRC、云端 SHA-256、Bundle ID、版本、Files 配置、最低 iOS 版本、ARM64 Mach-O 平台、编译后的图片资源和 8 个内嵌 FFmpeg 框架；同时确认主程序实际链接转换引擎。
- 确认未保留签名目录或 provisioning profile。交付为需侧载工具签名的 IPA。
- 文件大小：12,669,945 字节。详细信息见 `IPA_BUILD.json`。

## 尚未验证

- 侧载签名、安装、启动，以及真机的 Files / 照片选择器交互。
- iPhone 上 VideoToolbox 的实际硬件解码／编码启用情况、速度与长时间稳定性。
- 所有格式与所有参数组合。现有验证覆盖代表性路径；运行时能力检查不能替代完整兼容性测试。

当前交付已包含编译和打包校验通过的未签名 IPA。仍需使用侧载工具签名，并在 iPhone 上完成安装、运行及硬件编解码性能验证。


## Build 2：LiveContainer 启动依赖修复

Build 1 的包结构与主程序平台校验通过，但遗漏了内嵌 universal ARM64 框架内部的递归依赖。用户在 LiveContainer 中实际启动时报告 `@rpath/libswiftCoreMedia.dylib` 加载失败。这是已确认的 Build 1 启动问题，不能把早先的静态校验视为真机启动成功。

Build 2（构建记录见 IPA_BUILD.json）补充：

- 7 个框架的系统 Swift 依赖改为明确的 `/usr/lib/swift/libswiftCoreMedia.dylib`。
- 应用增加 `/usr/lib/swift` 与 `@loader_path/Frameworks`；框架增加系统路径及 `@loader_path/..` 以定位同目录框架。
- 新检查同时支持普通 ARM64 Mach-O 与 universal 单 ARM64 容器，要求主程序和 8 个转换框架全部被扫描，并检查所有内嵌依赖。
- 使用实际 Build 1 IPA 回归：原包检查失败，修正后的 9 个二进制全部通过，确认有 7 处引用被修正。
- 云端构建、18 项核心测试、媒体 smoke tests 和打包检查全部通过。下载后重新检查实际归档与所有二进制依赖，云端 SHA-256 一致。

未在用户的 LiveContainer 或 iPhone 上实测修复后的启动结果。LiveContainer 启动仍需真机重测。

## 1.1.0 / Build 3

- 本地 25 项核心回归通过，新增逐源原始码率、缺失码率估计、旋转和音轨元数据、旧队列解码、文件符号链接别名去重、图片缩放与质量独立，以及 HDR 原生路由／最终视频复制。
- 全部 18 个应用 Swift 文件通过 Mac Catalyst 类型检查。
- ImageIO JPEG 与 FFmpeg WebP 实际输出均与滑块目标 118×89 一致，降低质量不改变宽高。
- 真实 10 位 HLG 和 PQ 灰阶渐变素材经系统识别为 HDR；映射后 BT.709、8 位像素、目标宽高、15 fps、1 秒截取和音轨均通过校验。HLG 在 MKV 输入上验证无损整理，PQ 在旋转输入上验证实际像素方向。与无色调映射基线比较，实际像素有明显变化，避免把色彩矩阵差异误判为 HDR 色调映射。
- 云端 Xcode 27.1 / iOS 27.1 SDK 的核心回归、真实媒体测试和 Release 构建全部成功；构建号 3，记录 https://github.com/Coolliangyuu/FormatForge/actions/runs/48051706415 。
- 实际 IPA 校验通过：版本 1.1.0、Build 3、ARM64 iPhoneOS、最低 iOS 27、Files 标志、图片资源、无签名归档、ZIP CRC、云端 SHA-256 一致、主程序与 8 个框架全部扫描，7 处系统 Swift CoreMedia 引用仍为绝对路径。归档 12,758,110 字节。详情见 `IPA_BUILD.json`；Build 2 历史记录保存在 `BUILD2_IPA_BUILD.json`。
- 新增 UI 交互与 iPhone 硬件性能仍需 iPhone 真机测试。
