# Terra Sentinel — Docs

Reference documents for the Godot **Defender** clone in this repo. The project is named "Stargate" because it was ported from the Monkey 2 sample at [`blitz-research/monkey2/bananas/stargate`](https://github.com/blitz-research/monkey2/tree/develop/bananas/stargate) (~1,950 lines, zlib/libpng licensed), which itself labelled itself "Defender II" / "Stargate" but implemented Williams *Defender* (1980) mechanics. **There is no Stargate teleport icon, no Inviso powerup, no Yllabian Dogfight, no Firebomber Showdown** — those are 1981 *Stargate* additions absent from both the upstream sample and this port. See [`waves.md`](waves.md) §8 for the full deviation table.

## Why this project exists

The Monkey 2 engine is effectively unmaintained — its last release was years ago, and modern macOS/Windows toolchains are increasingly hostile to old SDL2/OpenGL samples. The Monkey 2 `stargate` sample is one of the best small-game samples shipped with that engine: a complete, idiomatic, well-organized Williams *Defender* (1980) clone in ~1,950 lines, zlib/libpng-licensed. (The sample labelled itself "Defender II", but mechanically it implements Defender, not the 1981 sequel — see the heritage note above.) Moving it onto **Godot 4.6+ / GDScript 2** — a maintained, cross-platform engine with first-class 2D, headless CI, and an editor that actually opens on current OSes — preserves the sample as a playable artifact and fixes the original's known gaps (commented-out audio, no gamepad, no high-score persistence). Verbatim translation first; polish-pass deviations second, all documented in `vendor/monkey2-to-godot4-migration.md` §16.

## The Documents

### [game-analysis.md](game-analysis.md) — *the Godot implementation, the "what"*

Source-level walkthrough of the Godot codebase as it stands today: autoloads, scene tree, actor base class, every enemy FSM, wave progression, UI layer, persistence, testing harness, web export. Read this to understand how the game actually works in this repo. ~64 KB, 34 sections.

- §3 Boot flow & the five autoloads
- §4 Coordinate model (planet / scanner / render spaces; the cylindrical X torus)
- §6 Camera as a sibling Node2D, manually positioned each tick
- §7 Frame lifecycle — `_physics_process` vs `_process`
- §8 The `Actor` base class — tick template, motion, frag scatter, `_draw` decision tree
- §11 Manual AABB collision via asymmetric matrix
- §12–§21 Per-actor deep dives (Player → Bonus)
- §23 WaveManager — difficulty curve, baiter/lander warp, count sync
- §24 Game-mode state machine (TITLE / PLAYING / DIALOG / PAUSED)
- §25 UI layer (HUD, Minimap, DialogOverlay, TitleScreen, LivesIcons, SmartBombIcons, ScreenFlash)
- §29 Five-tier GdUnit4 testing harness + headless quirks
- §30 Web export pipeline
- §32 Preserved quirks

### [vendor/monkey2-stargate-analysis.md](vendor/monkey2-stargate-analysis.md) — *the original Monkey 2 sample, the "what" of the source*

Source-level reverse-engineering of the original Monkey 2 Stargate code. Read this to understand the upstream sample's architecture (only needed if you're cross-referencing the vendored Monkey 2 source under `docs/vendor/monkey2-stargate/`).

- §3 World model & three coordinate spaces (planet / render / scanner)
- §4 Window, views, and the fixed-rate 60 Hz game loop
- §5 The Actor system — type tags, registries, update pipeline, collision matrix, frag (implode/explode) effect
- §6 Player & Lazer
- §7 Enemy behaviors — Humanoid, Lander, Mutant, Bomber, Bomb, Pod, Swarmer, Baiter, Bullet, Bonus
- §8 Planet — mountain heightmap, starfield, minimap
- §9 Wave progression & difficulty scaling
- §10 Scoring & lives
- §13 Porting checklist
- §14 Quirks and known issues in the original

### [vendor/monkey2-to-godot4-migration.md](vendor/monkey2-to-godot4-migration.md) — *the "how"*

The authoritative translation cheat sheet. Written for an AI coding agent driving the port. Every Monkey 2 construct has a concrete Godot 4 equivalent here.

