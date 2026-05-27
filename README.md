# Terra Sentinel — a Godot Defender clone

> A Godot 4 port of a Williams *Defender* (1980) clone, translated line-by-line from the Monkey 2 [`blitz-research/monkey2/bananas/stargate`](https://github.com/blitz-research/monkey2/tree/develop/bananas/stargate) sample. Originally named "Stargate" after that sample; renamed **Terra Sentinel** to steer clear of the Williams/MGM trademark — see the Heritage note below.

<h1 align="center">
  <a href="https://mbackschat.github.io/terra-sentinel-game/">PLAY IN YOUR BROWSER →</a>
</h1>

<p align="center">
  <a href="https://mbackschat.github.io/terra-sentinel-game/">
    <img alt="Play Terra Sentinel now" src="https://img.shields.io/badge/play%20now-mbackschat.github.io%2Fterra--sentinel--game-ff4500?style=for-the-badge&labelColor=000000">
  </a>
</p>

<p align="center">
  <em>No install. Click the canvas once to start audio, then press <b>Space</b>. High scores persist in your browser. Works in Chrome and Firefox.</em>
</p>

![status](https://img.shields.io/badge/status-feature--complete-brightgreen) ![tests](https://img.shields.io/badge/tests-passing-brightgreen) ![engine](https://img.shields.io/badge/Godot-4.6%2B-478cbf) ![license](https://img.shields.io/badge/license-MIT-blue) [![Play in browser](https://img.shields.io/badge/play-in%20browser-blueviolet)](https://mbackschat.github.io/terra-sentinel-game/)

[![Terra Sentinel gameplay — defend the humanoids](docs/demo/gameplay.gif)](https://mbackschat.github.io/terra-sentinel-game/)

> *Three seconds of wave 1: a Lander is mid-abduction, a Bomber drifts in, a Baiter incoming from the right, humanoids on the ground. Player thrusts and fires. Full 960×540 [MP4](docs/demo/gameplay.mp4) — see also the [enemy showcase](docs/demo/enemies.mp4) and the [Pod-to-Swarmer payoff](docs/demo/pod-burst.mp4) (silent — [why](docs/demo-capture.md#why-the-mp4-has-no-audio)).*

---

## What is this?

A faithful recreation of one of the most influential shoot-'em-ups ever shipped. Williams' design language — horizontal-scrolling planet defense, humanoid abduction risk, the Mutant escalation, the screen-spanning laser — set the template for a whole generation of side-scrollers.

The Monkey 2 sample is a clean ~1,950-line implementation by the Blitz Research team. Their engine is no longer maintained, and the source ships with audio disabled and several arcade-cabinet features dropped (high-score persistence, attract mode, gamepad). **This port preserves the source 1:1 in Godot 4 GDScript, then layers back the missing arcade features as a polish pass.**

### Heritage — it's Defender

The arcade model is **Williams *Defender* (1980)**. The upstream Monkey 2 sample called itself "Stargate" (and labelled itself "Defender II") but implemented Defender mechanics; this port inherited that name, then renamed to **Terra Sentinel** to avoid the Williams *Stargate* (1981) / MGM *Stargate* trademarks — though the extracted sprite atlas keeps its original `stargatesprites.png` filename. The Defender-fidelity iteration (see `docs/plans/done/defender-fidelity-plan.md`) now matches Defender on all five fronts: roster shape, scoring, Hyperspace, Smart Bomb, and the planet-destroyed "Space" mode. For the full per-mechanic comparison see [`docs/waves.md`](docs/waves.md) §8.

### Why does it matter?

- **Preservation.** Old samples bit-rot. The Monkey 2 toolchain barely builds on modern macOS or Linux; Godot 4.6 ships on every desktop OS and runs the same scene file unchanged.
- **Pedagogy.** The migration documents (`docs/`) are written for an AI agent or a human reader — every Monkey 2 construct gets a concrete Godot equivalent, and every quirk gets a citation back to the source line. If you're learning Godot 2D, the per-actor scripts and the test suite are an unusually complete worked example.
- **Just for the love of the game.** Williams' 1981 design holds up. Twenty seconds of play and you'll know why every horizontal shooter since owes it something.

---

## Features

### Gameplay (verbatim source)

- **Full 8-screen-wide cylindrical planet** with random-walk mountain terrain and parallaxing stars.
- **10 humanoids** patrolling the surface, four enemy state machines hunting them.
- **The Lander → Mutant conversion** — let a Lander reach the top with a humanoid in tow, and it spawns a Mutant that hunts *you*.
- **5 enemy types** ramping with difficulty: Landers (the bread-and-butter abductors), Mutants (fast pursuers), Bombers (altitude-matchers that drop persistent bombs), Pods (slow drifters that burst into 8 Swarmers when killed), Baiters (pressure-mechanic darters that spawn faster as a wave drags on).
- **Difficulty curve** `Difficulty = sqrt(min((wave - 1) / 20, 1))` — square-root ramp saturating at wave 21, exactly per `game.monkey2:154`.
- **Wave-by-wave roster scaling** with humanoid replenish every 5 waves.
- **Source's exact lazer mechanic** — screen-spanning beam, leading edge 16 px/tick, trailing edge at 70 % for the stretched look. Rendered as a 3-dash pulse per Williams *Defender* 1980's CRT-era streak look (leading dash 2× longer and brighter).
- **Extra life every 10,000 points** (the integer-division trick from `player.monkey2:40-43`).

### Defender-fidelity additions (`docs/plans/done/defender-fidelity-plan.md`)

A focused iteration brought the port to full Williams *Defender* (1980) parity beyond the verbatim Monkey 2 sample:

- **Williams Defender wave roster** — fixed lookup `[[15,0,0],[20,3,1],[20,4,3],[20,5,4]]` that flattens at wave 4, replacing the upstream's smooth formulas that overshot the original.
- **Defender-accurate scoring** — Mutant 150, Swarmer 150 (the source had them at 200 / 100).
- **Hyperspace** (`H` / gamepad Y / Triangle) — Asteroids-style emergency teleport. Random reentry point with a brief invuln window. Used as a last-ditch escape; the random reentry might rematerialise you inside an enemy.
- **Smart Bomb** (`S` / gamepad LB) — screen-clearing panic mechanic. Start with 3, +1 awarded on every 10,000-point band alongside the extra life. One press destroys every visible non-humanoid enemy and awards their points.
- **Planet-destroyed "Space" mode** — losing every humanoid mid-wave triggers an audio explosion, a screen flash, and a frag-scatter animation that blows the mountains apart. The wave continues without terrain; the next wave is a Mutants-only roster against the starfield. Survive until the next %5 restock wave and the planet returns.

### Arcade polish (deliberate deviations from source, see `docs/vendor/monkey2-to-godot4-migration.md` §16)

- **Sprite atlas** wired up — original `stargatesprites.png` regions, with the 3×3-block frag scatter on explode.
- **Audio enabled** — the source's commented-out `PlaySound` calls are uncommented and routed through a Godot audio bus. Plus a **Defender ambience layer**: HBDV pulsing heartbeat cue at game start + BG1 continuous filtered-noise background under PLAYING.
- **Gamepad support** — every action multi-bound to standard Xbox/PS gamepad buttons.
- **Pause** (`P` / gamepad Start) — overlay shows the full controls listing. Esc deliberately unbound: Safari intercepts it to exit HTML5 fullscreen, which would make in-fullscreen pause impossible.
- **Fullscreen toggle** (F / gamepad Select) — works on desktop *and* in the browser; aspect ratio preserved with letterboxing on non-16:9 displays.
- **High-score persistence** — top 5 scores saved to `user://highscores.cfg`, displayed via an attract-mode cycle on the title screen (matching the Williams arcade cabinet behavior).
- **Attract-mode demo** — leave the title screen idle for 6s and a CPU pilot takes over and plays wave 1 silently, with humanoid rescues and threat-prioritised lead firing. What Williams *Defender* 1980 arcade cabinets did to draw passers-by, dropped by the Monkey 2 sample and restored here. Press Space to start, or any other input to dismiss.
- **HUD chrome** — Defender-style dark-purple scanner outline + horizontal divider at the bottom of the top status strip + white view-indicator brackets inside the scanner showing the currently-visible playfield slice.
- **macOS-friendly testing** — full test suite runs headless with no window focus theft.

### Engineering

- **Five test tiers** — unit, integration, camera/rendering, full-scene playtest, informal smoke — all green, fully headless (~1 min).
- **Documented test infrastructure** — `docs/playtest-guide.md` covers the GdUnit4 SceneRunner gotchas (async `simulate_frames`, headless Input pollution, `_process` timing) that bit during development.
- **Migration journal** — `docs/vendor/monkey2-to-godot4-migration.md` is a 1,800-line cheat sheet with corrections inline. A re-doer following it from scratch lands at the same feature set.

---

## Quick start

### Prerequisites

- **Godot 4.6+** ([download](https://godotengine.org/download)). On macOS: `brew install --cask godot`.

### Run the game

```bash
git clone https://github.com/mbackschat/terra-sentinel-game.git
cd terra-sentinel-game
godot --path . res://main/Main.tscn
```

Or open `project.godot` in the Godot editor and hit **F5**.

### Play in browser

**[mbackschat.github.io/terra-sentinel-game](https://mbackschat.github.io/terra-sentinel-game/)** — every push to `main` rebuilds and redeploys via GitHub Actions. Click the canvas once to satisfy the browser's autoplay gate, then press **Space**. High scores persist in the browser's IndexedDB.

To rebuild the web version yourself: `./tools/web/build.sh` (requires Godot 4.6.3 Web export templates). To test the build locally end-to-end (headless Chrome smoke + screenshot): `./tools/web/test_local.sh`. Full details — single-threaded-export rationale, CI workflow, debugging a red build — in [`docs/web-build.md`](docs/web-build.md).

### Run the test suite

```bash
./runtests.sh                                       # everything (headless, ~1 min)
./runtests.sh tests/unit                            # just unit tests
./runtests.sh tests/playtest/playtest_lander_fsm.gd # single file
./runtests.sh --windowed tests/playtest             # windowed mode (needed for screenshots)
```

The wrapper invokes GdUnit4's CLI with the flags needed to suppress macOS window-focus theft. See `docs/playtest-guide.md` for the full testing story.

### Controls

| Key | Gamepad | Action |
|-----|---------|--------|
| `A` | D-pad ↑ | Pitch up |
| `Z` | D-pad ↓ | Pitch down |
| `.` (period) | A / R1 | Thrust forward |
| `Alt` / `Shift` / `X` | B | Reverse direction |
| `/` (slash) | X / L1 | Fire lazer |
| `H` | Y / Triangle | Hyperspace (random teleport) |
| `S` | LB / L1 | Smart Bomb (clears screen) |
| `Space` | Start / A | Title → start game |
| `P` | Start | Pause / resume (overlay also lists controls) |
| `Q` | — | Quit to title (only while paused) |
| `F` | Select / View | Fullscreen (toggle) |
| `F1` | — | Toggle invincibility (debug) |
| `F2` | — | Explode all humanoids — forces Space mode entry (debug) |

Full play instructions are in [`MANUAL.md`](MANUAL.md).

---

## Project layout

```
terra-sentinel-game/
├── README.md, MANUAL.md, LICENSE
├── project.godot                project config + InputMap + autoloads
├── runtests.sh                  headless GdUnit4 wrapper
├── main/                        Main.tscn + state machine
├── globals/                     autoloads (World, GameState, ActorRegistry, Audio, HighScores)
├── actors/                      one folder per actor type + Sprites helper + Actor base
├── world/                       Planet + WaveManager
├── ui/                          TitleScreen, DialogOverlay, Minimap, LivesIcons
├── assets/                      sprites, sounds
├── addons/gdUnit4/              vendored test framework
├── tests/{unit,integration,playtest}/
├── tools/capture_demo/          one-shot harness that refreshes docs/demo/ assets
├── tools/web/                   web-build + local smoke harness (puppeteer-core)
├── .github/workflows/web.yml    CI: test → build web export → deploy to GitHub Pages
└── docs/                        migration story + demo assets + vendored Monkey 2 source
```

### Documentation

| File | Audience |
|---|---|
| [`docs/README.md`](docs/README.md) | Doc map. Read first. |
| [`docs/game-analysis.md`](docs/game-analysis.md) | Architecture reference for the Godot codebase — autoloads, actor base, FSMs, UI, testing. 34 sections, ~64 KB. |
| [`docs/waves.md`](docs/waves.md) | The wave/level system — configuration formulas, runtime spawn behaviour, survival strategy, and the three test files that verify it. |
| [`docs/vendor/monkey2-stargate-analysis.md`](docs/vendor/monkey2-stargate-analysis.md) | Reverse-engineering of the original Monkey 2 sample. Needed only when cross-referencing upstream source. |
| [`docs/vendor/monkey2-to-godot4-migration.md`](docs/vendor/monkey2-to-godot4-migration.md) | How the port was done. 17 sections, 1,800 lines, a complete recipe for re-doing it. |
| [`docs/playtest-guide.md`](docs/playtest-guide.md) | How to write GdUnit4 playtests. Documents the headless quirks that ate the most time. |
| [`docs/demo-capture.md`](docs/demo-capture.md) | How to regenerate the screenshots and GIF above when the game's visuals change. |
| [`docs/web-build.md`](docs/web-build.md) | Web export pipeline — local build + headless smoke harness + GitHub Pages CI workflow. |
| [`docs/TESTDRIVE.md`](docs/TESTDRIVE.md) | Manual playtest checklist — what to look for when verifying a build by hand. |
| [`docs/vendor/monkey2-guide.md`](docs/vendor/monkey2-guide.md) | Monkey 2 language reference. Only needed when reading the original source. |
| [`docs/vendor/monkey2-guide-addendum.md`](docs/vendor/monkey2-guide-addendum.md) | Monkey 2 advanced patterns. Same audience as above. |
| [`MANUAL.md`](MANUAL.md) | Player-facing manual — how to play. |
| [`CLAUDE.md`](CLAUDE.md) | Project-scoped instructions for an AI coding agent. |

---

## Credits & licensing

- **Original Stargate sample**: Blitz Research, distributed with Monkey 2 under the [zlib/libpng license](https://github.com/blitz-research/monkey2/blob/develop/LICENSE.TXT). Used as source material for the port.
- **Original arcade game**: *Defender* (1980), Williams Electronics. Designed by Eugene Jarvis, Larry DeMar, Sam Dicker, and others. The sprite atlas this port renders is the *Stargate* (1981) ROM artwork extracted by the upstream Monkey 2 sample author — so the game looks like Stargate but plays like Defender. This project is a tribute, not affiliated with or endorsed by Williams / Midway / Warner.
- **This port**: Released under the [MIT License](LICENSE). The zlib/libpng license of the upstream sample has no contagion clause — derivative works can choose their own license. We chose MIT for maximum permissiveness.

---

## Acknowledgments

The Blitz Research Monkey 2 sample is one of the cleanest small-game codebases ever published — it's the reason this port was even tractable. If you're learning game programming, read [`docs/vendor/monkey2-stargate/src/`](docs/vendor/monkey2-stargate/) (the vendored copy that ships with this repo) end-to-end at least once.
