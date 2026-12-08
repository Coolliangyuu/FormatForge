# 依赖与来源

## 固定依赖

Swift 适配与原生 XCFramework 来源：

- https://github.com/jaywcjlove/ffmpeg-kit
- 固定提交：`0bd85df8f9693061f6f979414662baaf876a3e20`
- 本地包：`Vendor/FFmpegKit`
- 媒体核心：随包二进制在本次 Mac 测试中报告 FFmpeg `n6.0`。

保留了上游源文件、构建脚本、README、LICENSE，以及 XCFramework 内部的 LICENSE / SOURCE 文件。可通过上游 `ios.sh` / `macos.sh` / `apple.sh` 与库配置脚本重建；这些构建脚本未在本环境重建验证。

当前随包二进制启用了 `libx264` 等组件，原生框架内 LICENSE 标明 **GPL v3.0**；Swift 适配仓库根 LICENSE 为 LGPL-3.0。不能把这一组现成二进制笼统称作纯 LGPL 构建。分发时须按实际组件许可准备相应材料；若产品需要其他许可组合，应重建不含 GPL 组件的媒体引擎并重新测试格式能力。这不影响个人开发和现阶段源码验证的技术路径。

本次没有替作者为新写的应用源码选定开源许可；作者标识为 CoolLiangYu。第三方组件保持各自许可。

## 本地修改

`Vendor/FFmpegKit/Sources/CFFmpegBridge/CFFmpegBridge.c` 增加日志级别过滤：

- 使用 `pthread_once` 解析原生 `av_log_get_level`。
- 在自定义回调中遵守当前日志级别，避免把大量 trace 日志装入内存。
- 保留 `AV_LOG_STDERR (-16)` 输出片段，以读取 FFprobe JSON。

应用的 FFprobe 读取器只拼接上述 JSON 输出片段，避免将混入的诊断日志作为 JSON 解析。该问题已在真实媒体测试中重现并修复。

## 官方技术参考

- Apple Files 文件共享：https://developer.apple.com/documentation/fileprovider
- Apple Info.plist 文件共享键：https://developer.apple.com/documentation/bundleresources/information-property-list/uifilesharingenabled
- FFmpeg 编码文档：https://ffmpeg.org/ffmpeg-codecs.html
- FFmpeg 许可说明：https://ffmpeg.org/legal.html
- Xcode 系统要求：https://developer.apple.com/xcode/system-requirements
- GitHub Xcode 27 环境：https://github.com/actions/runner-images/blob/main/images/macos/xcode-27-arm64-Readme.md
