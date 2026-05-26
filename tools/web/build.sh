#!/usr/bin/env bash
# Build the single-threaded Web export of Terra Sentinel.
#
# Usage:
#   ./tools/web/build.sh
#
# Produces:
#   build/web/index.html
#   build/web/index.pck       (game assets + scripts)
#   build/web/index.wasm      (Godot runtime, ~30 MB)
#   build/web/index.js        (Godot's JS loader)
#   build/web/index.audio.worklet.js
#   build/web/index.icon.png
#
# Requirements:
#   - godot 4.6.3 on PATH (or $GODOT_BIN set)
#   - Web export templates installed (Editor → Manage Export Templates, or run
#     `curl -L <tpz-url> | tar -xJ -C ~/Library/Application\ Support/Godot/export_templates/`)
#
# The preset name "Web Single-threaded" must exactly match export_presets.cfg.
# Thread Support is off so the resulting build does NOT require COOP/COEP
# headers — GitHub Pages can serve it directly. See docs/web-build.md.

set -e
cd "$(dirname "$0")/../.."

GODOT_BIN="${GODOT_BIN:-$(command -v godot)}"
if [ -z "$GODOT_BIN" ]; then
    echo "godot not found on PATH and GODOT_BIN not set." >&2
    exit 1
fi

mkdir -p build/web
rm -f build/web/index.*

echo "==> Exporting Web Single-threaded build..."
# Godot 4.6.3 on macOS occasionally segfaults during cleanup AFTER a successful
# --headless --export-release (signal 11 in ObjectDB::cleanup). The artifacts
# are already written when this happens. Don't trust the exit code — validate
# the produced files instead. The `|| true` keeps `set -e` from aborting.
"$GODOT_BIN" --headless --path . --export-release "Web Single-threaded" \
    "$(pwd)/build/web/index.html" || true

REQUIRED=(index.html index.pck index.wasm index.js index.audio.worklet.js index.icon.png)
MISSING=0
for f in "${REQUIRED[@]}"; do
    if [ ! -s "build/web/$f" ]; then
        echo "  missing or empty artifact: build/web/$f" >&2
        MISSING=1
    fi
done
[ $MISSING -ne 0 ] && exit 1

echo "==> Web build OK: $(du -sh build/web | cut -f1) total"
ls -lh build/web/
