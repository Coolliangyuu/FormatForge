#!/bin/bash
set -euo pipefail
forge_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$forge_root"
python3 - <<'PY'
from pathlib import Path
import shutil
root=Path.cwd(); target=root/'.build/EngineSmoke'; (target/'Sources').mkdir(parents=True,exist_ok=True)
(target/'Package.swift').write_text('''// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "EngineSmoke", platforms: [.macOS(.v14)], dependencies: [.package(path: "../../Vendor/FFmpegKit")], targets: [.executableTarget(name: "EngineSmoke", dependencies: [.product(name: "ffmpegkit", package: "ffmpegkit")], path: "Sources")])
''')
files=list((root/'FormatForge/Core').glob('*.swift'))
files += [root/'FormatForge/Services'/name for name in ['FFmpegEngine.swift','FileLibrary.swift','ImageConverter.swift','HDRToneMapper.swift','SourceInspector.swift']]
files.append(root/'Scripts/EngineSmoke.swift')
for p in files: shutil.copy2(p,target/'Sources'/p.name)
PY
export CLANG_MODULE_CACHE_PATH="$forge_root/.build/modules"
export SWIFT_MODULECACHE_PATH="$forge_root/.build/modules"
swift run --package-path .build/EngineSmoke --scratch-path .build/smoke EngineSmoke
