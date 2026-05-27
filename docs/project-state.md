# Project State

Snapshot of capabilities shipped today. For when each feature landed and the *why* behind it, see [`CHANGELOG.md`](../CHANGELOG.md).

**Live build:** [mbackschat.github.io/terra-sentinel-game](https://mbackschat.github.io/terra-sentinel-game/) — single-threaded Godot Web export, redeployed on every push to `main` by `.github/workflows/web.yml`.

## Gameplay

- ✅ **Verbatim port (Steps 0–14)** — full Williams *Defender* (1980) mechanics: planet, player, lazer, humanoid + five enemy types (Lander, Mutant, Bomber, Pod / Swarmer, Baiter), WaveManager, scanner. — see CHANGELOG `[1.0.0]`
- ✅ **Defender-fidelity iteration** — wave roster lookup table, accurate Mutant/Swarmer scoring (150/150), Hyperspace, Smart Bomb, planet-destroyed Space mode. — see CHANGELOG `[Unreleased]`
- ✅ **Defender quick wins** ([`docs/plans/done/defender-quick-wins.md`](plans/done/defender-quick-wins.md)) — HUD chrome (scanner outline + divider + view-indicator brackets), arcade-order left column (lives → score → bombs), right-side `HI` score readout, HBDV heartbeat cue + BG1 continuous background, 3-dash laser pattern. — see CHANGELOG `[Unreleased]`
- ✅ **Attract-mode demo** ([`docs/plans/done/attract-demo-plan.md`](plans/done/attract-demo-plan.md)) — 6 s idle on the title screen → CPU plays wave 1 silently with invincibility. — see CHANGELOG `[Unreleased]`
- ✅ **Pause overlay with controls listing** — `P` or gamepad Start pauses; overlay shows the full controls table; `Q` quits to title. Hard-pauses the scene tree. — see CHANGELOG `[Unreleased]`
- ✅ **High-score persistence + attract cycling** — top-5 saved to `user://highscores.cfg`; title alternates INFO ↔ HIGH_SCORES every 5 s. — see CHANGELOG `[1.0.0]`
- ✅ **Fullscreen toggle** — `F` or gamepad Select; desktop + Web (HTML5 Fullscreen API). — see CHANGELOG `[1.0.0]`
- ✅ **Gamepad support** — every action multi-bound with an `InputEventJoypadButton`. — see CHANGELOG `[1.0.0]`
- ✅ **Sprite atlas + 3×3 frag scatter** — `stargatesprites.png` per-actor anim arrays; chunky implode/explode scatter. — see CHANGELOG `[1.0.0]`
- ✅ **Audio scaffold** — `globals/Audio.gd` autoload with one-shot and looping APIs. — see CHANGELOG `[1.0.0]` and `[Unreleased]`

## Engineering

- **Five test tiers** — unit / integration / camera-rendering / playtest / informal smoke — fully headless, full suite ≈ 1 min on Apple M1. See [`playtest-guide.md`](playtest-guide.md) and [`game-analysis.md`](game-analysis.md) §29.
- **Web build pipeline** — single-threaded Godot export, local + CI test via puppeteer-core (headless Chrome waits for the `Godot Engine v4.` console banner before screenshotting), deployed to GitHub Pages. See [`web-build.md`](web-build.md).
- **Demo capture harness** — `tools/capture_demo/capture.sh` regenerates the README hero GIF + per-enemy stills via a scripted `Main.tscn` run with strict dirty-state detection. See [`demo-capture.md`](demo-capture.md).
- **Manual-playtest hard gate** for any change touching camera, rendering, UI, or input — established after the Step 7 incident where four visual bugs shipped with 76/76 green tests.
- **Layout-overflow check** for any dynamic UI content — caught a high-score-overlay regression that passed state-only assertions. Documented in [`playtest-guide.md`](playtest-guide.md).

## Out of scope (deliberately)

- **1981 *Stargate* additions** — teleport icon, Inviso powerup, Yllabian Dogfight, Firebomber Showdown, six extra enemy types. Out of scope by design (this port targets Williams *Defender* 1980, see the heritage note in the top-level [`README.md`](../README.md) and [`docs/README.md`](README.md)).
- Screen shake on explosion.
- Background music (HBDV + BG1 ambience covers the arcade's actual audio layer).
- Particle systems replacing the frag scatter (the chunky pixel scatter is the intended retro aesthetic).
- High-score name entry — currently anonymous top-5.

## Heritage

Ported verbatim-first from the Monkey 2 sample at [`blitz-research/monkey2/bananas/stargate`](https://github.com/blitz-research/monkey2/tree/develop/bananas/stargate) (~1,950 lines, zlib/libpng licensed). The Monkey 2 sample labelled itself "Defender II" / "Stargate" but mechanically implements Williams *Defender* (1980). Polish-pass deviations are documented in [`vendor/monkey2-to-godot4-migration.md`](vendor/monkey2-to-godot4-migration.md) §16. The Monkey 2 source is vendored read-only at `docs/vendor/monkey2-stargate/`.
