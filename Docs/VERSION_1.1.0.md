# 1.1.0 / Build 3

## 更新内容

原始参数随素材检查加载。码率的自动状态用 0 表示，实际执行时逐文件解析；显式设置优先。缺失的可选新参数可从 1.0.0 的任务队列正常恢复。

图片缩放取 1–100%，有损质量默认 100%，两者独立。ImageIO 和 FFmpeg 使用同一目标宽高计算；ImageIO 将缩略图再精确调整到计算尺寸，避免取整差异。方向由 ImageIO／FFmpeg 应用。

文件选择使用规范化并解析符号链接后的路径作为身份，导入返回值、列表勾选和任务来源共享同一身份。

HDR 提示置顶。HEVC 默认保留 HDR，关闭后进入 AVFoundation 高位深解码、Core Image 浮点色彩管理和显式 HDR→SDR 映射，然后进行 BT.709 的 8 位编码；H.264 的 HDR 输入也进入这条路径。系统读不了的容器先无损 remux 为 MOV。视频一次编码，然后 FFmpeg 复制该视频并从原始快照编码所选音轨。最后明确写入 BT.709 VUI／容器色彩信息，不把修改标签当作色调映射。原生帧时间重新归一化，保持截取后的目标帧率。

iOS 原生编解码实现由系统选择，可用时使用硬件，不使用仅 macOS 可用的 AVVideoEncoderSpecificationKey。常规 FFmpeg 视频仍优先请求 VideoToolbox，并保留硬件确认／回退信息。

## What's changed

Source metadata, per-file original bitrate defaults, top HDR notices and a HEVC Preserve HDR switch; actual native HDR-to-SDR rendering followed by stream-copy muxing; independent image resolution and quality sliders; canonical selection identities preventing duplicate counts. Lossy image quality defaults to 100%.

## 验证

- 25 项核心测试：包含旧队列解码、逐源码率、旋转与音轨参数、文件别名去重、分辨率／质量独立、HDR 路由和免二次视频编码。
- 真实媒体：常规音视频转换与取消；ImageIO JPEG 和 FFmpeg WebP 的缩放结果；HLG→HEVC SDR、PQ→H.264 SDR 的 BT.709、8 位像素、实际像素差异、宽高、帧率、截取时长与音轨。
- Xcode 27.1 / iOS 27.1 SDK 云端测试与构建成功；下载后检查版本、SHA-256、ZIP、主程序和 8 个框架依赖均通过，保留 7 处明确的系统 Swift CoreMedia 引用。详见 `IPA_BUILD.json`。未在用户 iPhone 上完成这些新增功能的交互和性能实测。

公开发布暂停。/ Public release is on hold.
