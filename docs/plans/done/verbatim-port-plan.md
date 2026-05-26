# Plan: Full Monkey 2 → Godot 4 Migration of Stargate, TDD-Driven

## Context

The goal is a complete port of the **Stargate** sample (a Williams *Defender* (1980) clone — the upstream sample mislabels itself "Defender II" / "Stargate" but implements Defender mechanics; 1,960 lines across 18 `.monkey2` files, zlib/libpng-licensed) from the abandoned **Monkey 2** engine to **Godot 4.6+ / GDScript 2**.

Two reference documents in `docs/` already define the target architecture and translation rules:

- `docs/vendor/monkey2-stargate-analysis.md` — source-level reverse-engineering (the "what")
- `docs/vendor/monkey2-to-godot4-migration.md` — authoritative translation cheat sheet, with a 14-step workflow in §13 (the "how")

The Monkey 2 source is available read-only at `/Users/mbackschat/Projects/oss/monkey2/bananas/stargate/`.

**User decisions captured (this session):**

1. The Godot project lives at the **root of `stargate-game/`** alongside `docs/`.
2. **Verbatim port first**, polish later. Match the original 1:1 — keep the commented-out audio, no gamepad, no high-score persistence, even preserve known quirks (e.g., unused `InSpace` global, `enemy.monkey2` dead stub). Open known-issue list is captured at the end of this plan for follow-up.
3. **GdUnit4** is the test framework, used for the entire red-green TDD loop.

**Why now / why this approach:** Monkey 2 is unmaintained. Godot 4 gives us a maintained engine with editor tooling, headless CI, an Input Map, audio, and a 60 Hz physics tick built in. Porting verbatim with full test coverage means the resulting Godot project is provably equivalent (per the tests) to the original behavior — making subsequent polish work safe.

---

## Test Strategy — How Red/Green Works for a Game Port

The hard part of TDD for a game is that "play feel" isn't easily asserted. We sidestep this by splitting the system into **three test tiers**, each with a clear assertion model:

### Tier 1 — Pure Logic (always TDD, no engine needed)

GdUnit4 unit tests on plain GDScript classes. Fast (<1 s for the whole suite). These cover:

- **World math:** `World.wrap_x()`, `World.delta_x()`, `World.scanner_x()`, `World.render_x()`, `World.planet_x()`.
- **Mountain heightmap generator:** length, value range, seam smoothing.
- **Scoring:** `Player.add_points()` extra-life-at-10k boundary (the `score/10000` integer-division trick).
- **Wave/difficulty derivations:** `next_attack_wave()` outputs for wave 1, 3, 5, 20 — `difficulty = sqrt(min((wave-1)/20, 1))`, `active_landers = clamp(wave*5+15, 0, 30)`, etc.
- **Frag noise table:** size 4096, all values in `[1.0, 1.5]`.

