# Plan: Sprite Atlas Integration (Polish Pass)

## Context

The verbatim Stargate port is complete (Steps 0-14 of `using-the-monkey2-to-godot4-migration-md-playful-pretzel.md`). All gameplay, AI, wave logic, UI, minimap, and audio scaffolding match source. The deliberate visual gap: **every actor renders as a debug-colored rectangle via `Actor._draw()`**, and the frag implode/explode effect is a fading rectangle outline rather than the source's 3×3-block scatter.

This pass replaces both with the real `stargatesprites.png` atlas from `~/Projects/oss/monkey2/bananas/stargate/src/`. After it lands, the game's visual character matches the 1981 Williams arcade original — small ship sprite, animated lander cycle, magenta humanoids walking the surface, the chunky particle scatter on explosions, lives shown as scaled-down ship icons next to the score.

**Scope confirmed with user**: full polish — actor sprites + 3×3 frag scatter + HUD lives icons + Bonus pop-up animation. All in one pass.

**Helper location**: static class `actors/Sprites.gd` (`class_name Sprites`, `const ATLAS = preload(...)` + static-var anim arrays). No autoload pollution.

## Approach

### 1. Atlas + Sprites helper (foundation)

Copy `~/Projects/oss/monkey2/bananas/stargate/src/stargatesprites.png` to `assets/sprites/`. Re-import via `godot --headless --import`.

Create `actors/Sprites.gd`:

```gdscript
class_name Sprites
extends Object

const ATLAS: Texture2D = preload("res://assets/sprites/stargatesprites.png")

# Per-actor anim arrays — eagerly built at first access.
# Coordinates from assets.monkey2's GrabAnim calls.
static var PLAYER_ANIM:   Array[AtlasTexture] = grab_anim(44,  27, 30, 12, 1, 0)
static var HUMANOID_ANIM: Array[AtlasTexture] = grab_anim(164,  1,  6, 16, 2, 36)
static var LANDER_ANIM:   Array[AtlasTexture] = grab_anim(204, 169, 18, 16, 4, 60)
static var MUTANT_ANIM:   Array[AtlasTexture] = grab_anim(0,    1, 18, 16, 1, 0)
static var BOMBER_ANIM:   Array[AtlasTexture] = grab_anim(308,  0, 12, 16, 4, 52)
static var BAITER_ANIM:   Array[AtlasTexture] = grab_anim(338, 144, 22,  8, 4, 68)
static var POD_ANIM:      Array[AtlasTexture] = grab_anim(112,  0, 14, 14, 1, 0)
static var SWARMER_ANIM:  Array[AtlasTexture] = grab_anim(0,   26, 10,  8, 1, 0)
static var BULLET_ANIM:   Array[AtlasTexture] = grab_anim(578,  0,  6,  6, 1, 0)
static var BOMB_ANIM:     Array[AtlasTexture] = grab_anim(542,  1,  6,  6, 2, 36)
static var BONUS_ANIM:    Array[AtlasTexture] = grab_anim(68, 101, 22, 10, 1, 0)

static func grab_image(x: int, y: int, w: int, h: int) -> AtlasTexture: ...
static func grab_anim(x: int, y: int, w: int, h: int, count: int, pitch: int) -> Array[AtlasTexture]: ...
```

Lazer is **not** in the table — its `_draw()` stays procedural (matches `lazer.monkey2:52-62`).

### 2. Actor base — _draw() rewrite

`actors/Actor.gd` gains:
- `var anim: Array[AtlasTexture] = []` — set by each subclass in `_init()`
- `var frag_atlas: AtlasTexture = null` — captured at explode/implode time so the scatter draws the right frame

`_draw()` becomes:

```gdscript
func _draw() -> void:
    if state == STATE_DEAD: return
    if state == STATE_FRAGGING:
        _draw_frag()
        return
    if anim.is_empty():
        # Fallback for actors not yet wired (or Lazer-style overrides)
        _draw_debug_rect()
        return
    _draw_sprite()
```

`_draw_sprite()`:
```gdscript
func _draw_sprite() -> void:
    var frame_idx: int = int(anim_time) % anim.size()
    var frame: AtlasTexture = anim[frame_idx]
    var dest_rect: Rect2 = Rect2(sprite_offset, sprite_size)
    if flags & FLAG_X_FLIP_IMAGE:
        # Mirror horizontally by flipping the dest rect width
        dest_rect = Rect2(sprite_offset.x + sprite_size.x, sprite_offset.y,
                          -sprite_size.x, sprite_size.y)
    draw_texture_rect_region(frame.atlas, dest_rect, frame.region)
```

