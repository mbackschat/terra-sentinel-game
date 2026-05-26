# TERRA SENTINEL — Player's Manual

> A Godot **Defender** clone. Originally named "Stargate" after the upstream Monkey 2 sample (Williams' 1981 sequel), renamed **Terra Sentinel** to avoid the trademark — but the gameplay is Williams *Defender* (1980): no teleport icon, no Inviso, no special boss waves. You pilot a ship across the surface of an alien planet, defending ten humanoids from waves of abducting Landers and the increasingly nasty company they keep.

**Play now**: [mbackschat.github.io/terra-sentinel-game](https://mbackschat.github.io/terra-sentinel-game/) (no install — click the canvas to start audio, then press Space).

![Terra Sentinel title screen](docs/demo/title-info.png)

---

## Your mission

The planet wraps left-to-right like a cylinder — fly forward long enough and you'll loop around to where you started. Ten **humanoids** wander the mountainous surface. Aliens want them. Your job: **stop the aliens. Save the humanoids. Survive.**

Lose humanoids and they're gone until the next wave divisible by 5 (waves 5, 10, 15…), which restocks the planet back to ten. **Lose all ten and the planet explodes** — the next wave plays out on a starfield-only background against a Mutants-only roster (Williams Defender 1980's "Space" mode). The planet only returns at the next %5 restock wave, so a careless wipe is now an expensive mistake.

---

## Controls

You can play with either a keyboard or a gamepad (any standard Xbox/PlayStation/Switch-Pro layout). Bindings:

| Action | Keyboard | Gamepad |
|---|---|---|
| **Pitch up** | `A` | D-pad ↑ |
| **Pitch down** | `Z` | D-pad ↓ |
| **Thrust forward** | `.` (period) | A button / R1 |
| **Reverse direction** | `Alt`, `Shift`, or `X` | B button |
| **Fire lazer** | `/` (slash) | X button / L1 |
| **Hyperspace** | `H` | Y / Triangle |
| **Smart Bomb** | `S` | LB / L1 |
| **Start / Confirm** | `Space` | Start / A |
| **Pause** | `P` | Start |
| **Quit to title** (while paused) | `Q` | — |
| **Fullscreen** | `F` | Select / View / Share |

A few feel notes carried over from the 1981 cabinet:

- **Reverse is a one-shot.** Tap it — you can't hold it. To flip again, release and tap.
- **Fire is also one-shot.** No auto-fire; one press = one lazer.
- **Thrust has weight.** Velocity ramps in and out slowly. You'll coast.
- **Hyperspace is a panic button.** One press warps you to a random spot with about a second of invulnerability. The reentry point is *random* — you might rematerialise inside an enemy. Defender's hyperspace was the same; that risk is the price of escape.
- **Smart Bomb clears the screen.** You start with 3, gain one more on every 10,000-point band (the same threshold as the extra life). One press destroys every visible enemy and bullet, but humanoids and anything off-screen survive. Use it when the screen is already overrun — the Pod-and-Swarmer kill (1000 + 8 × 150 = 2200) is the highest single-press score in the game.
- **The ship anchors near the left edge** when facing right (or right edge when facing left). The world scrolls past you, not the other way around.
- **Fullscreen toggles cleanly on desktop and in the browser.** In the browser, `ESC` always exits (browser-enforced; we can't override). The game renders at a fixed 960×540 aspect ratio, so on widescreen displays you'll see black bars on the sides — that's correct, not a bug.

---

## The lazer

![Player firing a lazer mid-flight](docs/demo/gameplay-firing.png)

Your only weapon, and a very particular one: it's not a projectile, it's a **stretched beam** that fires across the entire screen in a single second. Leading edge moves at 16 pixels per frame; trailing edge follows at 70 % of that, giving the beam its signature elastic look. Anything the beam passes through dies.

What the lazer hits (per `lazer.monkey2:67`):

- Humanoids (don't shoot your own people — this kills them too)
- Landers, Mutants, Bombers, Baiters
- Pods (1000 points — but burst into 8 Swarmers)
- Swarmers

What it does **not** hit: Bullets (the lazer beam is short-lived; you generally dodge bullets, not shoot them). Bombs (stationary; flying into them kills you, but you can't shoot them). Other lazers.

---

## Hyperspace

Press **`H`** (or **Y / Triangle** on a gamepad) to **teleport** to a random position on the planet, with about a second of post-arrival invulnerability. It's a Williams Defender 1980 panic button: you give up control of your reentry point in exchange for an immediate escape.

How it actually works:

- Your ship instantly relocates to a random `(x, y)` in the playfield.
- Velocity zeroes — you can re-thrust immediately, but you start from a stop.
- A ~1-second (60-tick) invulnerability window covers the reentry. Collisions during the window still award points but don't kill you. This protects you from the "rematerialised on top of a bullet" worst case.
- The rest of the game keeps running during the window. Abductions continue, Baiters can still spawn, and your own lazers (if a beam was already in flight) keep moving.

When to use it: the screen is already lost — too many enemies, no clean dodge, a Pod-swarmer cloud you can't out-run. The random reentry might land you inside another enemy, but the invuln window usually covers that case too. It's risky; it's also usually better than dying.

---

## Smart Bomb

![Smart Bomb clearing the screen mid-frag](docs/demo/smart-bomb.gif)

Press **`S`** (or **LB / L1** on a gamepad) to **destroy every visible non-humanoid enemy on screen** in one tick, awarding their points to you. You start with **3** Smart Bombs; you gain one more every 10,000 points (the same threshold as the extra life).

What it kills: Landers, Mutants, Baiters, Bombers, Bombs, Pods, Swarmers, and any in-flight enemy Bullets in view.

What it spares: humanoids (it's a *screen* clear, not a *world* clear, and you wouldn't want to incinerate the people you're defending), and anything off-screen.

The biggest single-press score in the game is **Smart-Bombing a fresh Pod**: the Pod is worth 1000, and the 8 Swarmers it would normally spawn all die immediately at 150 each, for `1000 + 8 × 150 = 2200` points. A normal Pod kill leaves you scrambling to chase 8 scattering Swarmers; a Smart Bomb kill harvests every point at once.

Smart Bombs **persist** across wave transitions, player respawns, and lost lives. The only thing that resets them is starting a brand-new game (same rule as lives).

---

## Space mode — the planet-destroyed wave

![Planet exploding into a starfield](docs/demo/space-explosion.gif)

If **all 10 humanoids** are lost in a wave (whether by Landers reaching the top with them in tow, or by Lander explosions that don't quite get the humanoid back to the ground), the planet **explodes**. There's an audio boom, a brief screen flash, and the mountains fragment outward over about a second and a half.

After that:

- The current wave keeps running, but on a **starfield-only background** — no terrain. Stars are visible everywhere, including where the mountains used to be.
- When the wave completes, the **next wave is Mutants-only** (no Landers, Bombers, or Pods to harvest for points). It's harder than a normal wave because Mutants are the most aggressive enemy in the game.
- Space mode persists across every wave until the next wave whose number is divisible by 5 (the existing humanoid-restock cadence). At that wave, the **planet returns**, 10 fresh humanoids spawn, and normal play resumes.

This is the cost of carelessness. Losing humanoids in waves 1–4 is forgivable (the wave 5 restock cleans it up), but losing *all ten* before the restock costs you an entire wave of score-grinding opportunity.

---

---

## The enemies

Quick-reference summary first; visual identification gallery below.

| Sprite | Name | Behavior | Score |
|---|---|---|---|
| Green | **Lander** | Hunts the nearest humanoid; descends to grab it; ascends with it toward the top of the screen. If it reaches the top, the humanoid is converted into a Mutant. Fires bullets at you. | **150** |
| Dark green | **Mutant** | Spawned when a Lander succeeds with a humanoid. Aggressively chases your ship — tracks both axes. Fires fast. Has an anti-cheese rule: if you fly straight at it, it dodges vertically. | **150** |
| Pink | **Bomber** | Patrols horizontally, slowly matching your altitude. When you're within 32 pixels vertically and on-screen, drops 1–4 stationary bombs. | **250** |
| Orange-red | **Bomb** | Stationary, self-destructs after 5 seconds. Flying into one is fatal. | (no points) |
| Light magenta | **Pod** | Slow drifter in the upper half of the planet. **Don't shoot one unless you're ready** — killing it spawns 8 Swarmers in random directions. | **1000** |
| Orange | **Swarmer** | The Pod's payback. Random unit velocity, wraps top/bottom of the screen, never changes course. Always 8 at once. | **150 each** |
| Cyan | **Baiter** | Pressure-mechanic enemy. Spawns rarely but more often the longer a wave drags. Darts at you with 60–120-tick course corrections. Fires fast. | **200** |
| Red | **Bullet** | Enemy projectile. Aimed at where you *were* when fired, with a small lead. Self-destructs after 5 seconds. | **75** if you can shoot it (rare) |
| Magenta | **Humanoid** | Your charge. Wanders the surface harmlessly. Catch a falling one for **500** rescue points. | (rescue: 500) |

### Visual reference

The screen is small and the sprites are tiny — learning to recognize each type at a glance is the difference between dodging and dying. Here's what to look for.

**Lander** — the small green octopus shape; the bread-and-butter abductor. In this still it's descending toward a humanoid on the ground (the magenta dot at the bottom):

![Lander descending toward a humanoid](docs/demo/enemy-lander.png)

**Humanoid being abducted** — when a Lander succeeds, it ascends carrying its prey. If it reaches the top of the screen, the humanoid is converted into a Mutant — your worst-case scenario. Shoot the Lander mid-flight to free the human (and catch the falling body for a +500 rescue bonus):

![Lander mid-abduction, humanoid in tow](docs/demo/enemy-humanoid.png)

**Mutant** — darker green, more compact than a Lander, far more aggressive. Always chasing you:

![Mutant in pursuit](docs/demo/enemy-mutant.png)

**Bomber + Bomb** — the Bomber is the wide pink shape; the orange-red square below it is a freshly-dropped bomb. Bombs are stationary but lethal:

![Bomber with a dropped bomb below](docs/demo/enemy-bomber.png)

**Pod** — the magenta cross-shape drifting in the upper half. Worth 1000 points if you shoot it, but it bursts into 8 Swarmers — only fire if your reverse is sharp:

![Pod drifting in the upper half of the playfield](docs/demo/enemy-pod.png)

**Swarmers** — the orange scatter after a Pod kill. They fly off at random unit velocities and never change course, so dodging is mostly about reading their trajectories:

![Aftermath of a Pod kill — Swarmers scattered](docs/demo/enemy-swarmers.png)

A 3-second clip of the Pod → Swarmer payoff in motion:

![Pod kill releasing 8 Swarmers](docs/demo/pod-burst.gif)

**Baiter** — cyan, fast, late-wave pressure mechanic. Spawns rarely at first, more often the longer a wave drags:

![Baiter darting toward the player](docs/demo/enemy-baiter.png)

### Everything at once

The full enemy roster in a single wave — Landers, a Mutant, a Bomber, a Pod, a Baiter, plus humanoids on the ground:

![Multiple enemy types attacking simultaneously](docs/demo/enemies.gif)

---

## The flow of a wave

1. **Wave starts.** New roster spawns based on the wave number — see the table below.
2. **Landers spawn in batches of 5**, with a 10-second cooldown between batches (or sooner if all 5 die first). 15–30 Landers warp in per wave.
3. **Pods and Bombers** are on the playfield from the start of each wave.
4. **Baiters** appear on an escalating timer that halves each time one spawns.
5. **The wave ends** when every enemy is dead and no more Landers are waiting to warp.
6. **`ATTACK WAVE N COMPLETE`** dialog appears for ~3 seconds.
7. **Next wave** begins automatically. Humanoids are restored to 10 every 5th wave.

### Wave roster — matches Williams *Defender* (1980)

| Wave | Landers | Bombers | Pods | Difficulty |
|---|---|---|---|---|
| 1 | 15 | 0 | 0 | 0.00 (easy — tutorial wave) |
| 2 | 20 | 3 | 1 | 0.22 |
| 3 | 20 | 4 | 3 | 0.32 |
| 4+ | 20 | 5 | 4 | 0.39 and rising |
| 5 | 20 | 5 | 4 | 0.45 + humanoids refilled |
| 21 | 20 | 5 | 4 | 1.00 (cap) |

The roster flattens at wave 4 (Defender's lookup table). After that the roster is identical from wave to wave — the difficulty curve cranks up *velocity* and *fire rate* on the existing enemies until it saturates at wave 21.

If you lose every humanoid mid-wave, the next wave is a **Space mode** wave: Mutants only, no terrain. The planet returns at the next %5 restock wave. See "Lose humanoids…" above.

---

## Lives & game over

![Player ship exploding into 3×3 frag chunks](docs/demo/frag-explosion.png)

- **You start with 2 lives.** (Yes, two. This is a verbatim source quirk — Williams arcade machines were quarter-eaters.)
- **Every 10,000 points awards a bonus life**, no upper limit.
- **You die when** an enemy or bomb touches your ship. The frag scatter plays, you respawn at the center of the planet on the same wave with one fewer life.
- **Game over** when you die with 0 lives left. A `GAME OVER` dialog displays for ~3 seconds, then the title screen returns. Your score is added to the top-5 list if it qualifies.

---

## Scoring

| Action | Points |
|---|---|
| Shoot a Lander | 150 |
| Shoot a Mutant | 150 |
| Shoot a Swarmer | 150 |
| Shoot a Baiter | 200 |
| Shoot a Bomber | 250 |
| Shoot a Pod | 1000 (but pay attention — 8 Swarmers incoming) |
| Catch a falling Humanoid | 500 |
| Shoot a Bullet | 75 (rare) |

Extra life threshold: **every 10,000 points** — and a bonus Smart Bomb on the same threshold.

The full Pod-and-Swarmer payoff if you can sweep all 8: 1000 + 8 × 150 = **2200 points**. A Smart Bomb fired into a fresh Pod is the cleanest way to take all 9 in one press.

---

## High scores

![Title screen, high-score panel](docs/demo/title-highscores.png)

Top **5 scores** are persisted on your machine at `user://highscores.cfg`. On macOS this resolves to `~/Library/Application Support/Godot/app_userdata/Terra Sentinel/highscores.cfg`.

The title screen alternates every 5 seconds between the **TERRA SENTINEL info panel** (the controls table you saw on first launch) and the **HIGH SCORES table**. Press `Space` on either to start a new game.

To wipe the list: delete `highscores.cfg`.

---

## Tips from the cabinet

- **Don't shoot Pods unless your reverse is sharp.** Eight Swarmers chasing you with random velocity are surprisingly hard to kill.
- **Watch the minimap** — the top-of-screen scanner shows enemy positions across the whole planet. A green dot rising toward the top of the scanner is a Lander successfully abducting a humanoid.
- **Catch falling humanoids early.** A humanoid released from a dying Lander falls under gravity (`+0.01 px/tick²`). You can catch it mid-fall (`+500` points and the humanoid is rescued); if it hits the ground before you reach it, it walks home but you get nothing.
- **Reverse mid-thrust.** The ship keeps its forward momentum for a beat after you flip, then accelerates the new direction. Useful for U-turns at the edges of a Lander wave.
- **When in doubt, fire.** The lazer crosses the screen in ~1 second; the cooldown is the single rising-edge debounce. Mash slash to keep up sustained fire.

---

## Developer cheats

Two undocumented function keys for test-driving without grinding through a real run:

| Key | Effect |
|-----|--------|
| `F1` | **Toggle invincibility.** A small cyan `INVINCIBLE (F1)` label appears in the top-right HUD column when it's on. Collisions still award points; the player just doesn't die. Off by default. Independent of the Hyperspace invuln window — neither cheat can override or get overridden by the other. |
| `F2` | **Explode every live humanoid.** Forces immediate entry into Space mode without waiting for ~5 minutes of natural humanoid loss. Useful for verifying the planet-explosion animation, the mutants-only roster on the next wave, and the %5-wave restock. |

Both are intentionally bound to function keys (which the rest of the game does not use) so they can't conflict with normal play or accidentally fire during a real run.

---

Good luck. Save the humanoids.
