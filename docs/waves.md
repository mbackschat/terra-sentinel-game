# Waves — Configuration, Survival, Testing

Everything about the wave (level) system: how a wave is configured, what spawns when, how to actually survive one, and how the codebase verifies the wave logic works. Companion to [`game-analysis.md`](game-analysis.md) §23 (WaveManager) and §24 (game-mode state machine).

## 1. What a Wave Is

A **wave** is one round of combat between two dialog screens. It begins when `Main` enters `GameMode.PLAYING` (either from the title or from a `WAVE_COMPLETE`/respawn transition), runs until one of two conditions ends it, and is wholly defined by:

- The **per-wave roster** — counters in `GameState.active_*` populated by `WaveManager.compute_for_wave(wave)`.
- The **difficulty scalar** — `GameState.difficulty ∈ [0, 1]`, derived from the wave number.
- The **warp queues** — `landers_to_warp` (remaining landers not yet spawned) and `baiter_timer` (ticks until the next Baiter).

A wave ends when **either**:

- All enemies dead AND `landers_to_warp == 0` AND player alive → `attack_wave_complete = true` → `DIALOG(WAVE_COMPLETE)` → next wave.
- Player dies → `player_killed = true`. If `lives > 0`, instant respawn (no dialog) into the *same* wave with the spawn queues intact. If `lives == 0` → `DIALOG(GAME_OVER)` → title.

Source: `world/WaveManager.gd` (152 lines) is the entire spec.

## 2. Per-Wave Configuration

`WaveManager.compute_for_wave(wave)` is a **static** pure mutator on `GameState`. It runs once at wave entry — every counter below is set from a single integer (the wave number) and one RNG-independent formula:

```gdscript
GameState.attack_wave        = wave
GameState.difficulty         = sqrt(min((wave - 1) / 20.0, 1.0))
if wave % 5 == 0:
    GameState.active_humanoids = 10            # replenish every 5th wave
GameState.active_landers     = 0               # populated via warp queue, see §3
# Roster lookup: DEFENDER_ROSTER[mini(wave-1, 3)] — see §2.1 for the full table.
GameState.landers_to_warp    = DEFENDER_ROSTER[idx][0]   # 15 / 20 / 20 / 20 (wave 1 / 2 / 3 / 4+)
GameState.active_mutants     = 0               # spawned dynamically by abducting landers
GameState.active_bombers     = DEFENDER_ROSTER[idx][1]   # 0  / 3  / 4  / 5
GameState.active_pods        = DEFENDER_ROSTER[idx][2]   # 0  / 1  / 3  / 4
GameState.active_swarmers    = 0               # spawned by killed pods
GameState.init_baiter_timer  = round(2400 - 1200 * difficulty)
GameState.baiter_timer       = init_baiter_timer
```

### 2.1 Concrete values per wave

| Wave | Difficulty | Landers (queue) | Bombers | Pods | Humanoids restocked? | Initial baiter timer (ticks) |
|---:|---:|---:|---:|---:|:---:|---:|
| 1   | 0.000 | 15 | 0 | 0 | yes (game start) | 2400 |
| 2   | 0.224 | 20 | 3 | 1 | — | 2131 |
| 3   | 0.316 | 20 | 4 | 3 | — | 2021 |
| 4   | 0.387 | 20 (cap) | 5 (cap) | 4 (cap) | — | 1936 |
| 5   | 0.447 | 20 | 5 | 4 | **yes** | 1864 |
| 6   | 0.500 | 20 | 5 | 4 | — | 1800 |
| 10  | 0.671 | 20 | 5 | 4 | **yes** | 1595 |
| 15  | 0.837 | 20 | 5 | 4 | **yes** | 1396 |
| 20  | 0.975 | 20 | 5 | 4 | **yes** | 1230 |
| 21+ | 1.000 (cap) | 20 | 5 | 4 | — | 1200 (cap) |

These values come from `WaveManager.DEFENDER_ROSTER` — a fixed lookup of `[15,0,0]`, `[20,3,1]`, `[20,4,3]`, `[20,5,4]` for waves 1, 2, 3, and 4+ respectively. Williams *Defender* 1980 uses the same shape: a gentle tutorial wave, two ramping waves, then a flat roster from wave 4 onward.

So the wave system has **two independent ramps**, each capping at a different point:

- **Roster** (landers / bombers / pods) flattens at **wave 4** at 20/5/4. From wave 4 onward the total count of each enemy type is fixed.
- **Difficulty** caps at wave 21 (`(21-1)/20 = 1.0`).

Between wave 4 and wave 21, the *number* of enemies stays the same — only **speed** (lander/mutant `i_velocity`), **fire rate** (`fire_max` interpolation, see §2.4), and **baiter frequency** (initial timer drops from 1936 to 1200) get worse. That's the design's escalation: you don't fight more enemies, just harder ones.

### 2.2 The difficulty curve

