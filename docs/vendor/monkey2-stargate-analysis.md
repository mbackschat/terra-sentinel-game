# Stargate (Monkey 2) — Reverse-Engineering Analysis for Engine Migration

> Detailed source-level breakdown of `bananas/stargate/` from the Monkey 2 repository (`blitz-research/monkey2`, zlib/libpng license). Goal: give you enough understanding of the game's architecture, data flow, and behavior to port it cleanly to another engine (Godot, Unity, MonoGame, Love2D, Bevy, raylib, etc.).

Source code at: https://github.com/blitz-research/monkey2/tree/develop/bananas/stargate

The Stargate sample is roughly 1,950 lines of Monkey 2 code spread across 18 source files. It is an authentic recreation of the 1981 Williams Electronics arcade game **Stargate** (a.k.a. *Defender II*) — a horizontally-scrolling 2-D shoot-'em-up where the player defends humanoids on the surface of a planet from waves of alien attackers. This document explains the architecture from the ground up.

---

## 1. The Game in One Paragraph

You pilot a ship across a horizontally-wrapping planetary landscape. Ten humanoids stand on the mountainous surface. Green **Landers** descend from the sky, grab a humanoid, and try to carry it to the top of the screen — if any one succeeds, it becomes a far more dangerous **Mutant** that hunts you aggressively. **Bombers** patrol horizontally and drop persistent bombs near your altitude. **Pods** drift slowly; shoot one and eight darting **Swarmers** burst out. If a wave drags on, fast pursuit **Baiters** spawn to hurry you up. Every enemy can fire homing **Bullets**. You have a sideways **Lazer** that fires across the whole screen and an instant-reverse-direction button. Score thresholds at every 10,000 points award an extra life. Survive each wave, restart the cycle with more enemies, repeat until dead.

---

## 2. Project Layout

```
bananas/stargate/
├── main.monkey2                     ' AppInstance/window bootstrap (12 lines)
└── src/
    ├── stargate.monkey2             ' main Window, top-level views (289 lines)
    ├── game.monkey2                 ' world state, wave logic, world wrapping (232 lines)
    ├── actor.monkey2                ' base Actor class, the entire actor system (409 lines)
    ├── assets.monkey2               ' sprite-atlas loader (37 lines)
    ├── planet.monkey2               ' mountain terrain, starfield, minimap (107 lines)
    ├── player.monkey2               ' Player input + state (118 lines)
    ├── lazer.monkey2                ' Player weapon (68 lines)
    ├── humanoid.monkey2             ' Humanoid state machine (103 lines)
    ├── lander.monkey2               ' Lander AI state machine (178 lines)
    ├── mutant.monkey2               ' Mutant pursuit (66 lines)
    ├── bomber.monkey2               ' Bomber AI (65 lines)
    ├── bomb.monkey2                 ' Stationary bomb (25 lines)
    ├── pod.monkey2                  ' Pod + 8-Swarmer burst (44 lines)
    ├── swarmer.monkey2              ' Swarmer drift (35 lines)
    ├── baiter.monkey2               ' Baiter timed pursuit (60 lines)
    ├── bullet.monkey2               ' Enemy projectile (49 lines)
    ├── bonus.monkey2                ' Score pickup animation (43 lines)
    ├── enemy.monkey2                ' (Empty stub — unused; 17 lines)
    ├── stargatesprites.png          ' Master sprite atlas
    ├── *.wav                        ' Sound files (audio is commented out!)
    └── titlepage.html               ' Title screen rendered via mojox HtmlView
```

The dependency tree is shallow. `main.monkey2` only imports `stargate.monkey2`, which imports everything else. Every gameplay file is in `Namespace stargate`. There is no editor tool, no level format, no save system — it's a single coherent codebase you can grok in a sitting.

---

## 3. World Model & Coordinate Systems

This is the **first thing to internalize** before reading any actor code. The game uses three coordinate spaces and switches between them constantly. Constants from `game.monkey2`:

```
WindowWidth   = 960
WindowHeight  = 540
ScannerHeight = 80                        ' minimap height
ScannerWidth  = ScannerHeight * 8 = 640   ' minimap width
PlanetHeight  = WindowHeight - ScannerHeight = 460
PlanetWidth   = PlanetHeight * 8 = 3680   ' the world is 8 screens wide
ViewWidth     = WindowWidth   = 960
ViewHeight    = PlanetHeight  = 460
ViewX         = (PlanetWidth - ViewWidth) / 2 = 1360
```

The three coordinate spaces:

1. **Planet coordinates** — the canonical world space. X runs `0 … PlanetWidth-1` and wraps around like a cylinder. Every actor stores its position here.
2. **Render coordinates** — the visible viewport, `0 … ViewWidth`. This is the framebuffer space for the play area. The horizontal `ScrollX` global controls where the visible window starts in planet space.
3. **Scanner coordinates** — the minimap at the top of the screen, `0 … ScannerWidth`. A scaled-down representation of the full planet.

Four helper functions in `game.monkey2` mediate between them:

```monkey2
Function WrapX:Float( x:Float )                          ' bring x into [0, PlanetWidth)
Function DeltaX:Float( sx:Float, dx:Float )              ' shortest signed distance, wraps
Function ScannerX:Float( x:Float ) Return WrapX(x - ScrollX)
Function RenderX:Float( x:Float )  Return ScannerX(x) - ViewX
Function PlanetX:Float( x:Float )  Return WrapX(ScrollX + ViewX + x)
```

