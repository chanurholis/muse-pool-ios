#!/bin/sh
# Builds MusePoolCore with plain swiftc and runs CoreCheck. Works with Command Line Tools only
# (SwiftPM needs a full Xcode on this machine). Usage: scripts/check-core.sh
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PKG="$ROOT/Packages/MusePoolCore"
OUT="${TMPDIR:-/tmp}/musepool-corecheck"
rm -rf "$OUT" && mkdir -p "$OUT"
swiftc -emit-library -emit-module -module-name MusePoolCore \
  -emit-module-path "$OUT/MusePoolCore.swiftmodule" -o "$OUT/libMusePoolCore.dylib" \
  "$PKG"/Sources/MusePoolCore/*.swift
swiftc -I "$OUT" -L "$OUT" -lMusePoolCore -Xlinker -rpath -Xlinker "$OUT" \
  -o "$OUT/corecheck" "$PKG"/Sources/CoreCheck/main.swift
"$OUT/corecheck"