- §0 Agent instructions (target version, conventions, what to preserve verbatim)
- §1 Project setup — directory layout, project settings, autoloads
- §2 Language construct mapping (Monkey 2 → GDScript)
- §3 Framework mapping (Mojo → Godot — boot, game loop, drawing, input, audio, assets, sprite atlas)
- §4 Math type mapping (Vec2f → Vector2, etc.)
- §5 The Actor system translation — base class, registry, manual AABB collision (see §5.3 correction)
- §6 Camera & wrap-around world — **§6 corrected 2026-05-25**: the Camera2D is a sibling, not a Player child
- §7 Specific Stargate pattern translations (mountains §7.1 corrected, minimap, frag effect, lazer)
- §8 State machines
- §9 UI (replacing mojox)
- §10 Side-by-side pattern cheatsheet
- §11 Naming conventions
- §12 Pitfalls — incl. re-import-after-class_name, GdUnit4 orphan errors, `_init` vs `_ready` for autoload reads
- §13 **Step-by-step porting workflow (14 steps)**
- §14 Glossary

### [waves.md](waves.md) — *the wave/level system*

How waves are configured (the per-wave formula and concrete values for waves 1–21+), how the lander/baiter warp queues run at runtime, how to actually survive (threat priority, scoring tactics, the +10,000-pt free life), and how the codebase tests it all (three files across three tiers, with concrete file:test mapping and gaps called out). §8 compares against the arcade model — Williams *Defender* (1980) — and proposes a ROI-ordered Defender-fidelity roadmap. Companion to `game-analysis.md` §23 and §24.

### [TESTDRIVE.md](TESTDRIVE.md) — *manual playtest guide*

How to play the current build by hand: open `Main.tscn` in the editor, run, see the current visible state of the port. Updated each step. Used for the 20% of test verification that needs human eyes — subjective feel, animation smoothness, real-keyboard behavior.

### [demo-capture.md](demo-capture.md) — *refreshing the README / MANUAL assets*

How the screenshots and animated GIF in `docs/demo/` are produced. The capture harness (`tools/capture_demo/capture_demo.gd`) drives `Main.tscn` through a scripted sequence of game states and saves PNGs; `tools/capture_demo/capture.sh` then ffmpeg-composes the animation frames into a GIF + MP4 and copies the stills into place. Re-run when the game's visual surface changes.

### [web-build.md](web-build.md) — *web export pipeline*

How the browser-playable build is produced (`./tools/web/build.sh`), tested locally (`./tools/web/test_local.sh` — drives a real headless Chrome via puppeteer-core and asserts on the post-boot screenshot), and deployed to GitHub Pages (`.github/workflows/web.yml`). Covers the single-threaded-export constraint, IndexedDB-backed save paths, and CI debugging.

### [playtest-guide.md](playtest-guide.md) — *automated playtest tier*

How to *write* automated playtests using GdUnit4's `SceneRunner`. Loads `Main.tscn` end-to-end, simulates input + frames, asserts on live scene state. Covers ~80% of what a manual playtest would catch, with screenshots saved to `user://playtest_screenshots/` for visual review.

Contains the hard-won Godot-headless quirks that took an afternoon to learn:
- GdUnit4 refuses headless mode by default — needs `--ignoreHeadlessMode`.
- `simulate_frames(N)` advances ~0.4·N physics ticks in headless (use generous counts).
- `Input.action_press()` works headless (state-based polling); `_input(InputEventKey)` callbacks don't.
- Screenshots are blank in headless — use `--windowed` to capture.
- The playtest tier already found 3 real source-fidelity bugs.

## Suggested Reading Order

1. **game-analysis.md** — understand how the Godot codebase works today.
2. **TESTDRIVE.md** + **playtest-guide.md** — for hands-on verification and adding tests.
3. **vendor/monkey2-stargate-analysis.md** — only if cross-referencing the upstream Monkey 2 source.
4. **vendor/monkey2-to-godot4-migration.md** — only if re-doing or extending the original port itself.
5. Consult the Monkey 2 guides (in `vendor/`) only when a specific source construct is unclear.

## Project State / History

What's shipped today, organized by capability area: **[`project-state.md`](project-state.md)** — a feature inventory with links into the chronology.

When each feature landed and the *why* behind it: **[`../CHANGELOG.md`](../CHANGELOG.md)** — dated release log.

These two files are the single sources of truth for "what's here" and "what changed". This index doc points to them but does not duplicate their content.
