# 大酷转格式 · FormatForge

[简体中文](README.md) · Author: **CoolLiangYu** · Version **1.1.0 (Build 3)**

iOS / iPadOS **27.0+**, bundle ID `com.CoolLiangYu.FormatForge`. Native SwiftUI app for local video, audio and image conversion, with a vendored FFmpegKit engine. The repository remains private and public releases are on hold pending device testing.

## What's changed in 1.1.0

- Inspect original video bitrate, dimensions, frame rate, HDR type, pixel format, duration and audio track details before conversion. Inspect image dimensions, frame count and file size.
- Video and audio bitrates follow each source by default. Manual overrides apply to the batch and can be reset. Estimates and target codec limits are indicated.
- HDR warnings appear first. HEVC has a Preserve HDR switch, disabled for SDR inputs. Turning it off invokes native HDR-to-SDR tone mapping; H.264 output also uses this SDR path.
- Image resolution scale and lossy quality have independent sliders. Quality defaults to 100%. Exact output dimensions update as scale changes.
- Imported files are automatically selected in the library. Canonical file identities prevent aliases from counting as two selections.
- Includes the Build 2 LiveContainer Swift runtime loading fix.

## Files and conversion

Imported copies and completed outputs are stored in the app's Documents directory, accessible through Apple's Files app:

```text
Files › On My iPhone / iPad › 大酷转格式
├── 导入文件 (Imports)
└── 转换完成 (Exports)
```

Import from Files or Photos, select one or more files, adjust output settings and start the queue. Outputs can be previewed, shared or saved elsewhere in Files. Originals are retained. Jobs use coordinated snapshots and only move complete results into Exports. Canceled and failed temporary files are cleaned up. Existing names receive a numeric suffix.

Video settings include container, codec, bitrate, frame rate, resolution, audio parameters, track selection, trimming and mute. Stream-copy remuxing avoids decoding when compatible. Audio extraction skips the video stream. The catalog contains 50 output configurations; availability is based on the actual system and engine components. See the Chinese README for the complete format lists.

Image scaling reduces each source's pixel dimensions independently; quality affects lossy encoding only. GIF/TIFF multi-frame preservation uses ImageIO, WebP uses FFmpeg. Other targets require exporting the first frame when multi-frame input is detected. JPEG transparency is flattened to white.

## Hardware and HDR

Regular video conversions query device capabilities, request VideoToolbox decoding when supported and prefer hardware H.264/HEVC encoding. Hardware encoding uses `-allow_sw 0`. Compatible retries retain working hardware components where possible; software fallback can be disabled. Decode requests without log confirmation are labeled accordingly.

HDR-to-SDR uses high-bit-depth AVFoundation decoding, explicit Core Image tone mapping in a floating-point color workspace and an 8-bit BT.709 native encode, then FFmpeg copies the encoded video and merges the selected audio from the original snapshot. Video is encoded once. iOS selects its native codec implementation, using hardware when available; the UI reports system encoding without claiming a measured hardware confirmation. Native decoding must support the source; unsupported containers are first remuxed into MOV without re-encoding. HDR inputs currently require H.264/HEVC output or stream copy. HEVC HDR preservation retains 10-bit color signaling; Dolby Vision dynamic metadata is not guaranteed.

## Build and sideload

Use Xcode 27 with the iOS 27 SDK on a compatible Mac, or manually run **Build sideload IPA** in GitHub Actions. Open `FormatForge.xcodeproj`, or run:

```sh
bash Scripts/test-core.sh
bash Scripts/smoke-test.sh
bash Scripts/build-ipa.sh
```

The generated unsigned IPA is `Artifacts/DaKu-FormatForge-1.1.0-build3-unsigned.ipa`. Your sideloading tool must sign the app and all embedded frameworks. `Scripts/generate-project.py` regenerates the Xcode project without XcodeGen. Runtime validation covers the main executable and all eight embedded frameworks, including FAT ARM64 slices.

In LiveContainer, enable **Fix File Picker** in this guest app's individual settings if Files selection produces no callback. Alternatively share from Files to LiveContainer and choose FormatForge. See [the official guide](https://github.com/LiveContainer/LiveContainer#fix-file-picker--local-notification).

## Validation and limits

See [validation records](Docs/VALIDATION.md) for core regression, real media tests and cloud build details. Tests cover representative paths; iPhone/LiveContainer UI behavior, long conversions and device hardware performance still require testing on the user's phone. Keep long jobs in the foreground; the system grants only limited background execution time. DRM content, MIDI rendering and network playlists are unsupported. Subtitle and attachment streams are excluded.

Licenses, pinned dependencies and local changes are recorded in [dependency notes](Docs/DEPENDENCIES.md) and the bundled third-party notices. Public source and binary release remains paused.
