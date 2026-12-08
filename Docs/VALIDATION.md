# 验证记录

验证日期：2026-12-08。环境：Intel Mac，macOS 26.7.2，Command Line Tools / Swift 6.3.3。当前环境没有完整 Xcode 或 iOS 27 SDK。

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

## 尚未验证

- 完整 iOS 27 SDK 下的 Xcode 编译、资源编译、框架嵌入和 IPA 生成。
- 侧载签名、安装、启动，以及真机的 Files / 照片选择器交互。
- iPhone 上 VideoToolbox 的实际硬件解码／编码启用情况、速度与长时间稳定性。
- 所有格式与所有参数组合。现有验证覆盖代表性路径；运行时能力检查不能替代完整兼容性测试。
- GitHub Actions 工作流在用户账户中的实际运行。

因此当前交付不能描述成“已可安装的最终发行版”。需要在 Xcode 27 环境完成构建和 iPhone 验证后，才能交付经验证的 IPA。
