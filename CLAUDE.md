# Terra Sentinel — Project Instructions

A Godot **Defender** clone, ported from the Monkey 2 `stargate` sample to **Godot 4.6+ / GDScript 2**. The project was originally named "Stargate" after the upstream Monkey 2 sample (which itself was labelled "Defender II" but implemented Defender mechanics); it has since been renamed **Terra Sentinel** to avoid the Williams/MGM trademark. The actual gameplay is Williams *Defender* (1980), not the 1981 Stargate/Defender II additions (no teleport, no Inviso, no special boss waves). It started as a verbatim-first port of the Monkey 2 source, but the project now **gravitates toward Williams *Defender* fidelity** — not as an official switch, but as a general bias decided feature-by-feature. When upstream behaviour and Defender behaviour diverge, Defender wins unless there's a reason to keep the port quirk.

Two behaviours look like bugs but are intentionally Defender-correct — guardrail comments at the code sites explain them, so don't "fix" them: the ship/lazer fly **through mountains** (terrain is scenery; see `main/Main.gd::_install_collision_matrix`), and the HUD shows **`LIVES 2`** at start while the player actually gets 3 ships (see the decrement in `world/WaveManager.gd::restart_game`).

**Project state.** Verbatim-first port + polish passes, now biasing toward Defender fidelity. See [`docs/project-state.md`](docs/project-state.md) for the current capability inventory and [`CHANGELOG.md`](CHANGELOG.md) for the dated history. **5 test tiers, fully headless, full suite ~1 min** (exact counts and timings deliberately omitted — they're brittle; check `runtests.sh` output for the live numbers).

## Working conventions

Folded in from the maintainer's global instructions so this repo is self-contained. Apply to any AI agent (or human) collaborating here.

### Markdown style

Don't hard-wrap markdown at a fixed column (72/80). Write one paragraph per line. When an existing file uses hard wrapping, prefer unwrapping it over preserving the convention — it's almost always vestigial.

### Commit messages

Subject line only by default. Add 1–2 body sentences only for non-obvious *why*. No bullet lists, no test counts, no restating the diff/plan.

### Coding mindset

- Don't assume. Don't hide confusion. Surface tradeoffs.
- Minimum code that solves the problem. Nothing speculative.
- Touch only what you must. Clean up only your own mess.
- Define success criteria. Loop until verified.

(See "TDD principles for this port" below for the project-specific testing rules that supplement these.)

### Persistence preference

When you learn something durable and useful about the project, update `CLAUDE.md` or the relevant doc under `docs/` rather than writing to project-level memory files. The maintainer works across multiple machines; project memory doesn't travel.

### Docs sweep on every change

Any change that's visible to a user, reader, or maintainer requires a repo-wide doc sweep **before the change is considered done**. The fail-mode is updating one doc and missing the others — easy when the same fact (a feature name, a count, a control binding, a piece of state) is duplicated across many places.

How to sweep:

1. **Name what changed.** The new term itself, plus the names of similar adjacent things that already exist. If you added an action, grep for the existing actions. If you bumped a count, grep for the old count. If you renamed something, grep for the old name.
2. **Grep the whole repo.** Exclude `docs/vendor/`, `addons/`, `.git/`, `.godot/`, and any generated/build directories. Everything else is in scope — `README.md`, `CHANGELOG.md`, every `.md` under `docs/`, code comments, test descriptions, even file paths if a rename was involved.
3. **Update every match consistently.** Anywhere a list of similar items exists, the new item belongs in that list too. Anywhere a count or summary depends on what changed, update it. Anywhere the old name appears, update or remove it.
4. **When in doubt, sweep.** A wasted grep costs nothing; a stale claim surfacing later is reputational damage. If the change is genuinely internal (private method, comment fix, test refactor that doesn't change behaviour), skip — otherwise sweep.

The same discipline applies to plans: when a plan step ships, sweep for every reference to that step's status, count, or details.

Also: remind the user about outdated demo assets. But leave it to the user to ask for updating them.


## Polish passes shipped (deliberate deviations from source)

Each is in source-out-of-scope but enabled here. If a re-doer wants verbatim only, skip these:

- **Sprite atlas integration** — `actors/Sprites.gd` static class loads `stargatesprites.png`, exposes per-actor `Array[AtlasTexture]` anim arrays. `Actor._draw` renders the real atlas frame; `FLAG_X_FLIP_IMAGE` is negative-width Rect2.
- **3×3 frag scatter** — chunky implode/explode visual ported literally from `actor.monkey2:227-242`.
- **Audio playback** — `Audio.init_sounds()` called in `Main._ready`; `Audio.play("laser", -6.0)` etc. wired at the formerly-commented source call sites. Volume conversion: source `.5` amplitude ≈ −6 dB, `.75` ≈ −3 dB. **Looping background sounds** via `Audio.LOOP_PATHS` + `Audio.start_loop(name, volume_db)` / `Audio.stop_loop(name)` / `Audio.stop_all_loops()` — currently used for the BG1 continuous background (Defender sound ROM cmd `$0F`, FNOISE engine). HBDV (cmd `$01`) plays as a one-shot game-start cue via the regular `Audio.play("heartbeat", ...)` API. One dedicated `AudioStreamPlayer` per loop; `loop_mode = LOOP_FORWARD` + `loop_end = mix_rate * length` set on the `AudioStreamWAV` at load time. Loop WAVs must use `compress/mode=0` (PCM) in their `.import` file — Godot 4.6's QOA decoder doesn't honour looping. Respects `demo_mute`. See `docs/vendor/defender-arcade.md` §3.
- **Pause** — `pause` action bound to P + gamepad Start (Esc deliberately unbound — Safari intercepts it to exit HTML5 fullscreen). Main is `PROCESS_MODE_ALWAYS`, children explicitly `PAUSABLE`, and `_enter_pause` sets `get_tree().paused = true` so every Actor's `_physics_process` actually halts. The pause overlay shows the full controls listing (`Main._PAUSE_TEXT`); `_enter_pause` expands DialogOverlay's TextLabel rect to fit and `_exit_pause`/`_exit_pause_to_title` restore the default rect so the next wave/game-over dialog renders compact. While paused, `Q` (`quit_to_title` action) returns to the title screen (score discarded).
- **Fullscreen toggle** — `fullscreen` action bound to F + gamepad Select (button_index 4). `Main._toggle_fullscreen` switches `DisplayServer.window_get_mode()` between WINDOWED and FULLSCREEN; same code path serves desktop and Web export (HTML5 Fullscreen API). Polled in every `GameMode` (TITLE through PAUSED). Rising-edge tracker `_fullscreen_held`. Bound to F because F11 conflicts with the browser's own chrome-fullscreen binding.
- **Gamepad** — every action multi-bound with `InputEventJoypadButton`. Zero code changes — `Input.is_action_pressed` is source-agnostic.
- **High-score persistence + attract-mode title cycling** — `globals/HighScores.gd` saves top-5 to `user://highscores.cfg`. Title screen cycles INFO ↔ HIGH_SCORES every 5s (Williams arcade pattern). Don't add a separate Label overlay — overlap-tested the hard way.
- **Attract-mode demo** — after 6s of idle on the title, a `BotController` (RefCounted helper in `actors/player/BotController.gd`) takes over the Player and plays wave 1 silently with invincibility. Substitution is via `Player.bot_controller` field + `Player._read_intent()` branching — one code path, no subclass. Threat priority queue + lead firing in `_select_target` / `_steer_toward`. `WaveManager` tops up humanoids and refills the lander queue while `GameState.demo_active` is true so the planet never destroys and Space-mode never triggers. `Audio.demo_mute` silences laser/explosion/powerup during the demo. Title overlay stays visible at 30% with a wordmark-only render. Any user input (`start_game` → PLAYING, anything else → TITLE) exits. See `docs/plans/done/attract-demo-plan.md`.
- **HUD chrome (Defender-fidelity)** — `Minimap._draw` paints a 1 px dark-purple outline around the 640×80 scanner, plus a white view-indicator inside it (two open brackets at scanner pixels `[~236.5, ~403.5]` marking the visible playfield band — the scanner content scrolls under the indicator). `Main.tscn::HudSeparator` paints a 1 px dark-purple divider across the full window at y=80. All chrome uses `Color(0.22, 0.10, 0.78)`. The first cut used cyan (debug-text colour, not arcade); corrected per `docs/vendor/defender-arcade.md` §1.4. **Left column** holds Lives (top, y=2..12), two-line Score (y=14..64), Smart Bombs (y=66..78) in arcade top-to-bottom order; both icon widgets are left-aligned (leftmost icon hugs x=0). **Right column** holds the new `HighScoreLabel` (`HI <top>` in yellow) above the optional `InvincibleLabel`. Two-line-Score rect must budget for `Label`'s 49 px min_size at 16 pt — sizing to the offset extent of 40 caused a real overlap before the fix; `tests/playtest/playtest_hud_layout.gd` pins this.
- **Laser dash pattern** — `Lazer._draw` renders three dashes (leading 2× length + 2 trailing at 1× length, 6 px gaps) instead of a single solid bar; leading uses `Color.YELLOW`, trailing uses `Color(0.77, 0.77, 0)` to land the requested 1.3× brightness contrast (saturated yellow can't be brightened, so trailing is dimmed by 1/1.3). Below 14 px beam width, falls back to a single solid bar so the freshly-spawned beam stays visible. `coll_rect` unchanged — collision physics identical. See `docs/plans/done/defender-quick-wins.md` §5.

## Where things live

- `docs/README.md` — entry point to all docs
- `docs/game-analysis.md` — architecture reference for the Godot codebase (autoloads, actor base, every FSM, wave/UI/testing/web). Start here for "how does the current code work"
- `docs/waves.md` — wave/level system reference — per-wave formulas, spawn behaviour, survival strategy, and the three test files (unit + integration + playtest) that verify it
- `docs/vendor/monkey2-stargate-analysis.md` — reverse-engineering of the original Monkey 2 sample (only needed when cross-referencing upstream source)
- `docs/vendor/monkey2-to-godot4-migration.md` — translation cheat sheet (note: §5.3, §6, §7.1 have correction callouts as of 2026-05-25; the doc oversimplified the camera model and the collision approach)
- `docs/TESTDRIVE.md` — how to play the current build by hand (manual playtest checklist)
- `docs/playtest-guide.md` — how to write automated playtests with GdUnit4's `SceneRunner`; documents the headless quirks (frame-ratio, input-state pollution, screenshot caveats) that bit us during Step 11
- **Monkey 2 source**: vendored read-only at `docs/vendor/monkey2-stargate/` (snapshot of upstream `blitz-research/monkey2@3f6be81d`). Read it directly when porting — no separate clone needed. Upstream canonical reference: https://github.com/blitz-research/monkey2/tree/develop/bananas/stargate. **Never edit files under `docs/vendor/`** — they're the authoritative reference.
- `docs/plans/done/defender-fidelity-plan.md` — shipped iteration: roster lookup + scoring + Hyperspace + Smart Bomb + planet-destroyed Space mode. Includes the "Deviations & findings" log at the bottom for the post-mortem context.
- `docs/plans/attract-demo-plan.md` — active plan: CPU-controlled ship for arcade-style attract-mode demo on the idle title screen
- `docs/plans/done/` — shipped plans archived for reference (verbatim port + sprite atlas integration)

## Testing harness — GdUnit4

- **Framework:** GdUnit4 v6.1.3, vendored under `addons/gdUnit4/`.
- **CLI runner:** `./runtests.sh [path...]` at the project root. Defaults to **headless** mode (no window, no macOS focus theft):
  ```bash
  ./runtests.sh                                        # everything (headless, ~1 min)
  ./runtests.sh tests/unit                             # just unit tests
  ./runtests.sh tests/playtest                         # the SceneRunner-driven tier
  ./runtests.sh tests/integration/test_lander_fsm.gd   # one file
  ./runtests.sh --windowed tests/playtest              # opens a window — needed for screenshots
  ```
- **Re-import is required after introducing any new `class_name` OR modifying a `.tscn`/scene resource** — run `godot --headless --import` before the test command. The runner will report `Identifier "Foo" not declared in the current scope` for a missing class, or *silently hang at boot* for an outdated `.tscn` (Godot waits to resolve the scene; the test process never starts). If a `runtests.sh` invocation that normally finishes in seconds is still alive after a minute, the likely cause is a missing re-import.
- **Headless game smoke** is `godot --headless --quit-after 600 res://main/Main.tscn`. Exit-zero proves **no crash**, NOT visual correctness. Don't conflate the two.
- **For new playtests** read `docs/playtest-guide.md` first — it documents the SceneRunner quirks (frame-ratio, input-state pollution, screenshot caveats) that took an afternoon to derive.

## Web build (`tools/web/` + GitHub Pages)

Browser-playable build via Godot's single-threaded Web export. Local build: `./tools/web/build.sh` (requires Web export templates at `~/Library/Application Support/Godot/export_templates/4.6.3.stable/`). Local smoke test: `./tools/web/test_local.sh` — builds, serves with `python3 -m http.server`, drives real headless Chrome via puppeteer-core (`node_modules/`, ~38 MB, gitignored), waits for Godot's "Godot Engine v4." console banner, screenshots, and asserts on the post-boot canvas. CI workflow `.github/workflows/web.yml` mirrors the local pipeline and deploys to GitHub Pages. Full details in `docs/web-build.md`.

Single-threaded export is required because GitHub Pages cannot set the COOP/COEP headers that threaded Web builds need for SharedArrayBuffer.

## Refreshing the demo assets (`docs/demo/`)

The README hero GIF + the MANUAL screenshots are produced by a one-shot capture harness under `tools/capture_demo/`. Re-run when sprites/HUD/title content changes:

```bash
./tools/capture_demo/capture.sh
```

Godot opens windowed for ~30 s (headless captures are blank — DummyTexture limitation), then ffmpeg composes `docs/demo/gameplay.{gif,mp4}` and copies the still PNGs. The capture suite lives outside `tests/`, so `runtests.sh` never picks it up — it is strictly opt-in. Full details (what each still represents, ffmpeg recipe, troubleshooting) in `docs/demo-capture.md`.

## TDD principles for this port

1. **Red → green → next step.** Write the failing test first. In the test docstring or comment, cite the Monkey 2 source file + line range so future readers know where the contract comes from (e.g. `# Per actor.monkey2:189-197`).

2. **Manual playtest is a hard gate between any visible step.** When the step touches camera, rendering, scrolling, UI, input, or anything the user can see, the step is **not done** until the user has run the editor and confirmed it visually. Tell the user explicitly what to look for. Skipping this gate is how visual bugs ship while 100% of tests stay green — it already happened once (mountains stuck to camera, ship glued to viewport center).

3. **Five test tiers:**
   | Tier | Path | What it asserts |
   |---|---|---|
   | Unit | `tests/unit/` | Pure logic — math, FSM transitions, scoring |
   | Integration | `tests/integration/` | Actor behavior — input simulation, FSM with scene tree |
   | Camera/rendering | `tests/integration/test_camera.gd` + coordinate contracts in `tests/unit/test_minimap.gd` / `test_sprites.gd` | Visual contracts — player anchor, visible world rect, scanner-blip mapping, atlas-frame selection. Actual pixel output isn't headless-testable; verified via playtest screenshots + the manual visual gate. |
   | **Playtest** | `tests/playtest/` | Full-scene end-to-end via GdUnit4 `GdUnitSceneRunner` — loads `Main.tscn`, simulates input + frames, asserts on dialog state, wave transitions, cross-actor wiring. See `docs/playtest-guide.md`. |
   | Smoke | (informal) | `godot --headless --quit-after N` proves no crash |

   Camera/rendering tests are the addition learned from the Step 7 incident. The playtest tier (added 2026-05-25) automates ~80% of what a manual playtest verifies and captures screenshots to `user://playtest_screenshots/` for visual review.

   **Layout-overflow check** (added during high-score polish): for any dynamic UI content, also assert `control.get_content_height() <= control.size.y` (or equivalent). State-only assertions like "label.text contains 'HIGH SCORES'" pass even when the text renders off-screen. See `docs/playtest-guide.md` "Layout-overflow verification" + migration doc §12.22.

4. **Cross-reference the source when the migration doc says "use X".** The doc has known oversimplifications (§6 Camera, §7.1 Mountain rendering). If the doc says one thing and the source does another, the **source wins** for behavior fidelity. Re-open `docs/vendor/monkey2-stargate/src/<file>.monkey2` whenever you're about to translate something non-trivial.

5. **Multi-bind every input action.** Original key + at least one non-modifier backup. macOS Option (LeftAlt) is unreliable across versions; some Linux WMs grab Alt for window dragging. Current bindings as backup pattern: `reverse` = Alt | Shift | X. Apply the same to any new action.

6. **Clean up spawned siblings in `after_test()`.** Several actors spawn new actors as siblings (Player → Lazer, Humanoid → Bonus, Lander → Mutant). `auto_free()` only tracks objects you registered, so spawned siblings leak and report as GdUnit4 orphan errors. Standard pattern:
   ```gdscript
   func after_test() -> void:
       for child in get_children():
           if child is Lazer or child is Bonus or child is Mutant:
               remove_child(child)
               child.free()
   ```

7. **Reset process-wide engine state in `after_test()` or risk a 20-minute exit hang.** `get_tree().paused`, `Input` action presses, and autoload fields persist across tests within a single godot process. Combined with a `RichTextLabel` that has `fit_content=true` + `bbcode_enabled=true` in the scene tree, leaving the tree paused at test end wedges godot's exit phase for ~20 minutes — the engine can't drain queued layout work on a paused tree. Symptom: the test framework's reported `Total execution time` matches expectations but `time ./runtests.sh` wallclock is many minutes longer. Full incident + fix pattern in `docs/playtest-guide.md` headless-gotcha #7. Standard cleanup:
   ```gdscript
   func after_test() -> void:
       if get_tree() != null:
           get_tree().paused = false
       # Plus any autoload state your test mutated:
       # GameState.demo_active = false
       # Audio.demo_mute = false
   ```

## Architectural decisions made during the port

### Collision: manual AABB, not Area2D

`Main._collide_actors()` walks the asymmetric collision matrix from `ActorRegistry.collision_matrix` and tests `actor.coll_rect.intersects(other.coll_rect)` for each pair. This matches `actor.monkey2:313-346` 1:1 and avoids the per-actor .tscn files Area2D would require. The migration doc §5.3 once recommended Area2D — it has a correction callout noting the actual choice. Tests assert on `coll_rect` math, not on `area_entered` signals.

### Rendering: atlas-driven `_draw()` (with debug-rect fallback)

`actors/Sprites.gd` is a static helper that preloads `assets/sprites/stargatesprites.png` and exposes per-actor `Array[AtlasTexture]` constants (PLAYER_ANIM, LANDER_ANIM, etc.) built from each `InitX()`'s `GrabAnim(x, y, w, h, count, pitch)` call in the source. Each Actor subclass sets `anim = Sprites.<NAME>_ANIM` in `_init()`. `Actor._draw()` picks the current frame as `anim[int(anim_time) % anim.size()]` and renders via `draw_texture_rect_region`. `FLAG_X_FLIP_IMAGE` is handled by a negative-width destination rect (faithful to source `actor.monkey2:248-250` `xscale=-1`).

The frag implode/explode visual (`Actor._draw_frag`) ports `actor.monkey2:227-242` literally — 3×3 chunks of the captured `frag_atlas` fly outward by `frag_noise[i] * frag_scale * frag_time + 1`. Lazer keeps its custom procedural `_draw()` (yellow multi-segment beam — 3 dashes per Defender's CRT-era streak look, no atlas use).

`debug_color` is retained as a fallback for any actor whose `anim` is unset — useful for new actors not yet wired.

### Mountain access: `World.mountains` + `World.mountain_y(x)`

`Planet.generate_mountains()` is a `static` method (testable without scene tree). `Planet._ready` calls it and writes the result to `World.mountains` (autoload field). Any actor that needs ground level reads `World.mountain_y(x)`. Tests can set `World.mountains` directly to a known array in `before_test()`.

### `GameState.scroll_x` is for the Minimap, not the camera

With the camera positioned manually each tick in `Main._update_camera()`, `scroll_x` is no longer the camera position. It's still updated by `Actor._apply_motion` (player branch) because `World.scanner_x` / `World.render_x` use it — those will matter for the Minimap (Step 12). Don't delete it.

## Coordinate model — the camera is not a "follow the player" Camera2D

The original Stargate renders in screen-space: the player anchors at screen x = `render_x` (≈144 from the left when facing right), and `ScrollX` is *derived* from the player's planet position. Godot equivalent:

- **Camera2D is a sibling** of Player (not a child), placed in `main/Main.tscn`
- Position updated each `_physics_process`:
  ```gdscript
  camera.global_position = Vector2(
      player.position.x - player.render_x + VIEW_WIDTH * 0.5,
      VIEW_HEIGHT * 0.5)
  ```
- X anchors the ship at screen x = `render_x`; Y is locked at viewport center so pitching up/down moves the ship visibly within the frame
- Mountains and other actors live at **absolute world positions** in `[0, PLANET_WIDTH)`; the camera handles scrolling

See `main/Main.gd::_update_camera()` for the working implementation.

## Project layout

```
project.godot, runtests.sh, .gitignore, icon.svg, CLAUDE.md
addons/gdUnit4/                 vendored test framework
globals/                        autoloads
  World.gd                      coord math + constants
  GameState.gd                  per-run state (score, lives, scroll_x, wave...)
  ActorRegistry.gd              counts, collision matrix, blip colors, points
actors/                         one folder per actor type
  Actor.gd                      base class
  player/  humanoid/  lander/  mutant/  lazer/  bonus/  ...
world/                          Planet (mountains + stars), WaveManager (TBD)
main/                           Main.tscn + Main.gd (bootstrap, collision loop, camera)
ui/                             TitleScreen, HUD, DialogOverlay, Minimap (TBD)
tests/unit/                     pure-logic tests
tests/integration/              actor + camera/rendering tests
```
