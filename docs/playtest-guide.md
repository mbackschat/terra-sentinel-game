# Playtest Tier — Automated End-to-End Testing

> The fifth and most integration-y of the test tiers (unit / integration / camera-rendering / playtest / informal smoke). Playtests load `main/Main.tscn` end-to-end via GdUnit4's `GdUnitSceneRunner`, simulate input + physics frames, and assert on the live scene state. They catch the cross-system bugs that single-actor integration tests miss: dialog timing, wave transitions, collision-matrix interactions, scene cleanup across waves, edge-case state pollution.

This guide documents both the *what* and the *why* — including the specific quirks GdUnit4 + Godot 4.6 throw at you in headless. **If you're writing a new playtest, read this once; it'll save you hours of "why is my test flaky".**

## Quick reference

| Task | Command |
|---|---|
| Run all playtests (headless, no window) | `./runtests.sh tests/playtest` |
| Run one playtest | `./runtests.sh tests/playtest/playtest_foo.gd` |
| Run with a real window (needed for screenshots) | `./runtests.sh --windowed tests/playtest` |
| Run the full suite (unit + integration + playtest) | `./runtests.sh` |

Each playtest finishes in <500 ms; the full tier is ~10 s. Long-session playtests (`playtest_long_session.gd`) take ~9 s on their own.

## Where this tier fits

```
tests/
├── unit/          Pure-logic tests — no scene tree. Math, FSMs, scoring.
├── integration/   Single-actor or paired-actor behavior. Direct .tick() calls.
│                  Also: tests/integration/test_camera.gd holds visual contracts.
└── playtest/      Full-scene end-to-end via SceneRunner. Loads Main.tscn,
                   drives input, asserts on state across all systems.
```

Playtests are the slowest of the three tiers. They exist because some bugs only manifest at the integration level — e.g., "after game-over, does the next Space press start a new game?" requires the entire title→play→dialog→title→play loop wired through Main, WaveManager, DialogOverlay, and the Input system together.

## When manual playtests still matter

The playtest tier replaces ~80% of what `docs/TESTDRIVE.md`'s "what to look for" checklist asked the user to verify. It doesn't replace the remaining 20%:

- **Subjective feel** — pacing, animation smoothness, "is this fun".
- **Visual quality** — sprite alignment, color choices.
- **Real-keyboard timing** — playtests use `Input.action_press()` to simulate input, not actual key events. The verbatim source has fire/reverse debounce that should be exercised by a real player at game-start.

The CLAUDE.md "manual playtest is a hard gate" rule still applies for those — but for everything else, the playtest tier is the verification.

### Concrete incident that drove the visual-gate rule

On the Step 7 → Step 8 boundary, automated tests reached 76/76 green and the user opened the build to discover four visual/UX bugs:

1. Mountains drawn camera-relative — they appeared stationary while only parallaxed stars moved.
2. `Camera2D` was a child of Player and followed in Y — pitching up/down yanked the world instead of moving the ship within the frame.
3. `LeftAlt` reverse binding broken on macOS (Option key intercept, `location:1` strictness).
4. `window/stretch/aspect` missing — gray bands at non-16:9 windows.

Unit + state-machine tests assert numeric and FSM facts; they say nothing about what shows up on screen. The TDD plan had explicit "Manual play verify" milestones I skipped because automated tests were green and I wanted momentum. The user had to find the bugs by playing.

The fix codified throughout this guide:
- Hard playtest gate before declaring any visible step done.
- A camera/rendering test sub-tier under integration.
- Cross-reference the *source*, not just this doc. When migration recommendations and source behavior conflict, source wins.
- Multi-bind every input action with a non-modifier backup so platform quirks don't silently break the user's experience.
- `godot --headless --quit-after N` exit-zero proves no-crash, not visual correctness.

The same lesson re-surfaced during the high-score polish pass — see "Layout-overflow verification" below for the second pattern this incident bred.

## Anatomy of a playtest

```gdscript
extends GdUnitTestSuite

const MAIN_SCENE: String = "res://main/Main.tscn"


func test_my_scenario() -> void:
    var runner := scene_runner(MAIN_SCENE)
    var main: Main = await PlaytestHelper.start_game(runner)

    # Manipulate the scene state to set up the scenario.
    main.player.invincible = true
    main.player.position = Vector2(1500, 200)
    PlaytestHelper.clear_all_enemies(main.actors_root)

    # Drive frames and assert.
    await runner.simulate_frames(20)
    assert_int(main.mode).is_equal(Main.GameMode.DIALOG)

    PlaytestHelper.take_screenshot(main.get_viewport(), "my_scenario")
```