`explode()` / `implode()` capture the current frame:
```gdscript
func explode() -> void:
    if not anim.is_empty():
        frag_atlas = anim[int(anim_time) % anim.size()]
    ...
```

### 3. Frag scatter (the implode/explode visual)

Port of `actor.monkey2:227-242` / migration doc §7.3:

```gdscript
func _draw_frag() -> void:
    if frag_atlas == null:
        # Fallback (e.g., Bonus actor without sprite has no frag visual)
        _draw_debug_frag()
        return
    var region: Rect2 = frag_atlas.region
    var w: float = region.size.x
    var h: float = region.size.y
    var noise_idx: int = 0
    var iy: float = 1.0
    while iy < h - 1.0:
        var ix: float = 1.0
        while ix < w - 1.0:
            var t: float = frag_noise[noise_idx % FRAG_NOISE_SIZE] * frag_scale * frag_time + 1.0
            var dx: float = ix - w * 0.5
            var dy: float = iy - h * 0.5
            var src_rect: Rect2 = Rect2(region.position.x + ix - 1.0, region.position.y + iy - 1.0, 3, 3)
            var dst_rect: Rect2 = Rect2(dx * t - 1.0, dy * t - 1.0, 3, 3)
            draw_texture_rect_region(frag_atlas.atlas, dst_rect, src_rect)
            noise_idx += 1
            ix += 3.0
        iy += 3.0
```

`frag_noise` already exists as a static `PackedFloat32Array` of size 4096 with values in `[1.0, 1.5]` — initialized once in `Actor._init_frag_noise()`.

### 4. Per-actor wiring

Each `actors/<name>/<Name>.gd` _init() adds one line right after the existing `sprite_loaded = true`:

```gdscript
anim = Sprites.PLAYER_ANIM     # or HUMANOID_ANIM, LANDER_ANIM, etc.
```

That's it — the existing `sprite_size`, `sprite_offset`, `anim_speed`, `anim_frame_count` already match the source dimensions. The `debug_color` field becomes a fallback (used only if `anim.is_empty()`, which is no longer the case).

Lazer.gd is unchanged (custom `_draw()` keeps the procedural beam).

### 5. HUD lives icons (replaces "LIVES N" text)

- Update `main/Main.tscn` ScoreLabel to show only `"SCORE %d   WAVE %d"` (drop the LIVES portion).
- Add a `LivesIcons` Control to `HUD` at offset (130, 86), height 16. Custom `_draw()` script:

```gdscript
class_name LivesIcons
extends Control

func _draw() -> void:
    if GameState.current_player == null: return
    var icon: AtlasTexture = Sprites.PLAYER_ANIM[0]
    var src: Rect2 = icon.region
    # Source stargate.monkey2:75-78 — scale .75, spacing image.Width + 4.
    var scaled_w: float = 30.0 * 0.75
    var spacing: float = (30.0 + 4.0) * 0.75
    for i in GameState.current_player.lives:
        draw_texture_rect_region(icon.atlas,
            Rect2(i * spacing, 0, scaled_w, 12.0 * 0.75), src)

func _process(_delta: float) -> void:
    queue_redraw()
```

Main.gd's score-text update line becomes:
```gdscript
score_label.text = "SCORE %d   WAVE %d" % [player.score, GameState.attack_wave]
```

### 6. Bonus actor — animation already supported

`Bonus.gd` is already animated via `anim_frame_count` — just needs `anim = Sprites.BONUS_ANIM` added. The 200-tick drift behavior + score awarding stays intact.

## Critical files

| Action | Path |
|---|---|
| **NEW** | `actors/Sprites.gd` |
| **NEW** | `ui/LivesIcons.gd` |
| **NEW** | `assets/sprites/stargatesprites.png` (copied from oss/monkey2) |
| **MODIFIED** | `actors/Actor.gd` — _draw rewrite, frag_atlas field, capture in explode/implode |
| **MODIFIED** | each of `actors/player/Player.gd`, `humanoid/Humanoid.gd`, `lander/Lander.gd`, `mutant/Mutant.gd`, `bomber/Bomber.gd`, `pod/Pod.gd`, `swarmer/Swarmer.gd`, `baiter/Baiter.gd`, `bullet/Bullet.gd`, `bomb/Bomb.gd`, `bonus/Bonus.gd` — one-line `anim = Sprites.X_ANIM` in `_init()` |
| **MODIFIED** | `main/Main.tscn` — score label text format, add `LivesIcons` Control |
| **MODIFIED** | `main/Main.gd` — score_label.text format string |
| **UNCHANGED** | `actors/lazer/Lazer.gd` (custom _draw stays) |
| **DOCS** | `CLAUDE.md` "Architectural decisions" — remove "debug rectangles, atlas later" note; `docs/TESTDRIVE.md` — remove "no sprite atlas yet" limitation; `docs/index.md` — note polish pass landed |

