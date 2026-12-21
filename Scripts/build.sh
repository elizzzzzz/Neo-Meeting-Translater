#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
Scripts/prepare.sh
Scripts/swift.sh build -c release
# File Provider may reattach FinderInfo while signing a synced directory.
# Assemble, sign and audit the archive on the local temporary volume first.
mkdir -p dist
stage=$(mktemp -d "${TMPDIR:-/tmp}/nmt-build.XXXXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/NMT.app/Contents"
mkdir -p "$app"/{Resources,MacOS,Frameworks}
cp Scripts/Info.plist "$app/Info.plist"
cp .build/release/NMT "$app/MacOS/NMT"
cp .local/sdk/sherpa_onnx/lib/{libsherpa-onnx-c-api,libonnxruntime}.dylib "$app/Frameworks/"
cp LICENSE NOTICE THIRD_PARTY_NOTICES.md "$app/Resources/"
cp .local/sdk/sherpa_onnx-2.0.1.dist-info/licenses/LICENSE "$app/Resources/sherpa-onnx-LICENSE"
cp .local/ort-{LICENSE,ThirdPartyNotices.txt} "$app/Resources/"
swift -module-cache-path "$PWD/.local/cache" Scripts/Icon.swift .local/NMT.iconset
iconutil -c icns .local/NMT.iconset -o "$app/Resources/NMT.icns"
# Keep only portable library search paths in the bundle.
otool -l "$app/MacOS/NMT" | awk '/LC_RPATH/{getline;getline;sub(/^ *path /,"");sub(/ \(offset.*$/,"");if(/^\// && !/^\/usr\/lib\/swift/)print}' | while IFS= read -r path; do
  install_name_tool -delete_rpath "$path" "$app/MacOS/NMT"
done
xattr -cr "$stage/NMT.app"
for f in "$app"/Frameworks/*.dylib; do codesign --force --sign - "$f"; done
codesign --force --sign - "$stage/NMT.app"
codesign --verify --deep --strict "$stage/NMT.app"
version=$(plutil -extract CFBundleShortVersionString raw "$app/Info.plist")
archive="NMT-${version}-macOS-arm64.zip"
ditto -c -k --keepParent --norsrc "$stage/NMT.app" "$stage/$archive"
ditto -x -k "$stage/$archive" "$stage/unpacked"
codesign --verify --deep --strict "$stage/unpacked/NMT.app"
if [[ -e dist/NMT.app ]]; then mv dist/NMT.app "$stage/previous.app"; fi
mv "$stage/NMT.app" dist/NMT.app
mv "$stage/$archive" dist/
(cd dist && shasum -a 256 "$archive" > SHA256SUMS)
echo "$PWD/dist/NMT.app"
