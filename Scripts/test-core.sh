#!/bin/bash
set -euo pipefail
forge_root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$forge_root"
mkdir -p .build/cache .build/modules
export CLANG_MODULE_CACHE_PATH="$forge_root/.build/modules"
export SWIFT_MODULECACHE_PATH="$forge_root/.build/modules"
forge_dev="$(xcode-select -p)"
if [[ "$forge_dev" == *CommandLineTools ]]; then
  export DYLD_LIBRARY_PATH="$forge_dev/Library/Developer/usr/lib${DYLD_LIBRARY_PATH:+:$DYLD_LIBRARY_PATH}"
  swift test --disable-sandbox --scratch-path .build/core --cache-path .build/cache \
    -Xswiftc -F -Xswiftc "$forge_dev/Library/Developer/Frameworks" \
    -Xlinker -rpath -Xlinker "$forge_dev/Library/Developer/Frameworks"
else
  swift test --scratch-path .build/core --cache-path .build/cache
fi