Pattern per test: write the test referencing the exact constants/formulas from the Monkey 2 source (which I've now read directly), see it fail (red), implement the helper, see it pass (green).

### Tier 2 — Actor Behavior (TDD via GdUnit4 SceneRunner)

Headless scene runner that simulates `_physics_process` ticks and input events. These cover:

- **Actor base:** velocity application + wrap-X, `FLAG_CLAMP_Y` / `FLAG_WRAP_Y` / `FLAG_AUTODESTROY` semantics, `destroy_timer` countdown.
- **Player FSM-less control:** holding "thrust" raises `velocity.x` toward `direction * 10` with `0.025` lerp; "pitch up/down" sets `velocity.y` with `0.2` lerp; "reverse" debounce flips `direction` once per press; the `renderx ≈ 144` anchor with `±4 px/frame` drift.
- **Lander FSM transitions:** `IDLE → HOMING` when a `HUMANOID_IDLE` exists in scope; `HOMING → ATTACKING` when `abs(delta_x) < abs(i_velocity.x)`; `ATTACKING → PICKINGUP` on close-enough check; `PICKINGUP` reaching `y=0` spawns `Mutant` and explodes the lander.
- **Humanoid FSM transitions:** `IDLE → UNDER_ATTACK` when lander marks; `PICKED_UP → FALLING` when lander dies mid-pickup; `FALLING → IDLE` on ground (`pos.y >= mountains[x]`); `FALLING → RESCUED` on player collide; `RESCUED → IDLE` on ground (spawns `Bonus`, awards 500).
- **Lazer:** spawns at `player.position`, leading edge moves `±16 px/tick`, trailing edge at 70%, destroyed when off-view; `Area2D` collision shape spans the beam each tick.
- **Mutant pursuit:** velocity tracks player via `delta_x` sign; anti-cheese Y-inversion when facing same direction as player.
- **Baiter pursuit:** target-leading (`velocity.x += player.velocity.x`); recompute every 60–120 ticks.
- **Bullet:** spawns toward player, has `AUTODESTROY`, self-destructs after 300 ticks.
- **Pod → Swarmer burst:** killing a Pod spawns exactly 8 Swarmers.
- **Bomb:** stationary, destroys itself after 300 ticks.

Pattern per test: instantiate the actor in a fresh scene tree, set up dependencies (one humanoid + one lander, etc.), simulate N physics frames, assert resulting state.

### Tier 3 — Integration / Smoke (manual verify, automated where feasible)

- **Smoke tests:** scene loads, all 18 actor scenes instantiate without errors, an empty game tick doesn't throw.
- **Wave-progression integration:** run `WaveManager` forward N seconds with no input, assert that `LandersToWarp` decreases and `ActiveLanders` rises in batches of 5.
- **Manual play verification:** I cannot run the original Monkey 2 build (the engine isn't installed) — instead I'll verify the Godot port by running `godot --headless --import` for build correctness, then opening the editor for manual play sessions at milestones 8 (lander loop works) and 13 (UI complete). User-driven manual playtests are the final acceptance step.

### Why GdUnit4 specifically

- `SceneRunner` lets us `simulate_frames(n)` and `simulate_action_press("thrust")` against a real scene tree — essential for player input + collision integration tests without spinning the GUI.
- Headless CLI runner: `godot --headless --path . -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a tests/` keeps the red-green loop sub-second.
- Fluent assertions (`assert_int(...).is_equal(150)`) and parameterized tests via `@warning_ignore` decorators.

---

## Project Layout

In `/Users/mbackschat/Projects/stargate-game/` (existing directory, currently only `docs/`):

```
stargate-game/
├── docs/                           ← existing reference docs (untouched)
├── project.godot                   ← new — Godot project root
├── icon.svg
├── main/
│   ├── Main.tscn                   ← bootstrap scene + autoload wiring
│   └── Main.gd
├── globals/                        ← autoload singletons (replace Monkey 2 globals)
│   ├── World.gd                    ← wrap_x, delta_x, render_x, planet_x, mountains constants
│   ├── GameState.gd                ← score, lives, attack_wave, difficulty, scroll_x, active_* counts
│   └── ActorRegistry.gd            ← group-based actor counts + collision matrix
├── actors/
│   ├── Actor.gd                    ← base class, frag effect, fire_timer, auto-flags
│   ├── player/{Player.tscn,Player.gd}
│   ├── humanoid/{Humanoid.tscn,Humanoid.gd}
│   ├── lander/{Lander.tscn,Lander.gd}
│   ├── mutant/{Mutant.tscn,Mutant.gd}
│   ├── bomber/{Bomber.tscn,Bomber.gd}
│   ├── bomb/{Bomb.tscn,Bomb.gd}
│   ├── pod/{Pod.tscn,Pod.gd}
│   ├── swarmer/{Swarmer.tscn,Swarmer.gd}
│   ├── baiter/{Baiter.tscn,Baiter.gd}
│   ├── bullet/{Bullet.tscn,Bullet.gd}
│   ├── lazer/{Lazer.tscn,Lazer.gd}
│   └── bonus/{Bonus.tscn,Bonus.gd}
├── world/
│   ├── Planet.tscn / Planet.gd     ← mountain heightmap + parallax stars
│   └── WaveManager.gd              ← UpdateGame, NextAttackWave, WarpLanders, WarpBaiter
├── ui/
│   ├── TitleScreen.tscn            ← replaces titlepage.html (BBCode RichTextLabel)
│   ├── HUD.tscn                    ← score + lives icons (replaces StatsView)
│   ├── Minimap.tscn / Minimap.gd   ← scanner with blips
│   └── DialogOverlay.tscn          ← wave complete / game over fade dialog
├── assets/
│   ├── sprites/stargatesprites.png ← copied from oss/monkey2/.../src/
│   ├── sounds/*.wav                ← four wavs (kept for later — verbatim port leaves audio commented)
│   └── titlepage_source.html       ← kept as reference, not loaded at runtime
├── addons/
│   └── gdUnit4/                    ← test framework
└── tests/
    ├── unit/                       ← Tier 1 — pure logic
    │   ├── test_world.gd
    │   ├── test_scoring.gd
    │   ├── test_wave_progression.gd
    │   └── test_mountains.gd
    └── integration/                ← Tier 2 — SceneRunner-driven
        ├── test_actor_base.gd
        ├── test_player.gd
        ├── test_lazer.gd
        ├── test_humanoid_fsm.gd
        ├── test_lander_fsm.gd
        ├── test_mutant.gd
        ├── test_baiter.gd
        ├── test_bomber_bomb.gd
        ├── test_pod_swarmer.gd
        ├── test_bullet.gd
        └── test_wave_manager.gd
```

### Project Settings (per migration doc §1.2)

- Display → Window: 960×540, Stretch Mode "viewport", Stretch Aspect "keep".
- Rendering → Textures → Default Texture Filter: **Nearest** (preserve pixel-art look).
- Physics → 2D → Physics Tick Rate: **60 Hz** (matches the Monkey 2 `Timer(60, OnUpdate)`).
- Input Map: `thrust`, `reverse`, `fire`, `pitch_up`, `pitch_down`, `start_game` — bound to the original keys (Period, LeftAlt, Slash, A, Z, Space).
- Autoloads: `globals/World.gd`, `globals/GameState.gd`, `globals/ActorRegistry.gd`.

---

## Execution — Step-by-Step (Layering TDD onto Migration Guide §13)

Each step lists the **tests written first** (red), then the **implementation** that makes them green. Every step ends with a green test suite before moving on. Reference: migration doc §13 for the original 14-step skeleton; numbered references like *(MG §5.1)* mean a specific section of `docs/vendor/monkey2-to-godot4-migration.md`; source references like *(actor.monkey2:55–62)* are line numbers in `~/Projects/oss/monkey2/bananas/stargate/src/`.

### Step 0 — Scaffold + GdUnit4

- Create `project.godot` with the settings above.
- Install GdUnit4 into `addons/gdUnit4/`.
- Add a trivial `tests/unit/test_smoke.gd` that asserts `1 == 1` and runs via the GdUnit4 CLI. Green → toolchain works.

### Step 1 — World math (Tier 1 TDD)

Tests in `tests/unit/test_world.gd`:

- `wrap_x(-10) == 3670`, `wrap_x(3680) == 0`, `wrap_x(100) == 100`.
- `delta_x(10, 3670) == -20`, `delta_x(3670, 10) == 20`, `delta_x(0, 1840) == ±1840` (boundary).
- `render_x(planet_x(0)) == 0` round-trip identity.

Implement `globals/World.gd` per *(MG §6.1)* — use Godot's `fposmod` for `wrap_x`. Direct translation of `game.monkey2:55–92`.

### Step 2 — Mountain heightmap (Tier 1 TDD)

Tests in `tests/unit/test_mountains.gd`:

- `mountains.size() == World.PLANET_WIDTH` (3680).
- Every value in `[PLANET_HEIGHT - 160, PLANET_HEIGHT - 16]`.
- `abs(mountains[0] - mountains[PLANET_WIDTH - 1]) <= some_epsilon` (seam smoothing).
- Determinism: with `seed(42)`, two generated arrays are identical.

Implement `world/Planet.gd::generate_mountains()` per *(MG §7.1)* + `planet.monkey2`.

### Step 3 — Actor base class (Tier 2 TDD)

Tests in `tests/integration/test_actor_base.gd`:

- An Actor with `velocity = (10, 0)` moves +10 px/tick in x.
- An Actor at `position.x = 3675` with `velocity.x = 10` lands at `x = 5` after one tick (wrap).
- `FLAG_CLAMP_Y` clamps `position.y` to `[0, VIEW_HEIGHT]`.
- `FLAG_WRAP_Y` wraps `position.y`.
- `FLAG_AUTODESTROY` calls `queue_free()` once off-view.
- `destroy_timer = 3` causes `queue_free()` after exactly 3 frames.

Implement `actors/Actor.gd` per *(MG §5.1)*, direct translation of `actor.monkey2:42–267`. Frag effect's visual output is **not** unit-tested; only the state transition `state == FRAGGING` → `state == DEAD` after `fragTime >= 1`.

### Step 4 — Player (Tier 2 TDD)

Tests in `tests/integration/test_player.gd` using SceneRunner:

- Hold "thrust" 60 frames → `velocity.x > 0` and approaches 10 (within ~0.5).
- Hold "pitch_up" 5 frames → `velocity.y` approaches -4.
- Release all inputs → `velocity.x *= 0.99` per frame, `velocity.y *= 0.3`.
- Press "reverse" once → `direction` flips, `FLAG_X_FLIP_IMAGE` toggles; hold it → no further flip until release (debounce).
- Press "fire" → a `Lazer` is added to the scene; hold → only one lazer (debounce).
- `add_points(150)`: score becomes 150, lives unchanged.
- `add_points(10_000)` from score=0: lives +1.
- `add_points(150)` from score=9_990: lives +1 (crosses 10k boundary).
- `add_points(150)` from score=10_140: lives unchanged.

Implement `actors/player/Player.gd` per *(MG §13.6)* + direct translation of `player.monkey2`. Camera follow uses `Camera2D` with `offset.x = clamp(velocity.x * 16, -100, 100)` per *(MG §6)*.

### Step 5 — Lazer (Tier 2 TDD)

Tests in `tests/integration/test_lazer.gd`:

- Lazer spawned at `player.position` with `direction = 1`: `render_x0 == World.render_x(player.position.x)`, `render_vx == +16`.
- After 1 frame: `render_x0` advances 16, `render_x1` advances `16 * 0.7 = 11.2`.
- Beam `Area2D` rectangle shape covers `[min(x0, x1), max(x0, x1)]` × 2 px.
- Leading edge leaves viewport → lazer is freed within one frame.

Implement `actors/lazer/Lazer.gd` per *(MG §7.4)*. `Area2D` shape size adjusted each `_physics_process`.

### Step 6 — Humanoid (Tier 2 TDD)

Tests in `tests/integration/test_humanoid_fsm.gd`:

- IDLE: `position.y == mountains[int(position.x)]`, velocity is `i_velocity`.
- UNDER_ATTACK: `velocity == Vector2.ZERO`.
- PICKED_UP: `velocity.y == -lander.i_velocity.y`.
- FALLING from rest: `velocity.y` increases by `0.01` per frame; on ground → `state == IDLE`.
- FALLING + player collide → `state == RESCUED`, one `Bonus` spawned.
- RESCUED on ground → `state == IDLE`, second `Bonus` spawned, `player.score += 500`.

Implement `actors/humanoid/Humanoid.gd` per *(MG §8.1)* + direct translation of `humanoid.monkey2`.

### Step 7 — Lander FSM (Tier 2 TDD)

Tests in `tests/integration/test_lander_fsm.gd`:

- New Lander with no humanoids in scene stays IDLE.
- With one HUMANOID_IDLE → transitions to HOMING within one tick, `lander.humanoid == that_one`.
- HOMING + `abs(delta_x) < abs(i_velocity.x)` → ATTACKING; humanoid → UNDER_ATTACK.
- ATTACKING + close enough vertically → PICKINGUP; humanoid → PICKED_UP.
- PICKINGUP reaching `y <= 0` → spawns one Mutant at lander.position, lander.state = DEAD/FRAGGING, humanoid is destroyed.
- Lander killed mid-ATTACKING → humanoid.state == IDLE again.
- Lander killed mid-PICKINGUP → humanoid.state == FALLING.
- Difficulty=0: `i_velocity` in `[0.5, 1]` range; Difficulty=1: in `[2, 3]` range (verify with seeded RNG).

Implement `actors/lander/Lander.gd` per *(MG §13.8)* + direct translation of `lander.monkey2`.

### Step 8 — Mutant (Tier 2 TDD)

Tests in `tests/integration/test_mutant.gd`:

- Velocity.x sign tracks `sign(delta_x(mutant.x, player.x))`.
- Velocity.y sign tracks `sign(player.y - mutant.y)`.
- Anti-cheese: when `same_direction(player) AND abs(dx) > abs(dy)` → `velocity.y` inverts.
- `ActorPoints == 200`.

Implement `actors/mutant/Mutant.gd`. Direct translation of `mutant.monkey2`.

### Step 9 — Remaining enemies (Tier 2 TDD)

One small test file per actor:

- **Bomber + Bomb** (`test_bomber_bomb.gd`): bomber matches player altitude, drops 1–4 bombs within 32 px vertical; bomb is stationary and self-destructs after 300 ticks. *(Pod velocity bug — duplicate y assignment in pod.monkey2:18–19 — is preserved per verbatim policy.)*
- **Pod + Swarmer** (`test_pod_swarmer.gd`): killing one Pod spawns exactly 8 Swarmers at pod.position; each Swarmer has random velocity and `FLAG_WRAP_Y`.
- **Baiter** (`test_baiter.gd`): velocity = `(player_pos - baiter_pos).normalized() * 2 + Vector2(player.velocity.x, 0)`; recompute interval in `[60, 120]`.
- **Bullet** (`test_bullet.gd`): spawned toward player, has `FLAG_AUTODESTROY`, `destroy_timer == 300`.

### Step 10 — Wave / difficulty manager (Tier 1 + Tier 2 TDD)

Tests in `tests/unit/test_wave_progression.gd` and `tests/integration/test_wave_manager.gd`:

- `next_attack_wave()` at wave 1: `difficulty == 0.0`, `landers_to_warp == 20`, `active_bombers == 0`, `active_pods == 0`.
- Wave 3: `landers_to_warp == 30` (capped), `active_bombers == 3`, `active_pods == 2`.
- Wave 5: `active_humanoids == 10` (replenish trigger), `active_bombers == 9` (capped).
- Wave 21: `difficulty == 1.0` (saturation).
- `WarpLanders` spawns batches of ≤5 with 600-tick cooldown; never spawns a second batch while any lander is alive.
- `WarpBaiter`: `BaiterTimer` countdown, then spawn one Baiter, halve `InitBaiterTimer`.
- Game-over: `UpdateGame()` sets `PlayerKilled = True` when player's state hits 0.
- Wave-complete: `UpdateGame()` sets `AttackWaveComplete = True` when all enemies + `LandersToWarp == 0`.

Implement `world/WaveManager.gd` per *(MG §13 step 12)* + direct translation of `game.monkey2:150–232`.

### Step 11 — UI (smoke tests only)

No deep TDD — UI behavior is visual. Smoke tests:

- TitleScreen instantiates without errors; pressing `start_game` emits the expected signal.
- HUD instantiates; binding `GameState.score = 1500` reflects in the label.
- DialogOverlay shows for `dialog_timer` frames, then hides.

Implement `ui/TitleScreen.tscn` (`RichTextLabel` BBCode replacing `titlepage.html`), `ui/HUD.tscn`, `ui/DialogOverlay.tscn` per *(MG §9)*.

### Step 12 — Minimap (Tier 1 TDD on coordinate math, smoke for rendering)

Tests in `tests/unit/test_minimap.gd`:

- `scanner_x_to_screen(x)` maps `[0, PLANET_WIDTH)` to `[0, SCANNER_WIDTH)`.
- A blip for an actor at planet `x` appears at `scanner_x((x - scroll_x)) * (SCANNER_WIDTH / PLANET_WIDTH)`.

Implement `ui/Minimap.gd` per *(MG §7.2)*.

### Step 13 — Audio left commented (verbatim policy)

No implementation. The `Audio` autoload skeleton from *(MG §3.6)* is created but unused; the existing `# PlaySound(...)` calls in the source stay commented in their GDScript translations. The four `.wav` files are copied into `assets/sounds/` for future use. Captured as known-issue follow-up.

### Step 14 — Smoke + integration runs

- `godot --headless --import` exits 0.
- `godot --headless --path . -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a tests/` runs entire suite green.
- Manual play session: open editor, run `Main.tscn`, press Space → game starts; play 30 seconds → no errors in console.

---

## Files to Be Modified / Created (Critical Paths)

The bulk of the work is **new file creation** in the existing empty project. Concretely:

- **Autoloads** (3 files): `globals/World.gd`, `globals/GameState.gd`, `globals/ActorRegistry.gd`. Constants and helpers come from `game.monkey2` and `actor.monkey2`.
- **Base class** (1 file): `actors/Actor.gd` — translation of `actor.monkey2:42–267`. The template-method `_physics_process` from *(MG §5.1)*.
- **Per-actor scene+script pairs** (12 actors × 2 files = 24): `actors/<name>/<Name>.tscn` and `.gd`. Each script is a direct translation of the corresponding `<name>.monkey2`. Pattern is identical across all twelve — only the FSM logic and stats differ.
- **World+UI** (≈8 files): Planet, WaveManager, Minimap, TitleScreen, HUD, DialogOverlay, Main scene + script.
- **Tests** (≈15 files): one test script per actor + the four unit-test files.

Reusable pieces from the migration doc that I'll lift verbatim:

- `Actor` base class — *(MG §5.1)* lines 871–979.
- `ActorRegistry` autoload — *(MG §5.2)* lines 983–1022.
- `World` autoload — *(MG §6.1)* lines 1100–1124.
- The compaction-iteration pattern is **dropped** because Godot's `queue_free()` handles cleanup — *(MG §10.5)*.
- `set_fire_timer(easy, hard)` — *(MG §10.3)*.

**Do not edit** anything under `/Users/mbackschat/Projects/oss/monkey2/` — that's the read-only reference checkout.

---

## Verification

### Continuous (during each step)

```
godot --headless --path . -s addons/gdUnit4/bin/GdUnitCmdTool.gd -a tests/
```

Must finish green before moving to the next step. Each step's tests must reference the corresponding behavior from the Monkey 2 source — no test that exists only to mirror the Godot implementation.

### Milestone checks (manual play sessions)

- **After Step 8** (Lander + Humanoid loop complete): I should be able to fly the ship, watch Landers grab Humanoids, shoot the Landers, catch falling Humanoids — the smallest gameplay-meaningful loop. Per migration doc §13 step 8: *"If you can rescue a falling humanoid, you've got 70% of the game's feel."*
- **After Step 10** (all enemies + wave system): full waves cycle, Mutants spawn on lander conversion, Pods burst into Swarmers, Baiters dart in.
- **After Step 12** (UI + minimap): feature parity with the original sample.

### Final acceptance

1. Headless test suite green.
2. Manual play of 3+ complete waves without console errors.
3. Visual diff against the analysis-doc descriptions: minimap blips visible, score display updates, extra life at 10k, wave-complete dialog fades, game-over dialog appears, then title screen returns.

---

## Out of Scope (Captured for Follow-Up)

These are deliberately **not** in this plan, per the "verbatim port first" decision:

1. **Audio playback** — `# PlaySound(...)` calls stay commented; wavs are placed under `assets/sounds/` for later use.
2. **Gamepad support** — Input Map only binds the original keyboard keys.
3. **High-score persistence** — score resets every run (matches original).
4. **Pause function** — original has none.
5. **Pod velocity bug** (`pod.monkey2:18–19` duplicate Y assignment) — preserved as-is.
6. **`enemy.monkey2` dead-stub class** — skipped entirely (verified unused in spot-check; no subclass extends it).
7. **`InSpace` global** — declared but never used in source; omitted.
8. **Bullets / bombs on minimap** — original `BlipColors[]` doesn't register them; we match.
9. **Window resizing / fullscreen modes** — locked to 960×540.

A follow-up plan can address these in a single "polish" pass after the verbatim port is verified.

---

## Open Questions

None blocking. Two minor items worth flagging:

- The original sample has both `stargatesprites.png` and a larger `stargatesprites.jpg`. The `.png` is what the code imports — the `.jpg` appears to be a legacy artifact. We'll only copy the `.png`.
- GdUnit4 versioning: pin to a specific release tag (e.g. `v4.5.0`) committed under `addons/gdUnit4/` to keep tests reproducible across Godot updates.

---

## Lessons learned mid-port (added 2026-05-25, after Step 7 playtest)

The user opened the build after Steps 0–7 and found three visual/UX bugs that the 76-green test suite had not caught:

1. Mountains drawn at camera-relative coords appeared stationary — only the parallaxed stars looked like they were moving.
2. Camera2D as a Player child followed in both axes, gluing the ship to the viewport center and yanking the world up/down on pitch input.
3. `LeftAlt` reverse-binding was unreliable on macOS (Option key intercept, location=1 strictness).

These slipped through because **the test pyramid only covered logic and state machines, not visual contracts.** TDD on a game port has the same trap as TDD on a UI: green unit tests are necessary, not sufficient. Four corrections going forward:

### 1. Manual playtest is a hard gate between visible steps

The plan already had two "Milestone — Manual play verify" tasks. I treated them as advisory and plowed through. They are now **hard gates**: a step that touches camera/rendering/scrolling/UI/input is **not done** until the user has run the editor and confirmed the visual behavior. Before moving to the next step I will name what the user should look for. Documented as memory `feedback-tdd-visual-gate`.

### 2. New "camera/rendering" test tier

The original plan listed three tiers (unit, integration, smoke). Adding a fourth: **camera/rendering tests** in `tests/integration/test_camera*.gd` and `test_render_*.gd`. These assert visual contracts:

- "When player is at world x=1840 with render_x=144, the camera centers at world x=2176 (player.x - render_x + VIEW_WIDTH/2)."
- "When player.position.y changes, camera.global_position.y stays at VIEW_HEIGHT/2."
- "Mountains drawn within a viewport window of the camera's world position; outside that window, no draw calls."
- For Step 12 (Minimap): "Blip for an actor at planet x maps to scanner x via `wrap((x - scroll_x) * SCANNER_WIDTH / PLANET_WIDTH)`."

These get the same red-green treatment as logic tests. **First test of each subsequent step that touches visuals.**

### 3. Cross-reference the source whenever the migration doc suggests a shortcut

The migration doc §6 said "use a Camera2D and let it follow the player." Taken literally, that's the bug above — the doc oversimplified because the source's screen-space rendering model doesn't translate to a child-Camera2D. The doc has now been corrected (§6 + §7.1) with prominent callouts dated 2026-05-25. Going forward: **whenever the doc says "use X," I re-open the corresponding `.monkey2` file to confirm the source behavior, and if there's a discrepancy I write a test that pins the source behavior.** Likely future trouble spots:

- Collision: doc recommends Area2D + collision_layer/mask; source uses manual AABB. The current build uses manual AABB (per `Main._collide_actors`) and works fine. If we switch to Area2D for Step 9+, write tests asserting that the collision matrix from source InitX functions is preserved.
- Animation: doc recommends AnimatedSprite2D + SpriteFrames; source uses indexed-into-array `anim:Image[]`. Sprite step (currently deferred — using debug rectangles) will need both approaches verified.
- Dialog fade: doc recommends `Tween`; source uses a manual `dialogTimer` counting from 1.0 to 0.0 modulating `BackgroundColor` alpha. Step 11.

### 4. Multi-bind every input action

`reverse` is now bound to Alt OR Shift OR X. Apply the same pattern to any new actions added in Step 11 (start_game, pause if added, etc.). macOS Option (LeftAlt) cannot be the only binding for anything critical.

### Updated definition of "step complete"

A step is complete when **all** of these hold:

1. Tests written first, all green (`./runtests.sh` exit 0).
2. New camera/rendering tests added if the step touches visuals.
3. `godot --headless --quit-after 600 res://main/Main.tscn` exit-zero.
4. **User playtest confirmed** if the step changes anything the user can see.
5. Source quirks documented if intentionally preserved or skipped.

Steps 0–7 were retroactively closed under the old definition. From Step 8 onward, the new definition applies.

### Project-level documentation

The harness + principles are now in `CLAUDE.md` at the project root so they auto-load in every session. The corrections to the migration doc are inline (search for "2026-05-25" callouts in `docs/vendor/monkey2-to-godot4-migration.md`).

---

## Plan corrections (added 2026-05-25, audit after Step 7)

A careful audit of the plan against the working code surfaced several stale assumptions and gaps. The corrections below override the original plan text where they conflict.

### Collision approach — manual AABB, not Area2D

The original test strategy (Tier 2) referenced Area2D + collision_layer/mask. **Final decision: manual AABB in `Main._collide_actors`, matching the source's `actor.monkey2:313-346` `CollideActors()`** — see migration doc §5.3 correction. Reasons: (1) the source's collision matrix is asymmetric in a way that layer/mask bitmasks don't express naturally, (2) Area2D requires per-actor .tscn files but we're code-only, (3) ~100 actors is trivially fast for manual AABB. Tests assert on `Rect2.intersects(other.coll_rect)`, not on `area_entered` signals. Step 9+ enemy tests follow this pattern.

### Rendering during the in-progress port

The plan didn't address how actors render before the sprite atlas is wired in. **Decision: debug-colored rectangles drawn via `Actor._draw()` until a dedicated sprite-atlas integration step.** Each subclass sets `debug_color` and the base class draws a solid rect of `sprite_size` at `sprite_offset`. The real `stargatesprites.png` integration (AtlasTexture regions, AnimatedSprite2D for animated actors, frag-block scatter visual) is **deferred to a polish pass after Step 14**. This is not in the original plan; documenting here so it doesn't surprise anyone at Step 11 / UI.

### Cross-actor player reference

Source has a `Global PlayerUp:Player` referenced by Mutant, Baiter, Bullet, Bomber. **Decision: `GameState.current_player: Player` field set by Main when the player is spawned, read by enemy AI.** This is a new field on the GameState autoload; the plan didn't mention it. Add to Step 8 (Mutant) as a prerequisite — verified by a test that asserts `GameState.current_player` is populated when Main `_ready` finishes.

### Mountain access pattern

The plan put `Mountains:Float[]` on `world/Planet.gd`. **Actual: `World.mountains: PackedFloat32Array` with helper `World.mountain_y(x: float) -> float`** so Humanoid and Lander can look up ground level without referencing the Planet scene node directly. `Planet._ready` calls `Planet.generate_mountains()` (a `static` method) and writes the result to `World.mountains`. Tests set `World.mountains` directly. Worth keeping the generator `static` on Planet so it's testable without scene-tree setup.

### Toolchain notes the plan got wrong or omitted

- GdUnit4 version is **v6.1.3**, not v4.5.0 (the Open Questions section's guess).
- After adding any new `class_name`, you must `godot --headless --import` before tests can find it — see migration doc §12.11.
- `after_test()` cleanup is required whenever an actor spawns siblings — see migration doc §12.12.

### Per-actor scenes

The plan's "Files to Be Modified" predicted 12 × (.tscn + .gd) pairs. **Actual through Step 7: .gd files only**, no per-actor .tscn. Actors instantiate via `Actor.new()` in code (e.g., `Lander.new()` in Main's spawn loop, `Lazer.new()` in `Player._spawn_lazer`). This works for verbatim port + debug-color rendering; per-actor scenes become useful when integrating sprites (polish pass). Plan estimate ~12 unnecessary files removed from scope.

### Known visual glitch (resolved 2026-05-25)

`Lazer._draw()` previously used `GameState.scroll_x + World.VIEW_X` to convert render-space x to world-space x for drawing. This produced a wrap-seam glitch where the beam rendered ±PLANET_WIDTH off-screen when `scroll_x + VIEW_X + render_x0 > PLANET_WIDTH` — most visible during direction reversal, which swings `scroll_x` by ~670 px over ~2.8 s while a beam is in flight. Fixed by drawing in local Node2D coordinates using `render_x1 - render_x0` as the beam length (no scroll math, no wrap math). Regression pinned by `tests/playtest/playtest_lazer_wrap_seam.gd`.

### `GameState.scroll_x` role clarification

With the new camera model (sibling Camera2D positioned manually), `scroll_x` is no longer the camera position — that's computed directly from `player.position.x - player.render_x` in `Main._update_camera()`. `scroll_x` is now only used by `World.scanner_x` / `World.render_x` (called by Minimap in Step 12 to map planet coords to scanner pixels). `Actor._apply_motion` still updates it when the player moves, which is needed for the Minimap. Document this in the Minimap step so future-me doesn't think it's dead code.
