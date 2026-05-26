#!/usr/bin/env bash
# Wrapper around GdUnit4's CLI runner.
#
# Usage:
#   ./runtests.sh                          # full suite, headless (no window, no focus theft)
#   ./runtests.sh tests/unit               # subset
#   ./runtests.sh tests/playtest/foo.gd    # single playtest
#   ./runtests.sh --windowed tests/playtest  # open a real window (needed for screenshots)
#
# By default we run headless so the test process never grabs window/keyboard focus on
# macOS. Pass --windowed when running playtests that need to capture screenshots —
# the headless renderer is null and produces blank PNGs.

set -e
cd "$(dirname "$0")"

GODOT_BIN="${GODOT_BIN:-$(command -v godot)}"
if [ -z "$GODOT_BIN" ]; then
    echo "godot not found on PATH and GODOT_BIN not set." >&2
    exit 1
fi

WINDOWED=0
FILTERED_ARGS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --windowed)
            WINDOWED=1
            shift
            ;;
        *)
            FILTERED_ARGS+=("$1")
            shift
            ;;
    esac
done

if [ ${#FILTERED_ARGS[@]} -eq 0 ]; then
    FILTERED_ARGS=("tests")
fi

HEADLESS_FLAGS=()
EXTRA_GDUNIT_ARGS=()
if [ $WINDOWED -eq 0 ]; then
    HEADLESS_FLAGS=(--headless --audio-driver Dummy)
    # GdUnit4 refuses to run input-simulating tests in headless mode by default
    # because InputEvents are not transported by the engine in headless. Pass
    # --ignoreHeadlessMode to override; tests that rely on InputEvents will still
    # behave as if there was no input, so use --windowed for playtest input scenarios.
    EXTRA_GDUNIT_ARGS=(--ignoreHeadlessMode)
fi

# Mirror addons/gdUnit4/runtest.sh's invocation but with --headless prepended.
# The -d --remote-debug pair prevents Godot's CLI debugger from looping on parse errors.
"$GODOT_BIN" "${HEADLESS_FLAGS[@]}" --path . -s -d --remote-debug tcp://127.0.0.1:0 \
    res://addons/gdUnit4/bin/GdUnitCmdTool.gd "${EXTRA_GDUNIT_ARGS[@]}" -a "${FILTERED_ARGS[@]}"
exit_code=$?

# Mirror the copy-log step from the upstream script.
"$GODOT_BIN" "${HEADLESS_FLAGS[@]}" --path . --quiet -s \
    res://addons/gdUnit4/bin/GdUnitCopyLog.gd -a "${FILTERED_ARGS[@]}" > /dev/null 2>&1 || true

exit $exit_code
