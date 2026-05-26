#!/usr/bin/env bash
# Build the Web export + serve it + headless-load in real Chrome + assert it
# booted. The full local smoke harness for the GH-Pages-bound build.
#
# Usage:
#   ./tools/web/test_local.sh
#
# What it catches:
#   - Build failures (missing artifacts, wrong preset name)
#   - HTTP serving failures (wrong filenames, missing assets)
#   - JS loader errors (Uncaught / ReferenceError / TypeError / WebAssembly failures)
#   - wasm instantiation failure (Godot's "Godot Engine v4." banner never logged)
#   - Canvas init failure (screenshot is blank or near-blank)
#
# What it explicitly does NOT catch (would need Playwright + scripted input;
# see docs/web-build.md for rationale):
#   - Audio actually playing (browser autoplay policy gates AudioContext on a
#     user gesture; the smoke is pre-gesture)
#   - Gameplay correctness (we never press Space)
#   - IndexedDB-backed user:// persistence
#
# Success: exits 0; copies the captured screenshot to build/web/_smoke.png so
# a human can eyeball it post-hoc. Failure: exits non-zero and dumps relevant
# log tail.

set -e
cd "$(dirname "$0")/../.."

./tools/web/build.sh

PORT=8081
LOG="$(mktemp -t stargate-web-chrome.XXXXXX.log)"
SHOT="$(mktemp -t stargate-web-shot.XXXXXX.png)"
SERVER_LOG="$(mktemp -t stargate-web-serve.XXXXXX.log)"

python3 -m http.server --directory build/web "$PORT" >"$SERVER_LOG" 2>&1 &
SERVER_PID=$!
trap 'kill $SERVER_PID 2>/dev/null || true; rm -f "$LOG" "$SHOT" "$SERVER_LOG"' EXIT

# Wait for the server to come up (~6 s budget).
for _ in $(seq 1 30); do
    if curl -fsS -o /dev/null "http://localhost:$PORT/index.html" 2>/dev/null; then
        break
    fi
    sleep 0.2
done

# HTTP-sanity-check each required artifact (catches preset-vs-script name drift).
echo "==> Verifying artifacts over HTTP..."
for f in index.html index.pck index.wasm index.js index.audio.worklet.js; do
    if ! curl -fsS -o /dev/null "http://localhost:$PORT/$f"; then
        echo "  HTTP 404 for /$f" >&2
        exit 1
    fi
done
echo "    OK"

if [ ! -d node_modules/puppeteer-core ]; then
    echo "==> Installing puppeteer-core (one-time, ~38 MB into node_modules/)..."
    npm install --no-audit --no-fund --silent
fi

echo "==> Driving the build with puppeteer (boot detection + screenshot)..."
# smoke.js waits for "Godot Engine v4." in the page console BEFORE
# screenshotting — the load event fires too early for wasm builds.
if ! node tools/web/smoke.js "http://localhost:$PORT/index.html" "$SHOT"; then
    echo "==> FAIL: smoke.js reported failure." >&2
    exit 1
fi

cp "$SHOT" build/web/_smoke.png
SZ=$(stat -f%z "$SHOT" 2>/dev/null || stat -c%s "$SHOT")
echo "==> Web smoke OK"
echo "    Screenshot: build/web/_smoke.png ($SZ bytes)"
echo "    Open in browser: open http://localhost:$PORT/index.html  (server is killed on exit)"
