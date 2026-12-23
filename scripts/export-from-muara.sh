#!/bin/sh
# Builds MusePoolCore + the export tool with plain swiftc (Command Line Tools suffice) and runs it.
# Usage: scripts/export-from-muara.sh --out ~/Desktop/musepool-export.mpx
#        scripts/export-from-muara.sh --verify ~/Desktop/musepool-export.mpx
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PKG="$ROOT/Packages/MusePoolCore"
OUT="${TMPDIR:-/tmp}/musepool-export-tool"
mkdir -p "$OUT"
if [ ! -x "$OUT/export-from-muara" ] || [ -n "$(find "$PKG/Sources/MusePoolCore" "$ROOT/scripts/export-from-muara" -newer "$OUT/export-from-muara" -name '*.swift' 2>/dev/null)" ]; then
  swiftc -emit-library -emit-module -module-name MusePoolCore \
    -emit-module-path "$OUT/MusePoolCore.swiftmodule" -o "$OUT/libMusePoolCore.dylib" \
    "$PKG"/Sources/MusePoolCore/*.swift
  swiftc -I "$OUT" -L "$OUT" -lMusePoolCore -Xlinker -rpath -Xlinker "$OUT" \
    -o "$OUT/export-from-muara" "$ROOT"/scripts/export-from-muara/main.swift
fi
exec "$OUT/export-from-muara" "$@"
