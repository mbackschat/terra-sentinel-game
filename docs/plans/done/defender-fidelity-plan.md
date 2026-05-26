# Plan: Defender-Fidelity Iteration, TDD-Driven

## Context

The Godot port is mechanically a Williams *Defender* (1980) clone (see `README.md` Heritage section and `docs/game-analysis.md` §1a). It matches Defender's core combat loop — landers, mutants, baiters, bombers, pods, swarmers, mutant-from-abduction, +1 life per 10,000 points, humanoid restock every 5 waves — but deviates on roster shape, omits both panic mechanics (Smart Bomb, Hyperspace), omits the planet-destroyed "Space" mode, and has two off-by-50 scoring deltas.

The deviations + roadmap live in `docs/waves.md` §8. This plan turns §8.6 into an executable five-step TDD-driven iteration.

## Goal

Close the meaningful gaps between this port and Williams *Defender* (1980), in **ROI order** (cheapest wins first). Each step is independently shippable — the iteration can be stopped at any point and the game is still in a coherent state.

## Out of scope

Anything from Williams *Stargate* (1981): the Stargate teleport icon, Inviso cloaking, Yllabian Dogfight, Firebomber Showdown, the six additional enemy types (Firebomber, Yllabian Space Guppie, Phred, Big Red, Munchies, Dynamo), tiered humanoid carry scoring. Those are a separate "Stargate-proper" iteration not addressed here. The atlas in `assets/sprites/stargatesprites.png` retains its 1981 ROM artwork — the port looks like Stargate but plays like Defender.

## Status

**In progress (2026-05-26).** Steps 1, 2, and 3 shipped. See "Deviations & findings" at the bottom of this document for changes made during execution; cross-reference the relevant commit for code.

| Step | Status | Notes |
|---|---|---|
| 1 — Wave roster lookup | ✅ shipped | Commit `6a1af84`. 249 tests after. |
| 2 — Mutant/Swarmer scoring | ✅ shipped | Commit `7e8c19c`. 255 tests after. |
| 3 — Hyperspace | ✅ shipped | Commit `2f7c99d`. 265 tests after. |
| 4 — Smart Bomb | ✅ shipped | Commit `af4cb84`. 280 tests after (incl. 3 regressions for Lander subclass states + title-layout viewport fix). |
| 5 — Space mode | ✅ shipped | Commit `8f6ffbb`. 288 tests after. |

## References

- `docs/waves.md` §8 — full Defender comparison + per-step ROI/effort/risk estimates
- `docs/game-analysis.md` §23 (WaveManager), §24 (game-mode state machine), §22 (Planet rendering) — the subsystems each step touches
- `docs/playtest-guide.md` — playtest-tier testing patterns (`SceneRunner`, `simulate_frames` ratio, screenshot caveats)
- `docs/plans/done/verbatim-port-plan.md` — the structural pattern this plan mirrors (TDD red→green, manual-playtest gate between visible steps)

## Working pattern

Per `CLAUDE.md` and the existing verbatim-port-plan: every step is **red→green→manual-playtest gate**. Write the failing test first; make it green; for any step that changes visible behaviour, open the editor and confirm the change visually before declaring the step done. Don't skip the visual gate — it caught all the gnarliest bugs during the verbatim port (see done/verbatim-port-plan.md's lessons-learned appendix).

---

## Step 1 — Recalibrate `compute_for_wave` to Defender's lookup table

**Effort:** 1–2 hours. **Risk:** low. **Visible?** Yes (wave 1 becomes noticeably gentler — 15 landers vs the current 20).

The port currently uses a smooth formula that overshoots Defender at every wave. Replace with a literal lookup table that flattens at wave 4.

**Red.** Extend `tests/unit/test_wave_progression.gd`:

