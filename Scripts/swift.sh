#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export DYLD_LIBRARY_PATH="$PWD/.local/sdk/sherpa_onnx/lib"
export CLANG_MODULE_CACHE_PATH="$PWD/.local/cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$CLANG_MODULE_CACHE_PATH"
# This package uses Swift Testing exclusively. Avoid a redundant XCTest launch.
if [[ ${1:-} == test ]]; then set -- "$@" --disable-xctest; fi
exec swift "$@" --disable-sandbox --cache-path "$PWD/.local/swift-cache" --config-path "$PWD/.local/swift-config" --security-path "$PWD/.local/swift-security" -Xlinker -rpath -Xlinker "$DYLD_LIBRARY_PATH"
