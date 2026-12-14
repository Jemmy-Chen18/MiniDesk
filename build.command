#!/bin/zsh
set -eu
cd "${0:A:h}"
dest="${1:-$PWD/build}"
bundle="$dest/MiniDesk.app"
mkdir -p "$bundle/Contents/"{MacOS,Resources}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/minidesk.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
export CLANG_MODULE_CACHE_PATH="${MODULE_CACHE_DIR:-$tmp/cache}"
mkdir -p "$tmp/MiniDesk.iconset"
swiftc tools/Icon.swift -o "$tmp/Icon"
"$tmp/Icon" "$tmp/MiniDesk.iconset" "$bundle/Contents/Resources/MiniDesk.icns"
cp Info.plist "$bundle/Contents/"
cp docs/Guide.*.html "$bundle/Contents/Resources/"
cp -R Resources/*.lproj "$bundle/Contents/Resources/"
plutil -lint "$bundle/Contents/Resources/"*.lproj/Localizable.strings
plutil -lint "$bundle/Contents/Info.plist"
clang -arch arm64 -mmacosx-version-min=14.0 -fobjc-arc -Wall -O2 Sources/Sidecar.m -framework Foundation -o "$bundle/Contents/MacOS/Sidecar"
swiftc -swift-version 5 -target arm64-apple-macos14.0 -O -module-cache-path "$CLANG_MODULE_CACHE_PATH" Sources/*.swift -o "$bundle/Contents/MacOS/MiniDesk"
codesign --force --sign - "$bundle/Contents/MacOS/Sidecar"
codesign --force --sign - "$bundle"
codesign --verify --deep --strict --verbose=2 "$bundle"