The pattern is consistent across all the playtest files. Three rules:

1. **Always `await` the runner**. `runner.simulate_frames(N)` is a coroutine that returns `self` — without `await`, the call returns immediately and zero frames advance. This is the #1 cause of mysterious "the assertion sees the initial state" failures.

2. **Use `PlaytestHelper.start_game(runner)`** to get past the title screen. It handles input state reset, frame counts, and returns the `Main` instance.

3. **Capture screenshots at key moments**. They're saved to `user://playtest_screenshots/<name>.png` (`~/Library/Application Support/Godot/app_userdata/Terra Sentinel/playtest_screenshots/` on macOS). Screenshots are silently skipped in headless mode — to capture, run with `--windowed`.

## Helpers in `tests/playtest/PlaytestHelper.gd`

| Helper | Purpose |
|---|---|
| `start_game(runner)` | Async. Resets input state, presses Space, returns the `Main` scene root once in PLAYING. |
| `reset_input_state()` | Releases every InputMap action. Call from `before_test()` if a test relies on a clean input slate. `start_game` already does this. |
| `count_actors(actor_type)` | Reads `ActorRegistry.count(type)` — counts live actors of that type. |
| `find_first_actor(tree, actor_type)` | Returns the first live Actor of the type, or null. Useful for `lander.humanoid`, `bomber.bombing`, etc. inspection. |
| `find_all_actors(tree, actor_type)` | All live actors of the type. For "verify 8 swarmers spawned". |
| `spawn_into(actors_root, EnemyClass)` | Instantiates `EnemyClass.new()` and adds to `actors_root`. Used to seed scenarios deterministically. |
| `clear_all_enemies(actors_root)` | Destroys every enemy actor (preserves Player and Humanoid). Zeros `landers_to_warp`. Used to fast-forward to wave-complete. |
| `wait_for_mode(runner, main, target_mode, timeout=3000)` | Async. Polls `main.mode` until it equals `target_mode` or the timeout elapses. |
| `wait_for(runner, predicate, timeout=3000)` | Async. Generic version — pass a closure: `func(): return main.mode == X`. Preferred over `wait_for_mode` for compound conditions. |
| `take_screenshot(viewport, name)` | Saves PNG (or no-ops in headless). |
| `sample_pixel(viewport, x, y)` | Returns the Color at screen (x, y). Returns `TRANSPARENT` in headless. |

## The headless gotchas (read these or suffer)

This was the most painful section to learn. Documenting so future-me doesn't re-derive.

### 1. GdUnit4 blocks headless by default

If you run `godot --headless ... GdUnitCmdTool.gd`, GdUnit4 itself prints:

> Headless mode is not supported! ... Godot 'InputEvents' are not transported by the Godot engine in headless mode and therefore have no effect in the test!

It demands `--ignoreHeadlessMode`. **Our `runtests.sh` adds this automatically** when running without `--windowed`.

The warning is accurate: keyboard events are not dispatched in headless. So `runner.simulate_key_press(KEY_SPACE)` and `runner.simulate_action_pressed("name")` don't fire `_input` callbacks. The workaround is `Input.action_press("name")` which sets the action state directly, polled via `Input.is_action_pressed`.

### 2. `simulate_frames` ≠ physics ticks

`runner.simulate_frames(N)` awaits N `process_frame` signals (render frames). It does NOT guarantee N `_physics_process` calls. In headless mode the observed ratio is **~0.4 physics ticks per simulate_frames** — because render frames fire unbounded and physics is throttled to 60 Hz.

Practical impact:

- `simulate_frames(2)` gives ~0.8 physics ticks. Sometimes 0, sometimes 1 — non-deterministic.
- `simulate_frames(8)` gives ~3 physics ticks. Reliable for triggering one state transition.
- For a 200-tick dialog to expire, you need ~500 simulate_frames.

**Always use generous frame counts.** `simulate_frames(2)` is too aggressive; `simulate_frames(8)` is the minimum for any single state transition. For waiting on outcomes that need many physics ticks (dialog expiry, lander batch completion), use `PlaytestHelper.wait_for(runner, predicate, timeout=3000)` — it polls and short-circuits.

### 3. Input state is global

