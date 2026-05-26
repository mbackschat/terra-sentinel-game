# Vendored Monkey 2 Stargate sample

> Read-only reference copy of the Williams Stargate (1981) sample shipped with the Monkey 2 engine. Vendored so it travels with this repo — no separate clone required.

## Source

- **Upstream:** https://github.com/blitz-research/monkey2/tree/develop/bananas/stargate
- **Upstream license file:** https://github.com/blitz-research/monkey2/blob/develop/LICENSE.TXT (zlib/libpng — `LICENSE.txt` in this folder is the upstream copy)
- **Vendored at upstream commit:** `3f6be81d73388b800a39ee53acaa7f4a0c6a9f42` ("Fix linker creating .so instead of exec") — the latest commit on the upstream `develop` branch at the time the port was authored.
- **License:** zlib/libpng. Permissive. Allows redistribution and modification with attribution.

## Files

```
main.monkey2           bootstrap (15 lines)
src/
├── stargate.monkey2   main Window, top-level views (289 lines)
├── game.monkey2       globals, wave logic, world wrapping (232 lines)
├── actor.monkey2      base Actor class + collision/update loops (409 lines)
├── assets.monkey2     sprite-atlas loader (37 lines)
├── planet.monkey2     mountain terrain + starfield + minimap (107 lines)
├── player.monkey2     Player input + state (118 lines)
├── lazer.monkey2      Player weapon (68 lines)
├── humanoid.monkey2   Humanoid 5-state FSM (103 lines)
├── lander.monkey2     Lander 4-state FSM (178 lines)
├── mutant.monkey2     Mutant pursuit (66 lines)
├── bomber.monkey2     Bomber + bomb-burst AI (65 lines)
├── bomb.monkey2       Stationary bomb (25 lines)
├── pod.monkey2        Pod + 8-Swarmer burst (44 lines)
├── swarmer.monkey2    Swarmer drift (35 lines)
├── baiter.monkey2     Baiter pursuit (60 lines)
├── bullet.monkey2     Enemy projectile (49 lines)
├── bonus.monkey2      Score-pickup animation (43 lines)
├── enemy.monkey2      (Empty stub — unused; 17 lines)
└── titlepage.html     Title-screen HTML (mojox.HtmlView source)
```

About 1,960 lines of Monkey 2 across 18 source files plus the title page. The PNG sprite atlas, four WAV sound effects, and PNG/JPG variants of the atlas are NOT vendored here — they live alongside the rest of our assets in `assets/sprites/` and `assets/sounds/` of the parent repo.

## Read-only

Don't edit these files. They're a snapshot used as the authoritative reference during the Godot port (`docs/monkey2-to-godot4-migration.md` cites them by line number). If we ever need to update the snapshot to a newer upstream commit, re-vendor from scratch by:

```bash
git clone https://github.com/blitz-research/monkey2 /tmp/monkey2
cp -R /tmp/monkey2/bananas/stargate/main.monkey2 vendor/monkey2-stargate/
cp -R /tmp/monkey2/bananas/stargate/src/*.monkey2 vendor/monkey2-stargate/src/
cp /tmp/monkey2/bananas/stargate/src/titlepage.html vendor/monkey2-stargate/src/
cp /tmp/monkey2/LICENSE.TXT vendor/monkey2-stargate/LICENSE.txt
```

…then update the commit SHA at the top of this file.

## Compliance with zlib/libpng

The three license conditions:

1. **Don't claim authorship.** This folder isn't ours — the upstream copyright (Mark Sibly + the Blitz Research Stargate sample authors) is preserved in `LICENSE.txt` and acknowledged in the project's root `LICENSE` file.
2. **Mark modifications.** No file in this folder is modified from upstream. If a future re-vendor includes patches, mark them inline.
3. **Don't remove the notice.** `LICENSE.txt` here is the upstream notice, preserved.

The root `LICENSE` of the parent repo also includes the project-level attribution per the courtesy clause of the zlib license ("an acknowledgment in the product documentation would be appreciated but is not required").