`DeltaX` is critical. It returns the signed shortest distance from `sx` to `dx` across the cylindrical world — if you're at planet x=10 and the player is at planet x=3670, `DeltaX` returns about `-20` (going the short way around), not `+3660` (going the long way). Every enemy that targets the player uses this; without it they'd all run the wrong direction near the wrap seam.

The world is **8× wider than the screen** (the magic number `8` appears in two places: `ScannerWidth = ScannerHeight * 8` and `PlanetWidth = PlanetHeight * 8`). That's the Defender/Stargate signature scale.

### Migration note

In any engine you choose, model the world as a 1-D torus on X. Two approaches work:

1. **Modular positions**: store positions in `[0, PlanetWidth)` and apply `WrapX` after every move. Render anything near the seam twice (once at `x` and once at `x ± PlanetWidth`) to avoid pop-in. Distance/targeting uses the `DeltaX` formula.
2. **Camera-relative rendering**: keep the actor at a large absolute X if you prefer, but always render relative to `(playerX, cameraOffset)`. Less robust at seam boundaries.

The Monkey 2 code uses approach (1).

---

## 4. The Window, Views, and the Game Loop

`stargate.monkey2` defines four view classes that compose the visible UI, plus the main `Stargate` window class.

### 4.1 The View hierarchy

`mojo`/`mojox` provides a `View` widget system (think CSS-like layout boxes), where every `View` has `OnMeasure`, `OnRender`, `Frame`, `Layout`, `Gravity`. The Stargate window stacks four views via a small custom container:

| View         | Job                                                          | Position                                |
|--------------|--------------------------------------------------------------|------------------------------------------|
| `GameView`   | Renders the planet, mountains, stars, and all actors          | Full window                              |
| `ScannerView`| Renders the minimap with enemy blips and the mountain outline | Top-center, `ScannerWidth × ScannerHeight` |
| `StatsView`  | Renders score + extra-lives icons                             | Used twice — top-left and top-right     |
| `PlayView`   | A simple `View` container that holds the four above           | Wraps everything                         |

The window flips its `ContentView` between **`titlePage`** (a `mojox.HtmlView` rendering `titlepage.html` — yes, the title screen is just HTML!) and **`playView`** (gameplay). The flip happens when the player presses Space on the title screen.

### 4.2 The fixed-rate game loop

This is critical and **different from the MonkeyBreaker pattern in the main guide**. Stargate does **not** run game logic from `OnRender`. Instead, it sets up a `Timer` in `Stargate.New()`:

```monkey2
New Timer( 60, OnUpdate )       ' 60 Hz fixed-rate callback
```

A `Timer` from `mojo.app` fires its callback at the given frequency regardless of render frequency. So Stargate runs **game logic at a deterministic 60 Hz** while rendering whenever the window asks for it. `OnUpdate` calls `App.RequestRender()` itself, so in practice rendering also happens at ~60 Hz, but the two are decoupled.

Inside `OnUpdate` the flow is:

1. If we're on the title screen and Space is pressed → flip `ContentView` to `playView`, call `StartNewGame()`, set `playing = True`.
2. If a dialog is currently visible (e.g., "ATTACK WAVE 3 COMPLETE" / "GAME OVER"), tick down a timer. When it expires, decide where to go next — back to title, restart the wave, or proceed.
3. Call `UpdateGame()` — the actual gameplay tick.
4. Detect post-conditions: if the wave is over → show "WAVE COMPLETE" dialog; if the player died and has no lives → show "GAME OVER"; if just died → `RestartGame()`.

`UpdateGame()` (in `game.monkey2`) is short and worth quoting in full:

```monkey2
Function UpdateGame()
    WarpBaiter()                              ' maybe spawn baiter
    WarpLanders()                             ' maybe spawn landers
    UpdateActors()                            ' tick every actor
    If PlayerKilled Or AttackWaveComplete Return
    CollideActors()                           ' resolve collisions
    ' Recount enemies, set AttackWaveComplete / PlayerKilled flags...
End
```

Pure imperative — the actor system handles everything else. Rendering doesn't get a turn here at all; the four views' `OnRender` methods are invoked separately by Mojo's render path and just iterate the live actor lists.

### Migration note

Use a fixed-timestep update loop at 60 Hz (most engines provide one — Godot's `_physics_process(delta)`, Unity's `FixedUpdate`, Love2D `function love.update(dt)` with accumulator, etc.). Keep rendering decoupled at the engine's natural rate. Velocities in this codebase are **expressed in units-per-tick at 60 Hz**, not units-per-second — `velocity.x = 4` means "4 pixels per 60Hz tick" = 240 px/s. When porting, either keep that timestep or scale all velocities by `60 * dt` if you switch to a variable timestep.

---

## 5. The Actor System — Core Abstraction

`actor.monkey2` is the heart of the codebase. Every interactive game entity inherits from `Actor`. The system is built around three globals and a base class.

### 5.1 Type tags and the global registries

Each entity has an integer **type tag** (`ACTOR_PLAYER`, `ACTOR_HUMANOID`, `ACTOR_LANDER`, `ACTOR_MUTANT`, `ACTOR_BOMBER`, `ACTOR_BAITER`, `ACTOR_POD`, `ACTOR_SWARMER`, `ACTOR_LAZER`, `ACTOR_BULLET`, `ACTOR_BOMB`, `ACTOR_BONUS` — 12 used values out of 32 reserved). The reason for type tags despite OOP being available is **fast type-bucketed iteration and collision filtering**. Four parallel global arrays are indexed by type tag:

```monkey2
Global ActorStacks   : Stack<Actor>[] = New Stack<Actor>[32]   ' all live actors per type
Global ActiveActors  : Int[]          = New Int[32]            ' count per type
Global Collisions    : Int[][]        = New Int[][32]          ' collision matrix
Global BlipColors    : Vec4f[]        = New Vec4f[32]          ' minimap blip color per type
Global ActorPoints   : Int[]          = New Int[32]            ' score awarded for killing
```

`ActorStacks[ACTOR_LANDER]` is the live stack of all Lander instances; `Collisions[ACTOR_LAZER]` is the array of type tags the lazer can hit. This **collision matrix** approach is identical in spirit to Unity's layer collision matrix — but here it's explicit data.

### 5.2 The Actor states

`state` is an integer with three meaningful values plus subclass-specific extensions:

```
ACTOR_FRAGGING = -1   ' currently playing the "implode" or "explode" animation
ACTOR_DEAD     =  0   ' free for cleanup
ACTOR_ALIVE    =  1   ' normal (subclasses may use higher numbers as substates)
```

`Humanoid` and `Lander` overload `state` with additional values (`HUMANOID_PICKEDUP=3`, `LANDER_ATTACKING=3`, etc.) to encode their AI state machine. The convention is: `state > 0` means alive in some form, `state = 0` means dead, `state = -1` means animating.

### 5.3 The Actor fields

Every actor has:

| Field             | Purpose                                                                       |
|-------------------|--------------------------------------------------------------------------------|
| `type`, `state`, `flags` | Identity, life-cycle phase, behavior bitflags                         |
| `position`, `velocity`   | `Vec2f`, in planet coordinates / per-tick                              |
| `image`, `anim`, `animTime`, `animSpeed` | Current frame; the frame array; the float "phase" |
| `frag`, `fragTime`, `fragSpeed`, `fragScale` | Implode/explode particle-shatter effect state |
| `fireTimer`, `fireMin`, `fireMax`       | If non-zero, fires a bullet on countdown            |
| `destroyTimer`    | Self-destruct after N ticks (used by `Bomb`)                                  |
| `inview`, `renderx`, `collRect` | Cached visibility, screen-X, world-space AABB                   |

`flags` is a bitmask with four behavior toggles:

```
ACTOR_WRAPY        = 1   ' wrap Y position (used by Bombers, Pods, Swarmers, Baiters)
ACTOR_CLAMPY       = 2   ' clamp Y to viewport (used by Player, Mutant)
ACTOR_AUTODESTROY  = 4   ' destroy when off-screen (used by Bullet, Bonus)
ACTOR_XFLIPIMAGE   = 8   ' draw mirrored (used by Player when facing left)
```

### 5.4 The update pipeline

Every tick, `UpdateActors()` walks every non-empty `ActorStacks[id]` and calls each actor's `Update()`. Two things make this fast:

1. **Compaction during iteration.** As it walks, dead actors are skipped and live ones written back to a "put" cursor; afterwards the stack is resized. So dead entries are pruned in O(n) without separate cleanup passes.
2. **Type buckets.** Iteration is type-keyed so collision tests can pair one type's bucket against another type's bucket directly.

`Actor.Update()` is a non-virtual template method:

- If `state = ACTOR_FRAGGING`, advance the implode/explode animation and return.
- Call `OnUpdate()` (virtual — subclasses override this).
- Tick `destroyTimer` if set.
- If `inview` and `fireTimer > 0`, count down; on zero, spawn a `New Bullet(Self)` and reset.

`Actor.OnUpdate()` is the **default movement implementation** (subclasses can either let it run via `Super.OnUpdate()` or replace it entirely). It applies velocity, wraps X, advances the animation frame, applies the `WRAPY`/`CLAMPY` flags, computes `renderx` and `inview`, applies `AUTODESTROY`, and builds the collision AABB.

The player special-cases scrolling here:

```monkey2
If type = ACTOR_PLAYER
    inview = True
    ScrollX = WrapX( position.x - renderx - ViewX )
Else
    renderx = RenderX( position.x )
    inview  = renderx + image.Bounds.Right > 0 And renderx + image.Bounds.Left < ViewWidth
End
```

This is how the camera follows the player. The player's `renderx` is kept fixed-ish (in `player.monkey2`, it's `144` by default, shifting up to ±some px based on horizontal velocity), and `ScrollX` is *derived* from that to make the math work out. The camera is "subject-relative", not "follow with smoothing" — which is why the camera response feels arcade-instantaneous, exactly like the original Williams machine.

### 5.5 Collision system

`CollideActors()` (in `actor.monkey2`) is a straightforward typed double-loop:

```
for each type id in 1..31:
    for each id2 in Collisions[id]:
        for each actor in ActorStacks[id]:
            for each actor2 in ActorStacks[id2]:
                if actor.collRect.Intersects( actor2.collRect ):
                    actor.OnCollide( actor2 )
```

It's O(n × m) per type pair with no spatial partitioning. That's perfectly fine here because the live actor counts are small (typically ≤ 100 across all types) and the `Collisions[]` table is *asymmetric* — only one direction is registered, so each pair is tested once.

The collision matrix as registered by the various `Init*()` functions:

| Type     | Collides with                                                                 |
|----------|--------------------------------------------------------------------------------|
| Player   | Lander, Bullet, Mutant, Bomber, Bomb, Baiter                                   |
| Lazer    | Humanoid, Lander, Mutant, Bomber, Pod, Swarmer, Baiter                         |
| Humanoid | Player (only — for catching falling humanoids)                                 |
| (other)  | (none — they're the *target* side of someone else's collision list)            |