## Existing functions / utilities reused

- `Actor.frag_noise` static `PackedFloat32Array` (already initialized in `actors/Actor.gd:24-30`) — drives the scatter offset
- `Actor.flags & FLAG_X_FLIP_IMAGE` (already set by Player on reverse) — drives horizontal mirror
- Existing per-actor `sprite_size`, `sprite_offset`, `anim_speed`, `anim_frame_count` — already match source dimensions; no changes needed
- `GameState.current_player` — `LivesIcons` reads lives count from here

## Tests

Existing tests are **not affected** — they assert on actor state/behavior, not on `_draw()` output. Per the Explore agent's check:

- `tests/integration/test_actor_base.gd` sets `sprite_size/offset/loaded` but doesn't assert on the rendered pixels — safe.
- `tests/integration/test_bullet.gd` sets `sprite_loaded = true` — safe.
- All 214 existing tests should still pass unchanged.

**New tests** (Tier 1, pure logic):

- `tests/unit/test_sprites.gd` — verify atlas loaded, `grab_image(x,y,w,h)` returns AtlasTexture with correct `region`, `grab_anim()` returns array of correct size with correct per-frame regions, each anim array matches source GrabAnim arity (PLAYER=1, HUMANOID=2, LANDER=4, etc.). ~10 cases.

**New playtest** (Tier 4, scene-level):

- `tests/playtest/playtest_sprite_atlas.gd` — load Main.tscn, start game, assert each spawned actor has a non-empty `anim` array referencing the atlas. Capture a screenshot in `--windowed` mode for visual review. ~3-4 cases.

## Verification

1. **Re-import**: `godot --headless --import` exits clean.
2. **Full suite**: `./runtests.sh tests/` — 214 + ~14 new tests still green, 0 orphans.
3. **Headless smoke**: `godot --headless --quit-after 600 res://main/Main.tscn` exits clean.
4. **Manual playtest** (the hard gate per CLAUDE.md):
   - Title screen looks unchanged (just BBCode text, no atlas use there).
   - Press Space → game starts with real ship sprite (30×12 with yellow/cyan markings).
   - Humanoids walk the surface with the 2-frame walk cycle (slow).
   - Landers cycle through 4 frames quickly (anim_speed = 0.5).
   - Shoot a lander — instead of a fading rect, the sprite explodes into 3×3 chunks flying outward (the source's signature visual).
   - HUD shows "SCORE 0   WAVE 1" with 2 small ship icons next to it (lives = 2 per source quirk).
   - Bomber drops bombs; bombs are tiny 6×6 sprites.
   - Pod kill → 8 Swarmer sprites burst out.
   - Lazer beam still renders as the yellow procedural rectangle (untouched).

## Out of scope (deliberate)

- **Audio playback** — still dormant per verbatim policy.
- **Gamepad / pause / high-score persistence** — not in source.
- **Per-actor `.tscn` files** — code-only instantiation stays.
- **Anti-aliasing or sprite filtering** — texture filter is already Nearest globally.
- **Editor-side AtlasTexture .tres resources** — we build them in code (simpler, one place).

## Order of execution (low-risk incremental)

1. Copy atlas + create `Sprites.gd` + `test_sprites.gd` — verify with `./runtests.sh tests/unit/test_sprites.gd`.
2. Rewrite `Actor._draw()` to keep debug-rect fallback when `anim.is_empty()`. Run full suite — should still be 214 green.
3. Wire `Player.anim = Sprites.PLAYER_ANIM` only. Manual playtest — ship should appear sprited, all enemies still debug rects.
4. Wire each enemy one at a time (Humanoid, Lander, Mutant, Bomber, Pod, Swarmer, Baiter, Bullet, Bomb, Bonus). Full suite + headless smoke after each batch.
5. Implement frag scatter in `_draw_frag()`. Manual playtest — explosions look chunky.
6. Add `LivesIcons` Control + update HUD label format. Manual playtest — icons next to score.
7. Update CLAUDE.md / TESTDRIVE.md / index.md. Run full suite one more time.
8. Final headless smoke + ask user to playtest before declaring done.