`difficulty = sqrt(min((wave - 1) / 20, 1.0))` — square-root because **the early waves should feel like real escalation, not a tutorial**. Square-root rises fast near zero (wave 1 → 2 jumps difficulty 0.00 → 0.22; that's an immediate threat increase) and tapers near 1.0 (wave 18 → 19 → 20 jumps 0.92 → 0.97 → 1.00; almost flat). Linear would give a 20-wave gradual yawn; squared would back-load the difficulty unfairly.

### 2.3 What difficulty actually scales

Three subsystems read `GameState.difficulty`:

- **Lander velocity** (`actors/lander/Lander.gd:27-29`): `i_velocity = v_easy.lerp(v_hard, difficulty)` where easy is `randf_range(0.5, 1)` per axis and hard is `randf_range(2, 3)`. A wave-1 lander moves at ~0.75 px/tick; a wave-21 lander at ~2.5.
- **Mutant velocity** (`actors/mutant/Mutant.gd:30-32`): same `lerp` pattern. Easy `(2-4, 1-2)`, hard `(3-5, 2-3)`.
- **Fire rate** (`Actor.set_fire_timer(easy, hard)`, `actors/Actor.gd:243`): `fire_max = (hard - easy) * difficulty + easy`. Used by Lander (`150, 50`), Mutant (`50, 10`), Baiter (`150, 15`). A wave-21 mutant fires every 10 ticks at minimum (~6× per second at 60 Hz physics) — punishing.
- **Initial baiter timer** (`2400 - 1200 * difficulty` ticks, capped at 1200 ticks ≈ 20 seconds at wave 21).

Bomber, Pod, Bullet, Bonus, Bomb, Swarmer, Humanoid **do not** read difficulty — their behaviour is identical at every wave. (Bomber `velocity.x` is rolled once at `_init` from a static `randf_range(1, 2)`.)

### 2.4 Things that *don't* change per wave

For clarity, here's what stays constant from wave 1 through wave 1,000,000:

- Player physics, including `direction * 10` max thrust velocity, `±4` pitch velocity, and the 0.99/0.025/0.2 lerp coefficients.
- Score values per kill (Lander=150, Mutant=150, Baiter=200, Bomber=250, Pod=1000, Swarmer=150, Bullet=75, humanoid rescue=500).
- Free life every 10,000 points (`Player.add_points`).
- Starting lives = 3.
- Lander warp **batch size** (5) and **cooldown** (600 ticks between batches when landers are still alive).
- Bomber bomb-drop window (`|player.y - self.y| < 32`) and burst size (1–4 bombs, 10–30 ticks apart).
- Pod-to-swarmer multiplier (8 swarmers per killed pod, always).
- Bullet speed (4 px/tick) and timeout (300 ticks).

## 3. Spawn Behaviour at Runtime

`compute_for_wave` populates the counters; the actual spawning is two separate paths.

### 3.1 Wave-entry roster (in `WaveManager.restart_game`)

Called when entering a wave from `start_new_game` or after a dialog expires. After it clears any leftover non-player children and resets the registry, it spawns the roster directly:

- `active_humanoids` Humanoid instances — each at `(randf() * PLANET_WIDTH, mountain_y(x))` on the surface.
- `active_landers` Lander instances — note this is **always 0** for any wave because `compute_for_wave` zeroes it; landers come from the warp queue (§3.2).
- `active_mutants` Mutant instances — also normally 0, since they only spawn when a Lander completes an abduction. If you bypass and force `active_mutants > 0` (test setup), each spawns at a `World.random_position()`.
- `active_bombers` Bomber instances — random position in the upper half of the planet.
- `active_pods` Pod instances — random position in the upper 75% of the planet.
- `active_swarmers` Swarmer instances — normally 0, since they only spawn from killed Pods.

The player is preserved across the cleanup; its position is reset to `(PLANET_WIDTH / 2, VIEW_HEIGHT / 2)` and `state = STATE_ALIVE`.

### 3.2 The lander warp queue

`WaveManager.warp_landers(actors_root)` runs every physics tick during PLAYING. The cadence:

1. If `landers_to_warp <= 0` → return (queue empty).
2. Decrement `lander_warp_timer`.
3. **Gate**: if `active_landers > 0 AND lander_warp_timer > 0` → return (still landers alive AND cooldown unfinished).
4. Otherwise reset `lander_warp_timer = 600` and spawn `min(landers_to_warp, 5)` new Landers; decrement the queue.

The gate is the heart of the "wave keeps refilling" feel. As long as you kill landers fast enough that none remain alive, the gate fails its `active_landers > 0` check and the next batch arrives immediately. If even one lander survives, the next batch waits up to 600 ticks (10 seconds at 60 Hz). So:

- **Wave 1**: 15 landers, spawning 5 immediately (since `active_landers == 0`), then 5 every ~10s until they're all out, possibly faster if you kill the previous batch first.
- **Wave 2+**: 20 landers (Defender's flat queue size). Same cadence.

### 3.3 The baiter warp queue

`WaveManager.warp_baiter(actors_root)` runs every tick during PLAYING.

1. Decrement `baiter_timer`.
2. If `baiter_timer > 0` → return.
3. Else: spawn **one** Baiter; `init_baiter_timer = init_baiter_timer / 2 + randi() % 300`; `baiter_timer = init_baiter_timer`.

Each Baiter spawn **halves the next interval** (plus a `[0, 300]` ticks of random jitter). So:

| Baiter # | Initial interval (wave 1) | After halving (worst case) | After jitter [0, 300] |
|---:|---:|---:|---:|
| 1 | 2400 | — | first spawn at ~2400 ticks ≈ 40 s |
| 2 | 2400 → 1200 | 1200 | next at ~1200–1500 ticks ≈ 20–25 s |
| 3 | 1200 → 600 | 600 | next at ~600–900 ticks ≈ 10–15 s |
| 4 | 600 → 300 | 300 | next at ~300–600 ticks ≈ 5–10 s |
| 5 | 300 → 150 | 150 | next at ~150–450 ticks ≈ 2.5–7.5 s |
| 6 | 150 → 75 | 75 | next at ~75–375 ticks ≈ 1.3–6.3 s |
| 7+ | converges to ~300 ticks (jitter dominates) | | |

So the system converges to a steady-state Baiter spawn every ~5 seconds **regardless of difficulty** — but at high difficulty the initial timer is smaller, so it reaches steady state faster. Baiters are the pressure mechanic against camping: clear all enemies fast or die.

### 3.4 Mutant and Swarmer — dynamic-only spawns

These two types are **never spawned at wave start in normal play**. They come from elsewhere:

- **Mutant** — spawned by `Lander` when its `STATE_PICKINGUP` reaches `y <= 0`. One mutant per successful abduction; the lander itself explodes after spawning.
- **Swarmer** — `Pod.on_killed` spawns 8 at the pod's position before the base class explodes. So your kill count of "swarmers per wave" is `8 × pods_killed`.

Both consequences create the meta-game pressure: a single missed lander mid-abduction becomes a permanent mutant for the rest of the wave; a single greedy pod kill produces eight wraparound enemies.

## 4. Wave-Complete and Player-Killed Logic

`WaveManager.update_game(actors_root)` runs every tick during PLAYING. After the warp calls, it:

1. **Early-return if either phase flag is set** (`player_killed || attack_wave_complete`). Once a flag is up, the dialog phase takes over.
2. Resync the `active_*` counts from `ActorRegistry.count(type)`.
3. Compute `active_enemies = landers + mutants + bombers + pods + swarmers` (humanoids are NOT in the count — losing all humanoids does not end the wave).
4. If `player.state == STATE_DEAD` (not just FRAGGING) → `player_killed = true`.
5. If player alive AND `active_enemies + landers_to_warp == 0` → `attack_wave_complete = true`.

The `STATE_FRAGGING` check on step 4 is what gives the player explosion its full visible playback before the dialog fires — the flag stays false during the 1-second frag scatter.

## 5. How to Survive

The wave system has three failure modes the player has to actively defend against. In rough priority order:

### 5.1 Stop landers before they reach the top

A successful abduction (lander reaches `y <= 0` with a picked-up humanoid) spawns a **permanent Mutant** for the rest of the wave. Mutants are the fastest, most aggressive enemy and the only one without `FLAG_WRAP_Y` (they clamp instead, so they stay in the playfield). A wave starting at 0 mutants but ending at 8 mutants is a losing wave.

Lander abduction has four states: IDLE (drifting) → HOMING (locked on a humanoid) → ATTACKING (descending) → PICKINGUP (carrying upward). Killing the lander in any state cleanly releases the humanoid:

- IDLE/HOMING → no consequence beyond +150 points.
- ATTACKING → humanoid returns to IDLE on the ground.
- PICKINGUP → humanoid switches to STATE_FALLING, gravity-falls back to the surface.

**Catch a falling humanoid mid-air**: fly into it during STATE_FALLING and the humanoid latches onto your ship (STATE_RESCUED). The collision spawns a Bonus actor that immediately awards **500 points** — the highest per-event score in the game next to a Pod kill. The humanoid is then carried back to the surface when you descend, releasing on landing for another Bonus.

So the killing-with-humanoid-mid-air combo is worth: 150 (lander) + 500 (mid-air rescue) + 500 (safe return) = **1150 points + a recovered humanoid**. Better than even killing a Pod (1000 points, 8 swarmers).

### 5.2 Watch your altitude when bombers are around

Bombers patrol horizontally and gradually match the player's Y. When their `|dy| < 32`, they queue a 1–4 bomb burst at 10–30 tick intervals. Bombs are stationary, self-destruct after 300 ticks (~5s), and kill on contact. The trap: if you sit at a fixed altitude, a bomber will descend, drop, and ascend through your line — the bombs stay where they're dropped. **Vary your altitude** when you see a bomber on the minimap; the `velocity.y += 0.01` adjustment is slow, so a sharp pitch change resets the bomber's queue.

### 5.3 Don't camp — Baiters arrive faster the longer you stall

The Baiter timer halves on every spawn. If you take 60 seconds to clear a wave, you'll face one Baiter; if you take 5 minutes you'll face ~10+, all coming at intervals that shrink toward 5 seconds apart. Baiters have target-leading velocity (`velocity.x += player.velocity.x`) and recompute their heading every 60–120 ticks — they will run you down if you're holding position.

The cure is offensive momentum: clear visible landers and bombers continuously, don't wait for the warp queue to empty before attacking the next batch.

### 5.4 The Pod kill is a trap, but a winnable one

A Pod is worth **1000 points** — the most expensive single kill — but spawns **8 Swarmers** at its position on death. Swarmers have `FLAG_WRAP_Y` (they bounce around the playfield) and randomised velocities, so the explosion-cloud spreads. Each swarmer is +150 points: kill all 8 and the Pod nets you `1000 + 8*150 = 2200` points.

Strategy: kill a Pod only when you have room to immediately follow up on the swarmer cloud. Killing one at low altitude near a lander cluster is a death sentence — the swarmers will mix with the lander column and you'll lose target identification. **The cleanest Pod kill is a Smart Bomb fired into a fresh Pod** — it eats the Pod plus all 8 Swarmers in one tick (worth the full 2200 points) without ever spreading the swarmer cloud.

### 5.5 Free life *and* free Smart Bomb every 10,000 points

`Player.add_points` grants `+1 life` AND `+1 Smart Bomb` on every 10,000-point band crossed (matching Williams Defender 1980). Three implications:

- **Score-grinding is survival-grinding twice over.** A high-scoring wave (3 humanoid rescues + a pod cleanup) can add a life *and* a panic-bomb.
- A bad-luck death isn't terminal as long as you've been earning points consistently.
- After ~10 minutes of competent play, you're effectively immortal in terms of lives — the game ends to *enemy density*, not to lives — and Smart Bombs stack so the late-game also gets easier to clear.

### 5.6 The five-wave humanoid restock — and the Space-mode consequence

Every fifth wave (5, 10, 15, 20…), `active_humanoids` is reset to 10. So if waves 1–4 burn 5 humanoids, you're back to a full ten at wave 5. This forgives streaks of losses, but **the restock doesn't fire on partial wave-5 success** — humanoids that survive into wave 5 are simply joined by new ones (the counter is set, not added).

**Losing all 10 humanoids is no longer free.** When the count hits zero (whether by Lander abduction at the top of the playfield, or by humanoids exploding in flight) the game enters Williams Defender 1980's **"Space" mode**: the planet explodes, the next wave plays out on a starfield-only background with a Mutants-only roster (no Landers, Bombers, or Pods to harvest for points), and the planet only returns at the next %5 restock wave. Surviving Space mode rewards a fresh ten humanoids. So the optimal play is still to *lose* humanoids in waves 1–4 if it means killing the Lander cleanly — but **don't lose all ten**, because Space mode is harder than a normal wave and you give up the score-grinding from non-Mutant kills until the planet returns.

## 6. How to Test the Wave System

Three test files own the wave system's coverage. They sit at the three tiers `runtests.sh` walks:

```
tests/unit/test_wave_progression.gd       — Tier 1: pure compute_for_wave math
tests/integration/test_wave_manager.gd    — Tier 2: warp_landers, warp_baiter, update_game flag transitions
tests/playtest/playtest_wave_lifecycle.gd — Tier 4: full Main.tscn → dialog → next wave
```

### 6.1 `tests/unit/test_wave_progression.gd` — the difficulty math

15 tests, all calling `WaveManager.compute_for_wave(N)` and asserting on `GameState` fields. No scene tree. **Use this tier when you change the difficulty formula or the per-wave roster lookup.** It's the cheapest test to write — five lines per case. Coverage:

| Test | Asserts |
|---|---|
| `test_wave_1_difficulty_zero` | wave 1 → 0.0 |
| `test_wave_6_difficulty_is_sqrt_quarter` | wave 6 → 0.5 |
| `test_wave_21_difficulty_one` | wave 21 → 1.0 (saturation) |
| `test_wave_1_defender_roster` | wave 1 → 15 / 0 / 0 |
| `test_wave_2_defender_roster` | wave 2 → 20 / 3 / 1 |
| `test_wave_3_defender_roster` | wave 3 → 20 / 4 / 3 |
| `test_wave_4_through_n_defender_final` | wave 4, 5, 6, 10, 21 → 20 / 5 / 4 |
| `test_wave_5_replenishes_humanoids` | `%5 == 0` → 10 |
| `test_wave_3_does_not_replenish_humanoids` | preserves previous count |
| `test_active_mutants_starts_zero_each_wave` | mutants always 0 at wave entry |
| `test_active_swarmers_starts_zero_each_wave` | swarmers always 0 |
| `test_active_landers_starts_zero_each_wave` | landers come from warp queue |
| `test_wave_1_init_baiter_timer_is_2400` | difficulty=0 baseline |
| `test_wave_21_init_baiter_timer_is_1200` | difficulty=1 cap |
| `test_baiter_timer_matches_init_at_wave_start` | timer starts at init value |

Run:

```bash
./runtests.sh tests/unit/test_wave_progression.gd
```

Adding a new compute_for_wave assertion: just add a `func test_*()`. No `before_test()` needed beyond the existing `GameState.reset()` — it's pure math against the autoload.

### 6.2 `tests/integration/test_wave_manager.gd` — warp + flag logic

11 tests, instantiates a real `WaveManager` + `actors_root` + (where needed) a Player. Sets a flat synthetic mountain row (`World.mountains` filled with `400.0`) so spawned Humanoids don't crash on `mountain_y`. Asserts on side effects — actor counts in `ActorRegistry` and flag values in `GameState`.

Coverage groups:

| Group | Tests | What's verified |
|---|---|---|
| Lander warp | `does_nothing_when_zero_left`, `spawns_first_batch_immediately`, `caps_batch_at_5`, `smaller_batch_when_remaining_less_than_five`, `gates_when_active_landers_and_timer_positive`, `spawns_again_when_timer_expires` | Initial spawn bypass, batch size, queue depletion, the cooldown gate |
| Baiter warp | `ticks_timer_down`, `spawns_when_timer_hits_zero`, `halves_init_timer_on_spawn` | Timer countdown, single-spawn semantics, the halving + jitter formula |
| update_game flags | `attack_wave_complete_when_no_enemies_and_no_landers_to_warp`, `attack_wave_not_complete_with_enemies_alive`, `attack_wave_not_complete_with_landers_still_to_warp`, `player_killed_when_state_is_dead`, `player_killed_not_set_while_fragging`, `update_game_short_circuits_when_player_killed` | Both end-of-wave conditions, the fragging-doesn't-trigger-yet behaviour, the early-return short-circuit |

**Cleanup pattern to mimic** when adding tests here: WaveManager spawns Landers and Baiters into `actors_root`, and a Lander completing pickup spawns a Mutant as a *sibling* (not under `actors_root`). The orphan-cleaning `after_test` walks `self.get_children()` looking for spawned siblings:

```gdscript
func after_test() -> void:
    for child in get_children():
        if child is Mutant or child is Bonus:
            remove_child(child)
            child.free()
```

If your new test causes Lazer or Bullet spawning, extend the type list. GdUnit4 will flag orphans as "ERROR: leaked instance" otherwise.

Run:

```bash
./runtests.sh tests/integration/test_wave_manager.gd
```

### 6.3 `tests/playtest/playtest_wave_lifecycle.gd` — full-scene end-to-end

4 tests, each loads `Main.tscn` via `scene_runner` and drives the entire scene as the player would. Asserts on `Main.mode`, `Main.dialog_kind`, `DialogOverlay.visible`, the dialog text, and post-transition `GameState` values.

| Test | Strategy |
|---|---|
| `test_wave_complete_when_all_enemies_dead_and_no_landers_to_warp` | Fast-forward: `PlaytestHelper.clear_all_enemies` zeroes `landers_to_warp` and frees all enemies. Wait for `Main.mode == DIALOG`. Assert dialog kind, visibility, and text contains "WAVE 1 COMPLETE" |
| `test_dialog_fades_in_over_its_lifetime` | After entering dialog, sample `background.color.a` early and late; assert later > earlier. Doesn't assert exact midpoint — `simulate_frames` is non-1:1 with physics ticks in headless |
| `test_wave_2_starts_after_dialog_expires` | Wait for `mode → DIALOG → PLAYING`. Assert `attack_wave == 2`, queue depth is in expected range, 10 humanoids spawned, 1 pod (per `compute_for_wave(2)`) |
| `test_difficulty_ramps_with_wave_number` | Directly invokes `compute_for_wave(6)` / `(21)` after loading the scene; cheap parity check that the runtime math matches the unit-tested math |

Each test calls `PlaytestHelper.take_screenshot(viewport, name)` at a key state — the screenshots land at `user://playtest_screenshots/<name>.png` when run windowed (`./runtests.sh --windowed`). In headless they're silent no-ops.

Key playtest helpers worth knowing:

- `PlaytestHelper.start_game(runner)` — drives past the title via `Input.action_press("start_game")` + frames. Returns the `Main` scene root.
- `PlaytestHelper.clear_all_enemies(actors_root)` — zeroes `landers_to_warp`, destroys+frees every non-Player non-Humanoid actor. Faster than killing them one at a time.
- `PlaytestHelper.wait_for(runner, predicate, timeout_frames=3000)` — polls a closure every 8 simulated frames. The timeout accounts for the headless 0.4× physics-to-render ratio.
- `PlaytestHelper.count_actors(type)` — reads `ActorRegistry.count`, NOT the scene tree (counts FRAGGING actors as dead, which is what you usually want).

Run:

```bash
./runtests.sh tests/playtest/playtest_wave_lifecycle.gd
./runtests.sh --windowed tests/playtest/playtest_wave_lifecycle.gd   # opens window for screenshots
```

### 6.4 Adjacent coverage (per-enemy playtests)

The wave system's *content* — what spawning a Bomber/Pod/Baiter actually does — is covered by the per-enemy playtest files:

- `tests/playtest/playtest_enemy_baiter.gd` — Baiter velocity recompute on timer + target-leading.
- `tests/playtest/playtest_enemy_bomber.gd` — Bomber altitude pursuit + bomb-drop burst (`|dy| < 32`).
- `tests/playtest/playtest_enemy_bullet.gd` — Bullet aim + target-leading.
- `tests/playtest/playtest_enemy_pod_swarmer.gd` — Pod → 8 Swarmers on kill.

And the per-actor integration tests under `tests/integration/test_*.gd`:

- `test_lander_fsm.gd` — all four lander state transitions + the abduction → mutant spawn chain.
- `test_humanoid_fsm.gd` — the 5-state humanoid FSM including rescue and fall.
- `test_mutant.gd` — pursuit AI + the anti-cheese Y inversion.
- `test_bomber_bomb.gd`, `test_bullet.gd`, `test_baiter.gd`, `test_pod_swarmer.gd` — individual actor logic.

These run as Tier 2 (no scene-tree loading) — faster than playtests but more brittle to refactor.

### 6.5 What's NOT covered (known gaps)

The current suite doesn't yet verify:

- **The lander warp-cooldown countdown across actual ticks** (only the per-call gate behaviour). A long-running playtest that watches `lander_warp_timer` drop from 600 → 0 while landers are alive would be ~1500 simulate_frames; doable but no test exists.
- **Baiter steady-state interval convergence**. The single-spawn halving is tested; the run-to-completion "by spawn 10 the interval is ~300 ticks" is not.
- **End-to-end wave 5 humanoid restock at the playtest tier**. Unit tests assert the count gets set; no test fast-forwards through 5 dialog cycles to verify the actual spawn.
- **Game-over after losing all lives**. `playtest_player_death.gd` covers single-life death; the lives-cascade (kill, respawn, kill, respawn, kill → game over) is not E2E tested.
- **The `update_game` short-circuit during dialog**. `test_update_game_short_circuits_when_player_killed` covers the pre-flag case; there's no integration test for "WaveManager continues to warp baiters during the dialog fade" (which is intentional behaviour — see `Main._physics_process` DIALOG branch).

These are the natural places to add tests when wave behaviour changes.

### 6.6 Adding a new wave-system test — recipe

1. **Logic-only change?** Add to `tests/unit/test_wave_progression.gd`. Use `WaveManager.compute_for_wave(N)` + `assert_*` on `GameState`. Cheapest path.
2. **Warp behaviour / flag transition?** Add to `tests/integration/test_wave_manager.gd`. Wire up the WaveManager + actors_root + a fake player following the `_spawn_player()` helper pattern; remember the orphan-cleanup `after_test`.
3. **Cross-actor interaction or dialog transition?** Add to `tests/playtest/playtest_wave_lifecycle.gd`. Load `Main.tscn`, use `PlaytestHelper.start_game()` to get past the title, set `player.invincible = true` to avoid stray kills, use `clear_all_enemies` to fast-forward, and `wait_for` to await the state transition. Always take a screenshot at the assertion point so the next person to break this test has something to compare against.

After introducing any new `class_name`, run `godot --headless --import` before `./runtests.sh` — GdUnit4 caches `class_name`s and will report "Identifier X not declared" until the cache catches up.

## 7. Quick Reference

```
WAVE LIFECYCLE
  Main.GameMode = TITLE → PLAYING ⇄ DIALOG → (loop) | (GAME_OVER) → TITLE
  Within PLAYING: WaveManager.update_game(actors_root) every physics tick
                  ├── warp_baiter  ── decrements baiter_timer; spawns on 0
                  ├── warp_landers ── spawns batches of 5 (cooldown 600 ticks)
                  └── sync counts → check end conditions

WAVE-COMPLETE PREDICATE  (active_enemies + landers_to_warp == 0) AND player.state >= 0
PLAYER-KILLED PREDICATE  player.state == STATE_DEAD   (not FRAGGING — explosion plays out)

PER-WAVE FORMULA
  difficulty       = sqrt(min((wave-1)/20, 1))
  DEFENDER_ROSTER  = [[15,0,0],[20,3,1],[20,4,3],[20,5,4]]   # waves 1, 2, 3, 4+
  (landers_to_warp, active_bombers, active_pods) = DEFENDER_ROSTER[mini(wave-1, 3)]
  init_baiter_timer= round(2400 - 1200*difficulty)
  active_humanoids = 10 if wave % 5 == 0 else (unchanged)

SCORE TABLE (per kill, awarded on collision/rescue) — Defender 1980 values
  Lander  150     Bullet  75     Humanoid rescue (mid-air + safe-return)  500 + 500
  Mutant  150     Pod    1000    Free life every 10,000 points
  Baiter  200     Swarmer 150
  Bomber  250

PLAYER TOOLS
  Hyperspace (H / gamepad Y)   Random teleport + 60-tick invuln. Random reentry — may rematerialise inside an enemy.
  Smart Bomb (S / gamepad LB)  Destroys all in-view non-humanoid enemies; awards points per kill. Start with 3, +1 per 10k band.

THREAT PRIORITY (don't ignore in roughly this order)
  1. Landers in HOMING/ATTACKING/PICKINGUP   (turn → permanent mutants)
  2. Bombers within 32 px of your altitude   (queue stationary 5-second kill zones)
  3. Baiter arrivals after ~30+ seconds in wave (recompute target-led velocity every 60-120 ticks)
  4. Mutants (fast, dodge, fire fast at high difficulty)
  5. Pods (only if you have airspace to clear the 8 swarmers immediately)
  6. Random bullets (target-led, 4 px/tick, but predictable arc once fired)

TEST FILES
  tests/unit/test_wave_progression.gd          15 cases — compute_for_wave math
  tests/integration/test_wave_manager.gd       11 cases — warp + flag transitions
  tests/playtest/playtest_wave_lifecycle.gd     4 cases — full Main.tscn end-to-end

RUN
  ./runtests.sh tests/unit/test_wave_progression.gd
  ./runtests.sh tests/integration/test_wave_manager.gd
  ./runtests.sh tests/playtest/playtest_wave_lifecycle.gd
  ./runtests.sh --windowed tests/playtest/                  # for screenshots
```

## 8. Relationship to Williams *Defender* (1980) — the model, and the roadmap

Williams *Defender* (1980) is the arcade model for both the upstream Monkey 2 sample and this port. (The project's name comes from the upstream sample, which called itself "Stargate" but implemented Defender mechanics — see the heritage notes in `README.md` and `game-analysis.md` §1a.) This section enumerates how the port deviates from Defender specifically, then proposes a ROI-ordered roadmap for a "match-Defender-more-faithfully" iteration.

### 8.1 Per-wave roster — Defender's shape, now matched by the port

The port now uses Defender's exact lookup (`WaveManager.DEFENDER_ROSTER`, §2.1). Historically it used a smooth formula that overshot Defender at every wave; that's been recalibrated as part of the §8.6 fidelity roadmap.

| Wave | Defender 1980 (Landers / Bombers / Pods) | Port (Landers / Bombers / Pods) | Δ |
|---:|---:|---:|---|
| 1 | **15** / 0 / 0 | **15** / 0 / 0 | match |
| 2 | 20 / 3 / 1 | 20 / 3 / 1 | match |
| 3 | 20 / 4 / 3 | 20 / 4 / 3 | match |
| 4 | **20 / 5 / 4 (Defender's final)** | 20 / 5 / 4 | match |
| 5 | 20 / 5 / 4 | 20 / 5 / 4 | match |
| 6+ | 20 / 5 / 4 | 20 / 5 / 4 | match |

**Defender flattens at wave 4** and the port now does the same. Escalation from wave 5 onward comes from `sqrt((wave-1)/20)` velocity/fire-rate scaling that saturates at wave 21, not from larger rosters. (Defender uses undocumented internal speed/aggression scaling for the same effect.)

For the historical pre-recalibration formulas (`mini(wave*5+15, 30)`, `clampi((wave-2)*3, 0, 9)`, `clampi(wave-1, 0, 5)`) see the §8.6 step 1 entry below and the commit history of `world/WaveManager.gd`.

### 8.2 Player tools — Defender's two panic mechanics

Both of Defender's panic mechanics are now in the port. Together they constitute Defender's full control-panel parity (§8.6 steps 3 and 4 shipped).

**Smart Bomb** ✅ (`S` key or gamepad LB / L1). Player starts with **3**; one extra is awarded every 10,000 points alongside the extra life. Pressing the smart-bomb button destroys every in-view non-humanoid enemy (Landers, Mutants, Baiters, Bombers, Bombs, Pods, Swarmers, Bullets) and awards points per kill; humanoids and off-screen enemies survive. A Smart Bomb that catches a fresh Pod scores 1000 + 8 × 150 = 2200 (the highest single-press score in the game; the source's "1150–2050" range assumed Defender's 7 swarmers, the port spawns 8). Implemented in `Player.fire_smart_bomb()`; the HUD widget `ui/SmartBombIcons.gd` renders one icon per remaining bomb below the lives row.

**Hyperspace** ✅ (`H` key or gamepad Y / Triangle). Asteroids-style emergency teleport: ship reappears at a **random** (possibly unsafe) position. A 60-tick (~1 s) invuln window covers the reentry, but during that time the rest of the game keeps running — abductions continue, baiters may spawn, your own shots keep moving. Used as a last-ditch escape when the screen is unrecoverable; players accept the random-reentry risk to escape certain death. Implemented in `Player.hyperspace()`; the invuln window is held in `Player.hyperspace_invuln_ticks`, separate from the F1 debug `invincible` flag so neither clobbers the other.

### 8.3 Wave mechanics that Defender has and the port lacks

**Planet-destroyed → "Space" mode** ✅ (shipped in §8.6 step 5). When all 10 humanoids are abducted (or killed by landers reaching the top with a humanoid in tow), the planet **explodes** and the next wave plays out on a starfield-only background with a Mutants-only roster (no Landers, Bombers, or Pods). Surviving the Space wave restores the planet at the next %5 restock wave.

This is the *consequence mechanic* that gives Defender's humanoid defence its weight. Implementation: `GameState.in_space_mode` flips on in `WaveManager.update_game` when the humanoid count hits zero; `WaveManager.restart_game` then suppresses the normal roster and spawns 5–10 mutants (count scales with `difficulty`); `Planet._draw` early-returns the mountain pass and lets the starfield render unculled. A debug cheat (`F2`) explodes every live humanoid so the entry can be tested without playing through a full failed run.

### 8.4 Scoring deviations from Defender 1980

| Enemy | Defender | Port | Δ |
|---|---:|---:|---|
| Lander | 150 | 150 | match |
| Mutant | 150 | 150 | match |
| Baiter | 200 | 200 | match |
| Bomber | 250 | 250 | match |
| Pod | 1000 | 1000 | match |
| Swarmer | 150 | 150 | match |
| Save humanoid (catch in air) | 500 | 500 | match |
| Deposit humanoid (land safely) | 500 | 500 | match |
| Pod destroyed by smart bomb (+swarmers) | 1150 – 2050 | 2200 (1000 + 8 × 150) | port +150 vs source range (8 swarmers instead of 7) |

Mutant and Swarmer flipped from 200 / 100 to Defender's 150 / 150 in §8.6 step 2 (the upstream Monkey 2 sample likely chose round numbers without referencing the original). The Pod-and-swarmer-via-smart-bomb arithmetic now resolves because §8.6 step 4 shipped Smart Bomb — but lands slightly higher than the Defender range because the port spawns 8 swarmers per pod, not 7 (preserved from the Monkey 2 source per `pod.monkey2:18-19`).

### 8.5 What the port DOES match from Defender 1980

Important to call out, because a "deviations" framing makes it sound like nothing matches — actually most things do:

- **Humanoid restock cadence**: every 5 waves (waves 5, 10, 15…). Exact match. (This is what the 1981 *Stargate* shifted to "waves 6, 11, 16"; the port stayed on Defender's cadence.)
- **Humanoid scoring**: flat 500 catch + 500 deposit. Exact match. (The tiered 500/1000/1500/2000 carry-scaling is a *Stargate-1981* addition that the port correctly does NOT have.)
- **Mutant-conversion mechanic**: Lander reaches top with a humanoid → spawns a Mutant. Exact match.
- **Lander/Baiter/Bomber/Pod scoring**: all match Defender exactly.
- **Baiter as a pressure mechanic**: timer-triggered spawn that arrives faster the longer the wave runs. Defender doesn't publish its exact formula, but the *behaviour* matches.
- **Pod-releases-swarmers-on-death**: matches the mechanic (port's count is 8 vs Defender's up-to-7 — close enough that the design intent is preserved).
- **+1 life every 10,000 points** *and* **+1 Smart Bomb on the same threshold**: both halves now match Defender, since §8.6 step 4 added the Smart Bomb mechanism. Both are granted from the same `bands_before` check in `Player.add_points`.

So the port is **mechanically faithful** to Defender's *core combat loop* (player tools aside) — the deviations are in roster shape, panic tools, and the consequence-of-humanoid-loss mechanic.

### 8.6 Defender-fidelity roadmap (5 steps, ROI-ordered)

If "match Defender 1980 more faithfully" is the next iteration goal:

**Step 1 — Recalibrate `compute_for_wave` to Defender's lookup table.** ✅ Shipped. Replace the formulas with literal tuples for waves 1–4, then flatten:

```gdscript
const DEFENDER_ROSTER: Array = [
    # (landers, bombers, pods)
    [15, 0, 0],    # wave 1
    [20, 3, 1],    # wave 2
    [20, 4, 3],    # wave 3
    [20, 5, 4],    # wave 4+
]

static func compute_for_wave(wave: int) -> void:
    var idx: int = mini(wave - 1, DEFENDER_ROSTER.size() - 1)
    var roster: Array = DEFENDER_ROSTER[idx]
    GameState.landers_to_warp = roster[0]
    GameState.active_bombers = roster[1]
    GameState.active_pods = roster[2]
    # difficulty curve still applies for velocity/fire-rate scaling
    GameState.difficulty = sqrt(min((wave - 1) / 20.0, 1.0))
    # ... rest unchanged (humanoid restock, baiter timer)
```

~10 lines of GDScript. Extend `tests/unit/test_wave_progression.gd` with cases for the new lookup. **Effort: 1–2 hours.** Risk: low — pure formula swap, tests catch regressions.

**Step 2 — Fix the Mutant and Swarmer point values.** ✅ Shipped. Trivial — change `ActorRegistry.actor_points[TYPE_MUTANT]` from 200 to 150, and `[TYPE_SWARMER]` from 100 to 150, in `main/Main.gd::_install_actor_points`. Update `waves.md` quick-reference table. **Effort: 15 minutes.** Risk: zero.

**Step 3 — Implement Hyperspace.** ✅ Shipped. Simplest panic mechanic to add:

- New input action `hyperspace` (suggest H key + gamepad Y button); multi-bind per CLAUDE.md convention.
- New method `Player.hyperspace()`: randomise `position` within the playfield, set a brief (~60-tick) invulnerability window (reuse the `invincible` flag), play a sound.
- Rising-edge polling in `Player.on_update` — same pattern as `fire_held` / `reverse_held`.
- Test: `tests/integration/test_player.gd` — `assert_vector(p.position).is_not_equal(start_pos)` after hyperspace call.

**Effort: half a day.** Risk: low. ~30 lines plus a test.

**Step 4 — Implement Smart Bomb.** ✅ Shipped. Bigger lift, but contained:

- New counter `Player.smart_bombs` starting at 3 (or `GameState.smart_bombs` if you want them to persist across deaths within a wave — Defender's behaviour is that they do).
- New input action `smart_bomb`.
- New method `Player.fire_smart_bomb()`: iterates `tree.get_nodes_in_group(&"actors")`, calls `actor.on_killed()` on every non-Player non-Humanoid actor in view. Award points per kill (using the existing actor_points table). Decrement the counter.
- Grant +1 smart bomb on each 10,000-point band crossing in `Player.add_points` (alongside the existing +1 life — the bands-before check already exists, so add one more side effect).
- New HUD widget showing smart-bomb count alongside lives (parallel to `LivesIcons.gd`).
- Tests: smart bomb destroys all in-view enemies, awards correct points, doesn't kill humanoids, decrements counter, restocks at 10k crossing.

**Effort: 1–2 days.** Risk: medium — touches HUD, scoring, and the kill loop. New screen real estate needed; consider where the counter renders.

**Step 5 — Implement Planet-Destroyed "Space" mode.** ✅ Shipped. Largest mechanical addition. Required pieces:

- New `Main.GameMode.SPACE` state, entered when `GameState.active_humanoids == 0` AND there are no humanoids in-flight (FALLING / PICKED_UP / RESCUED states zero too).
- A modified per-tick check in `WaveManager.update_game` — when `mode == SPACE`, suppress humanoid spawning and the lander warp queue; spawn a fixed mutant roster (Defender spawns roughly 5–10 mutants in Space mode, increasing over time).
- `Planet._draw` short-circuits when `mode == SPACE` — no mountains drawn (only the starfield).
- Wave-complete condition while in SPACE: all mutants dead. On completion → `mode = PLAYING`, restore 10 humanoids to mountain positions, next wave.
- Tests: at the integration tier verify the SPACE entry condition; at the playtest tier verify mountain rendering vanishes and that surviving SPACE restores humanoids.

**Effort: 2–3 days.** Risk: high. Touches the top-level state machine, the renderer, and the wave manager. Most disruptive change of the five — schedule it last and behind a feature flag if you ship it before fully tested.

### 8.7 What's NOT on the roadmap

Anything from the 1981 *Stargate* sequel — Stargate teleport icon, Inviso, Yllabian Dogfight, Firebomber Showdown, the six extra enemy types, tiered humanoid carry scoring — is explicitly out of scope. Those are a separate, larger project (a "Stargate proper" iteration); don't bundle them with the Defender-fidelity work above.
