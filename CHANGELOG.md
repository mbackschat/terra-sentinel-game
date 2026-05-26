# Changelog

All notable changes to this Terra Sentinel port (formerly "Stargate"). Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/).

## [Unreleased]

## [2.0.0] — 2026-05-26

Defender-fidelity iteration (`docs/plans/done/defender-fidelity-plan.md`), attract-mode demo (`docs/plans/done/attract-demo-plan.md`), and Defender quick-wins (`docs/plans/done/defender-quick-wins.md`) — HUD chrome, scanner view-indicator brackets, HBDV/BG1 ambience, arcade-order left HUD column, right-side `HI` score, 3-dash laser pattern. Pause overhauled to actually halt the playfield. Documentation reorganised: `docs/project-state.md` is the new feature inventory; `docs/index.md` renamed to `docs/README.md` for GitHub folder rendering; `CLAUDE.md`'s recurring "Project state (date)" header is now a stable pointer.

**Engineering snapshot:** full suite ≈ 50 s headless on Apple M1, 5 tiers, 0 failures.

### Changed (Defender fidelity)

- **Pods now drift visibly in 2D.** Upstream `pod.monkey2:18-19` used `Rnd(-.002,.002)` on x only (the y assignment was a duplicate of x), and the verbatim port preserved it — but at ±0.002 px/tick (~7 px/minute) the drift was imperceptible on both axes. Pods now drift on **both** axes at `±0.5` px/tick (~30 px/s max), a clearly-visible slow float aligned with Defender's meandering pods while staying in the "slow floater" tier (player thrust 10/tick, baiters 2/tick). `tests/integration/test_pod_swarmer.gd::test_pod_velocity_{x,y}_visible_drift` pin the range and visibility.
- **Dropped the "Verbatim policy" section from CLAUDE.md.** The project now biases toward Defender fidelity feature-by-feature rather than strict verbatim preservation, so the section was removed. Its two still-live guardrails (mountains have no collision; `LIVES 2` start = 3 total ships, Defender's default) moved to comments at their code sites (`main/Main.gd::_install_collision_matrix`, `world/WaveManager.gd::restart_game`) plus a short note in the CLAUDE.md project framing.

### Added (Defender audio fidelity)

- **Game-start heartbeat cue + continuous BG1 background.** Two distinct Defender audio elements:
  - **HBDV** (sound ROM cmd `$01`, GWAVE engine, 8 echoes × 22-step pattern on the hard-square `GSQ22` waveform) — the iconic loud melodic heartbeat. **Plays as a one-shot when the player presses Space** to start a game. New asset `assets/sounds/bg_heartbeat.wav`, played via the existing `Audio.play()` API.
  - **BG1** (sound ROM cmd `$0F`, FNOISE engine) — the *continuous* low rumbling pulse that runs under arcade gameplay. **Loops while in PLAYING.** New asset `assets/sounds/bg_background.wav`, played via new `Audio.start_loop(name, volume_db)` / `Audio.stop_loop(name)` / `Audio.stop_all_loops()` API. Wired into `Main.gd` transitions: starts on `_on_title_start_pressed`, stops on `_enter_title` / `_enter_pause` / `_enter_dialog(GAME_OVER)`; resumes on `_exit_pause` back to PLAYING. Respects `demo_mute` so the attract demo stays silent. Volume −12 dB.
  - The looping infrastructure works around two Godot 4.6 quirks documented in `docs/plans/done/defender-quick-wins.md` §3 "Deviations & findings": (1) `compress/mode=2` (QOA, the default) breaks looping → use `compress/mode=0` (PCM); (2) `edit/loop_end=-1` doesn't auto-populate `loop_end`, leaving it at 0 → `init_sounds()` overrides at runtime to `mix_rate * length`. Both regressions pinned by `tests/unit/test_audio.gd`.

### Changed (Defender HUD fidelity)

- **Scanner outline + top HUD divider** (dark blue-purple, `Color(0.22, 0.10, 0.78)`). Williams *Defender* 1980's arcade HUD framed the scanner with a thin dark-purple rectangle and ran a horizontal line at the bottom of the status strip to separate it from the playfield. The Monkey 2 sample omitted both (mojox `GameView` / `ScannerView` / `StatsView` render content but no chrome); our port preserved the omission. Restored here: `Minimap._draw` draws a 1 px dark-purple border around the 640×80 scanner rect; new `HudSeparator` ColorRect under `HUD` in `Main.tscn` paints a 1 px dark-purple strip across the full window at y = `World.SCANNER_HEIGHT` (80). The first cut used cyan, which is the colour of the polish-list debug text (`InvincibleLabel`) but not the arcade chrome — corrected against `docs/vendor/defender-arcade.md` §1.4.
- **Left column reordered to arcade top-to-bottom** (`docs/plans/done/defender-quick-wins.md` §4). `LivesIcons` + `ScoreLabel` + `SmartBombIcons` now sit to the **left** of the scanner (was right of it) in Defender's small-to-large order: lives at the top, two-line score in the middle, smart bombs at the bottom. Both icon widgets switched from right-aligned to **left-aligned** rendering; the leftmost icon hugs x=0 and the row grows rightward. The first cut sized the score rect at height 33 (matching `offset_bottom-offset_top=33`); `Label.size.y` then clamped to its 49 px min for two-line 16 pt text and bled into the bomb row. Layout retightened to lives 2..12, score 14..64, bombs 66..78. New `tests/playtest/playtest_hud_layout.gd` (3 cases) pins non-overlap + content-fits-rect + within-80-px-band — would have caught the original overflow.
- **Right-side `HI <top>` readout.** New yellow `HighScoreLabel` (`ui/HighScoreLabel.gd`) on the right side of the HUD band, mirroring Defender's single-player layout (`docs/vendor/defender-arcade.md` §1.3). Reads `HighScores.top_score()` each tick and renders `HI <value>`. `InvincibleLabel` keeps its existing top-right slot. Three new unit cases in `tests/unit/test_high_score_label.gd` pin the text contract.
- **Laser dash pattern** (`docs/plans/done/defender-quick-wins.md` §5). `Lazer._draw` now renders three dashes — one leading (2× length, full saturation `Color.YELLOW`) plus two trailing (1× length, dimmed to `Color(0.77, 0.77, 0)` for the requested 1.3× brightness contrast since saturated yellow can't be *brightened*). Two 6 px gaps separate the dashes. Below 14 px beam width, falls back to a single solid bar so the freshly-spawned laser stays visible during the first few ticks. `Lazer.coll_rect` is unchanged — collision physics identical. The Williams CRT-era "streak" look reproduced; the Monkey 2 sample drew a single solid bar.

### Changed (research vs. plan split)

- `docs/vendor/defender-arcade.md` reorganised into pure arcade research — no project, Monkey 2, or Godot references; section anchors (§1.1, §1.2, §1.3, §1.4, §2, §3, §3.1, §3.2) preserved so existing back-links resolve.
- New `docs/plans/done/defender-quick-wins.md` materialises the five-item polish plan derived from that research, with status per item and the Godot 4.6 looping-WAV findings folded into §3's "Deviations & findings". Items 1–5 all shipped.

### Changed (pause overlay)

- **Pause key moved off `Esc`.** Safari intercepts `Esc` to exit HTML5 fullscreen, which made in-fullscreen pause impossible on the web build. The `pause` action now binds to **P + gamepad Start only**. Removed the Esc keyboard event from `project.godot`'s `[input]` block; existing playtest tests are unaffected because they drive the `pause` action by name. Title-screen INFO BBCode, README controls table, MANUAL controls table, `CLAUDE.md`, `docs/game-analysis.md` action-bindings table, `docs/index.md`, `docs/TESTDRIVE.md`, and the `playtest_pause.gd` comment all updated. New regression `test_pause_action_not_bound_to_escape` asserts the InputMap has no `KEY_ESCAPE` event on `pause`.
- **Pause overlay shows the full controls listing.** Previously the overlay said only `"PAUSED\n\nEsc to resume    Q to quit"`. It now uses a BBCode `[table=2]` with right-aligned keys and left-aligned actions, matching the title screen's CONTROLS panel layout. Implementation: a new `PauseText` RichTextLabel inside `DialogOverlay.tscn` (sibling to the existing plain-text TextLabel); `_enter_pause` toggles which child is visible, `_exit_pause` / `_exit_pause_to_title` restore the default. Layout-overflow regression (`test_pause_overlay_fits_within_playfield`) and BBCode-parse regression (`test_pause_overlay_bbcode_parses_cleanly`) added — would have caught the two visible bugs that surfaced during iteration (32 pt overflow, mis-nested close tags rendering as literal text).

### Added (attract-mode demo)

- **Attract-mode demo** (`docs/plans/done/attract-demo-plan.md`). After `DEMO_IDLE_THRESHOLD_SEC` (6s) of idle on the title screen, a `BotController` takes over the Player and plays wave 1 silently — Williams *Defender* 1980's attract-cabinet pattern restored. The bot is invincible and uses a priority-queued threat selector (Lander STATE_PICKINGUP first, Pod last) with real lead firing (`predicted_y = target.y + target.velocity.y * (abs(dx) / 16.0)`). `WaveManager` tops up humanoid count to 10 and refills the lander queue while `GameState.demo_active`, so the planet never destroys and Space-mode never triggers. `Audio.demo_mute` silences all sounds during the demo. Title overlay stays visible at 30% opacity with a minimal wordmark render. `start_game` exits to PLAYING (fresh game); any other input exits to TITLE. Substitution is via `Player.bot_controller` field + `Player._read_intent()` branching — one code path, render_x bias / hyperspace tick / smart-bomb tick stay verbatim. New `tests/playtest/playtest_attract_demo.gd` (11 cases) and `tests/unit/test_bot_controller.gd` (3 cases) cover idle-trigger, transitions, target priority, lead firing, Space-mode suppression, and overlay state.

Bringing the port closer to Williams *Defender* (1980). Each step is independently shippable; see `docs/waves.md` §8.6 for the roadmap and per-step status.

### Changed (Defender-fidelity iteration)

- **Wave roster recalibrated to Defender's lookup table** (`docs/waves.md` §8.6 step 1). `WaveManager.compute_for_wave` now uses a fixed `DEFENDER_ROSTER` of `[[15,0,0],[20,3,1],[20,4,3],[20,5,4]]` for waves 1, 2, 3, and 4+ — replacing the smooth formulas (`mini(wave*5+15, 30)`, `clampi((wave-2)*3, 0, 9)`, `clampi(wave-1, 0, 5)`) inherited from the Monkey 2 sample, which overshot Defender at every wave. Wave 1 drops from 20 to 15 landers (Defender's tutorial wave); peak roster drops from 30/9/5 to 20/5/4. Difficulty curve, baiter timer, and humanoid restock unchanged. Three formula tests in `tests/unit/test_wave_progression.gd` retired in favour of four roster-lookup tests; `playtest_title_flow.gd` and `playtest_wave_lifecycle.gd` updated to assert the new counts.
- **Mutant and Swarmer point values match Defender 1980** (`docs/waves.md` §8.6 step 2). Mutant 200 → 150, Swarmer 100 → 150 in `Main._install_actor_points`. The full Pod sweep (Pod + 8 Swarmers) now scores 2200 instead of 1800. New `tests/unit/test_scoring.gd` locks down all six per-enemy values against the Defender reference.

### Added (Defender-fidelity iteration)

- **Hyperspace** (`docs/waves.md` §8.6 step 3). New `H` key + gamepad Y / Triangle action. One press warps the ship to a random position with a 60-tick (~1 s) invuln window — accepting the random-reentry risk that defines Defender's hyperspace mechanic. The invuln window lives in `Player.hyperspace_invuln_ticks` separate from the F1 debug `invincible` flag, so neither can clobber the other. New `tests/integration/test_hyperspace.gd` (10 cases) covers position change, invuln countdown, F1 independence, collision behaviour, and rising-edge debounce.
- **Smart Bomb** (`docs/waves.md` §8.6 step 4). New `S` key + gamepad LB / L1 action. Start with 3, +1 awarded on every 10,000-point band alongside the existing extra life. One press destroys every in-view non-humanoid enemy (Landers, Mutants, Baiters, Bombers, Bombs, Pods, Swarmers, Bullets) and awards their points; humanoids and off-screen enemies survive. New HUD widget `ui/SmartBombIcons.gd` renders one icon per remaining bomb under the lives row (placeholder sprite reuses the small bomb atlas region). The Pod-and-Swarmer one-shot scores the new maximum 1000 + 8 × 150 = 2200. Title screen controls panel updated. New `tests/integration/test_smart_bomb.gd` (15 cases) covers kill scope, score awards, humanoid immunity, no-op at zero, 10k band restock, rising-edge debounce, and Lander-subclass-state regressions (HOMING/PICKINGUP landers must also die).
- **Pause actually halts the playfield.** The original pause flipped Main's mode to `PAUSED` and showed the overlay but never set `get_tree().paused`, so each Actor's individual `_physics_process` kept running — sprites and enemies continued moving "behind" the PAUSED screen. Fixed by promoting Main to `PROCESS_MODE_ALWAYS` (so it keeps polling pause input) while marking its children `PAUSABLE` and toggling `get_tree().paused` on enter/exit. New regression `playtest_pause::test_pause_actually_halts_actors` pins the player's position across a 30-frame wait under pause; old tests would have passed even with the bug.
- **Quit to title from pause** — new `quit_to_title` action bound to `Q`. While paused the player can abandon the run and return to the title screen (score discarded; arcade convention is "die to record your score"). Pause overlay text updated to instruct: `PAUSED\n\nEsc to resume    Q to quit`.

- **HUD layout matches Williams Defender 1980.** `ScoreLabel` moves from overlaying the playfield to the top-left column (left of the minimap), shown as two lines (`SCORE n` / `WAVE n`). `LivesIcons` + `SmartBombIcons` + `InvincibleLabel` move to the top-right column (right of the minimap), stacked vertically. Playfield is now uncluttered — no HUD overlay. `InvincibleLabel` font shrunk to 12pt to fit the narrower column.

- **Planet-destroyed "Space" mode** (`docs/waves.md` §8.6 step 5). When the humanoid count hits zero (Landers reach the top with prey, or humanoids explode in flight), `GameState.in_space_mode` latches on; the next wave plays out on a starfield-only background (mountains skipped in `Planet._draw`) with a Mutants-only roster (5–10, scaled by `difficulty`). Surviving until the next %5 wave restores the planet and 10 humanoids. New `tests/integration/test_space_mode.gd` (8 cases) covers entry detection, idempotence, roster suppression, mutant spawn, restock-wave exit, and persistence across non-restock waves. Debug cheat: `F2` explodes every live humanoid so the entry can be tested without playing through a full failed run. Title screen restored its "If all are lost, you face the peril of SPACE!" warning. MANUAL.md "Lose humanoids…" paragraph rewritten — there's now a real consequence.

## [1.0.0] — 2026-05-25

The verbatim port of the Blitz Research Monkey 2 `stargate` sample (a Williams *Defender* (1980) clone — see the heritage note in `README.md`) to Godot 4.6+/GDScript 2 is feature-complete, plus seven polish passes that fill in the arcade-cabinet features the upstream sample deliberately omitted.

**Final stats:** 255 tests across 5 tiers, 0 failures, 0 orphans, fully headless, full suite in ~33 s on an Apple M1.

### Verbatim port — Steps 0–14 (`docs/plans/done/verbatim-port-plan.md`)

- **Step 0** — Project scaffold, Godot 4.6, GdUnit4 v6.1.3, smoke test green.
- **Step 1** — `World.wrap_x` / `delta_x` / `render_x` / `planet_x` / `scanner_x` ported from `game.monkey2:55-92`.
- **Step 2** — Mountain heightmap generator (`Planet.generate_mountains`), 1-D constrained random walk with seam smoothing, ported from `planet.monkey2:18-48`.
- **Step 3** — `Actor` base class with FRAGGING/DEAD/ALIVE states, FLAG_WRAP_Y / FLAG_CLAMP_Y / FLAG_AUTODESTROY / FLAG_X_FLIP_IMAGE, destroy_timer, fire_timer, frag noise table.
- **Step 4** — Player ship: input + smoothed velocity (0.025 thrust lerp, 0.3 release decay, 0.2 pitch lerp), reverse + fire debounce, extra-life-every-10k via integer-division trick (`player.monkey2:39-43`).
- **Step 5** — Lazer beam: leading edge +16 px/tick, trailing edge at 70%, screen-spanning collision rect rebuilt each tick.
- **Step 6** — Humanoid 5-state FSM (IDLE / UNDER_ATTACK / PICKED_UP / FALLING / RESCUED), gravity 0.01 px/tick² in FALLING, Bonus spawn on RESCUED-to-IDLE transition.
- **Step 7** — Lander 4-state FSM (IDLE → HOMING → ATTACKING → PICKINGUP), Mutant spawn on completion, humanoid handoff on lander death.
- **Step 8** — Mutant pursuit AI (delta_x sign tracking + anti-cheese Y inversion) and Bullet (target-leading via `player.velocity.x`, 300-tick timeout, FLAG_AUTODESTROY).
- **Step 9** — Remaining enemies: Bomber (altitude pursuit + 1-4 bomb burst within 32 px vertical), Bomb (stationary, 300-tick self-destruct), Pod (slow drifter), Swarmer (8-burst on Pod kill, FLAG_WRAP_Y, unit-magnitude random velocity), Baiter (target-leading pursuit with 60-120 tick recompute).
- **Step 10** — WaveManager: `compute_for_wave` (difficulty = sqrt((wave-1)/20), landers_to_warp = min(wave*5+15, 30), bombers = clamp((wave-2)*3, 0, 9), pods = clamp(wave-1, 0, 5), humanoid replenish every 5 waves), warp_landers in batches of 5 with 600-tick cooldown, warp_baiter with halving timer.
- **Step 11** — UI: TitleScreen (BBCode RichTextLabel replacing `titlepage.html`), HUD with score/wave label, DialogOverlay with fade-in backdrop, full state machine TITLE ↔ PLAYING ↔ DIALOG ↔ TITLE (death-with-lives is instant restart, no dialog).
- **Step 12** — Minimap: top-center 640×80 Control. Brown mountain outline + 3×3 blips per non-transparent `BlipColors[]` type (Bullet/Bomb/Bonus/Lazer correctly absent per source).
- **Step 13** — Audio scaffold: `Audio` autoload + four wavs copied to `assets/sounds/`. PlaySound calls commented per verbatim policy (enabled in polish pass).
- **Step 14** — Final smoke + integration runs. Headless `godot --headless --quit-after 600 res://main/Main.tscn` exits 0.

### Mid-port corrections

These shipped during the verbatim port and are inline in `docs/vendor/monkey2-to-godot4-migration.md` with dated callouts:

- **§5.3 — Collision approach reversed.** Doc once said "Use Area2D, not manual AABB"; actual implementation is manual AABB matching `actor.monkey2:313-346` (asymmetric collision matrix doesn't map cleanly to Godot's layer bitmasks).
- **§6 — Camera model corrected.** Camera2D is a *sibling* of the actors, manually positioned each tick to anchor the player at screen X = render_x, Y locked at viewport center. Not a Player child.
- **§7.1 — Mountain rendering corrected.** Drawn at absolute world coordinates so the camera scrolls them, not at camera-relative coords (which made them appear stationary while the camera moved).
- **§12 Pitfalls — 13 new entries.** `class_name` re-import requirement, GdUnit4 orphan errors from spawned siblings, `_init` vs `_ready` for autoload reads, `simulate_frames` async, `simulate_frames`-to-physics-tick ratio (~0.4 in headless), `Input.action_press` semantics, rising-edge tracker reset, macOS focus theft, Camera2D Y lock, source's `lives=2` quirk, mountains have no collision, state-correct ≠ layout-correct, `_process` not 1:1 with simulate_frames.

### Polish passes (deliberate deviations from source — `docs/vendor/monkey2-to-godot4-migration.md` §16)

- **Sprite atlas integration.** `actors/Sprites.gd` static class loads `stargatesprites.png` once, exposes per-actor anim arrays as `static var`s built from each `GrabAnim(x, y, w, h, count, pitch)` in source. Each Actor subclass adds one line in `_init`: `anim = Sprites.X_ANIM`. `Actor._draw` picks `anim[int(anim_time) % anim.size()]` and renders via `draw_texture_rect_region`. `FLAG_X_FLIP_IMAGE` handled by negative-width Rect2.
- **3×3 frag scatter.** Implode/explode breaks the captured `frag_atlas` into 3×3-pixel chunks that fly outward by `frag_noise[i] * frag_scale * frag_time + 1`, exactly per `actor.monkey2:227-242`.
- **HUD lives icons.** `ui/LivesIcons.gd` draws each remaining life as a `.75`-scaled player sprite, spaced `(image.width + 4) × .75` apart, mirroring `stargate.monkey2:75-78` StatsView.
- **Audio playback enabled.** `Audio.init_sounds()` called from `Main._ready`. Three previously-commented call sites uncommented: `Audio.play("laser", -6.0)` on fire, `Audio.play("explosion")` on actor death, `Audio.play("powerup", -3.0)` on lander pickup. Volume conversion: source `.5` amplitude ≈ −6 dB, `.75` ≈ −3 dB.
- **Pause.** New `pause` action bound to Esc + P + gamepad Start. New `GameMode.PAUSED` in Main state machine; hides dialog if active and shows centered "PAUSED" overlay. Disabled on title screen.
- **Gamepad support.** Every action multi-bound with `InputEventJoypadButton`: thrust = A + R1, reverse = B, fire = X + L1, pitch_up/down = D-pad, start_game = Start + A, pause = Start. Zero code changes — `Input.is_action_pressed` is input-source-agnostic.
- **High-score persistence + attract-mode title cycling.** `globals/HighScores.gd` autoload with `Array[int] scores` sorted descending, top 5 persisted to `user://highscores.cfg` via `ConfigFile`. Game-over inserts via `HighScores.add_score(player.score)` before the dialog runs. TitleScreen cycles INFO ↔ HIGH_SCORES every 5 seconds (classic Williams arcade attract pattern) — a free-floating Label overlay was tried first and overlapped the controls table; cycling solves it without overlap. Cycle suppressed when score list is empty.
- **Fullscreen toggle.** New `fullscreen` action bound to `F` + gamepad Select (button_index 4). `Main._toggle_fullscreen` flips `DisplayServer.window_get_mode()` between WINDOWED and FULLSCREEN; the same code path serves both the desktop build and the Web export (HTML5 Fullscreen API — the keypress satisfies the browser's user-gesture requirement). `F` was chosen over `F11` because browsers reserve `F11` for their own chrome-fullscreen binding. Aspect ratio preserved via the existing `stretch_aspect = "keep"` (letterboxes on non-16:9 displays).

### Testing infrastructure (built during the port)

- **Five test tiers**: unit (logic only, no scene tree), integration (single-actor or paired behavior, direct `tick()` calls), camera/rendering (visual contracts), playtest (full-scene end-to-end via GdUnit4 `SceneRunner`), informal smoke (`godot --headless --quit-after N`).
- **Headless test runner** (`runtests.sh`): wraps GdUnit4's CLI with `--headless --audio-driver Dummy --ignoreHeadlessMode` to prevent macOS window focus theft.
- **Layout-overflow verification** pattern (`get_content_height() <= size.y`) added after a high-score overlay shipped with green state-only tests.
- **Manual playtest as a hard gate** between any step that touches camera/rendering/UI/input — established after the Step 7 incident where four visual bugs shipped with 76/76 green tests.

### Documentation

- `README.md` — engaging project intro, features, quick-start, layout.
- `MANUAL.md` — player-facing manual: controls, enemies, scoring, tips.
- `CLAUDE.md` — project-scoped instructions for AI coding agents.
- `docs/index.md` — entry point for all docs.
- `docs/vendor/monkey2-stargate-analysis.md` — source-level reverse-engineering of the Monkey 2 sample.
- `docs/vendor/monkey2-to-godot4-migration.md` — 1,800-line translation cheat sheet + lessons-learned (17 sections).
- `docs/TESTDRIVE.md` — manual playtest checklist.
- `docs/playtest-guide.md` — GdUnit4 SceneRunner guide + headless gotchas.
- `docs/plans/done/verbatim-port-plan.md` and `docs/plans/done/sprite-atlas-plan.md` — the actual migration plans followed during development, including the lessons-learned appendix.
- `docs/vendor/monkey2-guide.md` / `docs/vendor/monkey2-guide-addendum.md` — Monkey 2 language reference (only needed when reading upstream source).
- `LICENSE` — MIT.

### Tooling

- **Web export pipeline.** Single-threaded Godot Web export deployed to GitHub Pages — playable at [mbackschat.github.io/terra-sentinel-game](https://mbackschat.github.io/terra-sentinel-game/). Local pipeline under `tools/web/`: `build.sh` exports, `test_local.sh` builds + serves + drives real headless Chrome via puppeteer-core (waits for Godot's `Godot Engine v4.` console banner before screenshotting — `chrome --screenshot` fires too early for wasm pages), `smoke.js` is the puppeteer driver. CI workflow `.github/workflows/web.yml` mirrors the same pipeline (`test` → `build` → `deploy`) inside `barichello/godot-ci:4.6.3` (image ships templates pre-baked, ~400 MB saved per run; needs explicit `libfontconfig1` install + `godot --headless --import` to prime the class_name cache before GdUnit4 will parse the CLI runner). Single-threaded chosen because GitHub Pages cannot set the COOP/COEP headers a threaded build requires for SharedArrayBuffer. Documented in `docs/web-build.md`.

- **Demo-asset capture harness.** `tools/capture_demo/capture_demo.gd` drives `Main.tscn` through a scripted sequence (title INFO/HIGH_SCORES, gameplay-firing, per-enemy reference stills, three short animation clips — abduction-drama / enemy-showcase / Pod→Swarmer burst, paused, frag-explosion). `tools/capture_demo/capture.sh` runs it windowed and ffmpeg-composes each animation as both GIF (480 px embed) and MP4 (native 960×540 lossless source). Strict `_save_clean()` helper auto-detects dirty state (dialog/pause overlay leaking) at save time, pushes a GdUnit warning naming the offending field, force-cleans, re-renders, then saves. Documented in `docs/demo-capture.md`. The harness lives outside `tests/` so `runtests.sh` never picks it up — strictly opt-in.

### Fixed

- **Lazer wrap-seam rendering.** `Lazer._draw()` previously translated render-space x to world-space x via `GameState.scroll_x + World.VIEW_X`, which missed the `wrap_x` applied to `position.x` inside `World.planet_x()`. When `scroll_x + VIEW_X + render_x0 > PLANET_WIDTH` the beam rendered ±PLANET_WIDTH off-screen even though it existed logically and collided correctly — most visible during direction reversal, which swings `scroll_x` by ~670 px over ~2.8 s while a beam is in flight. Fixed by drawing in local Node2D coordinates (`render_x1 - render_x0` as the beam length, anchored at the Node's transform). No `scroll_x` math in `_draw` means no wrap math. Regression pinned by `tests/playtest/playtest_lazer_wrap_seam.gd`; test stats now 252 / 252 green.

### Out of scope (deliberately not implemented)

Not in source either; would be additive features:

- Screen shake on explosion.
- Background music.
- Particle systems replacing the frag scatter (the chunky pixel scatter is the intended retro aesthetic).
- High-score name entry — currently anonymous top-5.
- ~~Pause time-scale freeze (we hard-pause via mode switch, which suspends `_physics_process` for game logic; actors visually stop but the test for "time doesn't advance" assumes mode discipline rather than `Engine.time_scale`).~~ — **The "actors visually stop" claim was wrong at 1.0.0** — the mode-switch only halted Main's orchestration, not each Actor's own `_physics_process`. Fixed in the Unreleased "Pause actually halts the playfield" entry above.
