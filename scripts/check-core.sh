#!/bin/sh
# Builds MusePoolCore with plain swiftc and runs CoreCheck. Works with Command Line Tools only
# (SwiftPM needs a full Xcode on this machine). Usage: scripts/check-core.sh
#
# Interop checks against muse-cli's Python libraries (noise, protobuf) run when
# MUSEPOOL_PYTHON points at a python that has them (default: the uv tool env of muse-cli);
# otherwise they are skipped and say so.
set -e
ROOT=$(cd "$(dirname "$0")/.." && pwd)
PKG="$ROOT/Packages/MusePoolCore"
OUT="${TMPDIR:-/tmp}/musepool-corecheck"
rm -rf "$OUT" && mkdir -p "$OUT"
swiftc -emit-library -emit-module -module-name MusePoolCore \
  -emit-module-path "$OUT/MusePoolCore.swiftmodule" -o "$OUT/libMusePoolCore.dylib" \
  "$PKG"/Sources/MusePoolCore/*.swift
swiftc -I "$OUT" -L "$OUT" -lMusePoolCore -Xlinker -rpath -Xlinker "$OUT" \
  -o "$OUT/corecheck" "$PKG"/Sources/CoreCheck/*.swift
MUSEPOOL_REPO="$ROOT" \
MUSEPOOL_PYTHON="${MUSEPOOL_PYTHON:-$HOME/.local/share/uv/tools/muse-cli/bin/python3}" \
MUSE_CLI_PKG="${MUSE_CLI_PKG:-$HOME/.local/share/uv/tools/muse-cli/lib/python3.11/site-packages/muse_cli}" \
"$OUT/corecheck"
