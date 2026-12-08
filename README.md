# 大酷转格式 · FormatForge

**English** | [简体中文](README.zh-CN.md)

Convert video, audio and images on an iPhone or iPad. Import a batch from Files or Photos, choose how to convert it, and find the finished files in Files. All media processing runs on the device.

`iOS / iPadOS 27+` · `SwiftUI` · `VideoToolbox / FFmpeg` · `v1.1.0`

<img src="FormatForge/Resources/Assets.xcassets/BrandIcon.imageset/BrandIcon.png" width="104" alt="FormatForge app icon">

## Features

| Feature | What you can do |
| --- | --- |
| Video | Convert to MP4, MOV, MKV, WebM and more. Set the codec, bitrate, resolution, frame rate and trim. Copy streams when the target container supports it. |
| Audio | Extract an audio track or convert between MP3, AAC, WAV, FLAC, Opus and more. Choose bitrate, sample rate and channels. |
| Images | Convert JPEG, PNG, HEIC, WebP, GIF, TIFF and more. Set lossy quality and output size. |
| Files and queue | Import from Files or Photos, convert in batches, cancel or retry, and preview or share the result. |

Supported video paths request VideoToolbox hardware decoding and prefer hardware encoding when available. The app checks available encoders on the device. Remuxing copies compatible streams, and extracting audio skips video decoding.

## What's new in v1.1.0

- Video and audio bitrates follow each source by default. Original dimensions, frame rate and audio details appear before conversion.
- HDR notices appear at the top. HEVC can preserve HDR or tone map the picture to BT.709 SDR.
- Image resolution and lossy quality have independent sliders. Dimensions update live and quality starts at 100%.
- Imported files are selected automatically and count once.

## Install and use

1. Download the unsigned IPA for iOS or iPadOS 27 or later and import it into your sideloading tool.
2. Select a conversion type and add media from Files or Photos. Set the output format and start the queue.
3. Find results under **Files → On My iPhone / iPad → 大酷转格式 → 转换完成**.

[GitHub Releases](https://github.com/Coolliangyuu/FormatForge/releases) · [Gitee 发行版 / Releases](https://gitee.com/CoolLiangYu/FormatForge/releases)

If tapping Open in Files does nothing in LiveContainer, enable **Fix File Picker** for FormatForge in LiveContainer's app settings and restart the guest app. [LiveContainer guide](https://github.com/LiveContainer/LiveContainer#fix-file-picker--local-notification)

## Build from source

Use Xcode 27 with the iOS 27 SDK. Open `FormatForge.xcodeproj` and choose the FormatForge scheme, or run `bash Scripts/build-ipa.sh` to create an unsigned IPA in `Artifacts/`. The repository includes the required XCFrameworks. Run `bash Scripts/test-core.sh` and `bash Scripts/smoke-test.sh` for the core and media conversion tests.

Build 3 was compiled for ARM64 iPhoneOS and checked with the core and media tests. Sideload installation and hardware performance on iPhone are still pending. [Validation records](Docs/VALIDATION.md)

## License

[GNU GPL v3](LICENSE) · [依赖和对应源码 / Dependencies and corresponding source](Docs/DEPENDENCIES.md)

Made by **CoolLiangYu**.
