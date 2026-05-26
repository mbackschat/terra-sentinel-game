# Defender Quick-Wins Plan

Arcade-fidelity polish derived from the research in `docs/vendor/defender-arcade.md`. Each item is a single-commit deviation from the verbatim Monkey 2 port — small enough not to need source-level rework, large enough to be visibly "Defender" rather than "generic shmup".

Source-of-truth for the arcade-side specification: `docs/vendor/defender-arcade.md`. This plan tracks how those specs land in the codebase.

Items 1–3 shipped during the iteration. Items 4–5 are the open work.

## Status

| # | Item | State |
|---|---|---|
| 1 | HUD frame colour fix (dark blue-purple, not cyan) | ✅ shipped |
| 2 | Scanner view-indicator brackets | ✅ shipped |
| 3 | HBDV heartbeat cue + BG1 continuous background | ✅ shipped |
| 4 | Right-side HUD with high-score display | ✅ shipped |
| 5 | Laser dash pattern | ✅ shipped |

## 1. HUD frame colour fix — shipped

**Arcade spec:** `docs/vendor/defender-arcade.md` §1.4. Scanner outline + status-strip divider are dark blue-purple, not cyan.

**Implementation:**
- `Color(0.22, 0.10, 0.78)` in `Main.tscn::HudSeparator` (1 px strip across the window at y=80) and `Minimap.gd::_SCANNER_BORDER_COLOR` (1 px inset border around the 640×80 scanner).

**Notes:** the first cut used cyan because the polish-list debug text (`InvincibleLabel`) is cyan; the arcade chrome is not.

## 2. Scanner view-indicator brackets — shipped

**Arcade spec:** `docs/vendor/defender-arcade.md` §1.2. Two open brackets (top + bottom horizontals with short vertical stubs at each end) frame the visible playfield slice on the scanner. Side edges are open — it is not a closed rectangle.

**Implementation:**
- `Minimap._draw_view_indicator()` paints the brackets at scanner pixels `[~236.5, ~403.5]` (width 167), drawn last over mountains + blips.
- Position is **invariant** of player position. The port's scanner is scroll-relative — `scroll_x` is derived in `Actor._apply_motion` so the visible playfield band always lands at the same scanner coordinates; the scanner content scrolls *under* the bracket overlay. Locked down by `tests/unit/test_minimap.gd`.

## 3. HBDV heartbeat + BG1 continuous background — shipped

**Arcade spec:** `docs/vendor/defender-arcade.md` §3.1 and §3.2. HBDV (cmd `$01`, GWAVE) is the iconic one-shot cue at game start — ~1.2 s, ends. BG1 (cmd `$0F`, FNOISE) is the continuous "throbbing engine room" loop under all gameplay.

**Implementation:**
- `assets/sounds/bg_heartbeat.wav` — HBDV capture, played as a one-shot via `Audio.play("heartbeat", -6.0)` in `Main._on_title_start_pressed`.
- `assets/sounds/bg_background.wav` — BG1 capture, looped via `Audio.start_loop("background", -12.0)`; stopped on `_enter_title` / `_enter_pause` / `_enter_dialog(GAME_OVER)`; resumed on `_exit_pause` back to PLAYING.
- Both respect `Audio.demo_mute` (attract-mode demo is silent).

### Deviations & findings — Godot 4.6 looping WAVs

Two import-pipeline quirks bit us during this work. Locking them down here so future-you isn't stuck re-debugging:

1. **`compress/mode=2` (QOA, the default) does not honour looping in Godot 4.6.** Setting `loop_mode = LOOP_FORWARD` on a QOA-compressed `AudioStreamWAV` plays once and stops. Use `compress/mode=0` (PCM) for any WAV intended to loop. File-size cost on a 1–2 second background sound is negligible.
2. **`edit/loop_end=-1` in the `.import` file does not auto-populate `loop_end` to the sample count.** The imported `AudioStreamWAV` has `loop_end=0`, which means "loop samples 0..0" (empty range) — playback ends immediately after the first iteration. Fix: override at runtime in `Audio.init_sounds()` via `loop_end = int(mix_rate * get_length())`. Regression locked down by `tests/unit/test_audio.gd::test_init_sounds_sets_loop_end_for_looping_wavs`.
3. **`loop_mode` on the `AudioStreamWAV` resource is honoured by `AudioStreamPlayer` at play-time.** No need to set it on the player — set it on the resource and it sticks.

