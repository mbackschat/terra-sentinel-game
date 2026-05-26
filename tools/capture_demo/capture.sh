#!/usr/bin/env bash
# Regenerate the demo screenshots + animated clips used in README.md and MANUAL.md.
#
#   ./tools/capture_demo/capture.sh
#
# Steps:
#   1. Runs tools/capture_demo/capture_demo.gd through GdUnit4 *windowed* (the
#      headless renderer produces blank textures — see docs/playtest-guide.md).
#      Godot steals macOS focus for ~30 s during this step.
#   2. Locates the user:// PNG output for this OS.
#   3. ffmpeg-composes five numbered frame sequences (anim1..5_NNN.png) into:
#        docs/demo/gameplay.{gif,mp4}         — hero "defend the humanoids" clip
#        docs/demo/enemies.{gif,mp4}          — enemy-variety showcase
#        docs/demo/pod-burst.{gif,mp4}        — Pod → Swarmer payoff
#        docs/demo/space-explosion.{gif,mp4}  — planet-destroyed Space mode entry
#        docs/demo/smart-bomb.{gif,mp4}       — Smart Bomb screen clear
#      Each GIF is downscaled to 480 px for markdown embed; each MP4 keeps
#      the native 960×540 as a lossless re-encode source.
#   4. Copies the still PNGs into docs/demo/.
#
# Requirements:
#   - godot on PATH (or $GODOT_BIN set)
#   - ffmpeg on PATH
#
# Re-run this whenever the game's visuals change. See docs/demo-capture.md for
# scenario design + ffmpeg recipe details.

set -e
cd "$(dirname "$0")/../.."
PROJECT_ROOT="$(pwd)"

GODOT_BIN="${GODOT_BIN:-$(command -v godot)}"
if [ -z "$GODOT_BIN" ]; then
    echo "godot not found on PATH and GODOT_BIN not set." >&2
    exit 1
fi
if ! command -v ffmpeg >/dev/null 2>&1; then
    echo "ffmpeg not found on PATH." >&2
    exit 1
fi

# Locate the user:// directory across OSes.
case "$(uname -s)" in
    Darwin)
        USER_DATA="$HOME/Library/Application Support/Godot/app_userdata/Terra Sentinel"
        ;;
    Linux)
        USER_DATA="${XDG_DATA_HOME:-$HOME/.local/share}/godot/app_userdata/Terra Sentinel"
        ;;
    MINGW*|MSYS*|CYGWIN*)
        USER_DATA="$APPDATA/Godot/app_userdata/Terra Sentinel"
        ;;
    *)
        echo "Unknown OS — set USER_DATA manually before re-running." >&2
        exit 1
        ;;
esac
DEMO_DIR="$USER_DATA/playtest_screenshots/demo"

echo "==> Running windowed capture (Godot will steal focus for ~30 s)..."
./runtests.sh --windowed tools/capture_demo/capture_demo.gd

if [ ! -d "$DEMO_DIR" ]; then
    echo "Expected capture output at $DEMO_DIR but the directory does not exist." >&2
    exit 1
fi

cd "$DEMO_DIR"

# encode_animation <prefix> <out-basename>
# Reads frames named "<prefix>NNN.png" and produces:
#   <basename>.mp4 (native 960×540, x264 lossless source)
#   <basename>.gif (480 px wide, palette-optimized for markdown embed)
encode_animation() {
    local prefix="$1"
    local basename="$2"
    local glob="${prefix}*.png"
    local ffmpeg_pattern="${prefix}%03d.png"

    # Use a shell glob (not the ffmpeg %d pattern) for existence check.
    local matches
    matches=( $glob )
    if [ ! -f "${matches[0]}" ]; then
        echo "warning: no frames matched '$glob' — skipping $basename" >&2
        return
    fi

    echo "    $basename — encoding MP4..."
    ffmpeg -y -loglevel error -framerate 30 -i "$ffmpeg_pattern" \
        -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p \
        -movflags +faststart \
        "$PROJECT_ROOT/docs/demo/$basename.mp4"

    echo "    $basename — encoding GIF (palette pass + paletteuse)..."
    # Textbook palettegen/paletteuse recipe. We experimented with the obvious
    # size-reduction flags (neighbor, max_colors, diff_mode=rectangle) and with
    # switching to animated WebP — see docs/demo-capture.md for the trail of
    # what didn't work and why. GIF stays best for this pixel-art content.
    local palette
    palette="$(mktemp -t stargate-palette.XXXX).png"
    ffmpeg -y -loglevel error -framerate 30 -i "$ffmpeg_pattern" \
        -vf "fps=30,scale=480:-1:flags=lanczos,palettegen=stats_mode=full" \
        "$palette"
    ffmpeg -y -loglevel error -framerate 30 -i "$ffmpeg_pattern" -i "$palette" \
        -filter_complex "fps=30,scale=480:-1:flags=lanczos[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=5" \
        "$PROJECT_ROOT/docs/demo/$basename.gif"
    rm -f "$palette"
}

echo "==> Encoding five animation clips..."
encode_animation anim1_ gameplay
encode_animation anim2_ enemies
encode_animation anim3_ pod-burst
encode_animation anim4_ space-explosion
encode_animation anim5_ smart-bomb

echo "==> Copying still PNGs into docs/demo/..."
STILLS=(
    title-info title-highscores gameplay-firing paused frag-explosion
    enemy-lander enemy-humanoid enemy-mutant enemy-bomber enemy-pod
    enemy-baiter enemy-swarmers
    feature-smartbomb-hud feature-smartbomb-clear
    feature-space-explosion feature-space-mode
)
for still in "${STILLS[@]}"; do
    if [ -f "$still.png" ]; then
        cp "$still.png" "$PROJECT_ROOT/docs/demo/$still.png"
    else
        echo "warning: $still.png missing from capture output" >&2
    fi
done

echo "==> Done. Updated assets under docs/demo/:"
ls -la "$PROJECT_ROOT/docs/demo/"
