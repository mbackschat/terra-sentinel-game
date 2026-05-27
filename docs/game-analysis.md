# Terra Sentinel (Godot 4.6+ / GDScript 2) — Architecture & Implementation Reference

A source-level walkthrough of how the Godot codebase is organized, how it boots, how every actor behaves, and how the supporting systems (collision, camera, wave progression, UI, persistence, audio, testing) fit together. Written for a reader who has the project checked out and wants to navigate or extend it.

The whole project is roughly **2,200 lines of GDScript** across **27 scripts** plus a handful of `.tscn` scene files, organised around five autoload singletons and one root `Main.tscn` scene. Everything renders into a fixed **960 × 540** viewport.

## 1. The Game in One Paragraph

You pilot a small ship over the surface of a cylindrical planet (the X axis wraps; the Y axis is bounded by a starfield ceiling and a mountain floor). Ten humanoids start scattered on the mountains; **landers** descend to abduct them and carry them to the top of the screen, where the captured humanoid becomes a **mutant** that hunts the player. Shoot landers carrying humanoids, catch the falling humanoid mid-fall, and you score a 500-point bonus. Clear every enemy on the planet and the wave is complete. Additional enemy types — **bombers** drop dumb bombs, **pods** burst into eight **swarmers** on death, **baiters** appear with increasing frequency the longer a wave drags, **bullets** are spawned by attacking enemies — escalate pressure with each wave. Lose all lives and the game ends; the score is persisted to a local top-five table that drives an attract-mode cycle on the title screen.

## 1a. Heritage: It's Defender

The arcade model is Williams **Defender (1980)**. The project was originally named "Stargate" after the upstream Monkey 2 sample (which mislabelled itself); it was renamed **Terra Sentinel** to avoid the Williams/MGM trademark. Concretely, this port has Defender's feature set: cylindrical scrolling planet, 10 humanoids, landers that abduct, mutants from abductions, baiters as pressure mechanic, pods that release swarmers on death, bombers (Defender's mine-droppers), bullets, +1 life every 10,000 points.

For the per-mechanic comparison with Defender — including roster deltas, the Defender-fidelity iteration's full results (Hyperspace ✅, Smart Bomb ✅, Space mode ✅), and any remaining open items — see [`waves.md`](waves.md) §8.

## 2. Project Layout

```
project.godot                     engine config, autoloads, input map, display
main/
  Main.tscn / Main.gd             root scene + top-level state machine + collision loop + camera
globals/                          autoload singletons (loaded before Main._ready)
  World.gd                        coordinate math, mountain table, constants
  GameState.gd                    per-run mutable state (score, lives, scroll, wave, counters, flags)
  ActorRegistry.gd                live actor counts, group helpers, collision matrix, blip colors, points
  Audio.gd                        lazy-init eight-voice AudioStreamPlayer pool
  HighScores.gd                   top-5 persistence via user://highscores.cfg
actors/                           one folder per concrete actor; Actor.gd base in actors/
  Actor.gd                        base class — tick(), motion, frag scatter, _draw branches
  Sprites.gd                      static atlas helper — preloads stargatesprites.png, builds AtlasTexture anims
  player/Player.gd
  lazer/Lazer.gd
  humanoid/Humanoid.gd
  lander/Lander.gd
  mutant/Mutant.gd
  bomber/Bomber.gd                bomb/Bomb.gd
  pod/Pod.gd                      swarmer/Swarmer.gd
  baiter/Baiter.gd
  bullet/Bullet.gd
  bonus/Bonus.gd
world/
  Planet.gd                       mountain heightmap, starfield, world _draw with seam-tile
  WaveManager.gd                  per-wave roster spawn, baiter/lander warp, count sync, flag transitions
ui/                               every UI node is a Control inside Main's HUD CanvasLayer
  TitleScreen.tscn / .gd          attract-mode INFO ↔ HIGH_SCORES cycling
  DialogOverlay.tscn / .gd        fade-in black overlay with `expired` signal
  Minimap.tscn / .gd              640×80 scanner — mountain trace + blips
  LivesIcons.gd                   row of scaled ship-sprite icons
assets/sprites/stargatesprites.png
assets/sounds/{Laser_Shoot5,Explosion6,Powerup8,Powerup10}.wav
addons/gdUnit4/                   vendored test framework
tests/{unit,integration,playtest}/
runtests.sh                       headless CLI test runner
tools/{capture_demo,web}/         demo-GIF/screenshot harness + web build/test pipeline
```

## 3. Boot Flow & Autoloads

`project.godot` declares five autoloads, loaded in this order before any scene runs:

1. `World` — pure data + math (constants, `wrap_x`, `delta_x`, `mountain_y`, `scanner_x`, `render_x`, `planet_x`, `random_position`, `random_velocity`)
2. `GameState` — per-run mutable state (everything from `score` and `lives` down to per-wave counters and the two phase-transition flags)
3. `ActorRegistry` — live actor counts plus the per-type lookup tables (collision matrix, blip colors, point values)
4. `Audio` — eight-voice audio pool, lazily initialised on first `init_sounds()` call
5. `HighScores` — top-5 score table; `_ready` loads from `user://highscores.cfg`

Autoloads are plain `extends Node` scripts registered with `*res://...` so they're singletons reachable by their declared global name from anywhere. Tests can poke fields on them directly between `before_test`/`after_test`.

After autoloads, the engine instantiates `main/Main.tscn` (set as `run/main_scene`). `Main._ready` then drives the rest of the bootstrap (`main/Main.gd:43`):

```
GameState.reset()
ActorRegistry.reset()
_install_collision_matrix()           # asymmetric attacker→[target] map
_install_actor_points()                # scoring table
_install_blip_colors()                 # minimap blip palette
Audio.init_sounds()
player = Player.new() + add to Actors  # persists across the whole session
camera = Camera2D.new()                # sibling of actors, manually positioned
dialog_overlay.expired.connect(...)
_enter_title()
```

The collision matrix, point table, and blip palette live on `ActorRegistry` because they're cross-cutting metadata multiple subsystems read (collision loop, scoring, minimap), and putting them in one autoload avoids duplicating the type→data tables in three places.

## 4. Coordinate Model

The world is a **1-D torus on X** with bounded Y. Three coordinate spaces appear in the code; all conversion lives in `World.gd`.

```
PLANET_WIDTH  = 3680     # PLANET_HEIGHT * 8
PLANET_HEIGHT = 460      # WINDOW_HEIGHT - SCANNER_HEIGHT
SCANNER_WIDTH = 640      # SCANNER_HEIGHT * 8
SCANNER_HEIGHT = 80
VIEW_WIDTH    = 960      # WINDOW_WIDTH
VIEW_HEIGHT   = 460      # = PLANET_HEIGHT
VIEW_X        = 1360     # = (PLANET_WIDTH - VIEW_WIDTH) / 2
```

**Planet space** (`x ∈ [0, PLANET_WIDTH)`, `y ∈ [0, PLANET_HEIGHT)`) is the authoritative position of every actor. `position.x` on every Actor node is wrapped to this range by `World.wrap_x(x)` after each motion step. `World.delta_x(sx, dx)` returns the signed shortest-arc difference (treats `>PLANET_WIDTH/2` as a wrap-around).

**Scanner space** (`World.scanner_x(planet_x) = wrap_x(planet_x - GameState.scroll_x)`) is the planet position re-anchored so that the player's current `scroll_x` is the visible viewport's left edge in planet coordinates. The minimap uses this to draw mountains and blips relative to the player.

**Render space** (`World.render_x(planet_x) = scanner_x(planet_x) - VIEW_X`) is the on-screen pixel column. The player anchors at `render_x ≈ 144` when facing right (`Player.DEFAULT_RENDERX`). The base class writes `render_x` into each actor every tick so `_draw` can place them, but **rendering is actually done via the Camera2D**, not by computing screen pixels from `render_x` directly (see §6). `render_x` survives as a field because (a) the player uses it as the anchor target for its parallax-style screen positioning, and (b) the Lazer uses it for its own custom procedural draw.

Inverse direction: `planet_x(view_x)` recovers the planet-x at a given on-screen column. Used only by `Lazer` to snap its leading edge back into planet space after stepping in render space.

`World.scroll_x` is **derived from the player's planet position**, updated every tick in `Actor._apply_motion` when `actor_type == TYPE_PLAYER` (`actors/Actor.gd:180`):

```gdscript
GameState.scroll_x = World.wrap_x(position.x - render_x - World.VIEW_X)
```

So the camera is not "following" the player in the Godot sense; `scroll_x` is a *consequence* of the player's velocity-biased `render_x`, and the camera positions itself off `scroll_x` indirectly (it reads `player.position.x - player.render_x + VIEW_WIDTH/2` — algebraically equivalent).

## 5. Scene Tree

`main/Main.tscn` is intentionally flat — there's no deep node hierarchy:

```
Main (Node2D, Main.gd)
├── Planet (Node2D, Planet.gd)
├── Actors (Node2D)                  ← every Actor instance is added here
├── WaveManager (Node, WaveManager.gd)
└── HUD (CanvasLayer)                 ← Controls live above world rendering
    ├── ScoreLabel (Label)            ← top-left of minimap (Williams Defender layout)
    ├── LivesIcons (Control, LivesIcons.gd)            ← top-right of minimap
    ├── SmartBombIcons (Control, SmartBombIcons.gd)    ← top-right, below lives
    ├── InvincibleLabel (Label)       ← shown when F1-toggled invincibility is on
    ├── Minimap (Control instance from Minimap.tscn)
    ├── ScreenFlash (ColorRect, ScreenFlash.gd)        ← Space-mode entry flash
    ├── DialogOverlay (Control instance from DialogOverlay.tscn)
    └── TitleScreen (Control instance from TitleScreen.tscn)
```