`OnCollide` is virtual. The default `Actor.OnCollide` is "kill the other, explode myself". `Player.OnCollide` adds the score for the type hit. `Lazer.OnCollide` adds the score and destroys *itself* but not via explosion. `Humanoid.OnCollide` switches its own state from `FALLING` to `RESCUED` and spawns a bonus.

### 5.6 The "frag" implode/explode visual

When an actor dies, `Explode()` swaps `state` to `ACTOR_FRAGGING` and starts an animation that breaks the sprite into many 3×3-pixel chunks that fly outward. `Implode()` is the same effect reversed — a sprite assembles from scattered pixels. Several enemies (`Lander`, `Baiter`) call `Implode()` from their constructor for a warp-in effect.

The code samples each 3×3 source pixel block and offsets it outward by a noise array (`fragNoise[]` — 4096 random floats in `[1.0, 1.5]` initialized once), scaled by `fragTime * fragScale`. As `fragTime` runs from 0→1 for explode (or 1→0 for implode), the chunks fly out (or in). The rendering loop is in `Actor.OnRender`:

```monkey2
For Local iy:= 1 Until frag.Height-1 Step 3
    For Local ix:= 1 Until frag.Width-1 Step 3
        Local t := (fragNoise[i] * fragScale) * fragTime + 1
        canvas.DrawRect( renderx + dx*t - 1, position.y + dy*t - 1, 3, 3, frag, ix-1, iy-1, 3, 3 )
        i += 1
    Next
Next
```

It's drawing the original sprite **but pushing each 3×3 block outward from origin by a noise-weighted scale `t`**. Result: a cheap-but-readable explosion effect that doesn't need particle sprites.

### Migration note

Three options for porting the actor system:

1. **Direct port.** Define an `Actor` base class with the same fields, replicate the type-tag buckets, copy the collision matrix and update/collide loops. This is what I'd recommend for engines without strong ECS (Love2D, raylib, MonoGame). Time to first working prototype: a day.

2. **Engine-native nodes.** In Godot or Unity, make each actor a scene/prefab with a script. Use physics/collision layers to replicate the matrix. Lose the explicit type-bucket arrays but gain editor tooling.

3. **Pure ECS.** In Bevy/Flecs/EnTT, model each component as type-erased. The actor `type` becomes a marker component. Collision pairs become system queries with `With<A>` and `With<B>` filters. Most modern.

For the explode/implode visual, all three approaches probably want to keep it custom — it's a deliberate retro aesthetic.

---

## 6. The Player

`player.monkey2` is small (~118 lines) and clean. Player is an `Actor` subclass with extra fields for `direction` (±1), a `reverse` debounce, a `fire` debounce, `lives` (start 3), and `score`.

Control bindings — `OnUpdate()` polls the keyboard directly:

| Key                          | Action                                                                  |
|------------------------------|--------------------------------------------------------------------------|
| `A` / `Z`                    | Pitch up / down (sets target velocity.y to ±4, smoothed at 0.2 factor)   |
| `LeftAlt`                    | Reverse direction (one-shot — must be released and re-pressed)           |
| `.` (Period)                 | Thrust forward in current direction (target velocity.x = ±10, smoothed)  |
| `/` (Slash)                  | Fire lazer (one-shot)                                                    |

Notes on the physics:

- `velocity.y` interpolates toward the target with `velocity.y += (target - velocity.y) * 0.2` — exponential approach, not snap. With no key pressed, decay is `velocity.y *= 0.3` (fast braking).
- `velocity.x` similar, but with a slow lerp factor `0.025` (acceleration feels weighty) and very slow drag `*= 0.99` (so the ship coasts a long way).
- The visible ship sits at `renderx ≈ 144` (when facing right) and the camera scrolls. When the player has forward velocity, `renderx` is allowed to drift further ahead by `velocity.x * 16`, clamped at ±4 per frame to prevent snap.

`AddPoints(points)` adds to `score` and grants an **extra life every 10,000 points** by comparing `score/10000` before and after. Simple and works because of integer division.

`OnCollide(actor)` for the player:

```monkey2
Method OnCollide( actor:Actor ) Override
    actor.OnKilled()
    AddPoints( ActorPoints[actor.type] )
    Explode()
End
```

So **the player dying counts the score from whatever they collided with** — ramming enemies is a valid (if costly) tactic that earns points.

### The Lazer

`lazer.monkey2` is the player's weapon — but it's not a projectile in the usual sense. It's a **screen-spanning beam** that extends across the entire view in one tick:

- Spawned at the player's position.
- `renderx0` advances by `rendervx = ±16 per tick` (so it crosses the 960-px view in ~60 ticks ≈ 1 second).
- A second point `renderx1` trails behind at 70% of that speed, creating a **stretched beam** — the visible "lazer" is a yellow rectangle from `min(renderx0, renderx1)` to `max(...)`, only 2 pixels tall.
- `collRect` is rebuilt every tick to be the full beam.

That's why the Williams Stargate weapon feels so satisfying — it's a moving line-segment collision, hitting everything in its path.

The lazer is removed when its leading edge leaves the viewport.

---

## 7. Enemy Behaviors

All enemies inherit from `Actor`. They override `OnUpdate()` to implement movement and (sometimes) state. Some override `OnKilled()` for special death effects.

### 7.1 Humanoid (`humanoid.monkey2`, 103 lines)

The humanoids are the McGuffin — protecting them is the player's goal. State machine:

