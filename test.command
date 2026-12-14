#!/bin/zsh
set -eu
cd "${0:A:h}"
tmp=$(mktemp -d "${TMPDIR:-/tmp}/minidesk-check.XXXXXXXX")
trap 'rm -rf "$tmp"' EXIT
export CLANG_MODULE_CACHE_PATH="${MODULE_CACHE_DIR:-$tmp/cache}"
cp -R Resources/*.lproj "$tmp/"
cp docs/Guide.*.html "$tmp/"
swiftc -swift-version 5 -target arm64-apple-macos14.0 -module-cache-path "$CLANG_MODULE_CACHE_PATH" Sources/Core.swift Sources/Language.swift tools/Checks.swift -o "$tmp/Checks"
"$tmp/Checks"