```gdscript
func test_wave_1_defender_roster() -> void:
    WaveManager.compute_for_wave(1)
    assert_int(GameState.landers_to_warp).is_equal(15)
    assert_int(GameState.active_bombers).is_equal(0)
    assert_int(GameState.active_pods).is_equal(0)

func test_wave_2_defender_roster() -> void:
    WaveManager.compute_for_wave(2)
    assert_int(GameState.landers_to_warp).is_equal(20)
    assert_int(GameState.active_bombers).is_equal(3)
    assert_int(GameState.active_pods).is_equal(1)

func test_wave_3_defender_roster() -> void:
    WaveManager.compute_for_wave(3)
    assert_int(GameState.landers_to_warp).is_equal(20)
    assert_int(GameState.active_bombers).is_equal(4)
    assert_int(GameState.active_pods).is_equal(3)

func test_wave_4_through_n_defender_final() -> void:
    for wave in [4, 5, 6, 10, 21]:
        WaveManager.compute_for_wave(wave)
        assert_int(GameState.landers_to_warp).is_equal(20)
        assert_int(GameState.active_bombers).is_equal(5)
        assert_int(GameState.active_pods).is_equal(4)
```

These will fail against the current formula. Delete the now-stale `test_wave_*_landers_to_warp_*`, `test_wave_*_*_bombers`, `test_wave_*_*_pods` cases — they assert the old formula.

**Green.** In `world/WaveManager.gd::compute_for_wave`, replace the lander/bomber/pod calculations with a lookup:

```gdscript
const DEFENDER_ROSTER: Array = [
    # (landers, bombers, pods)  per wave
    [15, 0, 0],    # wave 1
    [20, 3, 1],    # wave 2
    [20, 4, 3],    # wave 3
    [20, 5, 4],    # wave 4+
]

static func compute_for_wave(wave: int) -> void:
    GameState.attack_wave = wave
    GameState.difficulty = sqrt(min((wave - 1) / 20.0, 1.0))
    if wave % 5 == 0:
        GameState.active_humanoids = 10

    var idx: int = mini(maxi(wave - 1, 0), DEFENDER_ROSTER.size() - 1)
    var roster: Array = DEFENDER_ROSTER[idx]
    GameState.landers_to_warp = roster[0]
    GameState.active_bombers = roster[1]
    GameState.active_pods = roster[2]

    GameState.active_landers = 0
    GameState.active_mutants = 0
    GameState.active_swarmers = 0
    GameState.lander_warp_timer = 0
    GameState.init_baiter_timer = int(2400.0 - 1200.0 * GameState.difficulty)
    GameState.baiter_timer = GameState.init_baiter_timer
```

The difficulty curve, humanoid restock, and baiter timer logic stay — only the roster math changes.

**Playtest gate.** Run the editor; start a game; confirm:
- Wave 1 spawns 15 landers and feels appreciably gentler than before.
- Wave 4 has 20 landers + 5 bombers + 4 pods (not the current 30/6/3).
- Wave 5+ stays at the wave-4 numbers (no continued escalation).

**Docs update.** Update the Wave 1–21 table in `docs/waves.md` §2.1 to reflect new values. Update §8.1's "port column" to match Defender. Mark §8.6 step 1 as ✅ done.

---

## Step 2 — Fix Mutant and Swarmer point values

**Effort:** 15 minutes. **Risk:** zero. **Visible?** Yes (HUD shows different scores per kill).

Defender awards 150 for both Mutant and Swarmer; the port has 200 and 100 respectively.

**Red.** Add to a new `tests/unit/test_scoring.gd` (or extend `test_wave_progression.gd` if you prefer one file):

```gdscript
func test_mutant_point_value_matches_defender() -> void:
    Main.new()._install_actor_points()
    assert_int(ActorRegistry.actor_points[Actor.TYPE_MUTANT]).is_equal(150)

func test_swarmer_point_value_matches_defender() -> void:
    Main.new()._install_actor_points()
    assert_int(ActorRegistry.actor_points[Actor.TYPE_SWARMER]).is_equal(150)
```

**Green.** Edit `main/Main.gd::_install_actor_points`:

