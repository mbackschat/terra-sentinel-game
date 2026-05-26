# Plan: Attract-Mode Demo (Computer-Controlled Ship) — v2

## Changes from v1

Eight issues from review fixed. Tracking them up front so v1 → v2 is auditable:

1. **Space-mode pre-emption.** v1 assumed invincibility kept the demo on wave 1. It doesn't — landers can still abduct humanoids → planet destroyed → Space mode. v2 suppresses the entry detection during DEMO and respawns lost humanoids.
2. **Composition, not subclass.** v1 introduced `PlayerBot extends Player` and overrode `on_update` wholesale, silently dropping `render_x` velocity-bias, hyperspace tick-down, and smart-bomb tick-down. v2 keeps a single `Player` and adds `Player.bot_controller: BotController` — one code path, all invariants preserved.
3. **State zero-out on enter and exit.** v1's `_enter_demo` and `_exit_demo` didn't reset score / lives / smart_bombs. v2 has an explicit `_reset_player_state()` helper called on both transitions.
4. **Silent demo.** Bot firing every 30 ticks turned the title into a laser concert. v2 adds `Audio.demo_mute` checked inside `Audio.play`.
5. **Test-tunable timing.** v1 declared `DEMO_IDLE_THRESHOLD_SEC` as `const` → tests would wait ~10 wallclock seconds each. v2 makes it a `var` overridable per test (same for the bot's `fire_interval_ticks`).
6. **`is_bot` defined.** v1 tests referenced `main.player.is_bot` with no definition. v2 exposes it as a computed property: `return bot_controller != null`.
7. **Actual lead firing.** v1's "lead by `target.velocity * time_to_impact`" prose was contradicted by green code that just altitude-matched. v2 computes the predicted y at impact using lazer speed.
8. **Reverse done correctly.** v1's stub set `reverse_held = false` — a no-op, since `reverse_held` is the rising-edge tracker for the *input action*, not a request channel. v2's bot returns a `reverse_request` bit consumed by Player on the next tick.

## Context

Williams *Defender* (1980) ran a CPU-controlled demo session on the title-screen attract cycle to draw passers-by. Bot pilot, real gameplay, no coin needed. The Monkey 2 sample dropped this; the upstream sample's "title page" is a static HTML. Our port already ships a partial attract-mode cycle (`ui/TitleScreen.gd` cycles INFO ↔ HIGH_SCORES every 5s) — adding a DEMO phase extends that pattern with what the arcade actually did.

This is **not** part of the Defender-fidelity plan (`docs/plans/done/defender-fidelity-plan.md`), which targets wave roster and player tools. Attract-mode demo play is its own polish pass — parallel to the high-score persistence + attract cycling that already shipped.

## Goal

A bot-controlled ship that plays the game on the title screen, "kind of perfect" — fires lazers, dodges threats, rescues falling humanoids, never dies (uses the existing F1 invincibility flag as a safety net), and **never loses the planet** (Space-mode is suppressed during DEMO). Triggered by ~6s of idle input on the title; cleanly exits when the player presses Space-to-start or any other input.

Three independently-shippable steps, ROI-ordered. The iteration can stop at any point and the title screen is still in a coherent state (worst case: revert to the existing INFO ↔ HIGH_SCORES cycle).

## Out of scope

- **Mortal demo play.** Bot dies → demo restarts. Adds state complexity for negligible polish gain; recommended invincible-skilled approach hides AI imperfections and feels more deliberate.
- **Space-mode demo.** Even if the bot loses enough humanoids to trigger Space mode, the demo suppresses the transition and respawns humanoids to keep the visual at "Defender 1980 wave 1". Showing the bot survive Space mode would be a different showcase; we want the iconic arcade look.
- **Recorded-replay demos.** Replaying a captured input log is brittle to RNG drift (lander spawn positions, baiter timer jitter, mountain heightmap). A live AI is more robust and runs against the current game balance forever.
- **High-difficulty showcase.** The demo plays wave 1. No wave progression in the bot's session — keeps the showcase short and predictable.

## Status

**Not started.** This plan is the queue. No code work has begun.

## References

- `docs/plans/done/defender-fidelity-plan.md` — the structural pattern this plan mirrors (TDD red→green, manual-playtest gate between visible steps). Also: Step 5 of that plan introduced Space mode, which the demo must suppress.
- `docs/game-analysis.md` §6 (camera), §24 (Main state machine), §28 (input), §25.6 (TitleScreen attract cycle) — the subsystems each step touches.
- `actors/player/Player.gd` — the input-polling pattern that the bot needs to delegate to a controller; the `on_update` body is what the BotController must produce equivalent intent for.
- `actors/bullet/Bullet.gd:30-32` — the target-leading math the bot inverts for its own firing.
- `actors/lazer/Lazer.gd` — lazer speed = 16 px/tick (load-bearing for lead-firing math).
- `ui/TitleScreen.gd::Phase` — the existing attract-mode phase enum to extend.

## Working pattern

Per `CLAUDE.md` and the existing plans: every step is **red→green→manual-playtest gate**. Write the failing test first; make it green; for any step that changes visible behaviour, open the editor and confirm the change visually before declaring the step done.

Per the `### Docs sweep on every change` rule in `CLAUDE.md`: any user-visible addition gets a repo-wide grep for adjacent terms (existing phases, control bindings, polish-pass mentions) and consistent update across every match before commit.

## Architecture decisions

Read this section before writing code — these decisions cut across all three steps and were the source of v1's blockers.

### Composition, not subclass

The bot is a `BotController` (`actors/player/BotController.gd`) — a `RefCounted` helper with one method:

```gdscript
class_name BotController
extends RefCounted

# Returned to Player.on_update each tick. Mirrors the shape of what Player
# would read from Godot Input — so Player.on_update branches at a single point.
class BotIntent:
    var pitch: float = 0.0          # -1=up, 0=neutral, +1=down (mirrors Input.is_action_pressed("pitch_up/down"))
    var thrust: bool = false
    var reverse_request: bool = false   # one-shot rising-edge intent; Player consumes and clears
    var fire_request: bool = false      # one-shot rising-edge intent

var fire_interval_ticks: int = 30   # Step 1 stub; Step 2 may vary by target
var _fire_cooldown: int = 0

func decide(player: Player) -> BotIntent:
    # Subclass-style overrides happen by mutating this method body in each step.
    # Step 1: always-thrust + periodic fire (no targeting).
    # Step 2: replace body with _select_target + _steer_toward.
    pass
```

`Player.on_update` is the only file that knows whether input is human or AI:

```gdscript
# Player.gd — new helper that abstracts the input source.
func _read_intent() -> Dictionary:
    if bot_controller == null:
        return {
            "pitch_up": Input.is_action_pressed(&"pitch_up"),
            "pitch_down": Input.is_action_pressed(&"pitch_down"),
            "thrust": Input.is_action_pressed(&"thrust"),
            "reverse": Input.is_action_pressed(&"reverse"),
            "fire": Input.is_action_pressed(&"fire"),
        }
    var intent: BotController.BotIntent = bot_controller.decide(self)
    return {
        "pitch_up": intent.pitch < -0.5,
        "pitch_down": intent.pitch > 0.5,
        "thrust": intent.thrust,
        # The reverse_request / fire_request bits are rising-edge — the bot
        # produces a single-tick `true` and Player's existing rising-edge
        # debounce (`reverse_held` / `fire_held`) handles the rest naturally.
        "reverse": intent.reverse_request,
        "fire": intent.fire_request,
    }
```

`Player.on_update` body is then rewritten to consume the dict instead of calling `Input.is_action_pressed` directly. Every line below it (render_x bias, hyperspace tick, smart-bomb tick, `_apply_motion`) stays identical. **One code path; no behavioral drift between human and bot.**

`is_bot` is a computed property on Player:

```gdscript
var bot_controller: BotController = null

func is_bot() -> bool:
    return bot_controller != null
```

(GDScript 2 does have property getters, but a plain method is simpler and the tests can call `player.is_bot()` directly.)

### Space-mode suppression

Three small additions:

1. **`GameState.demo_active: bool = false`** — set true in `_enter_demo`, false in `_exit_demo`.
2. **`WaveManager.update_game`** early-returns the Space-mode entry-detection branch when `GameState.demo_active` is true. (The detection lives where Step 5 of the defender-fidelity plan added it — grep for `space` or the planet-destroyed transition.)
3. **Humanoid respawn during DEMO.** When `GameState.demo_active` is true and the live humanoid count drops below 10, `WaveManager` spawns replacements at random ground positions on the next tick. This keeps the visual "Defender wave 1" continuous even if the bot fails a defence.

Why both? The Space-mode suppression alone leaves the planet defender-less but populated by zero humanoids — visually wrong. The respawn alone won't help if the count hits zero between ticks. Belt + suspenders is cheap.

### Audio mute

Single flag on the `Audio` autoload:

```gdscript
# globals/Audio.gd
var demo_mute: bool = false

func play(sound: String, volume_db: float = 0.0) -> void:
    if demo_mute:
        return
    # ... existing body
```

`Main._enter_demo` sets `Audio.demo_mute = true`; `Main._exit_demo` clears it. Affects all sounds during DEMO (laser, explosion, powerup) — chosen over per-call silencing because there's no sound we'd want playing during attract.

### State reset on both transitions

```gdscript
# Main.gd — single helper used by _enter_demo, _exit_demo, and _on_title_start_pressed.
func _reset_player_state() -> void:
    player.score = 0
    player.lives = 3
    player.smart_bombs = Player.SMART_BOMB_START_COUNT
    player.hyperspace_invuln_ticks = 0
```

`_enter_demo` calls it before attaching the controller; `_exit_demo` calls it before `_enter_title`. The user pressing Space then runs through `_on_title_start_pressed` which calls it a third time — idempotent.

No `HighScores.add_score` write path is reachable during DEMO because Space-mode is suppressed and the bot is invincible — `_enter_dialog(GAME_OVER)` never fires. The plan deliberately doesn't add a "skip HighScores during DEMO" guard because there's nothing to skip.

### Test-tunable timing

`DEMO_IDLE_THRESHOLD_SEC` on Main is a `var`, not `const`. `BotController.fire_interval_ticks` is an instance field. Tests override both:

```gdscript
func test_demo_enters_after_idle_timeout() -> void:
    var runner := scene_runner(MAIN_SCENE)
    var main: Main = runner.scene() as Main
    main.DEMO_IDLE_THRESHOLD_SEC = 0.2    # was 10.0
    # ...
```

Without this the playtest tier balloons by ~30s. (Headless frame-ratio is ~0.4× per `docs/playtest-guide.md`, so 10s wall = ~600 game ticks = ~1500 `simulate_frames` calls.)

---

## Step 1 — `BotController` scaffold + trivial AI

**Effort:** 3–4 hours. **Risk:** low. **Visible?** Yes (ship moves on its own when triggered).

The minimal scaffold: Player gains a `bot_controller` field; a trivial `BotController` produces "thrust right, fire periodically" intent; Main has a new `GameMode.DEMO`, an idle timer, and enter/exit transitions wired to the Architecture decisions above.

**Red.** New `tests/playtest/playtest_attract_demo.gd`:

```gdscript
func before_test() -> void:
    # All demo tests need a shortened idle threshold or they take ~10s each.
    pass

func test_demo_enters_after_idle_timeout() -> void:
    var runner := scene_runner(MAIN_SCENE)
    await runner.simulate_frames(8)
    var main: Main = runner.scene() as Main
    main.DEMO_IDLE_THRESHOLD_SEC = 0.2
    await PlaytestHelper.wait_for(
        runner, func(): return main.mode == Main.GameMode.DEMO)
    assert_int(main.mode).is_equal(Main.GameMode.DEMO)
    assert_bool(main.player.is_bot()).is_true()
    assert_bool(main.player.invincible).is_true()
    assert_bool(GameState.demo_active).is_true()
    assert_bool(Audio.demo_mute).is_true()

func test_demo_exits_on_start_game_pressed() -> void:
    # Enter DEMO via idle, then press start_game.
    # Assert: mode == PLAYING, score == 0, lives == 3, smart_bombs == 3,
    # bot_controller == null, GameState.demo_active == false, Audio.demo_mute == false.

func test_demo_bot_fires_lazers_periodically() -> void:
    # In DEMO mode, observe player.lazers_fired increasing over ~3 seconds.

func test_demo_bot_does_not_die() -> void:
    # In DEMO mode for ~10 seconds with normal wave 1, player.state stays STATE_ALIVE.

func test_demo_does_not_enter_space_mode() -> void:
    # Force every humanoid to STATE_FALLING and let the demo run.
    # After 5 seconds, mountains are still visible (Planet has not destructed)
    # and the live humanoid count is back to 10 (respawn behaviour).
```

Also a unit-level test (`tests/unit/test_bot_controller.gd`):

```gdscript
func test_bot_intent_fires_on_cooldown() -> void:
    var bot := BotController.new()
    bot.fire_interval_ticks = 3
    var fake_player := Player.new()
    # Tick 0: fires immediately.
    assert_bool(bot.decide(fake_player).fire_request).is_true()
    # Ticks 1, 2: cooldown.
    assert_bool(bot.decide(fake_player).fire_request).is_false()
    assert_bool(bot.decide(fake_player).fire_request).is_false()
    # Tick 3: fires again.
    assert_bool(bot.decide(fake_player).fire_request).is_true()
    fake_player.free()
```

**Green.** Five pieces:

1. **`actors/player/BotController.gd`** — the `RefCounted` helper sketched in Architecture decisions. Step 1's `decide` body is the trivial AI:

   ```gdscript
   func decide(player: Player) -> BotIntent:
       var intent := BotIntent.new()
       intent.thrust = true
       # Step 1 ignores facing — always thrusts in the current direction.
       _fire_cooldown -= 1
       if _fire_cooldown <= 0:
           intent.fire_request = true
           _fire_cooldown = fire_interval_ticks
       return intent
   ```

2. **`Player.gd` refactor** — extract input-reading into `_read_intent()` (see Architecture decisions). Add `bot_controller: BotController = null` and `is_bot() -> bool`. Body of `on_update` calls `_read_intent()` and consumes the dict instead of `Input.is_action_pressed` directly. **No behavioral change for the human path — verify by running the full existing test suite.**

3. **`Main.GameMode.DEMO` enum value** at `main/Main.gd:17`. New tick path in `_physics_process` mirroring PLAYING (`wave_manager.update_game`, `_collide_actors`, `_update_camera`) but **skips** the wave-complete and player-killed checks at the end. Polls `start_game` (rising-edge) → `_exit_demo` + `_on_title_start_pressed`. Any other input event → `_exit_demo` (drops to TITLE).

4. **Idle timer** — `var _idle_timer: float = 0.0` and `var DEMO_IDLE_THRESHOLD_SEC: float = 6.0` (not `const`) on Main. In the TITLE branch, increment `_idle_timer` each tick; reset to 0 inside `_input(event)` when any key/joybutton press is detected (the existing `_input` handler at Main.gd:294-305 is the right place). At threshold, call `_enter_demo()`.

5. **`Main._enter_demo` / `_exit_demo`**:

   ```gdscript
   func _enter_demo() -> void:
       mode = GameMode.DEMO
       title_screen.visible = false
       score_label.visible = false   # Step 3 may re-enable
       _reset_player_state()
       player.invincible = true
       player.bot_controller = BotController.new()
       GameState.demo_active = true
       Audio.demo_mute = true
       wave_manager.start_new_game(actors_root)

   func _exit_demo() -> void:
       player.bot_controller = null
       player.invincible = Main.START_INVINCIBLE   # restore F1 default
       GameState.demo_active = false
       Audio.demo_mute = false
       _reset_player_state()
       wave_manager.start_new_game(actors_root)
       _enter_title()
   ```

6. **`WaveManager` changes** (single small addition):
   - Wrap the Space-mode entry detection in `if not GameState.demo_active`.
   - After the count-sync tail, if `GameState.demo_active and live_humanoid_count < 10`, spawn `10 - live_humanoid_count` humanoids at random ground X positions. Use the existing humanoid spawn helper.

   These two changes are the entire Space-mode suppression — small enough that they don't warrant a separate `DemoMode` class.

7. **`Audio.demo_mute` guard** — single early-return at the top of `Audio.play` (one line plus the field declaration).

**Playtest gate.** Open editor; let the title sit for 6s; confirm the ship spawns, starts firing silently, and the title screen disappears. Press Space; confirm clean transition to PLAYING with full lives/score reset. Let demo run 60+ seconds; confirm mountains still visible and humanoid count stays at 10 (even if bot is losing humanoids — the respawn should restore them).

**Docs update.** Add `### Demo / Attract Mode` subsection to `docs/game-analysis.md` §24 (game-mode state machine). Update `CLAUDE.md` polish-passes list with an `(in progress)` marker. Update README/CHANGELOG/TESTDRIVE/docs/index. Mark this step ✅.

---

## Step 2 — Threat-prioritised intercept + real lead firing

**Effort:** 1–2 days. **Risk:** medium. **Visible?** Yes (bot actually engages threats).

Replace Step 1's trivial `decide` body with a real heuristic AI: priority queue of threats; pitch/thrust toward the highest-priority target; **actually lead** the lazer by computing predicted target position at impact.

**Red.** Extend `tests/playtest/playtest_attract_demo.gd`:

```gdscript
func test_bot_kills_lander_in_view_within_5_seconds() -> void:
    # Force the demo to start with a single lander spawned in the wave roster.
    # After 5 seconds (~300 ticks), assert ActorRegistry.count(TYPE_LANDER) == 0.

func test_bot_intercepts_falling_humanoid() -> void:
    # Spawn a humanoid in STATE_FALLING. Within ~3 seconds, bot's coll_rect
    # intersects the humanoid (rescue trigger).

func test_bot_prioritises_picking_up_lander_over_idle_lander() -> void:
    # Two landers, one STATE_PICKINGUP, one STATE_IDLE. Bot kills the PICKINGUP first.

func test_bot_leads_moving_target() -> void:
    # Mutant doing horizontal pursuit at full speed.
    # Bot fires when predicted_y at impact matches its own y, not when current y matches.
    # Assert: lazer kill of mutant within 4 seconds. (Without lead-firing, bot would
    # consistently miss a fast horizontal target.)
```

**Green.** Two pieces:

1. **`BotController._select_target(player) -> Actor`.** Walk groups in priority order:

   ```
   1. Lander in STATE_PICKINGUP (about to convert humanoid)
   2. Lander in STATE_ATTACKING
   3. Humanoid in STATE_FALLING (rescue mission)
   4. Mutant within 200 px (immediate threat)
   5. Baiter in view
   6. Bomber within 64 px altitude band of self
   7. Lander in STATE_HOMING
   8. Lander in STATE_IDLE
   9. Swarmer (cleanup)
   10. Pod — skip (avoid the swarmer burst)
   ```

   Use `World.delta_x` for cylindrical distance; `ActorRegistry._group_name_for` + `tree.get_nodes_in_group` to enumerate per-type. Note: `BotController` is `RefCounted` and has no tree — pass `player.get_tree()` in via `player` argument.

2. **`BotController._steer_toward(player, target) -> BotIntent`** with real lead firing:

   ```gdscript
   const LAZER_SPEED_PX_PER_TICK: float = 16.0   # matches Lazer.gd
   const FIRE_ALIGN_TOLERANCE_PX: float = 8.0

   func _steer_toward(player: Player, target: Actor) -> BotIntent:
       var intent := BotIntent.new()
       var dx := World.delta_x(player.position.x, target.position.x)
       var dy := target.position.y - player.position.y
       var desired_direction := 1.0 if dx > 0 else -1.0

       # Reverse only when target is well behind us (avoid jitter).
       if desired_direction != player.direction and abs(dx) > 40:
           intent.reverse_request = true

       # Pitch toward target altitude.
       if dy > 4:
           intent.pitch = 1.0    # down
       elif dy < -4:
           intent.pitch = -1.0   # up
       # else: neutral; Player.on_update damps velocity.y *= 0.3

       intent.thrust = true

       # Real lead firing: predict target position at impact and align to *that*.
       # time_to_impact assumes lazer moves at LAZER_SPEED relative to ship along the
       # facing direction; for cross-screen shots this approximates well enough.
       var target_in_front: bool = (dx > 0) == (player.direction > 0)
       if target_in_front and _fire_cooldown <= 0:
           var time_to_impact: float = abs(dx) / LAZER_SPEED_PX_PER_TICK
           var predicted_target_y: float = target.position.y + target.velocity.y * time_to_impact
           var aim_dy: float = predicted_target_y - player.position.y
           if abs(aim_dy) < FIRE_ALIGN_TOLERANCE_PX:
               intent.fire_request = true
               _fire_cooldown = fire_interval_ticks

       _fire_cooldown -= 1
       return intent
   ```

   `decide` becomes:

   ```gdscript
   func decide(player: Player) -> BotIntent:
       var target := _select_target(player)
       if target == null:
           # No target → idle thrust to stay mobile.
           var intent := BotIntent.new()
           intent.thrust = true
           return intent
       return _steer_toward(player, target)
   ```

**Playtest gate.** Editor session — let the demo run for ~30 seconds, watch the bot engage and kill multiple enemies. Subjective check: does it look competent? Should kill 3+ landers and survive without taking any visible hits. Take a screenshot for the docs.

**Docs update.** Update `docs/game-analysis.md` Demo subsection to describe the threat-priority algorithm and lead-firing math. Mark step 2 ✅.

---

## Step 3 — Humanoid rescue + title overlay polish

**Effort:** 4–6 hours. **Risk:** low. **Visible?** Yes (rescue catches feel like a flex).

Two polish items that elevate the demo from "competent" to "great":

(a) **Mid-air humanoid catches.** The Space-mode suppression already keeps the planet alive, but mid-air catches are visibly distinct from "humanoid teleports back to ground via respawn". Detect `STATE_FALLING` humanoids and divert; the existing `HUMANOID → [PLAYER]` collision-matrix entry triggers the +500 Bonus visibly mid-screen.

(b) **Title overlay during demo.** Drop `TitleScreen.tscn::Background` opacity to ~30% during DEMO so the gameplay shows through but the STARGATE wordmark still anchors the screen. Authentic-arcade look. Fade the RichTextLabel content to match (one `modulate.a` call on the TitleScreen root covers both).

**Red.** Append to `playtest_attract_demo.gd`:

```gdscript
func test_bot_catches_falling_humanoid_within_3s_of_fall() -> void:
    # Force a humanoid into STATE_FALLING. Within 180 ticks, the humanoid's state
    # transitions to STATE_RESCUED (latched to bot) or STATE_IDLE (caught + delivered).

func test_title_overlay_visible_during_demo() -> void:
    # In DEMO mode, title_screen.visible should be true (overlay on top of gameplay),
    # but title_screen.modulate.a should be ~0.3 (was 1.0).
```

**Green.** Three pieces:

1. **Priority bump in `BotController._select_target`.** Move `Humanoid in STATE_FALLING` above `Lander in STATE_ATTACKING` (rescue takes precedence over reactive defence). The intercept math from Step 2 already handles "move toward target" — the rescue is a side effect of the existing `HUMANOID → [PLAYER]` collision matrix.

2. **`Main._enter_demo` overlay handling**:
   ```gdscript
   # Append to _enter_demo:
   title_screen.visible = true
   title_screen.modulate.a = 0.3

   # Append to _exit_demo:
   title_screen.modulate.a = 1.0    # restored before _enter_title
   ```

3. **`TitleScreen` minimal-render mode.** Add a `var demo_overlay: bool = false` field; `_render_current_phase` checks it and emits only the STARGATE wordmark + "Press Space to start" (drops the controls table and intro text — cleaner overlay against gameplay). `Main._enter_demo` sets it true before showing the overlay; `_exit_demo` sets it false.

**Playtest gate.** Editor session — let the demo run with a humanoid lured into FALLING (cheat: pre-set a Humanoid's state in `_ready` for testing). Confirm the bot diverts, catches it, and a Bonus actor appears. Also confirm the title wordmark is visible at ~30% opacity over the gameplay.

**Docs update.** Mark step 3 ✅. Move this plan to `docs/plans/done/attract-demo-plan.md` per the established workflow.

---

## Stop conditions

Each step is independently shippable. Reasonable stop points:

- After **Step 1**: ship moves on its own + Space-mode suppression keeps the planet alive. Looks weak (just thrust + fire) but the scaffolding (Architecture decisions) is the bulk of the risk and it's done. ~4 hours. Lowest-risk MVP.
- After **Step 2**: full skilled bot with lead firing. Looks competent. ~2 days total. The natural end point.
- After **Step 3**: polished arcade-style attract mode with humanoid rescue and title overlay. ~3 days total. The vision.

The inflection point is between 1 and 2 — Step 1 alone is a demo in name only; Step 2 is when the feature earns its keep. Skip Step 1 only if confident the heuristic AI is correct on the first try — otherwise Step 1's stubbed bot is useful debug scaffolding for Step 2.

## Done criteria

- All new playtest cases green via `./runtests.sh`.
- All existing tests still green (`./runtests.sh`) — especially the Player tests, since `Player.on_update` was refactored to consume `_read_intent()`.
- Manual playtest gate passed for every step that touched visible behaviour.
- Title screen idles for 6s → demo runs silently → user presses Space → game resets to a clean wave 1 (score 0, lives 3, smart_bombs 3, audio audible).
- Bot survives ≥30 seconds of demo play without dying (invincible safety net) and **without entering Space mode** (suppression + humanoid respawn).
- `docs/game-analysis.md` §24 has a Demo subsection covering the BotController architecture and Space-mode suppression.
- `MANUAL.md`, `README.md`, `CLAUDE.md`, `CHANGELOG.md`, `docs/index.md`, `docs/TESTDRIVE.md` mention the attract-mode demo as a shipped polish pass (via the standard docs sweep).
- Demo capture refreshed (`./tools/capture_demo/capture.sh`) — `title-info.png` may now want a companion `title-demo.png` showing the bot in action.
- This plan moves to `docs/plans/done/attract-demo-plan.md`.

## Recommended start

Begin with the **Architecture decisions** section, not Step 1's tests. Land the `_read_intent()` refactor on `Player` first, with the bot_controller field present but always null — verify the full existing suite still passes. That's the riskiest change (touches the hottest input path); doing it in isolation makes any regression obvious.

Then write Step 1's red tests and the trivial `BotController.decide`, plus the Main state-machine additions, in one PR. Step 1's stubbed bot is useful debug scaffolding for Step 2's heuristic tuning — the visible-but-dumb demo is what makes the AI iterable.