```
HUMANOID_IDLE        = 1    ' walking on the surface
HUMANOID_UNDERATTACK = 2    ' a lander has marked it
HUMANOID_PICKEDUP    = 3    ' being carried up by a lander
HUMANOID_FALLING     = 4    ' lander killed; falling under gravity
HUMANOID_RESCUED     = 5    ' player has caught it; carry it down to ground
```

In `IDLE`, the humanoid wanders horizontally at `Rnd(-0.1, 0.1)` px/tick and snaps its Y to `Mountains[position.x]` (the terrain height array — see §8). When a Lander picks one, the lander sets the humanoid's state to `PICKEDUP`. When the lander is killed mid-pickup, `Lander.OnKilled()` flips the humanoid's state to `FALLING`. Gravity in `FALLING`:

```monkey2
If velocity.y < 0 velocity.y = 0
velocity.y += .01      ' Earth-like acceleration in pixels/tick²
```

Until it hits the ground (`position.y >= Mountains[position.x]`) → back to `IDLE`. If the player collides with a `FALLING` humanoid, it becomes `RESCUED` and rides with the player. The player carries it down toward the surface, and when it touches ground, a `New Bonus(player)` is awarded.

### 7.2 Lander (`lander.monkey2`, 178 lines)

The flagship enemy. Five-state finite state machine:

```
LANDER_IDLE      = 1    ' wandering, searching for a humanoid
LANDER_HOMING    = 2    ' moving toward chosen humanoid
LANDER_ATTACKING = 3    ' descending onto humanoid
LANDER_PICKINGUP = 4    ' ascending with humanoid
```

In `IDLE`, the lander wanders. It periodically calls `FindRandomActor(ACTOR_HUMANOID, HUMANOID_IDLE)` — when one is found, transitions to `HOMING`. In `HOMING`, the lander moves horizontally toward the humanoid until `Abs(DeltaX(position.x, humanoid.position.x)) < Abs(ivelocity.x)` (within one tick of horizontal travel), then marks the humanoid `UNDERATTACK` and transitions to `ATTACKING`. The `DeltaX` is essential here so the lander can hunt across the wrap seam.

In `ATTACKING`, lander descends straight down (`velocity.x = 0`). When close enough to grab the humanoid, both transition: lander to `PICKINGUP`, humanoid to `PICKEDUP`. In `PICKINGUP`, lander ascends straight up carrying the humanoid until they reach `y = 0`. If they make it: **humanoid explodes, a Mutant spawns at the lander's position, and the lander silently destroys itself**. This is the conversion mechanic.

Velocity is interpolated by `Difficulty`:

```monkey2
Local v1 := New Vec2f( Rnd(.5,1), Rnd(.5,1) )   ' easy
Local v2 := New Vec2f( Rnd(2,3),  Rnd(2,3)  )   ' hard
ivelocity = v1.Blend( v2, Difficulty )          ' interpolate by difficulty
```

`Difficulty` is a global 0..1 value set in `NextAttackWave()` as `Sqrt(Min((AttackWave-1)/20.0, 1.0))`. So difficulty ramps up across the first 20 waves with a square-root curve (rapid early, plateau later) and caps at 1.0.

The fire timer also scales — `SetFireTimer(150, 50)` on lander means the inter-bullet delay interpolates from 150 ticks (easy) to 50 ticks (hard) by the same Difficulty value.

Landers `Implode()` on spawn for a teleport-in effect.

### 7.3 Mutant (`mutant.monkey2`, 66 lines)

What a Lander becomes when it converts a humanoid. Mutants are aggressively player-tracking — `OnUpdate()` computes `dx = DeltaX(position.x, player.x)` and `dy = player.y - position.y`, sets velocity to `±ivelocity.x` based on dx sign and `±ivelocity.y` based on dy sign. So Mutants always **slow-chase** the player.

There's one cute behavior tweak: if the Mutant is facing the same direction the player is moving AND the horizontal distance exceeds vertical, the mutant *inverts* Y direction. This is anti-cheese — prevents Mutants from being trivially lost by flying away in a straight line.