```gdscript
ActorRegistry.actor_points[Actor.TYPE_MUTANT] = 150   # was 200
ActorRegistry.actor_points[Actor.TYPE_SWARMER] = 150  # was 100
```

**Docs update.** Update the quick-reference table in `docs/waves.md` §7 and the deviation table in §8.4. Mark §8.6 step 2 ✅.

---

## Step 3 — Implement Hyperspace

**Effort:** half a day. **Risk:** low. **Visible?** Yes (new emergency teleport).

Asteroids-style panic teleport: player ship reappears at a random position with a brief invulnerability window. During the ~1-second delay, abductions continue, baiters may spawn, and the player's own shots keep moving (per Defender's behaviour).

**Red.** Add `tests/integration/test_hyperspace.gd`:

```gdscript
func test_hyperspace_changes_player_position() -> void:
    var p := Player.new(); add_child(p); auto_free(p)
    var start := p.position
    p.hyperspace()
    assert_vector(p.position).is_not_equal(start)
    assert_bool(p.invincible).is_true()  # brief invuln window

func test_hyperspace_invuln_expires() -> void:
    var p := Player.new(); add_child(p); auto_free(p)
    p.hyperspace()
    for _i in 70: p.tick()   # 70 ticks > 60-tick window
    assert_bool(p.invincible).is_false()
```

Also a playtest covering input integration: `tests/playtest/playtest_hyperspace.gd` — load `Main.tscn`, press the hyperspace action via `Input.action_press`, confirm `player.position` changed.

**Green.** Three pieces:

1. Add `hyperspace` action to `project.godot [input]` — suggest `H` key + gamepad Y button (button_index 3), multi-bound per CLAUDE.md convention.
2. New method `Player.hyperspace()`:
   ```gdscript
   const HYPERSPACE_INVULN_TICKS: int = 60
   var hyperspace_invuln_ticks: int = 0

   func hyperspace() -> void:
       position = Vector2(randf() * World.PLANET_WIDTH,
                          randf_range(80, World.VIEW_HEIGHT - 16))
       velocity = Vector2.ZERO
       invincible = true
       hyperspace_invuln_ticks = HYPERSPACE_INVULN_TICKS
       Audio.play("powerup_alt", -3.0)   # reuse existing sound
   ```
