# Demo asset capture

How the screenshots and animated GIF in `docs/demo/` are produced — and how to refresh them when the game's visuals change.

## When to re-run

Re-capture whenever the player-visible surface of the game shifts and the README / MANUAL assets risk becoming a lie:

- **Sprites or HUD changed** (new player ship, new enemy art, repositioned score label, minimap restyled).
- **Title screen content changed** (new logo treatment, controls panel reworded, new attract-mode phase).
- **New visual feature shipped** (a pause overlay restyle, a screen-shake, a particle effect that wasn't there before).
- **Resolution or aspect ratio changed.**

Cosmetic-only doc edits don't require a re-capture.

## What gets produced

All under `docs/demo/`:

**Stills**

| File | Source | Used by |
|---|---|---|
| `title-info.png` | TitleScreen forced to `Phase.INFO` | `MANUAL.md` title section |
| `title-highscores.png` | TitleScreen forced to `Phase.HIGH_SCORES` with seeded scores | `MANUAL.md` high-scores section |
| `gameplay-firing.png` | Wave 1 with the lazer beam in flight | `MANUAL.md` lazer section |
| `paused.png` | PAUSED mode showing the "PAUSED" overlay | (reserved) |
| `frag-explosion.png` | Player ship mid-frag (`frag_time ≈ 0.3`) | `MANUAL.md` lives & game-over section |
| `enemy-lander.png` | Lander descending toward a humanoid | `MANUAL.md` visual reference |
| `enemy-humanoid.png` | Lander mid-abduction with humanoid in tow | `MANUAL.md` visual reference |
| `enemy-mutant.png` | Mutant in pursuit | `MANUAL.md` visual reference |
| `enemy-bomber.png` | Bomber + freshly-dropped Bomb | `MANUAL.md` visual reference |
| `enemy-pod.png` | Pod drifting in the upper half | `MANUAL.md` visual reference |
| `enemy-baiter.png` | Baiter darting at the player | `MANUAL.md` visual reference |
| `enemy-swarmers.png` | Aftermath of a Pod kill | `MANUAL.md` visual reference |
| `feature-smartbomb-hud.png` | HUD bomb-icon row visible with 3 remaining bombs | `MANUAL.md` Smart Bomb section (reference) |
| `feature-smartbomb-clear.png` | Many enemies mid-frag after a Smart Bomb press | `MANUAL.md` Smart Bomb section (reference) |
| `feature-space-explosion.png` | Mountains mid frag-scatter — planet-destroyed transition | `MANUAL.md` Space mode section (reference) |
| `feature-space-mode.png` | Post-explosion Space wave — starfield + mutants, no terrain | `MANUAL.md` Space mode section (reference) |

**Animations** — each as both a 480 px GIF (for markdown embed) and a native-960×540 MP4 (lossless source for re-encoding).

| Clip | Scene | Used by |
|---|---|---|
| `gameplay.{gif,mp4}` | Hero "defend the humanoids" — abduction-in-progress, Bomber + Baiter incoming, player fires | `README.md` hero |
| `enemies.{gif,mp4}` | Enemy variety showcase — Lander, Mutant, Bomber, Pod, Baiter all on-screen simultaneously | `MANUAL.md` "Everything at once" section + README caption link |
| `pod-burst.{gif,mp4}` | The Pod → 8-Swarmer payoff in motion | `MANUAL.md` Pod section + README caption link |
| `space-explosion.{gif,mp4}` | Planet-destroyed transition — pre-explosion mountains → frag scatter + flash → settled starfield | `MANUAL.md` Space mode section |
| `smart-bomb.{gif,mp4}` | Screen full of enemies → Smart Bomb press → synchronised frag scatter | `MANUAL.md` Smart Bomb section |

The GIFs are intentionally half-resolution (480 px wide) so they embed cleanly in markdown views (GitHub clamps wide images). The MP4s keep the original 960×540 so they can be re-encoded without re-running the capture.

## How to re-run

```bash
./tools/capture_demo/capture.sh
```

That's the whole command. It:

1. Validates `godot` and `ffmpeg` are on `PATH`.
2. Runs `tools/capture_demo/capture_demo.gd` via the project's `runtests.sh --windowed`. **Godot opens a window and grabs macOS focus for ~30 s.** This is necessary — the headless renderer produces blank textures (documented in [`docs/playtest-guide.md`](playtest-guide.md) under "screenshot caveats"). On Linux/Windows the window still opens, but focus theft is a macOS-specific irritation.
3. Locates the per-OS `user://` directory where the harness wrote the frames:
   - macOS: `~/Library/Application Support/Godot/app_userdata/Terra Sentinel/playtest_screenshots/demo/`
   - Linux: `~/.local/share/godot/app_userdata/Terra Sentinel/playtest_screenshots/demo/`
   - Windows: `%APPDATA%/Godot/app_userdata/Terra Sentinel/playtest_screenshots/demo/`
4. ffmpeg-composes the 90 `anim_NNN.png` frames into `docs/demo/gameplay.mp4` (lossless) and `docs/demo/gameplay.gif` (palette-optimized for embed).
5. Copies the still PNGs into `docs/demo/`.
6. Prints the final directory listing.

Run `git diff docs/demo/` afterward to review what changed before committing.

## How the harness works

`tools/capture_demo/capture_demo.gd` is a single-test `GdUnitTestSuite`. It uses the same `GdUnitSceneRunner` infrastructure as the regular playtests, so:

- It can load `res://main/Main.tscn` end-to-end.
- It can `Input.action_press("fire")` / `Input.action_press("thrust")` to drive the player.
- It can `await runner.simulate_frames(N)` between captures to advance the game in a controllable way.

The capture loop is straightforward:

```gdscript
# Save the current viewport as a PNG into user://playtest_screenshots/demo/
func _save(viewport: Viewport, name: String) -> void:
    var img: Image = viewport.get_texture().get_image()
    img.save_png(OUT_DIR + name + ".png")
```

That's the entire screenshot mechanism. Each still is one `_save()` call at a chosen game state.

### Why outside `tests/`

The capture suite is under `tools/capture_demo/`, not `tests/`. `runtests.sh` defaults to scanning `tests/` only, so the capture script never runs as part of the normal CI / pre-commit suite — it's strictly opt-in via the dedicated wrapper. This matters because:

- The capture takes 5+ seconds and opens a window, both of which are hostile to a fast headless `./runtests.sh` workflow.
- The capture mutates `HighScores.scores` (to populate the title screen panel). A test that mutates a global autoload is fine when invoked in isolation, but would pollute the rest of the suite if it ran alongside other tests.

### Dirty-state auto-detection

Two bug classes have shown up at least once in the harness's history:

- **Dialog overlay leaking** — `PlaytestHelper.clear_all_enemies` (used in scene reset) zeros `GameState.landers_to_warp`. On the next physics tick `WaveManager` sees `active_enemies + landers_to_warp == 0` and flips `attack_wave_complete = true`, which puts Main into `DIALOG` mode and starts fading in an "ATTACK WAVE N COMPLETE" overlay. That overlay then lands on top of every subsequent screenshot until something resets the flag.
- **Pause overlay leaking** — the harness occasionally pressed `pause` twice (to enter then exit PAUSED) but in windowed mode the second press's rising-edge tracker can drop the toggle, leaving "PAUSED" visible on the next still.

To prevent both from silently shipping again, two helpers wrap `_save()`:

```gdscript
_save_clean(viewport, main, runner, name)
# Asserts: mode == PLAYING, dialog_overlay.visible == false,
#          attack_wave_complete == false, player_killed == false.
# On a dirty state: push_warning (which prints a GdUnit warning showing
# exactly which still and which field was wrong), force-clean the state,
# await 2 frames for the re-render, then save.

_save_paused(viewport, main, name)
# Asserts mode == PAUSED and overlay is visible (so the capture is
# actually showing PAUSED, not a stale dirty state).
```

Use `_save_clean` for every still that should depict normal gameplay; use `_save_paused` only for the paused capture. The animation frames (`anim1/2/3_NNN.png`) use the raw `_save` — frame-by-frame checks would be wasteful at 80+ frames per clip — but the `_reset_scene` helper invoked before each animation explicitly restores `landers_to_warp = 30` and clears the wave-complete + player-killed flags, so the dirty-state condition can't arise mid-clip.

When the warnings fire, they look like:

```
warning: capture_demo[enemy-lander]: dirty state detected, forcing clean
and re-rendering. Issues: dialog_overlay.visible=true (text='ATTACK WAVE
1 COMPLETE')
```

That tells you (a) what got captured wrong, (b) what the contamination was, (c) what code path likely caused it. The capture still ships — the helper force-cleans before saving — but the warning means somebody added a path that triggers the leak again and the fix should be made at that path, not by tweaking the assertion threshold.

### Why the harness, not manual screenshots

Manual screenshots get stale: someone retakes them at a different zoom level, on a different OS, with a different system cursor visible, and the docs drift. The harness:

- Captures at the project's canonical 960×540 viewport every time.
- Frames each shot at a known game state (specific wave, specific frag-time, specific dialog) so a re-capture six months from now produces a comparable image.
- Is itself versioned alongside the code — if a new HUD label appears, the harness probably needs an update too, and that update lives next to the code that introduced the change.

### Why simulate_frames stride matters

In **windowed** mode (the only mode that produces non-blank captures), `runner.simulate_frames(N)` advances roughly `N` physics ticks. The GIF uses `simulate_frames(2)` between samples × 90 captures = ~180 ticks of game time = ~3 s at 60 Hz. At 30 fps GIF output, that lands at exactly 3 s of playback (the frames are sampled at half the game's tick rate).

In **headless** mode the ratio is closer to 0.4× (documented in `docs/vendor/monkey2-to-godot4-migration.md` §12 pitfall 15), but headless captures are blank anyway so this doesn't matter for asset regeneration.

## Customizing the capture

If you want a longer / shorter / different-pacing animation, edit the constants near the top of `tools/capture_demo/capture_demo.gd`:

```gdscript
const ANIM_FRAMES: int = 90     # more frames = longer GIF
const ANIM_STRIDE: int = 2      # simulate_frames between captures
```

If you want a different scene as a still (say, a Mutant pursuing the player), spawn the actor directly via `PlaytestHelper.spawn_into(main.actors_root, Mutant)` after `start_game()`, advance a few frames, and call `_save()`. The pattern is already in the test for the frag-explosion still.

## ffmpeg recipe details

Both encodes happen inside `capture.sh`. The recipes:

**MP4 — lossless source, native resolution:**

```bash
ffmpeg -y -framerate 30 -i 'anim_%03d.png' \
    -c:v libx264 -preset slow -crf 18 -pix_fmt yuv420p \
    -movflags +faststart \
    gameplay.mp4
```

- `crf 18` is visually lossless for retro pixel art at this size.
- `yuv420p` + even dimensions is required for Safari/QuickTime/GitHub player compatibility. The 960×540 source already has even dimensions.
- `+faststart` puts the MP4's moov atom at the front so it streams (relevant when previewing directly on GitHub).

**GIF — palettegen + paletteuse, downscaled to 480 px:**

```bash
# Pass 1: derive an optimized palette from the whole frame sequence.
ffmpeg -y -framerate 30 -i 'anim_%03d.png' \
    -vf "fps=30,scale=480:-1:flags=lanczos,palettegen=stats_mode=full" \
    palette.png

# Pass 2: encode using the palette + Bayer dither.
ffmpeg -y -framerate 30 -i 'anim_%03d.png' -i palette.png \
    -filter_complex "fps=30,scale=480:-1:flags=lanczos[x];[x][1:v]paletteuse=dither=bayer:bayer_scale=5" \
    gameplay.gif
```

Two passes are necessary because GIF is palette-based: the single global palette has to be chosen from all frames at once. `lanczos` downscaling smooths the sub-pixel jitter in the minimap mountain row (see below). `bayer_scale=5` is a moderate dither setting — lower values smear; higher values look noisy on flat backgrounds.

If you need a larger or smaller GIF, change `scale=480:-1` to your target width.

### What we tried for size reduction and why none of it is in the recipe

A focused experiment session worked through every plausible knob. None of them improved on the textbook GIF recipe for this specific content (retro pixel art with hard-edge sprites, 1-px minimap mountain row, Bayer-dithered output). The trail of failed attempts is preserved here so the next person doesn't redo the same loops.

**`scale=flags=neighbor` — visible minimap flicker.**

Initial pitch: at exact 2:1 downscale (960 → 480) for pixel-art content, nearest-neighbour should preserve the pixel grid AND avoid inventing intermediate colours that inflate the palette. Measured savings: ~60 %.

What broke: the minimap's mountain row scrolls *sub-pixel* amounts each frame (`Minimap.scanner_to_planet_x` in `ui/Minimap.gd` reads `GameState.scroll_x`, which advances continuously with player velocity). The 1-px line therefore lands on fractional Y positions like 59.2, 59.4, 59.7 across consecutive frames. Lanczos blends that jitter into a continuously-visible line of varying intensity. Neighbour at 2:1 picks exactly one source row per output row — so the line is either *in* the kept row or *in* the dropped row, frame to frame. Strobing on/off flicker, immediately obvious in the GIF.

If the minimap is ever changed to render at integer-only positions (e.g. `floor(World.mountains[px] * sy)`), the source jitter goes away and neighbour becomes safe. Until then: lanczos.

**`palettegen=max_colors=128` — modest win, kept off for simplicity.**

Caps the global palette at 128 entries instead of the default 256. The game's actual colour count is small (background, brown mountains, per-enemy sprite palettes, lazer yellow), so 128 fits comfortably and 7-bit indices pack more densely than 8-bit. Measured savings: ~5–10 % across all clips, no visible quality cost.

Reason it's not in the recipe: minor enough that staying close to the textbook palettegen/paletteuse pipeline wins on simplicity. Revisit if total `docs/demo/` size becomes a real concern.

**`paletteuse=diff_mode=rectangle` — measured no savings on this content.**

The advertised behaviour: frame *N* re-encodes only the bounding rectangle of pixels that changed since frame *N-1*. Should be a big win on mostly-static playfield + minimap + HUD content.

Measured savings on our clips: **~0 %, and some files actually grew slightly** (e.g. `pod-burst.gif` +4 %, `smart-bomb.gif` +13 %).

Why it failed: Bayer dithering perturbs pixels by deterministic position-based offsets. The moment *anything* moves on screen — the player thrusting forward, the camera scrolling, an enemy walking — the dither offsets shift across nearby pixels in a wave pattern. The diff rectangle ends up covering almost the whole frame anyway. The optimisation has nothing meaningful left to skip.

An earlier (incorrect) theory blamed `diff_mode=rectangle` for the minimap flicker. That was a misdiagnosis — flicker came from `neighbor`, not from this flag. The two were enabled together; removing this one didn't fix it. Documented here so the same bad theory doesn't get repeated.

**Animated WebP — both larger AND worse-looking than GIF on this content.**

Initial pitch: WebP at q=75 is "industry-standard ~40 % smaller than GIF for similar quality" — applies to *most* content. For pixel-art with hard sprite edges and few colours, it doesn't.

Measured on `gameplay`:
- Original GIF: ~970 KB.
- WebP via `gif2webp` from the GIF intermediate (q=75): ~876 KB. Only ~10 % smaller, far below the projection.
- WebP via `img2webp` direct from PNG sequence (q=75): ~1133 KB. **17 % *larger* than the GIF.**
- Lowering `img2webp` to q=60/q=40/q=25: ~1.2–1.4 MB. Lower quality, *bigger* files (encoder spends more bits trying to approximate the destroyed pixel patterns).

Why it failed:
1. **WebP's lossy DCT encoder is built for photographs** with smooth gradients. Pixel-art's hard transitions look like high-frequency noise to it.
2. **At high quality (q ≥ 75) the encoder preserves the source faithfully**, including the 24-bit colour depth, producing big files.
3. **At lower quality the encoder *smooths* the transitions**, producing visible mush — and the resulting blur is harder to compress than the original sharp edges, so the file doesn't even get smaller.
4. **The user-visible result included apparent frame-drops** — inter-frame coding can't find clean matches in the dithered chaos, so it falls back to full-frame keyframes that read as jumps.

GIF wins here because LZW + palette quantisation matches our content exactly: ≤256 colours, repeated horizontal pixel runs, hard transitions. The general "WebP wins" intuition is correct for ~90 % of web content; pixel-art GIFs are the exception.

If the project ever moves to high-colour photographic content (e.g. a marketing splash render with smooth gradients), WebP becomes worth revisiting. For arcade gameplay clips, don't.

### Lessons

- **Benchmark before swapping formats.** "WebP is smaller than GIF" is true for photographs and false for pixel art; we should have measured one clip before changing the pipeline. Owed and ate.
- **Don't separately tune flags whose effects depend on each other.** The `neighbor` + `max_colors=128` + `diff_mode=rectangle` triple was added together. When the result flickered, isolating *which* flag caused it took more iterations than necessary — separately benchmarking each would have been faster.
- **The textbook recipe for GIF on pixel-art has had decades of tuning.** Outperforming it requires either content-specific knowledge (e.g. game-side changes to remove sub-pixel jitter) or accepting a different format entirely (MP4 via `<video>` works fine but loses some markdown-renderer portability).

## Why the MP4 has no audio

Deliberate — the capture pipeline is video-only:

1. The GdUnit harness writes one PNG per simulated frame to `user://playtest_screenshots/demo/`.
2. ffmpeg assembles the PNG sequence into MP4 / GIF.

PNGs carry no audio track, so the MP4 ends up silent. Two compounding reasons we don't try to fix this:

- **The GdUnit runner is not real-time.** It advances physics ticks as fast as the engine can churn — the 160 game-ticks our harness captures take roughly 5 wall-clock seconds of windowed runtime, not 2.7. Even if we recorded system audio in parallel, the playback timing wouldn't line up with the rendered frames.
- **Hero GIFs are silent by convention.** README embeds and short autoplay videos are silent by default in most browsers (autoplay-with-audio is blocked unless the user opts in), so an audio track adds size without payoff.

If you ever need an audio-bearing version (e.g. for a YouTube clip), the right path is a separate pipeline: rewrite the capture as a real-time scene runner (one tick per 1/60 s) and pipe the windowed game through OS-level screen+audio capture (macOS `ffmpeg -f avfoundation`, Linux PipeWire/PulseAudio, Windows WASAPI loopback). That's a meaningfully different harness; don't bolt it onto `capture_demo.gd`.

## When the capture fails

| Symptom | Cause | Fix |
|---|---|---|
| All PNGs are 0 bytes or all-black | Ran headless somehow | Re-run `./tools/capture_demo/capture.sh` (which forces `--windowed`) |
| `No animation frames found in $DEMO_DIR` | Capture suite crashed early | Check the GdUnit4 console output above — usually a typo or rename in `Main`/`Player` API. The suite is a normal test; debug it as one. |
| GIF looks washed out or banded | Palette pass failed | Re-run; if persistent, lower `bayer_scale` from 5 toward 3. |
| MP4 won't play in QuickTime | Wrong pixel format | Verify `-pix_fmt yuv420p` is in the encode command. |