The `Camera2D` is added at runtime as a child of `Main` (sibling of `Actors`, not parented to the player). `Main._ready` creates it imperatively (`main/Main.gd:60-65`) and `Main._update_camera` writes its `global_position` every physics frame.

Every Actor is added under `$Actors`. `WaveManager.restart_game` walks `actors_root.get_children()`, frees non-player children, and instantiates the new per-wave roster directly into that node. The player is the only persistent Actor — it's created in `Main._ready` and reused across waves (`Player.restart` resets its position/velocity/state in place).

## 6. Camera & Viewport

The viewport is fixed-size **960×540** with `stretch_mode = "viewport"` and `stretch_aspect = "keep"` — letterboxing happens in the host window, never the game space. The renderer is `gl_compatibility` (works on the web export target and old GPUs).

The camera is a `Camera2D` with `position_smoothing_enabled = false`. `Main._update_camera` runs every physics frame and sets:

```gdscript
camera.global_position = Vector2(
    player.position.x - player.render_x + VIEW_WIDTH * 0.5,
    VIEW_HEIGHT * 0.5 - SCANNER_HEIGHT * 0.5)        # = 190, not 230
```

The Y is locked at the **playfield centre** (the band below the scanner), NOT the viewport centre. With `WINDOW_HEIGHT = 540`, `SCANNER_HEIGHT = 80`, `VIEW_HEIGHT = 460`, setting `camera.y = 190` puts world Y=0 at screen Y=80 (immediately below the scanner) and world Y=460 at screen Y=540 (viewport bottom). This keeps the playfield from overlapping the minimap, which lives in a `CanvasLayer` at screen Y=0–80 with an opaque background.

Pitching the ship up/down moves it visibly within the playfield rather than scrolling the world. The X formula anchors the player at screen column `render_x` while everything else is drawn at its absolute planet coordinate (the camera handles scrolling). The player itself never has its `_apply_motion` clamped horizontally (`FLAG_CLAMP_Y` covers Y only); `position.x` advances freely and `wrap_x` keeps it inside the planet.

> **Lesson from the original port:** Earlier versions of this file claimed Y was locked at viewport centre — `camera.y = VIEW_HEIGHT * 0.5 = 230`. That centred the 460-tall playfield in the 540-tall viewport, leaving 40 px of padding on top *and* bottom — and the top 40 px got eaten by the minimap. Sprites in the upper playfield disappeared under the scanner. The Monkey 2 sample avoids this by using mojox layout views to allocate disjoint scanner/play rectangles; a single Godot viewport has to offset the camera instead. See `tests/integration/test_camera.gd::test_world_y_zero_maps_to_screen_y_scanner_height` for the pinned contract.

**Why this matters for `_draw` code.** All actors draw at their own local origin (their `position`), and the camera transforms them into view. Two exceptions:

- `Lazer._draw` draws in **local** Node2D coordinates and uses `render_x0`/`render_x1` to express its trailing edge as an offset from `position` — see §13.
- `Planet._draw` reads `get_viewport().get_camera_2d().global_position` to cull mountains and stars to a viewport-wide window — see §22.

## 7. The Frame Lifecycle

Two clocks drive the game:

- **`_physics_process(_delta)`** — the gameplay tick. Runs at Godot's fixed physics step (default 60 Hz). Every `Actor` overrides this to call its own `tick()` and then `queue_redraw()`. `Main._physics_process` runs the top-level state machine (collision loop, dialog tick, pause handling). `WaveManager.update_game` is called from `Main` here, not from its own `_process`.
- **`_process(delta)`** — used only by `Planet`, `Minimap`, `LivesIcons`, and `TitleScreen` to call `queue_redraw()` (or, in TitleScreen's case, to advance the attract-mode phase timer).

`Actor._physics_process` is two lines (`actors/Actor.gd:101`):

```gdscript
func _physics_process(_delta: float) -> void:
    tick()
    queue_redraw()
```

`tick()` (lines 107–133) is a template method:

1. If `state == STATE_FRAGGING`, advance `frag_time`. While positive, the actor is in the explosion/implosion animation. When `frag_time >= 1.0` the actor switches to `STATE_DEAD`; when `frag_time <= 0` (implode-complete) it switches back to `STATE_ALIVE`. Returns early in either case.
2. Call the virtual `on_update()` (default = `_apply_motion`).
3. If `destroy_timer > 0`, decrement it and call `destroy()` at zero.
4. If `in_view` and `fire_timer > 0`, decrement; at zero, spawn a `Bullet` and roll a fresh timer in `[fire_min, fire_max]`.

The order is deliberate: state-change effects (frag, destroy) book-end the `on_update` slot so subclasses don't have to remember to honour them.

## 8. The Actor Base Class

`actors/Actor.gd` (`class_name Actor`) is the substrate every interactive entity extends. It's a `Node2D` with `_draw` overridden. ~320 lines. Worth reading top-to-bottom — it's the most important file in the project.

### 8.1 State and tags

```
state ∈ {-1=FRAGGING, 0=DEAD, 1=ALIVE}
flags : OR of FLAG_WRAP_Y(1), FLAG_CLAMP_Y(2), FLAG_AUTODESTROY(4), FLAG_X_FLIP_IMAGE(8)
actor_type : TYPE_PLAYER(1), TYPE_HUMANOID(2), TYPE_LAZER(3), TYPE_LANDER(4),
             TYPE_MUTANT(5), TYPE_BOMBER(6), TYPE_BAITER(7), TYPE_POD(8),
             TYPE_SWARMER(9), TYPE_BULLET(16), TYPE_BOMB(17), TYPE_BONUS(20)
```

The type ID is set in each subclass `_init()` and becomes the key into `ActorRegistry`'s tables. It also determines the Godot group the actor joins — see §9.

### 8.2 Instance fields and footprint

```
position    Vector2 (inherited from Node2D, used as planet-space coords)
velocity    Vector2
in_view     bool — updated each tick by _apply_motion; gates fire_timer
render_x    float — screen column where this actor would draw (player: anchor target)
coll_rect   Rect2 — AABB in planet coords, recomputed every motion step
sprite_size, sprite_offset : Vector2  — drawn extent and top-left handle offset
sprite_loaded : bool                  — false until the subclass populates the above
anim        Array[AtlasTexture]       — frames; empty triggers debug-rect fallback
anim_time, anim_speed, anim_frame_count : float, float, int
```

`sprite_offset` is typically `(-size.x/2, -size.y/2)` for a centred handle. `_draw` adds `sprite_offset` to `position` to find the top-left corner.

### 8.3 `_apply_motion()` — the default `on_update`

`actors/Actor.gd:152` is where every actor's per-tick physics happens:

1. Set `in_view = false` (computed at step 5).
2. `position += velocity`; wrap X via `World.wrap_x`.
3. Advance animation phase: `anim_time = fposmod(anim_time + anim_speed, anim_frame_count)` if there is one.
4. Bail if `sprite_loaded == false` (subclass hasn't finished initialising yet).
5. Apply Y constraint per flags:
   - `FLAG_CLAMP_Y`: clamp `position.y` to `[-sprite_offset.y, VIEW_HEIGHT - (sprite_offset.y + sprite_size.y)]`. Used by `Player` and `Mutant`.
   - `FLAG_WRAP_Y`: wrap into `[0, VIEW_HEIGHT)`. Used by `Bomber`, `Pod`, `Swarmer`, `Baiter`.
6. If this is the player, mark `in_view = true` (always) and write `GameState.scroll_x` from `position.x - render_x - VIEW_X`. Otherwise compute `render_x = World.render_x(position.x)` and set `in_view` from whether `[left_edge, right_edge]` intersects `[0, VIEW_WIDTH]`.
7. If `FLAG_AUTODESTROY` and `not in_view`, call `destroy()` and return. Used by `Bullet` and `Bonus`.
8. Update `coll_rect = Rect2(position + sprite_offset, sprite_size)`, with an X wraparound correction if the rect would cross the seam.

Subclasses that need richer behaviour override `on_update()` and either call `_apply_motion()` at the end (`Player`, `Humanoid`, `Mutant`, `Bomber`, `Baiter`, `Lander`) or substitute their own motion entirely (`Lazer` advances in render space).

### 8.4 Death — explode, implode, destroy

Three exit paths leave an actor non-`ALIVE`:

- **`explode()`** — captures the current animation frame into `frag_atlas`, sets `frag_speed = 0.01`, `frag_scale = 50.0`, transitions to `STATE_FRAGGING`. Plays the explosion sound. The next `tick()` advances `frag_time` from 0 to 1, with `_draw_frag` rendering a 3×3 block scatter. At `frag_time >= 1.0`, switches to `STATE_DEAD`.
- **`implode()`** — same mechanic but reversed: starts at `frag_time = 1.0` with `frag_speed = -0.01`, so the actor *materialises* from a scattered cloud. When `frag_time <= 0` the actor returns to `STATE_ALIVE`. Used only by `Baiter` to give it a "warp-in" appearance.
- **`destroy()`** — skip the animation. Decrements registry count if it was alive; sets `STATE_DEAD`. Used for projectiles and short-lived actors. `schedule_destroy(n)` arms `destroy_timer` to fire `destroy()` after `n` ticks.

`STATE_DEAD` actors stay in the tree until something frees them. `WaveManager.restart_game` does the cleanup at wave boundaries. Within a wave, dead actors are *cheap*: `_draw` early-returns and the collision loop skips `state <= 0` (`Main._collide_actors` and `_apply_motion` both guard on this).

### 8.5 The frag scatter (`_draw_frag`)

`actors/Actor.gd:276` walks the captured `frag_atlas.region` in 3-pixel steps (the centre column of each 3×3 block lands on `ix, iy ∈ {1, 4, 7, …}`). For each block:

- Pick a noise value from the shared `Actor.frag_noise` table (4096 entries, pre-rolled at class-init to `randf_range(1.0, 1.5)`).
- Multiply by `frag_scale * frag_time + 1.0` to get the scatter distance.
- Offset from the sprite centre by `(ix - w/2, iy - h/2)` times that distance.
- Blit a 3×3 source region from the atlas to a 3×3 destination at the scattered position.

The shared frag-noise table is the trick that makes the explosion deterministic in feel (always scatters with the same pattern) without per-actor allocation. For an actor with no `anim` populated (the debug-render fallback path), `_draw_frag` falls back to a fading hollow rectangle.

### 8.6 The `_draw` decision tree (`actors/Actor.gd:262`)

```
if state == STATE_DEAD or not sprite_loaded : return
if state == STATE_FRAGGING                  : _draw_frag()  ← always wins
if anim.is_empty()                          : _draw_debug_rect()
else                                        : _draw_sprite()
```

`_draw_sprite` picks frame `anim[int(anim_time) % anim.size()]` and `draw_texture_rect_region`s it. When `FLAG_X_FLIP_IMAGE` is set, the destination rect's width is negated and the X anchor shifts by `sprite_size.x` — Godot's `draw_texture_rect_region` interprets negative width as a horizontal mirror, so no texture duplication is needed.

`_draw_debug_rect` is a coloured solid block used only when an actor hasn't been wired up to the atlas. None of the shipped actors hit it.

## 9. ActorRegistry — Tables and Groups

`globals/ActorRegistry.gd` holds four dictionaries keyed by `actor_type`:

- `counts`: `int → int` — live count per type. `register()` increments at `_ready`; `decrement()` runs on `destroy`/`explode`.
- `blip_colors`: `int → Color` — minimap dot color. Filled by `Main._install_blip_colors`. Bullet, Bomb, Bonus, Lazer are deliberately absent (no blip).
- `actor_points`: `int → int` — score award when this type is killed. Filled by `Main._install_actor_points`.
- `collision_matrix`: `int → Array[int]` — for each *attacker* type, the list of *target* types it can collide with. Filled by `Main._install_collision_matrix`. Asymmetric:
  - `PLAYER → [LANDER, BULLET, MUTANT, BOMBER, BOMB, BAITER]` (things that kill the player on touch)
  - `LAZER  → [HUMANOID, LANDER, MUTANT, BOMBER, POD, SWARMER, BAITER]` (things the beam hits — note humanoid is "hit" so the falling rescue trigger works)
  - `HUMANOID → [PLAYER]` (mid-fall rescue catch)

### 9.1 Groups instead of explicit lists

`Actor._ready` adds each instance to **two** Godot groups: `&"actors"` (everything) and `ActorRegistry._group_name_for(actor_type)` (`actor_2` for `TYPE_HUMANOID`, etc.). The minimap and the collision loop iterate these groups via `get_tree().get_nodes_in_group(...)`. This keeps lookup O(N_of_type) without maintaining a hand-rolled list. `ActorRegistry.find_random(type, with_state)` walks the group once from a random starting index — used by `Lander` to pick a target humanoid.

## 10. The Sprite Atlas

`actors/Sprites.gd` is a `class_name Sprites extends Object` static helper. It preloads `assets/sprites/stargatesprites.png` once at class init and exposes per-actor `Array[AtlasTexture]` constants:

```gdscript
static var PLAYER_ANIM   = grab_anim( 44,  27, 30, 12, 1,  0)
static var HUMANOID_ANIM = grab_anim(164,   1,  6, 16, 2, 36)
static var LANDER_ANIM   = grab_anim(204, 169, 18, 16, 4, 60)
static var MUTANT_ANIM   = grab_anim(  0,   1, 18, 16, 1,  0)
static var BOMBER_ANIM   = grab_anim(308,   0, 12, 16, 4, 52)
static var BAITER_ANIM   = grab_anim(338, 144, 22,  8, 4, 68)
static var POD_ANIM      = grab_anim(112,   0, 14, 14, 1,  0)
static var SWARMER_ANIM  = grab_anim(  0,  26, 10,  8, 1,  0)
static var BULLET_ANIM   = grab_anim(578,   0,  6,  6, 1,  0)
static var BOMB_ANIM     = grab_anim(542,   1,  6,  6, 2, 36)
static var BONUS_ANIM    = grab_anim( 68, 101, 22, 10, 1,  0)
```

`grab_anim(x, y, w, h, count, pitch)` builds `count` `AtlasTexture` frames stepping `pitch` pixels horizontally. `grab_image(x, y, w, h)` is the single-frame helper. Static so there's no autoload entry and no editor-imported `.tres` files — if the atlas is replaced, this one file changes and every actor follows.

Each Actor subclass references these arrays in `_init()` (e.g. `anim = Sprites.LANDER_ANIM`). `Actor._draw_sprite` indexes `anim[int(anim_time) % anim.size()]`.

The atlas-loaded texture's `default_texture_filter = 0` (set in `project.godot [rendering]`) gives nearest-neighbour pixel scaling — important so the small sprite frames stay crisp under any window scale.

## 11. Collision

`Main._collide_actors` (`main/Main.gd:203`) is the collision loop. Runs once per `_physics_process` during `GameMode.PLAYING` (suppressed in `DIALOG` and `PAUSED`). It walks the asymmetric matrix:

```gdscript
for actor_type in ActorRegistry.collision_matrix.keys():
    var targets = ActorRegistry.collision_matrix[actor_type]
    var attackers = get_tree().get_nodes_in_group(_group_name_for(actor_type))
    for a in attackers:
        if a.state <= 0 : continue
        for target_type in targets:
            var defenders = get_tree().get_nodes_in_group(_group_name_for(target_type))
            for t in defenders:
                if t.state <= 0 : continue
                if a.coll_rect.intersects(t.coll_rect):
                    a.on_collide(t)
                    if a.state <= 0 : break
```

It uses **manual AABB intersect**, not `Area2D`. Why: the matrix is asymmetric (only listed pairs fire), the AABB shape is already maintained by `_apply_motion`, and Area2D would require a `.tscn` and `CollisionShape2D` child for every actor. With 60-some live actors per wave the O(attackers × matrix-fanout × defenders) loop runs in microseconds.

`a.coll_rect` and `t.coll_rect` are in planet space — the wraparound correction in `_apply_motion` (`actors/Actor.gd:194-197`) handles the seam by sliding the rect left by `PLANET_WIDTH` if it would cross. Note this means an actor straddling the seam will *not* collide with one on the other side; in practice no spawn places enemies on the seam so this hasn't surfaced as a gameplay issue.

### 11.1 Collision handlers

Every Actor has two collision hooks:

- `on_collide(other)` — fired by the loop when this actor is the *attacker* in the matrix. Default: kills `other`, then explodes self. `Player`, `Lazer`, and `Humanoid` override (see their sections).
- `on_killed()` — called by `on_collide(self)` of an attacker. Default: `explode()`. `Lander` overrides to cancel a pending humanoid abduction; `Pod` overrides to spawn the eight-swarmer burst before exploding.

## 12. The Player (`actors/player/Player.gd`)

The persistent ship. Spawned once in `Main._ready`, reused across waves via `Player.restart`. Lives at `position = (PLANET_WIDTH/2, VIEW_HEIGHT/2)` on restart with zero velocity and `direction = 1.0`.

### 12.1 Movement model

Three inputs, each polled in `on_update`:

- **Pitch** (`pitch_up`/`pitch_down`): low-pass approach toward target Y velocity. `velocity.y += (±4 - velocity.y) * 0.2` when held; `velocity.y *= 0.3` when released (snappy stop).
- **Reverse** (`reverse`, rising-edge): flips `direction`; toggles `FLAG_X_FLIP_IMAGE` so the sprite flips.
- **Thrust** (`thrust`): `velocity.x += (direction * 10 - velocity.x) * 0.025` when held; `velocity.x *= 0.99` when released (long coast).

`FLAG_CLAMP_Y` keeps the ship inside the playfield vertically. Horizontal motion is unbounded — the player crosses the seam freely.

### 12.2 `render_x` anchor — velocity-biased

The player is the only Actor that writes its own `render_x` instead of computing it from world coordinates. `Player.on_update` (`actors/player/Player.gd:84-91`):

```gdscript
var rx: float
if direction > 0:
    rx = DEFAULT_RENDERX + max(velocity.x * 16, 0.0)        # 144 + lead-time when moving right
else:
    rx = VIEW_WIDTH - DEFAULT_RENDERX + min(velocity.x * 16, 0.0)
var dx = clamp(rx - render_x, -4.0, 4.0)
render_x += dx
```

So when the ship accelerates rightward, the camera "lags": the ship visibly drifts to the right side of the viewport, exposing more world ahead of it. When it reverses, `direction = -1` and the anchor flips to the right edge, giving the same look mirrored. The `clamp(... -4, 4)` rate-limits the anchor change so the camera doesn't jump.

Recall §6: `Main._update_camera` derives camera X from `position.x - render_x`, so this Player-side anchor adjustment *is* what controls camera framing.

### 12.3 Fire & scoring

`fire` (rising-edge) spawns a `Lazer` sibling under `$Actors`. `Audio.play("laser", -6.0)` plays the shoot sample.

`Player.add_points(points)` increments `score` and grants a free life on every 10,000-point crossing using integer-division banding: `if score / 10000 != bands_before: lives += 1`. The bands_before check is *required* — a naive `if score % 10000 < points` would miss spans that cross a band by exactly the score increment.

### 12.4 Collision

`Player.on_collide(actor)` kills the enemy, awards `ActorRegistry.actor_points[actor.actor_type]`, then explodes — unless `invincible` is set. `invincible` is the F1-toggle debug aid (`Main._input`, `actors/player/Player.gd:117-121`) — collisions still kill enemies and score points, but the player doesn't blow up. Useful for inspecting late-wave state. The current invincibility status is shown in the HUD via `InvincibleLabel` (cyan, top-right).

## 13. The Lazer (`actors/lazer/Lazer.gd`)

A horizontal beam fired by the player. Lives for ~60 ticks (until its leading edge exits the view) then destroys itself. The only actor that uses a **custom procedural `_draw`** — the beam is not an atlas sprite.

### 13.1 Motion

Two render-space anchors: `render_x0` (leading edge, advances at 16 px/tick) and `render_x1` (trailing edge, advances at 11.2 px/tick — 70% speed). The visual is a stretching rectangle between them.

```
render_x0 += render_vx                            # +16 or -16
position.x = World.planet_x(render_x0)            # leading edge → planet space
render_x1 += render_vx * 0.7                      # trailing edge lags
if render_x0 < 0 or render_x0 >= VIEW_WIDTH: destroy()
```

`coll_rect` is computed in planet coords from `min/max(planet_x(x0), planet_x(x1))` with a 2-pixel-tall height.

### 13.2 Custom `_draw` and the wrap-seam bug history

`Lazer._draw` draws **in local Node2D coordinates**, not in screen pixels. The Node's `position.x` is already the world position of the leading edge (set every tick by `World.planet_x(render_x0)`). The trailing edge sits `render_x1 - render_x0` units away in screen-space (negative when right-bound, positive when left-bound).

The current renderer splits that span into a **3-dash pattern** (Williams *Defender* 1980's CRT-era streak look, per `docs/vendor/defender-arcade.md` §2): one leading dash at 2× length in `Color.YELLOW` + two trailing dashes at 1× length in `Color(0.77, 0.77, 0)`. The dimmer trailing colour is `1/1.3` of leading — saturated yellow cannot be *brightened*, so trailing is dimmed instead to land the requested 1.3× contrast. Two 6 px gaps separate the dashes. Below the `_MIN_DASH_WIDTH = 14 px` threshold (freshly-spawned beam still building length) the renderer falls back to a single solid bar so the weapon stays visible during the first few ticks.

There was a wrap-seam regression where an earlier formula tried to convert render-x back to world-x manually (`render_x0 + GameState.scroll_x + VIEW_X`) and missed the `wrap_x` that `World.planet_x` applies internally. When the player crossed the seam, the beam would render ±PLANET_WIDTH off-screen. `tests/playtest/playtest_lazer_wrap_seam.gd` is the regression test. Don't reintroduce manual render→world math here — use `position.x` (which is already in planet space) plus a local offset.

### 13.3 Collision

`Lazer.on_collide(other)` kills `other`, awards points to the firing player via `player.add_points(...)`, then `destroy()`s (no explosion animation — beams just disappear).

## 14. The Humanoid (`actors/humanoid/Humanoid.gd`) — 5-state FSM

The McGuffin entity. Ten spawn at the start of every wave (`WaveManager.restart_game`), positioned at random planet-X with `position.y = mountain_y(x)` (sat on the surface).

```
STATE_IDLE         walking around on the mountains with small i_velocity drift
STATE_UNDER_ATTACK frozen in place (set by a homing Lander)
STATE_PICKED_UP    being carried up by a Lander (matches lander.i_velocity)
STATE_FALLING      humanoid is in free-fall (lander destroyed mid-abduction)
STATE_RESCUED      latched to player (player caught the falling humanoid)
```

Transitions are driven externally — `Lander` writes `humanoid.state = UNDER_ATTACK`, `PICKED_UP`, etc. — except `FALLING → IDLE` (humanoid lands on mountain) and `RESCUED → IDLE` (player carries it down), which the humanoid runs itself.

### 14.1 Per-state behaviour

- **IDLE**: `position.y = mountain_y(x)`; `velocity = i_velocity` (small horizontal drift).
- **UNDER_ATTACK**: `velocity = (0, 0)`. Lander is locked on but hasn't reached it yet.
- **PICKED_UP**: `velocity.x = 0`; `velocity.y = -lander.i_velocity.y` (rises *with* the lander).
- **FALLING**: gravity-like Y acceleration (`velocity.y += 0.01`, clamping the initial drop to 0). When the humanoid's Y reaches `mountain_y(x)`, snap to the surface and transition to IDLE.
- **RESCUED**: latched at `position.x = player.position.x`, slightly below the ship; when the player descends to the surface, the humanoid lands at `mountain_y(x)` and transitions to IDLE — and a `Bonus` actor is spawned, awarding 500 points.

`Humanoid.on_collide` only fires while FALLING — the collision matrix entry `HUMANOID → [PLAYER]` means humanoids "collide with" the player only when the player flies into a falling one. The handler latches the humanoid to the player (`state = RESCUED`) and spawns an immediate `Bonus` for the mid-air catch.

## 15. The Lander (`actors/lander/Lander.gd`) — 4-state FSM

The primary threat. Hunts humanoids; carries them to the top of the screen to convert them into mutants. The wave-completion condition depends on landers being killed faster than they can finish abductions.

```
STATE_IDLE       hovering, looking for an idle humanoid
STATE_HOMING     moving toward a locked humanoid; hover at hover_h above terrain
STATE_ATTACKING  descending vertically onto the humanoid
STATE_PICKINGUP  carrying humanoid upward; explodes self at screen top → spawns Mutant
```

### 15.1 Velocity blend by difficulty

In `_init`, `i_velocity` is set by interpolating two random ranges by `GameState.difficulty`:

```gdscript
var v1 = Vector2(randf_range(0.5, 1), randf_range(0.5, 1))   # easy
var v2 = Vector2(randf_range(2,   3), randf_range(2,   3))   # hard
i_velocity = v1.lerp(v2, GameState.difficulty)
```

So a wave-1 lander moves slowly; by wave 20+ it's fast. Difficulty = `sqrt(min((wave-1)/20, 1))`, capped at 1.0 (see §23).

`hover_h` is the lander's preferred altitude above the terrain — random `[48, 96]` pixels. In IDLE/HOMING, the lander tries to keep its `position.y` at `mountain_y(x) - hover_h`.

### 15.2 Per-state behaviour

- **IDLE**: drift at `i_velocity.x`; `velocity.y` corrects toward hover altitude. Search for a `Humanoid` in `STATE_IDLE` via `ActorRegistry.find_random(TYPE_HUMANOID, IDLE)`. On find → HOMING.
- **HOMING**: same velocity. When horizontal proximity to the humanoid drops below `i_velocity.x`, set `humanoid.lander = self`, `humanoid.state = UNDER_ATTACK`, transition to ATTACKING.
- **ATTACKING**: descend at `velocity = (0, i_velocity.y)`. When the lander's bottom reaches the humanoid's top: set `humanoid.state = PICKED_UP`, transition to PICKINGUP, play `Audio.play("powerup", -3.0)`.
- **PICKINGUP**: ascend at `velocity = (0, -i_velocity.y)`. When the humanoid's top reaches `y <= 0`: explode the humanoid (it's now off-screen), spawn a `Mutant` at the lander's position, explode the lander.

If the humanoid is killed by a lazer while UNDER_ATTACK/PICKED_UP, the lander reverts to IDLE. If the lander is killed mid-abduction, it sets the humanoid back to IDLE (still on the ground) or FALLING (already off the ground) before exploding — see `on_killed` (`actors/lander/Lander.gd:116`).

### 15.3 Fire timer

Set in `_init`: `set_fire_timer(150, 50)` — easy=150, hard=50, so at difficulty=0 the bullet interval is `[0, 150]` and at difficulty=1 it's `[0, 50]`. The base `tick()` handles the actual bullet spawn — see §20.

## 16. The Mutant (`actors/mutant/Mutant.gd`)

Aggressive pursuit enemy. Spawned when a lander completes an abduction (the lander's `STATE_PICKINGUP` reaches `y <= 0`). Position-initialized at the parent lander's location, then accelerates toward the player.

```gdscript
velocity.x = (dx > 0) ? i_velocity.x : -i_velocity.x
velocity.y = (dy > 0) ? i_velocity.y : -i_velocity.y
```

…where `dx = World.delta_x(self.x, player.x)` and `dy = player.y - self.y`. So the mutant always moves *toward* the player.

### 16.1 Anti-cheese Y inversion

`Mutant.on_update` has a clever final clause (`actors/mutant/Mutant.gd:60-63`):

```gdscript
var facing = (player.direction > 0) != (dx > 0)
if facing and abs(dx) > abs(dy):
    velocity.y = -velocity.y
```

When the player and mutant are converging horizontally (player facing one way, mutant on the corresponding side) AND the X distance dominates Y, **flip Y**. The mutant deliberately doesn't fly straight into the player's line of fire — it dodges vertically. Without this clause the player can park, point in one direction, and pick off all mutants as they line up; with it the mutants weave above/below.

`FLAG_CLAMP_Y` keeps mutants inside the playfield. `set_fire_timer(50, 10)` — quick bursts at high difficulty.

## 17. The Bomber & The Bomb

### 17.1 Bomber (`actors/bomber/Bomber.gd`)

Horizontal patroller. Spawns in the upper half of the planet with random `velocity.x ∈ [1, 2]` (sign random). Tracks the player's altitude via slow acceleration (`velocity.y += 0.01 * sign(player.y - self.y)`, capped at ±1). When close vertically (`|dy| < 32`) and visible, *queues a burst* of 1–4 bombs (`bombing = randi_range(1, 4)`). While `bombing > 0`, drops one bomb every 10–30 ticks. Note the structure: in-burst countdown takes priority; the new-burst trigger only fires when `bombing == 0`. So a bomber finishes its current burst before starting another.

### 17.2 Bomb (`actors/bomb/Bomb.gd`)

23 lines. `setup(bomber)` snaps to the bomber's position, calls `schedule_destroy(300)` — bombs self-vanish after 300 ticks if nothing kills them first. No movement, no fire timer. The Bomb-Player matrix entry kills the player on contact.

## 18. Pod & Swarmer

### 18.1 Pod (`actors/pod/Pod.gd`)

Slow-drifting, almost-stationary target. Velocity is `randf_range(-0.002, 0.002)`. Worth 1000 points — the most expensive single kill in the game. Lives anywhere in the upper 75% of the planet.

The trick: `Pod.on_killed` spawns **eight Swarmers at the pod's position** before letting the base class explode:

```gdscript
func on_killed() -> void:
    for i in 8:
        var s = Swarmer.new(); s.setup(self); add to actors
    super.on_killed()
```

So killing a pod releases a cloud of fast erratic enemies. Risk/reward balance is heavily reward-on-paper, risk-in-practice.

### 18.2 Swarmer (`actors/swarmer/Swarmer.gd`)

The mechanically simplest enemy. `setup(pod)` snaps to pod position (or random if `pod == null`); `velocity = World.random_velocity()` (random unit vector). No state, no AI — it just drifts. `FLAG_WRAP_Y` so it bounces around the playfield indefinitely.

## 19. Baiter (`actors/baiter/Baiter.gd`)

Pressure mechanic. Doesn't spawn at wave start — instead, `WaveManager.warp_baiter` spawns one when `GameState.baiter_timer` hits zero, and each spawn halves the next interval (`init_baiter_timer = init_baiter_timer / 2 + randi() % 300`). So the longer a wave drags, the faster baiters arrive — punishes camping.

Behaviour: timer ticks down (`60 - 120` per recompute). When zero AND in view, **resample** velocity from the player vector:

```gdscript
velocity = Vector2(World.delta_x(self.x, player.x), player.y - self.y).normalized() * SPEED
velocity.x += player.velocity.x       # target-leading
```

Between recomputes, velocity stays fixed — gives baiters their characteristic "darting" feel. They look smooth, not homing.

Baiter calls `implode()` in `_init` — it materialises from a frag cloud rather than appearing instantly. Visually identifies it as a wave-progression spawn vs. a wave-start spawn.

`set_fire_timer(150, 15)` — very fast at high difficulty.

## 20. Bullet (`actors/bullet/Bullet.gd`)

Enemy projectile. Not spawned directly — `Actor.tick` auto-spawns one when `fire_timer` hits 0 and the actor is in view (`actors/Actor.gd:129-133`). The spawning code calls `spawn_bullet()` which `Bullet.new()` + `setup(self)` + adds as a sibling under `$Actors`.

`Bullet.setup(shooter)` snaps to shooter position, aims at `GameState.current_player` with normalized direction × SPEED (4 px/tick), then **adds `player.velocity.x` to the bullet velocity** — target-leading. A moving player will outrun a non-leading bullet; this evens the engagement.

`FLAG_AUTODESTROY` cleans up bullets that leave the view. The 300-tick timeout is a safety net.

## 21. Bonus (`actors/bonus/Bonus.gd`)

Score popup. Spawned when (a) a Lander successfully picks up a humanoid (rare path — see §15), (b) a player catches a falling humanoid (the common rescue path — see §14), or (c) Humanoid's RESCUED→IDLE transition (the "carried home" rescue). The 500-point award happens *as a side effect of construction*: `Bonus.setup(player)` calls `player.add_points(500)`. The visible Bonus actor is mostly cosmetic — a 22×10 yellow icon that drifts away with the player's velocity for 200 ticks before auto-destroying.

`FLAG_AUTODESTROY` removes it if it leaves the viewport.

## 22. Planet — Mountains & Stars (`world/Planet.gd`)

### 22.1 Mountain heightmap

`Planet.generate_mountains()` (`static`, runnable without scene tree — so tests can call it directly) produces a `PackedFloat32Array` of length `PLANET_WIDTH = 3680`. The walk:

```
y starts at PLANET_HEIGHT - 16 (444), dy = -1
for x in [0, PLANET_WIDTH - 160):
    m[x] = y - 1
    flip dy with probability (0.01 in first half, 0.10 in second half)
    y += dy
    if y outside [PLANET_HEIGHT-160, PLANET_HEIGHT-16]: flip dy
```

The "tail ramp" (last 160 entries) forces `y` back up to `PLANET_HEIGHT - 16` so that `mountains[0]` ≈ `mountains[PLANET_WIDTH-1]` — the seam is height-continuous. Without the ramp the cylindrical wrap would show a visible cliff.

`Planet._ready` calls `generate_mountains()` and writes the result to **`World.mountains`** (the autoload field). Any actor that needs ground level reads `World.mountain_y(x)` (Humanoid and Lander). Tests set `World.mountains` directly to a known synthetic array in `before_test()`.

### 22.2 Starfield

`generate_stars()` produces 100 `{color, x, y}` dictionaries. Color is a normalized RGB vector (uniform-sphere), so stars are evenly distributed across the colour gamut. Position is random within a single VIEW_WIDTH-wide tile.

### 22.3 Draw — tile + cull

`Planet._draw` reads the active `Camera2D.global_position`, computes a `[cam_x - half_w, cam_x + half_w]` window, and:

- Fills the sky (slightly-blue near-black `Color(0, 0, 0.05)`) across that window.
- Iterates `x in [start_x, end_x]` and draws a 2×2 brown dot at `(x, mountains[wrap_x(x)])`. **Draws at the un-wrapped world X** so the wrap repeats cleanly across the seam.
- Tiles stars across 3 contiguous VIEW_WIDTH-wide bands centred on the camera, skipping any star that would render behind the mountains (its `y >= mountains[wrap_x(sx)]`).

Drawing 960 mountain columns plus ~300 stars per frame is negligible cost — no point pre-rendering to a pixmap.

## 23. WaveManager (`world/WaveManager.gd`)

The wave lifecycle. Owns the per-wave roster counters in `GameState` and the two phase-transition flags. Methods organised by role.

> See [`waves.md`](waves.md) for the survival guide, concrete per-wave numbers (waves 1–21+), and a walkthrough of the three test files that cover the wave system.

### 23.1 `compute_for_wave(wave)` — static, the difficulty curve

Pure write to `GameState`. Reproduces the per-wave roster:

```
attack_wave        = wave
difficulty         = sqrt(min((wave - 1) / 20, 1))
active_humanoids   = 10 if wave % 5 == 0 else (carried over)
active_landers     = 0  (carried over by landers_to_warp)
DEFENDER_ROSTER    = [[15,0,0],[20,3,1],[20,4,3],[20,5,4]]   # waves 1, 2, 3, 4+
(landers_to_warp, active_bombers, active_pods) = DEFENDER_ROSTER[mini(wave-1, 3)]
active_mutants     = 0
active_swarmers    = 0
init_baiter_timer  = round(2400 - 1200 * difficulty)
baiter_timer       = init_baiter_timer
```

So wave 1 is a 15-lander tutorial; waves 2 and 3 ramp through Bombers and Pods; wave 4 onward holds at 20/5/4 — the Williams *Defender* 1980 shape. Difficulty maxes at wave 21+, scaling velocity/fire-rate inside actors. Humanoids regenerate to 10 every fifth wave (forgiving the player after surviving losses).

`static` so it can be unit-tested without `actors_root` (see `tests/unit/test_wave_progression.gd`).

### 23.2 `start_new_game(actors_root)`

Called from `Main._on_title_start_pressed`. Resets `attack_wave = 0` and `active_humanoids = 10`, sets both phase flags, and calls `restart_game` — which will then bump to wave 1 and spawn the roster.

### 23.3 `restart_game(actors_root)`

The wave-boundary entrypoint. Called when entering a wave (start-of-game OR `DialogOverlay.expired` after a WAVE_COMPLETE dialog) AND when respawning after death (no dialog — instant restart).

1. If `player_killed`, decrement `player.lives`.
2. If `attack_wave_complete`, advance to next wave via `compute_for_wave(attack_wave + 1)`.
3. Clear both flags.
4. **Free all non-player children of `actors_root`**, reset `ActorRegistry.counts`, re-register the player.
5. Reset player state (alive, frag cleared, restart() to centre of planet), zero `scroll_x`.
6. Instantiate the per-wave roster: humanoids on the mountains, landers/mutants/bombers/pods/swarmers in their default-randomised positions.

### 23.4 `update_game(actors_root)` — the per-tick driver

Called from `Main._physics_process` during `PLAYING` (also during `DIALOG`, but early-returns on flag check):

1. `warp_baiter(actors_root)` — decrement `baiter_timer`; at zero, spawn one Baiter and halve the next interval.
2. `warp_landers(actors_root)` — if `landers_to_warp > 0` and either no landers are alive or `lander_warp_timer <= 0`, spawn `min(5, landers_to_warp)` new landers and reset cooldown to 600 ticks.
3. If `player_killed || attack_wave_complete`: return (the dialog phase takes over).
4. Resync `active_*` counters from `ActorRegistry.count(type)`.
5. Set `player_killed = true` if `player.state == STATE_DEAD`.
6. Set `attack_wave_complete = true` if player is still alive AND `active_enemies + landers_to_warp == 0` (no live enemies *and* no pending lander warps).

So a wave ends as soon as the last enemy dies and no more landers are queued — the player gets the "ATTACK WAVE N COMPLETE" dialog.

## 24. Game-Mode State Machine

`Main` carries a five-state enum (`Main.gd:17`):

```
GameMode = { TITLE, PLAYING, DIALOG, PAUSED, DEMO }
DialogKind = { WAVE_COMPLETE, GAME_OVER }
```

Top-level transitions:

```
                            Space
   TITLE  ────────────────────────────────────────► PLAYING
     ▲ │                                              │
     │ │  10 s idle                                   │
     │ ▼                                              │
     │ DEMO ─── Space ─────────────────────────────► PLAYING (fresh)
     │  │
     │  └── any other input ──┐
     │                        ▼
     └────────────────────── TITLE
     ▲                                                │
     │                                  wave cleared  │
     │                                                ▼
     │                          DIALOG(WAVE_COMPLETE) ──fade done──► PLAYING(next wave)
     │
     │  death, lives==0
     │                                player_killed && lives > 0
     │                                ─────────────────► (no dialog) PLAYING(same wave, fresh player)
     │
     └── DIALOG(GAME_OVER) ◄────── death, lives == 0
                  ▲
                  │  fade done → TITLE
                  └──

  any of PLAYING / DIALOG  ───────  pause press ────► PAUSED
                                       (toggles back)
```

### 24.1 PLAYING

`Main._physics_process` calls `wave_manager.update_game`, then `_collide_actors` (only if no phase flag is set), then `_update_camera`. After that, checks flags:

- `attack_wave_complete` → `_enter_dialog(WAVE_COMPLETE)`
- `player_killed`:
  - `lives > 0` → `wave_manager.restart_game(actors_root)` immediately (no dialog)
  - `lives == 0` → `_enter_dialog(GAME_OVER)`

### 24.2 DIALOG

`update_game` and `_update_camera` still run; collision is suppressed (the explicit `_collide_actors` is gated above). `DialogOverlay.tick()` decrements its timer and ramps the black background alpha from 0 → 1. When the timer expires, `expired` signal fires `_on_dialog_expired`:

- `WAVE_COMPLETE` → `wave_manager.restart_game` + back to PLAYING.
- `GAME_OVER` → `_enter_title()`.

Score persistence happens *before* the dialog fade in `_enter_dialog(GAME_OVER)`: `HighScores.add_score(player.score)` is called immediately so a top-5 finish is saved even if the player force-quits during the fade.

### 24.3 PAUSED

Triggered by the `pause` action (P / gamepad Start — Esc was deliberately unbound because Safari intercepts it to exit HTML5 fullscreen). True hard-pause — every PAUSABLE node halts.

**Architecture.** `Main.process_mode = PROCESS_MODE_ALWAYS` so its `_physics_process` keeps running during pause (needed to poll for the unpause press + Q-to-quit). All direct children of `Main` (Planet, Actors, WaveManager, HUD, Camera) are explicitly set to `PROCESS_MODE_PAUSABLE` in `Main._ready` so they halt when the tree pauses. New Actors spawned under `actors_root` inherit PAUSABLE from there and halt automatically. `_enter_pause()` sets `get_tree().paused = true`; `_exit_pause()` clears it.

This is the corrected version of a long-standing latent bug: the original implementation only flipped `mode = PAUSED` and gated Main's top-level orchestration (`update_game`, collision, camera) on the mode, but never paused the scene tree. Each Actor's individual `_physics_process` therefore kept running — sprites and enemies continued moving "behind" the overlay. The regression `tests/playtest/playtest_pause::test_pause_actually_halts_actors` pins the player's position across a 30-frame wait under pause and would have caught the original bug (which the original pause tests didn't, because they only checked `mode` and overlay visibility).

`_pause_resume_mode` remembers whether to return to PLAYING or DIALOG. Pause input uses rising-edge tracking (`_pause_held`) so a held key only triggers once — same pattern as `Player.fire_held` and `_start_game_held`. The overlay reuses `DialogOverlay` to show the full controls listing (`Main._PAUSE_TEXT`) over a 50% black background. `_enter_pause` expands DialogOverlay's TextLabel rect vertically (default 80px → 400px) so the multi-line controls block fits; `_exit_pause` and `_exit_pause_to_title` restore the default rect so subsequent wave-complete / game-over dialogs render at their compact size.

**Q quits to title.** While in PAUSED, the `quit_to_title` action (bound to `Q`) calls `_exit_pause_to_title()` — unpauses the tree, transitions to TITLE. Score is discarded; the run ends without being added to the high-score table (arcade convention: only deaths record scores).

### 24.4 TITLE

`title_screen` becomes visible; `score_label` hides. Rising-edge polling on `start_game` triggers `_on_title_start_pressed` which:

1. Hides the title; shows the score label.
2. Zeros `player.score` and `player.lives = 3`.
3. Calls `wave_manager.start_new_game(actors_root)` (which sets the flags and calls `restart_game` to spawn wave 1).
4. Mode becomes `PLAYING`.

The rising-edge tracker (`_start_game_held`) is reset on title-entry to whatever the current key state is — so a held Space at the game-over moment doesn't auto-skip the title.

**Idle timer.** While TITLE is active, `_idle_timer` accumulates whenever no wake action (any gameplay or system input — see `_DEMO_WAKE_ACTIONS`) is held. At `DEMO_IDLE_THRESHOLD_SEC` (default 6.0s — a `var`, not a `const`, so tests can shorten it), `_enter_demo()` fires.

### 24.5 DEMO

CPU-controlled attract mode — what Williams *Defender* 1980 arcade cabinets played to draw passers-by. Triggered by 6s of TITLE idle. The bot plays wave 1 forever (no progression); any user input exits.

**Architecture.** Composition, not subclass: `Player.bot_controller: BotController` is a `RefCounted` helper whose `decide(player) -> BotIntent` is called from `Player._read_intent()`. When the field is set, the intent shape (pitch / thrust / reverse_request / fire_request / hyperspace_request / smart_bomb_request) is translated to the same dict shape `on_update` would read from `Input.is_action_pressed`. One code path; the human and bot share render_x bias, hyperspace tick-down, smart-bomb tick-down, and the rising-edge `*_held` debouncers (`actors/player/Player.gd::_read_intent`, `::on_update`).

**AI priority queue** (`actors/player/BotController.gd::_select_target`). Walked top-to-bottom; first match wins:

1. Lander STATE_PICKINGUP — about to convert a humanoid into a Mutant.
2. Humanoid STATE_FALLING — rescue catch (Step 3 polish; takes precedence over reactive defence).
3. Lander STATE_ATTACKING.
4. Mutant within 200 px — immediate threat.
5. Baiter in view.
6. Bomber within ±64 px altitude band.
7. Lander STATE_HOMING.
8. Lander STATE_IDLE.
9. Swarmer (cleanup).
10. Pod — deliberately skipped (shooting bursts 8 Swarmers, net loss).

**Lead firing.** `_steer_toward(player, target)` aligns by predicted Y, not current Y:

```
time_to_impact = abs(dx) / 16.0          # lazer speed from Lazer.gd:27
predicted_y    = target.position.y + target.velocity.y * time_to_impact
fire           = aligned with predicted_y within ±8 px AND target in front
```

Reverse uses ±40-px hysteresis to avoid jitter near the player; pitch uses a ±4-px deadband.

**Space-mode suppression** (`world/WaveManager.gd::update_game`). After the registry count-sync, when `GameState.demo_active`:

- If `active_humanoids < 10`, spawn replacements at random ground positions (same pattern as `restart_game`).
- If `landers_to_warp == 0 and active_landers <= 1`, refill `landers_to_warp = 15` and zero the warp timer.

That keeps both counts non-zero, so the Space-mode entry detection and the `attack_wave_complete` latch never fire naturally. Belt-and-suspenders: the Space-mode trigger also has `not GameState.demo_active` in its guard, and the DEMO branch in `Main._physics_process` resets `attack_wave_complete = false` + calls `restart_game` if it ever latches anyway.

**Audio mute.** `Audio.demo_mute` early-returns from `Audio.play(...)` so the bot's laser firing doesn't turn the title into a concert. Set true on `_enter_demo`, false on `_exit_demo`. Affects all sounds during DEMO (laser, explosion, powerup) — chosen over per-call silencing because there's no sound we'd want playing during attract.

**Title overlay during DEMO.** The TitleScreen stays visible at `modulate.a = 0.3` so the TERRA SENTINEL wordmark anchors the screen while the bot plays beneath. `TitleScreen.demo_overlay = true` swaps `_render_current_phase` to the minimal `DEMO_OVERLAY_BBCODE` (wordmark + "Press Space to start") — the full controls table would be illegible over the playfield.

**Transitions:**
- `start_game` (rising edge) → `_exit_demo()` + `_on_title_start_pressed()` → PLAYING (fresh game).
- Any other wake action → `_exit_demo_to_title()` → TITLE.

`_exit_demo()` clears `bot_controller`, restores `invincible` to `Main.START_INVINCIBLE`, flips `GameState.demo_active = false` and `Audio.demo_mute = false`, restores the title to full opacity, and zeros `_idle_timer`.

## 25. UI Layer

All UI lives inside a single `CanvasLayer` named `HUD` in `Main.tscn`. The HUD is eight nodes:

The arcade HUD's three chrome elements — a thin dark-purple outline around the scanner, a horizontal dark-purple line bounding the bottom of the top status strip, and a white view-indicator inside the scanner marking the visible playfield band — are restored here. `Minimap._draw` paints the scanner outline plus the view-indicator brackets; a `HudSeparator` ColorRect (1 px tall, anchored top-full-width, `offset_top = 80`) paints the divider. Outline + divider use `Color(0.22, 0.10, 0.78)`. The view-indicator renders as two open brackets (top + bottom horizontals with short downward/upward stubs at the ends), invariant at scanner pixels `[~236.5, ~403.5]` — the scanner CONTENT scrolls under it as the player traverses. The Monkey 2 sample's mojox views had no chrome; we deviate to match arcade fidelity. See `docs/vendor/defender-arcade.md` §1.2 and §1.4.

The HUD band is divided into three columns, top to bottom:

- **Left of the scanner** — Defender's single-player status, smallest-to-largest top-to-bottom (`docs/vendor/defender-arcade.md` §1.1):
  - `LivesIcons` (y=2..12)
  - two-line `ScoreLabel` (y=14..64)
  - `SmartBombIcons` (y=66..78)
- **Centre** — `Minimap` (the scanner, 640 × 80).
- **Right of the scanner** — `HighScoreLabel` (`HI <top>` in yellow, y=5..38) with the optional `InvincibleLabel` (debug, F1) below it.

### 25.1 `ScoreLabel`

A plain `Label` showing `"SCORE %d\nWAVE %d"` (two lines, 16 pt). Updated every `_physics_process` in `Main`. Hidden during TITLE, shown during PLAYING/DIALOG. **Watch the min_size:** two-line 16 pt text has `Label.get_minimum_size().y ≈ 49 px`, and `Label.size.y` clamps to `max(offset_extent, min_size.y)`. Sizing the rect to the offset extent of 40 once caused the visible second line ("WAVE 1") to be drawn over by `LivesIcons` below — `tests/playtest/playtest_hud_layout.gd` pins the fix.

### 25.2 `LivesIcons` (`ui/LivesIcons.gd`)

A `Control` that draws one scaled-down (0.75) copy of `Sprites.PLAYER_ANIM[0]` per remaining life, spaced `(sprite_width + 4) * 0.75 = 25.5 px` apart. `_process` calls `queue_redraw` every frame. Reads `GameState.current_player.lives` directly. **Left-anchored:** the leftmost icon hugs `x=0` within the widget and the row grows rightward toward the scanner. Sits at the top of the left HUD column.

### 25.3 `SmartBombIcons` (`ui/SmartBombIcons.gd`)

`Control` parallel to `LivesIcons` — draws one `Sprites.BOMB_ANIM[0]` icon (2× scale) per remaining Smart Bomb. Reads `GameState.current_player.smart_bombs`. Left-anchored, same as `LivesIcons`. Sits at the bottom of the left HUD column, under the score.

### 25.4 `HighScoreLabel` (`ui/HighScoreLabel.gd`)

A yellow `Label` (`Color(1, 1, 0)`, 16 pt) showing `"HI <top>"`. Reads `HighScores.top_score()` each `_process` tick (the autoload is the source of truth; the label is a thin display wrapper). Sits in the right HUD column, mirroring Williams *Defender* 1980's single-player layout (`docs/vendor/defender-arcade.md` §1.3). Three unit cases in `tests/unit/test_high_score_label.gd` pin the text contract.

### 25.5 `InvincibleLabel`

A small cyan label showing "INVINCIBLE (F1)" when the debug toggle is on. Positioned in the right HUD column under `HighScoreLabel` at 12 pt. Visibility driven by `Main._update_invincible_display` after every F1 keypress. Debug-only — not part of the arcade HUD.

### 25.5 `Minimap` (`ui/Minimap.gd` / `Minimap.tscn`)

640×80 control at top-centre (`offset_left=160`). Renders three layers:

1. Black background fill.
2. Mountain trace — 1px brown dot per scanner-X column, sampled from `World.mountains` at `scanner_to_planet_x(sx)`.
3. Blips — 3×3 rect at scanner-space position per live actor whose type has a `blip_colors` entry, in a fixed draw order so the player blip ends up on top:

```
_BLIP_DRAW_ORDER = [HUMANOID, LANDER, MUTANT, BOMBER, POD, SWARMER, BAITER, PLAYER]
```

Three static coord helpers (testable independently):

- `planet_to_scanner_x(planet_x) = scanner_x(planet_x) * (SCANNER_WIDTH / PLANET_WIDTH)`
- `planet_to_scanner_y(planet_y) = planet_y * (SCANNER_HEIGHT / PLANET_HEIGHT)`
- `scanner_to_planet_x(scanner_pixel_x)` — inverse used for mountain sampling

The minimap iterates `tree.get_nodes_in_group(actor_<type>)` rather than walking `$Actors` — keeps it O(N_of_that_type) and lets dead actors stay in the tree harmlessly.

### 25.6 `DialogOverlay` (`ui/DialogOverlay.gd`)

A fullscreen overlay with a `Background` `ColorRect` (starts `alpha=0`) and a centred `TextLabel`. `show_dialog(text, duration)` resets the timer and makes it visible. `tick()` (called from `Main` during DIALOG mode, NOT from its own `_physics_process` — see comment in source) decrements the timer and ramps `background.color.a` from 0 to 1 (ramp = `1.0 - timer/duration`). At timer zero, emits `expired` and hides itself.

Reused as the visual for PAUSED — `Main._enter_pause` sets the text to "PAUSED" and a 50% black background without calling `show_dialog`, so no timer ticks.

### 25.7 `TitleScreen` (`ui/TitleScreen.gd`) — attract-mode cycling

A `Control` with a `Background` (solid black) and a `Content` (BBCode `RichTextLabel`). Has two phases that alternate every 5 seconds:

- **`INFO`** — title art (gradient orange/yellow), gameplay summary, control instructions, "Press Space to start". Static BBCode constant `INFO_BBCODE`.
- **`HIGH_SCORES`** — title art, "HIGH SCORES" header, top-5 entries from `HighScores.scores`, "Press Space to start". Built dynamically by `_build_high_scores_bbcode`.

`_process` decrements `_phase_timer` and flips phases at zero — but only if there's a score table to show. With an empty `HighScores`, the screen stays on INFO forever.

`refresh_high_scores()` is called from `Main._enter_title` to reset to the INFO phase after every game-over, so the player sees the title first with the cycle picking up afterward.

## 26. HighScores Persistence (`globals/HighScores.gd`)

Top-5 score table. Backing storage: `ConfigFile` at `user://highscores.cfg` (a per-user save path that survives across launches; on macOS it's under `~/Library/Application Support/Godot/app_userdata/Terra Sentinel/`).

```gdscript
add_score(value) -> bool      # returns true if it made the top-5 list
top_score() -> int            # 0 if empty
clear() -> void               # wipe + save
load_scores()                 # called from _ready
save_scores()                 # called automatically from add_score
```

`scores` is sorted descending in memory. `add_score` qualifies a score if the list isn't full OR the value exceeds the lowest entry, then re-sorts and truncates to 5. The list is persisted as a plain array of ints under `[scores] top = [...]`.

## 27. Audio (`globals/Audio.gd`)

Eight-voice round-robin pool. Lazy: `init_sounds()` is called once from `Main._ready`; before that, `play()` is a no-op (so tests that don't want sound don't get any).

```
SOUND_PATHS = {
    "laser":       "res://assets/sounds/Laser_Shoot5.wav",
    "explosion":   "res://assets/sounds/Explosion6.wav",
    "powerup":     "res://assets/sounds/Powerup8.wav",
    "powerup_alt": "res://assets/sounds/Powerup10.wav",
}
POOL_SIZE = 8
```

`init_sounds` loads each stream and creates 8 `AudioStreamPlayer` children. `play(name, volume_db)` finds the first non-playing player, assigns the stream + volume_db, and starts it. Eight voices avoids the "click and the laser stops because the explosion grabbed the voice" problem of single-channel audio.

Volume convention: dB-relative-to-source. `-6 dB ≈ 0.5 amplitude` is used for the laser (so the constant gunfire doesn't drown out everything else); `-3 dB ≈ 0.75 amplitude` for the lander powerup grab.

## 28. Input

Input is configured in `project.godot [input]` and read via `Input.is_action_pressed(name)`. Every action is **multi-bound** with at least one keyboard backup AND a gamepad button. Action map:

| Action | Primary key | Backup keys | Gamepad |
|---|---|---|---|
| `thrust` | `.` (period) | — | Right-trigger (7), A (0) |
| `reverse` | LeftAlt | Shift, X | B (1) |
| `fire` | `/` (slash) | — | X (2), Right-bumper (10) |
| `pitch_up` | A | — | D-Pad Up (11) |
| `pitch_down` | Z | — | D-Pad Down (12) |
| `start_game` | Space | — | Start (6), A (0) |
| `pause` | P | — | Start (6) |
| `fullscreen` | F | — | Select / View (4) |

Why two keyboard backups on `reverse`: LeftAlt on macOS is unreliable (window manager grabs it on some configs); Shift gives a frequent-finger fallback; X gives a non-modifier option for keyboards that have remapped Alt. The same backup philosophy applies to any new action.

Why `F` (not `F11`) for fullscreen: in the browser export, `F11` is reserved by the browser itself to toggle the *browser chrome* fullscreen, not the game canvas. Binding the in-game toggle to `F` keeps both available.

Two action-handling patterns appear in the code:

- **Continuous polling** (the common case): `Input.is_action_pressed(name)` in `_physics_process`. Used by all movement actions.
- **Rising-edge polling** (Player.fire, Player.reverse, Main.start_game, Main.pause, Main.fullscreen): a boolean `*_held` field tracks the previous press state; a transition `False → True` fires the action once. This works whether the press came from a real keyboard event OR from a test calling `Input.action_press` (the latter only sets state, no event is dispatched), which is why the playtest tier can drive `start_game` reliably.

`Main._input` (`main/Main.gd:222`) handles **F1** as a one-shot keypress (not via the action map) to toggle `player.invincible`. It's outside the action map because it's a debug feature with no gameplay binding.

## 29. Testing Harness — GdUnit4

Vendored under `addons/gdUnit4/` (v6.1.3). CLI entry point is `./runtests.sh` at the project root — defaults to headless (no window, no macOS focus theft). Five tiers:

| Tier | Path | What it asserts |
|---|---|---|
| Unit | `tests/unit/` | Pure functions: `World` coord math, mountain heightmap walk, wave progression, sprite atlas regions, audio scaffold, gamepad bindings, high-score sort/save, minimap coord transforms |
| Integration | `tests/integration/` | Actor behaviour with the scene tree: each actor in isolation, input simulation, FSM transitions, wave-manager spawn/cleanup, camera/render contracts |
| Camera/Rendering | `tests/integration/test_camera.gd` and similar | "Given world state, where does the player anchor on screen", "what world rect is visible" |
| Playtest | `tests/playtest/` | Full-scene end-to-end via GdUnit4's `GdUnitSceneRunner` — loads `Main.tscn`, simulates input + frames, asserts on dialog state, wave transitions, cross-actor wiring. Saves screenshots to `user://playtest_screenshots/` for visual review when run windowed |
| Smoke (informal) | — | `godot --headless --quit-after N res://main/Main.tscn` — exit-zero proves no crash, not visual correctness |

13 unit + 13 integration + 13 playtest scripts. The playtest tier is the most expensive but the most valuable — it catches cross-actor wiring bugs that single-actor integration tests miss.

`tests/playtest/PlaytestHelper.gd` is the shared utility — `static` only, no instances. Two important helpers:

- `take_screenshot(viewport, name)` — saves the current viewport to `user://playtest_screenshots/<name>.png`. Silent no-op in headless (the dummy renderer can't produce an image), so playtests pass in CI without spamming warnings.
- `reset_input_state()` — releases every action in `_ALL_ACTIONS`. Call from `before_test()` to prevent leakage when a prior test died mid-press.

**Critical headless quirks** (the kind that ate an afternoon to learn — see `docs/playtest-guide.md`):

- GdUnit4 requires `--ignoreHeadlessMode` for `GdUnitSceneRunner` in CI.
- `simulate_frames(N)` advances ~0.4·N physics ticks in headless (not N) — use generous counts.
- `Input.action_press()` works in headless (state-based polling); `_input(InputEventKey)` callbacks do **not** fire.
- After introducing any new `class_name`, run `godot --headless --import` before re-running tests — GdUnit4 will report "Identifier X not declared" until the class cache catches up.
- Spawned siblings (Player → Lazer, Humanoid → Bonus, Lander → Mutant) leak as GdUnit4 orphan errors unless explicitly freed in `after_test()`.

## 30. Web Export

The game runs in the browser via Godot's single-threaded Web export. Pipeline at `tools/web/build.sh`. Local smoke test at `tools/web/test_local.sh` — builds, serves via `python3 -m http.server`, drives real headless Chrome via puppeteer-core, waits for Godot's "Godot Engine v4." console banner, screenshots, and asserts on the post-boot canvas. CI mirror at `.github/workflows/web.yml` deploys to GitHub Pages.

**Single-threaded export** is mandatory because GitHub Pages can't set the COOP/COEP headers that threaded Web builds need for `SharedArrayBuffer`. The renderer choice (`gl_compatibility` in `[rendering]`) is web-friendly too.

`assets/sprites/stargatesprites.png.import` is set to nearest-neighbour filtering so the small atlas tiles render crisply in the browser.

Full details and CI debugging notes in `docs/web-build.md`.

## 31. Debug Aids

- **`F1`** — toggles `player.invincible`. Cyan "INVINCIBLE (F1)" badge appears top-right. Collisions still kill enemies and score points but the player doesn't explode. Useful for inspecting late-wave state.
- **`Main.START_INVINCIBLE`** — set to `true` to boot with invincibility already on. Useful for headless smoke tests that need a long survival window.
- **`tools/capture_demo/capture_demo.gd`** — the GIF/screenshot harness. Drives `Main.tscn` through a scripted sequence and writes PNGs. Opt-in (`./tools/capture_demo/capture.sh`), not part of the test suite. Must run windowed (DummyTexture can't produce images in headless).

## 32. Preserved Quirks

Some oddities of the implementation are deliberate:

- **Reserve count = 2, total ships = 3.** `GameState.lives` starts at 3 in `_ready`/`reset`, but `WaveManager.restart_game` decrements lives whenever it's invoked from a `player_killed` flag, and `start_new_game` raises that flag immediately — so the first life is "spent" on entry. The HUD therefore shows 2 ship icons after pressing Space on the first wave, and the player flies 3 ships total. This matches Defender's 3-ship default (the HUD shows reserves), so it's left as-is.
- **Pod drifts visibly in 2D (deviation from source).** Upstream `pod.monkey2:18-19` wrote `velocity.x` twice at ±0.002 px/tick (~7 px/minute — imperceptible). `actors/pod/Pod.gd` drifts both axes at ±0.5 px/tick (~30 px/s max) so pods visibly meander like Defender's pods, while staying slower than every other actor.
- **Mountains have no collision.** Neither the player nor the lazer collides with the terrain — mountains are background scenery, not solid geometry. Only humanoids and landers read `World.mountain_y(x)` for their own ground reference.
- **Lazer bounding-box reaches across the seam.** The wraparound correction in `_apply_motion` slides the rect left by `PLANET_WIDTH` when it would cross. An actor straddling the seam will not collide with one on the other side — fine in practice because no spawn places enemies at the seam.

## 33. Glossary

| Term | Meaning |
|---|---|
| Autoload | Godot singleton — a script registered in `project.godot [autoload]`, loaded before any scene |
| Group | Lightweight tag attached to a Node via `add_to_group(name)`; `tree.get_nodes_in_group(name)` returns all members |
| Planet space | `(x ∈ [0, 3680), y ∈ [0, 460))` — the authoritative position of every actor |
| Scanner space | Planet position re-anchored to current `scroll_x`, used by the minimap |
| Render space | On-screen pixel column, derived from scanner space via `render_x = scanner_x - VIEW_X` |
| `scroll_x` | World X at which the viewport's left edge sits; derived from `player.position.x - player.render_x - VIEW_X` |
| Wave roster | The per-wave enemy counts in `GameState.active_*`, populated by `WaveManager.compute_for_wave` |
| `STATE_FRAGGING` | Animation state between alive and dead, plays the 3×3 block scatter |
| Frag scatter | 3×3-pixel block explosion / implosion built from the actor's last sprite frame |
| `coll_rect` | AABB in planet coordinates, used by the manual collision loop |
| Attract mode | Title-screen behaviour cycling between info and high-score panels every 5 seconds |
| GdUnit4 | The vendored test framework — `addons/gdUnit4/` |
| `SceneRunner` | GdUnit4 helper that loads a full scene and drives it with simulated input + manual frame ticks |

## 34. Summary

The codebase is small (~2,200 lines GDScript) and explicitly *not* OOP-heavy. The discipline that holds it together:

- **Five autoload globals** carry every piece of state that's read across actors. No singleton scattering; no service locator. Just `World`, `GameState`, `ActorRegistry`, `Audio`, `HighScores`.
- **One base class** (`Actor`) owns the per-tick template method, motion math, frag animation, and the `_draw` decision tree. Every enemy subclass overrides `on_update` and (sometimes) `on_collide` / `on_killed` — typically 25–125 lines per actor.
- **Manual AABB collision** via an asymmetric matrix on `ActorRegistry`. No `Area2D`, no per-actor `.tscn`. The collision loop is 13 lines.
- **Camera positioning is a one-liner** off `player.position - player.render_x`; the camera is a sibling, not a child. World scrolling happens because the camera moves, not because mountains shift relative to a stationary camera.
- **Groups, not lists** for type-keyed iteration. `actor_<type>` group names plus `tree.get_nodes_in_group` is faster to write and harder to break than a hand-rolled per-type array.
- **Five test tiers** with the playtest tier (full-scene SceneRunner) covering most of the cross-cutting wiring bugs. The headless quirks are documented; the harness runs in ~1 min on a laptop.

Extending the game means: drop a new file under `actors/<name>/`, set `actor_type` to a new ID in `_init`, fill `sprite_size`/`anim`, override `on_update` (and maybe `on_collide`/`on_killed`), add the ID to the registry tables in `Main`, and write a matching integration test. The five-autoload, one-base-class, one-collision-loop spine doesn't change.