`Input.action_press("foo")` modifies a process-wide singleton. If a test fails between press and release, the next test sees a still-pressed action. Workarounds:

- `PlaytestHelper.start_game()` calls `reset_input_state()` first.
- If a playtest does its own input pressing (rather than via the helper), add `PlaytestHelper.reset_input_state()` at the top.
- The `reset_input_state()` helper releases every action defined in our InputMap.

### 4. Autoloads persist across tests, but Main._ready resets them

`World`, `GameState`, `ActorRegistry` are autoloads — they live for the entire test process. Between tests, scene_runner loads a fresh Main.tscn, whose `_ready()` calls `GameState.reset()` and `ActorRegistry.reset()`. Don't rely on this — if you spawn actors before driving Main into PLAYING mode, you may see weird counts. Use `start_game()` first.

### 5. Screenshots in headless are blank

`viewport.get_texture().get_image()` returns null in headless (the dummy renderer doesn't draw). `PlaytestHelper.take_screenshot()` silently no-ops in that case so it doesn't spam warnings.

**To capture screenshots**: `./runtests.sh --windowed tests/playtest`. This skips `--headless` flags, opens a Godot window, and renders real frames. The trade-off: on macOS the window briefly grabs keyboard/window focus during the test run.

### 6. After an aborted run, kill orphan `godot` processes manually

When a `runtests.sh` invocation gets cancelled mid-flight (timeout, interrupt, harness `TaskStop`), the `godot --headless` child process is **not** automatically reaped — only the bash wrapper is. The orphan keeps running until its test scope completes (potentially indefinitely if the abort interrupted a hung test). Symptoms: subsequent `runtests.sh` invocations hang for 8+ minutes on a suite that normally takes ~50s, while `ps aux | grep godot` shows multi-minute-old processes you didn't kick off this session.

**Recovery:** before the next run, sweep:

```bash
ps -eo pid,etime,command | grep godot | grep -v grep    # see orphans
pkill -f "godot.*GdUnit"                                # kill them
```

The agent-harness `TaskStop` is *not* sufficient — it terminates the shell wrapper only. Always `kill <pid>` (or `pkill -f`) the actual `godot` process after any aborted run, or accept that the next test run will be wedged.

**Don't remove `-d --remote-debug tcp://127.0.0.1:0` from `runtests.sh`.** It looks suspicious — Godot logs an `Unable to connect to host '127.0.0.1:0'` stderr line on every run, and it's tempting to assume that's the source of hangs. It isn't. The flag is intentional per upstream `addons/gdUnit4/runtest.sh`: port 0 is deliberately invalid so the debug listener connection is always refused, which suppresses Godot's interactive `debug>` CLI prompt on script parse errors. *Removing the flag was tried during the 21-minute-hang investigation; it did not help and was reverted.* The actual hang root cause was tests leaving `get_tree().paused = true` (see §7 below).

### 7. Reset process-wide engine state in `after_test()` or risk a 20-minute exit hang

`get_tree().paused`, `Input` action state, and every autoload's fields persist across tests within a single godot process. SceneRunner reloads `Main.tscn` per test, but the engine itself, the InputMap state, and autoloads carry over.

That's harmless for most state. But one specific combination wedges godot's exit phase for ~20 minutes after all tests pass: **paused tree + queued RichTextLabel layout work.** A test that leaves `get_tree().paused = true` and triggers `RichTextLabel` layout (via `fit_content=true` + `bbcode_enabled=true`, or by calling `get_content_height()` / `get_parsed_text()` on one) blocks godot's exit cleanup — the layout work can't drain on a paused tree, so the process spins waiting for it.

Real incident (commit `a386ec1`, the pause-overlay-with-controls work): adding a single `PauseText` RichTextLabel to `ui/DialogOverlay.tscn` + three new tests that left the tree paused while reading that label turned a 35 s suite into a **21-minute wallclock run**. The test framework's reported `Total execution time: 50s` was accurate — the other 20 minutes was godot stuck post-exit. `time ./runtests.sh` revealed the gap. Fixed by adding:

```gdscript
func after_test() -> void:
    if get_tree() != null:
        get_tree().paused = false
```

to `tests/playtest/playtest_pause.gd`. Brought the file from `>1 min hang` back to `~3 s`.

**Smoking-gun symptom for the future:** the framework's reported execution time matches expectations but `time ./runtests.sh` wallclock is many minutes longer. Always compare those two — they should be within ~3 s of each other.

**General rule:** any test that mutates global engine state (paused tree, Input actions, autoload fields like `GameState.demo_active` / `Audio.demo_mute`) must restore it in `after_test()`. `PlaytestHelper.reset_input_state()` already covers the Input case; pause and autoload state need explicit cleanup per test file.

### 8. Dialog timing was tricky

The DialogOverlay's own `_physics_process` decremented its timer reliably in real game runs but unreliably under SceneRunner. Fix: `Main._physics_process` calls `dialog_overlay.tick()` during DIALOG mode, owning the timer in the same process that drives mode transitions. Same lesson applies to any other "child node owns its own timer in `_physics_process`" pattern — pull the timer up to where the state machine lives.

## Bugs the tier found

This is what justifies the investment. Each was a real source-deviation that unit/integration tests didn't catch:

| Bug | Symptom | Where the playtest caught it |
|---|---|---|
| Game-over auto-restarted in place instead of returning to title (deviated from `stargate.monkey2:250-256`) | After GAME OVER dialog, mode flipped back to PLAYING with a fresh wave 1 — but the source's flow is GAME OVER → ContentView=titlePage → user presses Space → new game. | `playtest_player_death.gd::test_game_over_dialog_returns_to_title_after_dialog_expires` |
| `_start_game_held` rising-edge tracker was set on initial start_game but never reset on entering TITLE. Pressing Space after GAME OVER could silently no-op. | After game-over → title, pressing Space failed to start a new game. | `playtest_player_death.gd::test_pressing_space_after_game_over_starts_fresh_game` |
| DialogOverlay's own `_physics_process` was unreliable when driven by SceneRunner — timer didn't tick fast enough. | The fade-in alpha tested wrong; dialog expiry took too long. Fix moved the tick to Main. | `playtest_wave_lifecycle.gd::test_dialog_fades_in_over_its_lifetime` |

All three were real source-fidelity issues. The first two were behaviorally wrong (deviation from `stargate.monkey2`). The third was a Godot-port-only architecture issue that would have caused subtle timing differences in any real test environment.

## Coverage matrix — what each playtest verifies

| Playtest | Step(s) | Scenario |
|---|---|---|
| `playtest_title_flow.gd` | 11 | Start on title → press Space → playing wave 1; 10 humanoids + 5 landers spawned; camera anchors player at screen x=144. |
| `playtest_wave_lifecycle.gd` | 10, 11 | Wave-complete flag fires when enemies cleared; dialog fades in; wave 2 starts after dialog; difficulty ramps with wave number. |
| `playtest_player_death.gd` | 10, 11 | Death with lives → instant restart (NO dialog, per source); death without lives → GAME OVER dialog → TITLE; press Space resumes a fresh run. |
| `playtest_enemy_bomber.gd` | 9 | Bomber drops bombs when within 32 vertical px of player; bomb has 300-tick destroy timer. |
| `playtest_enemy_pod_swarmer.gd` | 9 | Killing a Pod spawns exactly 8 Swarmers; Swarmers inherit Pod position; Swarmer velocity has unit magnitude. |
| `playtest_enemy_baiter.gd` | 9 | Baiter recomputes velocity toward player when timer expires; recompute interval lands in [60, 120]. |
| `playtest_enemy_bullet.gd` | 8, 9 | Bullet aims at player at fire time; target-leading via player.velocity.x; 300-tick timeout. |
| `playtest_invincibility_toggle.gd` | (debug) | Invincibility default is off; setting it true makes collisions safe; HUD label tracks. |
| `playtest_long_session.gd` | All | ~9s of gameplay with invincibility on — advances through ≥1 wave, no leaks, actor counts stay bounded. |
| `playtest_minimap.gd` | 12 | Minimap visible in HUD after game start; blip colors installed for 8 actor types (and **not** for Bullet/Bomb/Bonus/Lazer per source); minimap is processing each frame. |
| `playtest_pause.gd` | Polish (Pause) | Pause toggles mid-game; pause ignored on title; resume restores PLAYING/DIALOG. |
| `playtest_title_layout.gd` | Polish (High-scores) | INFO phase fits within Control rect; HIGH_SCORES phase (with max-width scores) fits within Control rect; attract-mode cycles after PHASE_DURATION_SEC; doesn't cycle when scores empty; returning to title resets to INFO. |
| `playtest_lazer_wrap_seam.gd` | Bug fix | Lazer beam stays in the camera's visible rect when `scroll_x + VIEW_X + render_x0 > PLANET_WIDTH` (wrap-prone scenario triggered by direction reversal); beam geometry independent of `GameState.scroll_x`; direction reversal mid-flight doesn't lose the beam. Regression pin for the wrap-seam fix. |

That's the full playtest tier (every `tests/playtest/*.gd` file), covering Steps 8-12 + polish-pass items (pause, high-score title cycling) + the lazer wrap-seam regression.

## Adding a new playtest

1. Create `tests/playtest/playtest_<scenario>.gd`.
2. Extend `GdUnitTestSuite`. Call `PlaytestHelper` static methods directly; don't extend it.
3. Each test function: load scene → `start_game(runner)` → manipulate state → `simulate_frames` → assert.
4. Use generous frame counts (≥8 per state transition). Use `wait_for(predicate)` for outcomes that need many ticks.
5. If the test mutates Input state directly, call `PlaytestHelper.reset_input_state()` at the start.
6. Run in isolation first: `./runtests.sh tests/playtest/playtest_<scenario>.gd`. Then in the full tier to check for cross-test pollution.

If a playtest exposes a real bug: **fix the bug first, then add the playtest as the regression test**. Order matters — playtest authored against broken code locks in the broken behavior.

## CI / local workflow recommendation

- **Pre-commit**: `./runtests.sh` (everything, headless, no focus theft, ~1 min).
- **Manual visual review**: `./runtests.sh --windowed tests/playtest` to capture screenshots; browse `~/Library/Application Support/Godot/app_userdata/Terra Sentinel/playtest_screenshots/`. Do this once per visible step before claiming it done.
- **CI**: same as pre-commit. Headless is the default. No display required.

## Layout-overflow verification

A second class of bug that state-only playtests miss: silent overflow. The high-scores feature was added as a separate `Label` overlay; logical tests asserted `label.text` contained the right string but the rendered text overlapped the controls table off-screen.

The pattern that catches this:

```gdscript
func test_phase_content_fits_within_viewport() -> void:
    var runner := scene_runner(MAIN_SCENE)
    await runner.simulate_frames(4)
    var title: TitleScreen = (runner.scene() as Main).title_screen
    # ... force the state that triggered the bug — e.g., max-width scores ...
    await runner.simulate_frames(4)
    var rendered_h: float = title.content.get_content_height()
    var available_h: float = title.content.size.y
    assert_float(rendered_h).is_less_equal(available_h)
```

Apply to any `RichTextLabel`, `Label`, or `Container` that's added dynamically. Migration-doc reference: §12.22 "state-correct ≠ layout-correct".

## When SceneRunner's `_process` timing is unreliable

`simulate_frames(N)` awaits N `process_frame` signals, but `_process(delta)` callbacks may not fire 1:1 with those frames (especially in headless). For tests of `_process`-driven timing — animation phase, fade timers, attract-mode cycles — drive the callback directly:

```gdscript
title._process(TitleScreen.PHASE_DURATION_SEC + 0.1)
assert_int(title.phase).is_equal(TitleScreen.Phase.HIGH_SCORES)
```

This is the pattern in `playtest_title_layout.gd::test_cycles_to_high_scores_after_phase_duration`. Don't await frames for `_process`-timer outcomes — call the method with a `delta` argument big enough to trigger the transition. Migration-doc reference: §12.23.

## Limitations and known issues

- **Headless screenshots are blank.** Use `--windowed` for visual capture.
- **Real keyboard events aren't transported in headless.** `Input.action_press()` works (state-based polling) but `_input(InputEventKey)` callbacks don't fire. We polled in `_physics_process` to be compatible.
- **Frame-to-tick ratio varies by mode.** Don't write assertions that depend on exact tick counts. Use `wait_for(predicate)` for outcomes; for visual progressions, assert the *trend* (alpha grew, position changed) not exact midpoints.
- **`_process` callbacks aren't 1:1 with `simulate_frames`.** Drive `_process(big_delta)` directly for timer-based outcomes — see above.
- **Audio playback assertions** aren't implemented in our playtests. Audio is enabled in the polish pass but tests verify the API is callable (`test_audio.gd`), not whether sound came out. To test audio output you'd need to record signal emissions or use a custom AudioStreamPlayer subclass.
- **Visual diff** against golden images isn't automated. Possible future addition: hash known-good screenshots and compare. Currently relies on human review of `user://playtest_screenshots/`.