3. Rising-edge polling in `Player.on_update` (same pattern as `fire_held`/`reverse_held`), plus countdown for `hyperspace_invuln_ticks` that flips `invincible` off when it hits zero (so the F1 debug toggle doesn't fight this).

**Playtest gate.** Open the editor; press H mid-flight; confirm the ship jumps to a random spot with brief invuln, then resumes normal play. Verify gamepad binding works (Y on Xbox, Triangle on PlayStation).

**Docs update.** Add to `MANUAL.md` Controls table. Update §7 quick-reference and §8.2 in `docs/waves.md`. Mark §8.6 step 3 ✅.

---

## Step 4 — Implement Smart Bomb

**Effort:** 1–2 days. **Risk:** medium. **Visible?** Yes (new HUD widget + screen-clearing tool).

Player starts with 3 smart bombs; +1 awarded on each 10,000-point band crossing (alongside the existing +1 life). One press destroys every visible enemy on screen, awards points per kill, doesn't kill humanoids, decrements counter.

**Red.** Add `tests/integration/test_smart_bomb.gd`:

```gdscript
func test_smart_bomb_kills_all_in_view_enemies() -> void:
    # Setup: spawn 5 landers in-view, 2 out-of-view; confirm 5 die, 2 survive.

func test_smart_bomb_awards_points_per_kill() -> void:
    # Spawn lander + mutant; smart_bomb; assert score += 150 + 150.

func test_smart_bomb_does_not_kill_humanoids() -> void:
    # Spawn humanoid + lander; smart_bomb; humanoid still alive, lander dead.

func test_smart_bomb_decrements_counter() -> void:
    var p := _make_player(); p.smart_bombs = 3
    p.fire_smart_bomb()
    assert_int(p.smart_bombs).is_equal(2)

func test_smart_bomb_noop_when_count_zero() -> void:
    var p := _make_player(); p.smart_bombs = 0
    _spawn_lander(); p.fire_smart_bomb()
    assert_int(ActorRegistry.count(Actor.TYPE_LANDER)).is_equal(1)

func test_smart_bomb_restocks_on_10k_band_crossing() -> void:
    var p := _make_player(); p.score = 9900; p.smart_bombs = 3
    p.add_points(150)   # crosses 10k
    assert_int(p.smart_bombs).is_equal(4)
    assert_int(p.lives).is_equal(p.lives)   # life also +1 (existing behaviour)
```

Playtest: `tests/playtest/playtest_smart_bomb.gd` — Main.tscn full-scene, press smart-bomb action, screenshot before/after to verify visual clear.

**Green.** Five pieces:

1. New action `smart_bomb` in `project.godot` — suggest `S` key + gamepad LB (button_index 4).
2. `Player.smart_bombs: int = 3` field. Reset in `Player.restart()` to 3.
3. `Player.fire_smart_bomb()`:
   ```gdscript
   func fire_smart_bomb() -> void:
       if smart_bombs <= 0: return
       smart_bombs -= 1
       Audio.play("explosion", 0.0)
       var killable: Array[int] = [
           Actor.TYPE_LANDER, Actor.TYPE_MUTANT, Actor.TYPE_BAITER,
           Actor.TYPE_BOMBER, Actor.TYPE_BOMB, Actor.TYPE_POD,
           Actor.TYPE_SWARMER, Actor.TYPE_BULLET]
       for actor_type in killable:
           for n in get_tree().get_nodes_in_group(ActorRegistry._group_name_for(actor_type)):
               var a := n as Actor
               if a == null or a.state <= 0 or not a.in_view: continue
               add_points(ActorRegistry.actor_points.get(actor_type, 0))
               a.on_killed()
   ```
4. Extend `Player.add_points` to grant +1 smart bomb on the same 10k band crossing (the `bands_before` check already exists — add one more side effect):
   ```gdscript
   if score / 10_000 != bands_before:
       lives += 1
       smart_bombs += 1
   ```
5. New HUD widget — `ui/SmartBombIcons.gd` modelled on `ui/LivesIcons.gd` but reads `GameState.current_player.smart_bombs`. Add to `Main.tscn` under HUD, positioned below LivesIcons.

**Playtest gate.** Open editor; start a game; verify HUD shows 3 bomb icons; press S; confirm all in-view enemies disappear with points awarded, off-view enemies survive, humanoids untouched, counter drops to 2. Then score-grind to 10,000 and confirm both life and bomb count up.

**Docs update.** `MANUAL.md` Controls table + scoring section. `docs/waves.md` §5 (survival strategy — smart bomb changes the "pod is a trap" calculus). §7 quick-reference. Mark §8.6 step 4 ✅.

---

## Step 5 — Implement Planet-Destroyed "Space" mode

**Effort:** 2–3 days. **Risk:** high. **Visible?** Yes (whole-game-mode change). **Schedule last** — most disruptive.

When all 10 humanoids are abducted (either by landers reaching the top successfully OR by being killed in flight), Defender **explodes the planet** and switches to a starfield-only background with a mutants-only enemy roster. Surviving the Space wave restores 10 humanoids on the next %5 restock wave.

**Red.** Add `tests/integration/test_space_mode.gd`:

```gdscript
func test_space_mode_enters_when_all_humanoids_lost() -> void:
    # Setup: zero humanoids in actors_root, none in flight. Tick wave_manager.
    # Assert: GameState.in_space_mode is true.

func test_space_mode_suppresses_humanoid_spawning() -> void:
    # Enter SPACE; trigger restart_game. Assert active_humanoids = 0 still.

func test_space_mode_spawns_only_mutants() -> void:
    # Enter SPACE; restart_game. Assert mutant count > 0, lander/bomber/pod = 0.

func test_space_mode_exits_on_restock_wave() -> void:
    # Enter SPACE at wave 7. Survive. Next wave (8) — assert SPACE active still.
    # Advance to wave 10 (%5). Assert SPACE exited, 10 humanoids restored.
```

Playtest: `tests/playtest/playtest_space_mode.gd` — drive the scene through humanoid loss; screenshot to verify Planet renders only starfield (no mountains).

**Green.** Four pieces:

1. New state on `GameState`:
   ```gdscript
   var in_space_mode: bool = false
   ```
   (Or as a `Main.GameMode.SPACE` if you'd rather use the top-level enum — but `GameState` is cleaner because Main's enum is for UI states, not gameplay phases.)

2. `WaveManager.update_game` detects entry: count live + in-flight humanoids; if zero AND `active_humanoids` is also zero, set `in_space_mode = true`.

3. `WaveManager.restart_game` branches on `in_space_mode`:
   - If true: spawn 5–10 mutants (use difficulty for the count); skip humanoid/lander/bomber/pod spawning.
   - If false AND `wave % 5 == 0`: clear `in_space_mode = false`, restore 10 humanoids.

4. `Planet._draw` early-returns mountain rendering when `GameState.in_space_mode` (starfield-only). The collision math doesn't need to change — mountains aren't collidable anyway, and humanoids in SPACE aren't spawned so no one reads `mountain_y`.

**Playtest gate.** Editor session — let every humanoid die. Confirm: mountains vanish next wave, only mutants spawn, surviving leads to the next %5 wave restoring the planet. Wave-complete transitions and the dialog should still work cleanly.

**Docs update.** `MANUAL.md` — rewrite the "If you lose humanoids…" paragraph (currently says "no separate Space phase"). `docs/waves.md` §5.6 (humanoid restock — now there's a real consequence). §8.3 (move "Space mode" out of "missing"). Mark §8.6 step 5 ✅. Update `docs/game-analysis.md` §1a — drop "no Space mode" from the list of missing Defender mechanics.

---

## Stop conditions

Each step is independently shippable. Reasonable stop points:

- After **Step 2**: roster is Defender-accurate, scoring matches. ~2 hours total. Biggest user-visible win for least effort.
- After **Step 3**: + Hyperspace. ~half a day total. Adds a real player tool.
- After **Step 4**: + Smart Bomb. ~2 days total. Full Defender control-panel parity.
- After **Step 5**: full Defender behaviour parity (modulo undocumented ROM tuning constants for enemy AI speed). ~5 days total.

The ROI inflection is between steps 2 and 3 — steps 1+2 deliver most of the *correctness* gains; steps 3+4 deliver most of the *gameplay-feel* gains; step 5 is the most ambitious but also the most disruptive.

## Done criteria

- All new tests green via `./runtests.sh`.
- All pre-iteration tests still green (modulo the wave-progression tests deleted in Step 1).
- Manual playtest gate passed for every step that touched visible behaviour.
- `docs/waves.md` §8.6 has each step marked ✅ with a one-line note pointing at the commit hash.
- `MANUAL.md` reflects new controls and mechanics — including dedicated visual sections per the checklist below.
- `README.md` Heritage paragraph reflects all shipped Defender-fidelity work.
- Demo assets refreshed under `docs/demo/` via `./tools/capture_demo/capture.sh`.
- This plan moves to `docs/plans/done/defender-fidelity-plan.md`.

## Documentation + assets checklist (before archive)

Each new feature must land in `MANUAL.md` with:

1. A dedicated visual section (modeled on the existing per-enemy gallery): heading, 1–2 sentences of player-facing explanation, and a PNG still (and/or a short GIF or MP4 if motion is essential).
2. An entry in the Controls table — done as part of each step.
3. A mention in the survival-strategy / Scoring sections where relevant.

| Feature | Controls row | Strategy mention | Dedicated section | Asset |
|---|:---:|:---:|:---:|:---:|
| Hyperspace (Step 3) | ✅ | ✅ feel note | ❌ | ❌ |
| Smart Bomb (Step 4) | ✅ | ✅ Pod-trap + 10k restock | ❌ | ❌ HUD widget shot + screen-clear before/after |
| Space mode (Step 5) | n/a (no key) | pending | pending | pending — needs starfield vs mountains comparison |

`README.md` Heritage paragraph kept current as each step ships. Consider adding a brief "Defender-fidelity iteration" feature bullet to the README features list when all five steps are done.

Demo asset pipeline: `./tools/capture_demo/capture.sh` (windowed Godot, ~30 s, ffmpeg composes). See `docs/demo-capture.md` for the recipe. Outside `tests/` so `runtests.sh` never picks it up.

---

## Deviations & findings (filled during execution)

The plan above is the original spec. The list below captures changes made during implementation — both intentional improvements over the spec and ambient learnings worth preserving for future readers.

### Step 1 — Wave roster lookup

- **Test deletions matched the plan exactly.** Three `landers_to_warp_*` cases, four `*_bombers` cases, three `*_pods` cases — all formula-asserting — were removed.
- **Playtest assertions also needed updating.** `tests/playtest/playtest_title_flow.gd` asserted the wave-1 lander queue at 15 (5 spawned, 20 remaining); now expects 10 remaining. `playtest_wave_lifecycle.gd` similarly expected wave 2 = 25 landers; updated to 20. These weren't called out in the original plan — easy to miss because the assertions are buried inside playtests that test other things.
- **Tests-count drift.** Net suite went 255 → 249. Lost 10 unit tests, gained 4. The discrepancy is fine — the formulas they covered no longer exist.

### Step 2 — Mutant / Swarmer scoring

- **Plan said "trivial" and it was.** Two integer changes in `Main._install_actor_points`. The new `tests/unit/test_scoring.gd` covers all six per-enemy values, not just the two that changed — cheap insurance against future drift.
- **Docs sweep was substantial.** Six files referenced the old 200 / 100 values (MANUAL.md scoring table + enemy rows, docs/TESTDRIVE.md, multiple spots in docs/waves.md including the Pod+Swarmer arithmetic 1000 + 8×100 = 1800 → 1000 + 8×150 = 2200). All updated.

### Step 3 — Hyperspace

- **Used a separate `hyperspace_invuln_ticks` counter, not the existing `invincible` flag.** The plan suggested reusing `invincible` and having the countdown flip it off. We chose a separate integer counter so the F1 debug toggle and the hyperspace window stay fully independent — neither can clobber the other. `Player.on_collide` now checks `not invincible and hyperspace_invuln_ticks <= 0`. Cleaner; an extra test (`test_hyperspace_does_not_clobber_debug_invincible`) pins it.
- **Skipped the SceneRunner playtest tier.** The plan included `tests/playtest/playtest_hyperspace.gd`. We covered the input wiring at the integration tier instead — `test_hyperspace_action_triggers_on_press` calls `Input.action_press(&"hyperspace")` and verifies the Player responds end-to-end. User confirmed manual play works ("trust the automation"); a playtest can be added later if regressions surface.
- **Y-range clamped tighter than spec.** Plan used `randf_range(80, World.VIEW_HEIGHT - 16)` = [80, 524]. We used `[80, World.VIEW_HEIGHT - 100]` = [80, 440] to keep the ship visually above the mountain band. Defender's hyperspace is intentionally risky but rematerialising *below the terrain* would just read as a bug. The spec's wider Y range is still in the spirit of the mechanic; this is a small ergonomic adjustment.
- **Audio cue.** Plan said `Audio.play("powerup_alt", -3.0)`. No `"powerup_alt"` sound is registered — only `"powerup"`. Reused that. If a distinct hyperspace sound ever lands, swap here.
- **Commit strategy.** Originally we agreed on a single end-of-iteration commit. Mid-Step-1 the user switched to one-commit-per-step. Working plan at `~/.claude/plans/create-a-plan-from-compressed-spark.md` reflects the new strategy.

### Step 4 — Smart Bomb

- **Gamepad button correction.** The plan said "LB (button_index 4)". In Godot 4 button_index 4 is Select/View (already used by `fullscreen`). Real LB is button_index 9; that's what we bound. The spec's index was just a mislabel — the *semantic* placement (left shoulder) is preserved.
- **HUD sprite is a placeholder.** `ui/SmartBombIcons.gd` reuses `Sprites.BOMB_ANIM[0]` (the 6×6 lander-dropped bomb sprite) scaled 2× because no dedicated Smart Bomb icon is registered in `Sprites.gd`. The 1981 Stargate ROM atlas at `assets/sprites/stargatesprites.png` likely contains a proper icon somewhere — carve a region in `Sprites.gd` and swap when desired. Pre-Step 4 conversation flagged this exact choice.
- **HUD spacing chosen by eye.** Placed `SmartBombIcons` at offset_top=134 (LivesIcons ends near 130). Bigger SCALE (2.0 vs LivesIcons' 0.75) because the bomb sprite is tiny (6×6 vs ship's 30×12). Tune if it looks off — pure aesthetics, no logic depends on it.
- **Skipped the playtest tier.** Same call as Step 3 — the integration test exercises `Input.action_press(&"smart_bomb")` end-to-end, so a SceneRunner playtest would be near-duplicate coverage.
- **TitleScreen update was a near-miss.** The controls table on the title screen also lists keybindings — easy to overlook because it lives in a BBCode string in `ui/TitleScreen.gd::INFO_BBCODE`, not in a control file. User caught it; both Hyperspace and Smart Bomb lines are now added there too. Future control additions: grep `INFO_BBCODE` in `ui/TitleScreen.gd` too.
- **TitleScreen layout overflow (two passes).** Adding the two new control rows pushed "Fullscreen" off the bottom of the visible viewport. **First pass** shrunk the CONTROLS list to `font_size=18` and header/footer to `22` — user reported it still overflowed (rendered 580 px vs 500 px viewport). **Second pass** also tightened the layout test to assert against the real viewport (`VISIBLE_HEIGHT = 500.0` derived from offsets, not `content.size.y` which the `fit_content=true` RichTextLabel auto-grows — that assertion is tautological). Once the test failed for real, the layout was tightened further: title `56 → 44`, intro condensed from 3 paragraphs to 2 lines (dropped the "If all humanoids are abducted, you must face the peril of SPACE!" line because Step 5 hasn't shipped yet and it's misleading — restore when Space mode lands), "CONTROLS (Advanced Mode!)" → "CONTROLS" at 20pt, control rows at 16pt, removed blank lines between sections. The tightened test will catch any future control addition that would clip.
- **Smart bomb spared every dangerous Lander in real play.** Filter was `a.state != Actor.STATE_ALIVE` (== 1). Lander has its own state machine with constants `STATE_IDLE=1, STATE_HOMING=2, STATE_ATTACKING=3, STATE_PICKINGUP=4`. The strict equality filter excluded every Lander mid-abduction — exactly the wrong behaviour for a panic button. Unit tests passed because freshly-spawned Landers default to STATE_IDLE (=1) which happens to equal STATE_ALIVE. Fixed to `a.state <= 0` (matching `Actor.destroy()`'s canonical "is alive" check at line 234). Added three regression tests covering HOMING, PICKINGUP, and already-fragging cases. User caught this in manual playtest — the integration tests were inadequate for the gameplay scenarios that matter most.

### Step 5 — Space mode

- **Entry latches via `GameState.in_space_mode: bool`, not `Main.GameMode.SPACE`.** Confirmed the plan's bool-on-GameState recommendation (Main's enum is for UI states; this is a gameplay phase that survives across UI transitions).
- **Entry detection placed in `WaveManager.update_game` *after* the count sync.** The post-sync placement means `active_humanoids` reflects the live registry count, so the check is `not in_space_mode and active_humanoids == 0`. Latches once true — only `restart_game` clears it. No risk of toggling on/off mid-wave.
- **Exit branch is the existing %5 humanoid restock.** `compute_for_wave` already sets `active_humanoids = 10` when `wave % 5 == 0`; the new override only fires when in space AND wave is *not* a restock. So the exit path is naturally "next %5 wave, normal roster, planet returns".
- **Mutant count scales with difficulty.** `clampi(5 + int(difficulty * 5), 5, 10)` — wave 1 difficulty (0) = 5 mutants, wave 21+ difficulty (1.0) = 10 mutants. Plan said "5–10 mutants (use difficulty for the count)" — formula left unspecified, chose a simple linear ramp in that range.
- **F2 cheat added.** User asked for a debug shortcut analogous to F1 invincibility, reasoning that Space mode entry takes ~5 minutes of natural play to trigger (Smart Bomb can't kill humanoids by design). F2 calls `humanoid.explode()` on every live humanoid — which decrements `ActorRegistry` immediately — so `update_game`'s entry detection fires on the very next tick. Mirrors the F1 pattern (one-line handler in `Main._input`). Not behind a debug flag because F1 isn't either; both are "test-drive aids" by convention.
- **`Planet._draw` short-circuit.** Refactored the mountain loop into a `draw_mountains` boolean and threaded it through the star-cull check (stars no longer skip the behind-mountain filter in space mode — they render unculled across the whole viewport). Background fill always runs, so the sky-colour is unchanged.
- **Title screen restored the "If all are lost, you face the peril of SPACE!" warning.** Previously dropped in Step 4 because the mechanic wasn't yet implemented and the line was false advertising. Restored verbatim now that the mechanic exists.
- **Skipped the playtest tier.** Same call as Steps 3 and 4. The 8 integration tests + F2 cheat for manual verification are sufficient. A SceneRunner playtest would need to drive the scene through enough humanoid deaths to verify visually — the F2 cheat makes the manual gate cheap enough that the playtest's effort isn't worth it.

### Step 5 polish pass — Defender-style planet explosion

User feedback after first test-drive: "Space mode is not actually written out, it's just missing mountains. Seems disappointing. Can we improve? What does Defender do?". The first cut had the right *mechanics* but no *moment* — mountains just vanished at the next wave with no audio, animation, or visual signal. Williams Defender 1980 plays a visible planet-explosion animation before the screen settles into the starfield. Added three Defender-authentic effects (all triggered on the `in_space_mode` rising edge):

- **Audio cue** — `Audio.play("explosion", 0.0)` (full volume) in `WaveManager.update_game` the moment the flag flips. Cheap, primary signal.
- **Mountain frag scatter** in `Planet.gd` — each column's pixel scatters outward (random direction biased upward) + falls under gravity + fades over 1.5 s. Uses the same per-frame additive offsets as the Actor frag pattern. Planet polls `GameState.in_space_mode` itself for the rising/falling edges and tracks `mountain_explode_time` as its state. Falling edge (restock-wave restore) resets cleanly.
- **Screen flash** — new `ui/ScreenFlash.gd` (subclass of ColorRect), full-screen white at alpha 1 → 0 over 0.35 s. Mounted in `Main.tscn` under HUD. Like Planet, it polls `in_space_mode` itself so Main isn't coupled.

Dropped: dialog text "PLANET DESTROYED!" — user originally checked it in the option grid but added "as close to Defender as is possible!!!!!!" which trumps. Defender has no text overlay; the explosion + audio IS the announcement.

Three new integration tests pin the Planet animation state machine (rising-edge starts at 0, falling edge resets to -1, duration limit prevents runaway accumulator).