## 4. Right-side HUD with high-score display — shipped

**Arcade spec:** `docs/vendor/defender-arcade.md` §1.1 and §1.3. Lives + smart bombs sit to the **left** of the scanner (next to the score); the **right** side carries the high score in yellow (`HI <value>`).

**Implementation:**
- Lives + smart bombs moved into the left HUD column under the score: `LivesIcons` and `SmartBombIcons` in `Main.tscn::HUD` at `offset_left=10, offset_right=160` (was `805..955`). Both widgets switched from right-aligned to **left-aligned** rendering — the leftmost icon hugs `x=0` within the widget so the row grows rightward toward the scanner edge.
- New `ui/HighScoreLabel.gd` + `HighScoreLabel` Label node in `Main.tscn::HUD` on the right side (`offset_left=805, offset_right=955`, font-size 16, yellow). Reads `HighScores.top_score()` each tick and renders `HI <value>`.
- `InvincibleLabel` keeps its existing top-right slot (debug-only readout, not arcade chrome).

**Tests:** `tests/unit/test_high_score_label.gd` (label-text rendering) + the full suite stays green.

## 5. Laser dash pattern — shipped

**Arcade spec:** `docs/vendor/defender-arcade.md` §2. The laser is multi-segment, not a continuous bar. The arcade renders 3–5 bright dashes separated by ~6 px gaps in the firing direction; the leading dash is ~2× longer and ~1.3× brighter than the trailing dashes. On CRT phosphor the dashes blurred into a streak at speed — the signature Williams look.

**Implementation:**
- `actors/lazer/Lazer.gd::_draw` splits the leading-edge → trailing-edge span into 3 dashes: one leading at 2× length in `Color.YELLOW` plus two trailing at 1× length in `Color(0.77, 0.77, 0)`. Two 6 px gaps separate them. `Color.YELLOW` is already saturated at full RGB so a 1.3× *brightening* of the leading dash is impossible; the same contrast ratio is achieved by *dimming* the trailing dashes to `1/1.3 ≈ 0.77`.
- Below `_MIN_DASH_WIDTH = 14 px` (the freshly-spawned beam still building length) the renderer falls back to a single solid bar so the weapon stays visible during its first few ticks.
- `Lazer.coll_rect` is unchanged — collision is still a single horizontal strip spanning the full beam, physics identical to before. The existing `tests/integration/test_lazer.gd` and `tests/playtest/playtest_lazer_wrap_seam.gd` pin the geometry; both stay green.

---

## Out of scope (future arcade polish)

- **Talking ROM phrases** (`"DEFENDER"`, `"The humanoids must be protected"`) — speech samples were a separate Defender ROM. See `docs/vendor/defender-arcade.md` §3 introductory paragraph.
- **Wave-1 fanfare** (`ORGANT` cmd `$1B` Taccata) — distinctive arcade cue not yet ported.
- **Extra-life sound** (`XBV` cmd `$04`, every 10k-point band crossing) — currently silent.
- **Ship-materialise sound** (`APPEAR` cmd `$15`, LITEN) — plays in the arcade at every life-spawn; would also fit Hyperspace warp-in.
- **`BG2` turbine layer** (cmd `$10`, GWAVE) — second background layer that pitch-advances per wave.
- **Full playfield frame** — the arcade outlines the *entire* playfield with the dark-purple rectangle, not just a divider at y=80. Restoring the full frame would shift the playable rect down by ~1 px and require minor camera-anchor updates.

These are deliberately left for a later iteration; none are required for the arcade-fidelity feel.
