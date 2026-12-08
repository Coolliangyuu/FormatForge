#!/bin/bash
set -euo pipefail
forge_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$forge_root"
if ! xcodebuild -version >/dev/null 2>&1; then
  echo "需要完整 Xcode 27 与 iOS SDK。当前只有 Command Line Tools，无法生成 IPA。" >&2
  exit 1
fi
forge_sdk="$(xcrun --sdk iphoneos --show-sdk-version)"
if [ "${forge_sdk%%.*}" -lt 27 ]; then
  echo "当前 iOS SDK 为 $forge_sdk；本工程要求 iOS 27 SDK。请使用 Xcode 27 或云端工作流。" >&2
  exit 1
fi
python3 Scripts/generate-project.py
mkdir -p .build/ios Artifacts
xcodebuild -project FormatForge.xcodeproj -scheme FormatForge \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -derivedDataPath "$forge_root/.build/ios" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY= \
  ARCHS=arm64 ONLY_ACTIVE_ARCH=NO build
forge_app="$forge_root/.build/ios/Build/Products/Release-iphoneos/FormatForge.app"
if [ ! -d "$forge_app" ]; then echo "构建未产生 .app" >&2; exit 1; fi
forge_stage="$(mktemp -d "$forge_root/.build/ipa.XXXXXX")"
trap 'rm -rf "$forge_stage"' EXIT
mkdir -p "$forge_stage/Payload"
ditto "$forge_app" "$forge_stage/Payload/FormatForge.app"
forge_build="$(/usr/libexec/PlistBuddy -c 'Print CFBundleVersion' "$forge_stage/Payload/FormatForge.app/Info.plist")"
forge_version="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$forge_stage/Payload/FormatForge.app/Info.plist")"
forge_name="DaKu-FormatForge-${forge_version}-build${forge_build}-unsigned"
# Validate every embedded image; hosted dlopen loaders have different executable paths.
python3 Scripts/normalize-ios-runtime.py "$forge_stage/Payload/FormatForge.app" \
  --report "$forge_root/Artifacts/$forge_name.runtime.json"
# Sideload tools must sign the app and every embedded framework with the user's identity.
python3 - "$forge_stage/Payload/FormatForge.app" <<'PY'
from pathlib import Path
import shutil,sys,subprocess
app=Path(sys.argv[1])
for framework in app.rglob('*.framework'):
    subprocess.run(['codesign','--remove-signature',str(framework)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
subprocess.run(['codesign','--remove-signature',str(app)],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
for path in list(app.rglob('_CodeSignature')):
    if path.is_dir(): shutil.rmtree(path)
for path in list(app.rglob('embedded.mobileprovision')): path.unlink()
PY
forge_ipa="$forge_root/Artifacts/$forge_name.ipa"
rm -f "$forge_ipa"
(cd "$forge_stage" && /usr/bin/zip -qry "$forge_ipa" Payload)
shasum -a 256 "$forge_ipa" > "$forge_ipa.sha256"
echo "已生成：$forge_ipa"
echo "此 IPA 尚未签名。交给你的侧载工具对应用及所有内嵌框架重新签名后安装。"