Mutants fire bullets often (`SetFireTimer(50, 10)` — much faster than landers) and worth 200 points (vs Lander's 150).

### 7.4 Bomber (`bomber.monkey2`, 65 lines)

Patrols horizontally, tries to match the player's altitude, drops `Bomb` actors when within 32 pixels vertically of the player. Bombers don't fire bullets — bombs are their weapon. The bomb logic:

```monkey2
If bombing                                  ' currently in a bomb-drop sequence
    bombTimer -= 1
    If bombTimer <= 0
        New Bomb( Self )                    ' drop another
        bombTimer = Rnd( 10, 30 )
        bombing -= 1
    Endif
Else If inview And Abs( dy ) < 32
    bombing = Rnd( 1, 4 )                   ' start a bomb burst of 1-4 bombs
Endif
```

Bombers worth 250 points.

### 7.5 Bomb (`bomb.monkey2`, 25 lines)

Trivial — a stationary actor placed at the parent Bomber's position. Self-destructs after 300 ticks via `Destroy(300)`. It has no `OnUpdate` override, so it just sits there, animating its frames. The Player's `Collisions` array includes `ACTOR_BOMB`, so flying into one kills you.

### 7.6 Pod (`pod.monkey2`, 44 lines)

A slow-drifting target that exists to spawn Swarmers when killed:

```monkey2
Method OnKilled() Override
    For Local i:=0 Until 8
        New Swarmer( Self )
    End
    Super.OnKilled()
End
```

That's it for behavior. Pods are worth 1000 points (the highest in the game) but the Swarmer wave they release is what makes them dangerous.

### 7.7 Swarmer (`swarmer.monkey2`, 35 lines)

The simplest enemy mechanically: spawn at a position, move at a random velocity, wrap Y, never change direction. They don't override `OnUpdate` at all — they just inherit the base `Actor.OnUpdate` which applies velocity and handles wrapping. 100 points each. Eight per Pod kill = 800 bonus points but you have to dodge eight darting projectiles to claim them.

### 7.8 Baiter (`baiter.monkey2`, 60 lines)

Pursuit enemy spawned by a timer in `WarpBaiter()`. Doesn't appear in the wave starting count — `BaiterTimer` ticks down each tick during play and spawns one when it hits zero. The initial timer is `2400 - 1200 * Difficulty` (40 seconds at easy, 20 at hard difficulty), and each subsequent spawn halves the initial timer plus jitter. So Baiters appear with **increasing frequency the longer a wave lasts** — a pressure mechanic to prevent stalling.

Baiter movement is direct vector pursuit:

```monkey2
Local dx := DeltaX( position.x, player.position.x )
Local dy := player.position.y - position.y
velocity = New Vec2f( dx, dy ).Normalize() * speed   ' speed = 2.0
velocity.x += player.velocity.x                       ' lead the target
```

The `velocity.x += player.velocity.x` term is **target-lead prediction** — bias movement in the player's current direction of travel so the baiter doesn't just chase the tail.

The recompute is only triggered every `Rnd(60, 120)` ticks — Baiters change course every 1-2 seconds, not every tick. This is what gives them their characteristic "darting" motion in the original arcade.

### 7.9 Bullet (`bullet.monkey2`, 49 lines)

Enemy projectile, fired by `Actor.Update()` when `fireTimer` expires. Goes straight at the player at the moment of fire:

```monkey2
velocity = (player.position - position).Normalize() * speed   ' speed = 4
velocity.x += player.velocity.x                                ' lead the target
timeout = 300                                                  ' self-destruct after 5s
```

Same target-lead trick as Baiters. Bullets have `ACTOR_AUTODESTROY` set so they vanish the moment they leave the viewport.

### 7.10 Bonus (`bonus.monkey2`, 43 lines)

The "500 POINTS" pop-up animation spawned when a humanoid is rescued or caught. Pure visual — drifts away from the player position with random velocity, self-destructs after 200 ticks. The score is added in the `New Bonus(player)` constructor itself (`player.AddPoints(500)`), so the visible animation is decoration.

---

## 8. The Planet — Terrain, Stars, Minimap

`planet.monkey2` builds three pieces of static world data once at startup, then renders them per-frame.

### 8.1 Mountains

`Mountains:Float[]` is a `PlanetWidth`-long array where `Mountains[x]` is the Y coordinate of the surface at planet-X `x`. The generation walks left-to-right, taking a step `dy = ±1` with a 99% chance of keeping direction and 1% of flipping (90/10 in the right half). It clamps Y between `PlanetHeight-160` and `PlanetHeight-16`. The result is a continuous jagged ridge — a 1-D random walk constrained to a vertical band.

A final pass smooths the seam to make `Mountains[0]` and `Mountains[PlanetWidth-1]` match, so the wrap looks continuous.

`RenderPlanet(canvas)` draws this by iterating only the visible X range and drawing 2×2 brown rectangles at `Mountains[ WrapX(x0 + x) ]`:

```monkey2
canvas.Color = New Color( .75, .25, 0 )
For Local x := 0 Until ViewWidth
    canvas.DrawRect( x, Mountains[ WrapX( x0 + x ) ], 2, 2 )
Next
```

No drawing the entire planet — only what's on-screen. Cheap.

### 8.2 Stars

100 stars are generated with random color (normalized vector → bright pure-ish color) and random screen-space position. Rendering parallaxes them slowly — `tx = x0 * ViewWidth / PlanetWidth` — so they appear to drift past as the player moves. Stars are clipped behind mountains (`If ry >= Mountains[PlanetX(rx)] Continue`).

### 8.3 Minimap (Scanner)

The mini-mountains are pre-rendered once into a `Pixmap` of size `ScannerWidth * 2 × ScannerHeight` (double-width for seamless scrolling), then converted to a `MiniMountains:Image`. Per-frame, the scanner view draws a horizontally-shifted slice of this image:

```monkey2
canvas.DrawImage( MiniMountains, -ScrollX * ScannerWidth / PlanetWidth, -1 )
```

The double width is the trick that makes scrolling seamless — wherever you scroll to, the same image just slides without a wrap gap.

Enemy/player blips are then overlaid by `RenderBlips(canvas)` which walks every type stack with a non-zero blip color and draws a 3×3 dot for each live actor.

### Migration note

For any modern engine, generate the mountain height array once at level start, store it in a texture or array, and render the visible slice. A seamless cylindrical world is straightforward — just render twice when the camera crosses the seam, or do everything in shader.

The mini-mountains-as-pre-rendered-image trick is overkill on modern hardware — you can just render the minimap from the height array every frame at trivial cost (640 pixels).

---

## 9. Wave Progression & Difficulty Scaling

`NextAttackWave()` (in `game.monkey2`) controls the wave-by-wave content:

```monkey2
Function NextAttackWave()
    AttackWave += 1
    Difficulty = Sqrt( Min( (AttackWave-1)/20.0, 1.0 ) )
    If AttackWave Mod 5 = 0 Then ActiveHumanoids = 10     ' replenish humanoids every 5 waves
    ActiveLanders   = 0
    LandersToWarp   = Min( AttackWave*5 + 15, 30 )
    ActiveMutants   = 0
    ActiveBombers   = Clamp( (AttackWave-2)*3, 0, 9 )
    ActivePods      = Clamp( AttackWave-1, 0, 5 )
    ActiveSwarmers  = 0
    BaiterTimer     = 2400 - 1200 * Difficulty
End
```

Wave-by-wave expansion:

| Wave | Landers (total) | Bombers | Pods | Notes                                  |
|------|------------------|---------|------|----------------------------------------|
| 1    | 20               | 0       | 0    | Easy intro                             |
| 2    | 25               | 0       | 1    | Pod added                              |
| 3    | 30 (capped)      | 3       | 2    | First bombers appear                   |
| 4    | 30               | 6       | 3    |                                        |
| 5    | 30               | 9 (capped)| 4  | Humanoids replenished to 10            |
| 6+   | 30               | 9       | 5+   | Difficulty continues to scale velocities|
| 20   | 30               | 9       | 5    | Difficulty caps at 1.0                 |

So content saturates around wave 5, but enemy speed and fire-rate keep scaling up to wave 20.

The lander spawning is gated by `WarpLanders()` which spawns batches of up to 5 at a time, with a cool-down of 600 ticks (10 seconds) between batches, and **only if no active landers are currently on screen**. So you face one lander wave at a time, ~5 at a time, repeatedly. This pacing is what makes the wave feel manageable despite 30 total landers per wave.

### Migration note

Keep this design verbatim — it's well-tuned game-feel. The square-root difficulty curve and the gated wave spawning are both subtle but important. A common porting mistake is to spawn all enemies at once, which makes the game unplayably hard.

---

## 10. Scoring & Lives

Scoring per kill (from `ActorPoints[]` in the various `Init*()` functions):

| Target            | Points |
|-------------------|--------|
| Bullet (yes, you can shoot bullets) | 75    |
| Swarmer           | 100    |
| Lander            | 150    |
| Mutant            | 200    |
| Baiter            | 200    |
| Bomber            | 250    |
| Pod (then 8×Swarmer = 800 more) | 1000 |
| Humanoid rescue (bonus pickup) | 500 |

Some types (Bomb, Bonus, Lazer, Player itself) have no entry — they default to 0.

Extra life every 10,000 points. Starting lives: 3.

---

## 11. Assets

Three asset categories, all in `src/`:

1. **`stargatesprites.png`** — a single sprite atlas. All actor frames are sub-images extracted by `GrabImage(x, y, w, h)` and `GrabAnim(x, y, w, h, count, x_pitch)` in `assets.monkey2`. Per-actor extraction happens in each enemy's `Init*()` function. For example, `landerAnim = GrabAnim(204, 169, 18, 16, 4, 60)` extracts a 4-frame animation starting at atlas (204,169), each frame 18×16 px, advancing 60 px per frame.
2. **`*.wav`** — three sound effects (Laser_Shoot5, Explosion6, Powerup8, Powerup10) imported by `assets.monkey2`. **Audio playback is commented out everywhere** — every `PlaySound(...)` call in the codebase is preceded by `'` (Monkey 2 comment marker). The sound files are present but silent in the current build. Easy win when porting: hook the playback back up.
3. **`titlepage.html`** — the title screen, rendered by a `mojox.HtmlView`. This is loaded via `LoadString("asset::titlepage.html")` and assigned as the HTML source.

### Migration note

The sprite atlas is the simplest possible texture-atlas scheme — just (x, y, w, h) per region. Every engine handles this trivially. Re-export each sub-sprite as an individual PNG (`magick mogrify ...` or a Python script with PIL) if your target engine expects per-sprite files, or load the atlas and define UV rects.

---

## 12. State Machine for the Whole Game

Tying it all together, here's the high-level state flow from `Stargate.OnUpdate`:

```
                        ┌──────────────────┐
              Space ──→ │   TITLE SCREEN   │
                        │  (HTML titlepage)│
                        └────────┬─────────┘
                                 │ StartNewGame
                                 ▼
                        ┌──────────────────┐
                        │  PLAYING WAVE    │ ◀──┐
                        │  UpdateGame()    │    │
                        └────┬─────┬───────┘    │
                       wave  │     │ player     │
                    complete │     │ killed     │
                             ▼     ▼            │
              ┌─────────────────┐ ┌────────────────┐
              │  WAVE COMPLETE  │ │ PLAYER KILLED  │
              │  dialog 200 t   │ │ (lives > 0?)   │
              └────────┬────────┘ └────┬─────┬─────┘
                       │           yes │     │ no
                       │ RestartGame() │     │
                       └───────────────┘     ▼
                                       ┌────────────┐
                                       │ GAME OVER  │
                                       │ dialog     │
                                       └─────┬──────┘
                                             │
                                             ▼ titlepage
```

Both "WAVE COMPLETE" and "GAME OVER" use the same `TextDialog` pattern (from `mojox`), with a 200-tick fade-in via a `dialogTimer` ticking from 1.0 down to 0.0 modulating `dialogStyle.BackgroundColor` alpha. During the dialog, `UpdateGame()` still runs (so enemies keep moving in the background) but collision and wave-progression are suppressed.

---

## 13. Porting Checklist

Practical order to follow when migrating to another engine:

1. **Set up the coordinate system.** Implement `WrapX`, `DeltaX`, `RenderX`, `PlanetX`, `ScannerX` exactly. This is the foundation — every actor calls them.
2. **Generate the mountain array.** 1-D random walk between two Y bounds with terminal smoothing.
3. **Implement the Actor base + type-tagged registry.** Get one entity (a debug box) moving with wrap before adding anything else.
4. **Add the camera/player.** The camera-follows-player-by-deriving-ScrollX-from-renderx trick is non-obvious. Replicate that, or use a standard camera-lerp if you don't care about pixel-exact behavior.
5. **Implement the Lazer.** Screen-spanning beam with `collRect` rebuilt every tick — gives you an early test of collision plumbing.
6. **Add Humanoid + Lander.** This is the smallest gameplay-meaningful loop and exercises the FSM-based AI. If you can rescue a falling humanoid, you've got 70% of the game's feel.
7. **Add the remaining enemies** (Mutant, Bomber+Bomb, Pod+Swarmer, Baiter) — each is a simple `OnUpdate` override.
8. **Wave logic + difficulty scaling.** Direct port of `NextAttackWave()`.
9. **Scanner / minimap** — straightforward once mountains and actor lists exist.
10. **Score / lives / state machine** for title → play → wave complete → game over.
11. **Sounds and polish.** Hook up the WAVs (or replace with your own), keep or modernize the implode/explode effect, optionally add particles for thrust/explosions.

### Performance budget

The current code runs O(n + collisions) per tick where `n` is total live actors. With at most ~5 landers, ~100 swarmers (after pod kills), a handful of bombers/baiters/bullets, you're rarely over 100 actors and 1000 collision checks per tick. Any modern target engine will handle this without thinking. Don't over-engineer with spatial partitioning unless you scale up the action significantly.

### Difficulty knobs to expose

The codebase has several hard-coded balance numbers that would be worth surfacing as configurable when porting — initial lives (3), extra-life threshold (10,000), wave count for difficulty saturation (20), humanoid replenish interval (5 waves), max landers per wave (30), bullet/bomber/bomb speeds. Make them all data so you can iterate without recompiling.

---

## 14. Things the Code Does *Not* Do (and Maybe Should)

Quirks worth knowing about — these are either bugs, missing features, or deliberate omissions in the sample:

1. **No sound.** All `PlaySound(...)` calls are commented out. The sound files exist but never play. Maybe an SDL2/audio backend issue at the time the sample was last updated.
2. **`enemy.monkey2` is a dead stub.** `Class Enemy Extends Actor` is defined with an `OnCollide` that calls `actor.Collide(Self)` — but `Actor` has no `Collide` method (it's `OnCollide`). Nobody inherits from `Enemy`. It looks like an abandoned refactor.
3. **No high-score persistence.** Score resets every run.
4. **No pause.** The only way to suspend is to lose focus.
5. **One controller scheme only.** Keyboard-only, on a peculiar key map (A/Z for pitch, Period for thrust, Slash for fire, LeftAlt for reverse). No gamepad. No remapping.
6. **The minimap doesn't show projectiles** — bullets and bombs aren't on `BlipColors[]`. Players can't see incoming fire on the minimap.
7. **`InitBaiterTimer` is set in `NextAttackWave` but never re-used after the first call.** The `WarpBaiter` re-computation uses `InitBaiterTimer/2 + Rnd(300)` which decays toward zero across a long wave — a feature, but possibly stronger than intended.
8. **Pod and Swarmer spawn counts in `RestartGame` use stale globals.** `ActiveSwarmers` is set to 0 in `NextAttackWave` but `RestartGame` then spawns `ActiveSwarmers` of them after death — so this is fine on a fresh wave, but if `RestartGame` is called mid-wave (player died but wave continues), the swarmer count is whatever it was when reset. This is probably intentional resume behavior, but worth understanding.

---

## 15. Summary

Stargate is a well-organized, idiomatic Monkey 2 sample at about 1,950 lines. The key architectural ideas are:

- **A type-tagged actor system** with parallel per-type stacks for fast iteration and collision filtering.
- **A 1-D toroidal world** with explicit coordinate-space helpers.
- **A subject-relative camera** that derives `ScrollX` from the player's screen-space anchor.
- **A 60 Hz fixed-tick timer-driven game loop**, decoupled from rendering.
- **State-machine AI** for landers and humanoids (4-5 states each); reactive movement for others.
- **A difficulty curve** that interpolates velocities and fire rates between hand-tuned easy/hard pairs.
- **A collision matrix** registered per type, asymmetric so each pair is tested once.

None of these ideas are unique to Monkey 2 — they translate cleanly to any engine. The piece that requires the most thought during porting is the camera-via-derived-scroll trick; the rest is straightforward translation of imperative game code.

When you're done, you'll have a Defender-clone that probably runs better than the original sample (because you can finally turn the audio on).

---

A. Could you generate a side-by-side mapping table — Monkey 2 concept ↔ Godot 4 equivalent (Node, Area2D, signal, AnimationPlayer, etc.) — to use as a translation cheat sheet?

B. The "subject-relative camera" trick where `ScrollX` is derived from `renderx` is unusual — can you sketch a small standalone example that shows exactly how the math works, with diagrams of the three coordinate spaces?

C. The actor `frag` implode/explode effect is cute but ad-hoc — what's the modern equivalent (GPU particle system, shader-based)? Would it be cheaper or more expensive in practice on a target like Unity or Bevy?

D. Can you walk through implementing one specific enemy (say the Baiter) from scratch in Godot 4 GDScript, as a worked example of the porting process?

E. What's the right approach for the toroidal world in a 3D-capable engine — should I use the modular-position approach the source uses, or set up a longer linear world with seamless tiling, and what are the tradeoffs?
