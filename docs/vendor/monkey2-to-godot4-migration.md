# Monkey 2 → Godot 4 — Complete Migration Reference

> Translation cheat sheet for porting a Monkey 2 game (in particular `bananas/stargate/` from `blitz-research/monkey2`) to **Godot 4.6** with **GDScript 2**. Written to be fed to an AI coding agent (e.g. Claude Code) as the authoritative reference during a port — every Monkey 2 concept has a concrete Godot equivalent, with idiomatic GDScript patterns and the rationale behind each choice.

---

## 0. How to Use This Document (Agent Instructions)

> When this document cites Monkey 2 source by file:line (e.g., `actor.monkey2:189-197`), the file lives at `docs/vendor/monkey2-stargate/src/<name>.monkey2` in this repo (path from repo root; from this doc's location, `./vendor/monkey2-stargate/src/<name>.monkey2`). The full sample is vendored — no separate clone needed. Upstream canonical: https://github.com/blitz-research/monkey2/tree/develop/bananas/stargate.

This document is the reference for the migration. When porting Monkey 2 code to Godot 4:

1. **Identify the Monkey 2 construct** in the source you're translating (class, struct, function, loop, asset import, etc.).
2. **Look up the corresponding Godot 4 concept** in the table-of-contents below.
3. **Use the idiomatic GDScript pattern** shown in that section. Don't translate one-to-one if the idiomatic form differs — Godot's node-tree and signal model often produces shorter and clearer code than literal translation.
4. **Preserve numeric values and balance constants verbatim.** Difficulty curves, fire timers, spawn counts, score values — keep them identical to the original unless explicitly asked to retune.
5. **Velocities in the original codebase are per-60Hz-tick.** Convert to per-second by multiplying by 60, and use `_physics_process(delta)` so the simulation is frame-rate independent.
6. **Use typed GDScript 2 throughout.** `var x: int = 0`, not `var x = 0`. Function signatures get `-> ReturnType`. This catches errors at parse time and produces faster bytecode.
7. **One scene file per top-level entity.** Player → `Player.tscn`, each enemy type → its own `.tscn`. Scripts go next to scenes: `Player.tscn` + `Player.gd`.
8. **Use `class_name` for all script classes** so they're addressable from other scripts without `preload()`.
9. **When this doc and the source disagree, the source wins.** This doc was written during a real port and has known oversimplifications (the Stargate port shipped three mid-port corrections to §5.3, §6, §7.1 because the doc and the `.monkey2` source disagreed). Re-open the relevant `.monkey2` file for any non-trivial translation — the source is authoritative for behavior fidelity, this doc is a guide to translation patterns.
10. **Manual playtest is a hard gate before declaring any visible step done.** If a step touches camera, rendering, scrolling, UI, input, or anything the user can see, the step is not done until a human has run the editor and confirmed the visual. Tell the user what to look for. Skipping this gate is how visual bugs ship while 100% of tests stay green — the Stargate port hit this once (mountains stuck to camera, ship glued to viewport center; tests all green).

The target Godot version is **4.6+**. GDScript 2 features (typed signals, await, lambdas, static typed dictionaries) are assumed available.

### 0.1 Verbatim policy as a generic technique

Direct ports benefit from a deliberate "preserve source quirks" stance. The default is: **do not 'improve' on the source**. Concretely:

- **Numeric values, balance constants, FSM transitions:** translate exactly. Difficulty curves, spawn intervals, fire timers, score values — keep them identical to the original unless explicitly asked to retune.
- **Apparent bugs in the source:** preserve them. If the source has a duplicate assignment, an unused variable, a dead code path — preserve it. The Stargate port preserves `pod.monkey2:18-19`'s duplicate y-velocity assignment, `enemy.monkey2` (unused entirely), and `InSpace` (a dead global). Don't refactor as you port.
- **Commented-out source code:** preserve as commented-out target code. The Stargate source had every `PlaySound(...)` commented out. Our port translates each as `# Audio.play(...)` at the same call site. This (a) preserves the source's structure 1:1, (b) lets a polish pass uncomment in one greppable sweep, (c) makes the "deferred-feature" decision auditable.
- **Engine idioms override syntax fidelity.** Where Godot has a clearer idiomatic pattern (signals over manual callbacks, `_physics_process` over a hand-rolled tick loop, autoloads over file-scope globals), use the idiom. Verbatim policy is about *behavior*, not *spelling*.
- **Track every deliberate deviation** in a "polish passes" section of your CLAUDE.md or equivalent project doc. If you decide to add audio, gamepad support, pause, save state, etc. that the source didn't have, log them with their rationale. A future re-doer needs to know which features are source-fidelity and which are layered-on.

The verbatim policy is what makes port quality *measurable*: every behavioral divergence is a deviation, and every deviation has a documented reason.

---

## 1. Project Setup

### 1.0 Bootstrap a fresh Godot project

Before you touch the migration cheat sheet, get to a runnable empty Godot project in version control:

```bash
mkdir mygame && cd mygame
git init
godot --headless --quit                # creates project.godot if missing,
                                       # or just launch Godot.app -> New Project
```

`project.godot` is a plain INI file — version it. Add a `.gitignore`:

```
# Godot
.godot/
.import/
export.cfg
export_presets.cfg

# Test reports (if you adopt GdUnit4)
reports/

# Editor backups + OS junk
*.tmp
*~
.DS_Store
```

`.godot/` is Godot's import-cache directory; it's regenerated on first open. Never commit it. Note that **after any new `class_name`**, the cache must rebuild before tests / scripts can find the new symbol — run `godot --headless --import` (or just re-open the editor). See pitfall §12.11.

If your port is referencing upstream source files, **vendor them**. The Stargate port keeps the Monkey 2 source under `docs/vendor/monkey2-stargate/` (read-only) so every `actor.monkey2:189-197` cite resolves in-repo and the port is self-contained. Don't depend on a sibling clone on disk.

### 1.1 Recommended Directory Layout

A Monkey 2 project keeps everything flat under `src/` with assets co-located. Godot prefers a slightly more structured tree. The example below uses Stargate's actor names (Player, Lander, Planet, Minimap…); substitute your game's. The folder *categories* (`actors/`, `world/`, `ui/`, `globals/`, `assets/`, `tests/`) are reusable across game types.

```
res://
├── project.godot                 ' project config
├── icon.svg
├── main/
│   ├── Main.tscn                 ' the bootstrap scene (autoloads + first scene)
│   └── Main.gd
├── globals/                      ' autoload singletons (replace Monkey 2 module-level globals)
│   ├── GameState.gd              ' was: globals in game.monkey2
│   ├── World.gd                  ' was: WrapX, DeltaX, RenderX, PlanetX helpers
│   └── ActorRegistry.gd          ' was: ActorStacks, ActiveActors etc.
├── actors/
│   ├── Actor.gd                  ' base class (class_name Actor extends Node2D)
│   ├── player/
│   │   ├── Player.tscn
│   │   └── Player.gd
│   ├── lander/
│   │   ├── Lander.tscn
│   │   └── Lander.gd
│   └── ... (one folder per actor type)
├── world/
│   ├── Planet.gd                 ' mountain generation
│   ├── Starfield.gd
│   └── Minimap.tscn / .gd
├── ui/
│   ├── TitleScreen.tscn
│   ├── HUD.tscn
│   └── DialogOverlay.tscn
├── assets/
│   ├── sprites/
│   │   ├── stargatesprites.png   ' the atlas
│   │   └── stargatesprites.tres  ' AtlasTexture resources (one per sub-sprite)
│   ├── sounds/
│   └── fonts/
└── tests/
```

### 1.2 Project Settings to Set Up Front

In `project.godot` (or via Project → Project Settings in the editor):

- **Display → Window**: Viewport Width 960, Height 540, Mode "windowed", Stretch Mode "viewport", Stretch Aspect "keep".
- **Physics → 2D**: Physics Tick Rate 60 (Hz). This is the default but worth confirming — it's the `Timer(60, ...)` equivalent.
- **Rendering → Renderer**: Compatibility (GL Compatibility) is fine for a 2D game and runs everywhere including older hardware. Forward+ is overkill.
- **Input Map**: Define actions for every interactive input your game has. The Stargate set is `thrust`, `reverse`, `fire`, `pitch_up`, `pitch_down`, `start_game`, `pause` — substitute yours. **Multi-bind every action** with at least one non-modifier backup key, plus an `InputEventJoypadButton` for gamepad parity (see §16's polish-pass note). macOS Option (LeftAlt) is unreliable across versions; some Linux WMs grab Alt for window dragging.
- **Autoload**: Add `globals/GameState.gd`, `globals/World.gd`, `globals/ActorRegistry.gd` (or whatever names suit your game) as autoloads (singletons) so any script can reference `GameState.score` etc. See §1.1 for the pattern.

### 1.3 Pick a Test Framework

The Stargate port uses **[GdUnit4](https://github.com/MikeSchulze/gdUnit4) v6.1.3**, vendored under `addons/gdUnit4/`. Rationale:

- **CLI-friendly**: GdUnit4 ships `bin/GdUnitCmdTool.gd` which runs from `godot --headless`. Critical for CI and for headless ports where the editor isn't an option.
- **SceneRunner**: `GdUnitSceneRunner` loads a `.tscn` end-to-end, simulates input, drives `_physics_process` ticks. This is what makes the **playtest tier** possible (full-scene assertions without instantiating actors manually). See `docs/playtest-guide.md`.
- **`auto_free` + orphan detection**: tracks `auto_free()`-registered objects and reports leaks at suite end. Catches the "this actor spawned a child, child is leaking" class of bug — see pitfall §12.12.
- **Mature**: v6+ has stabilised; the Stargate port hit no framework bugs across 252 tests.

Alternatives considered (and rejected):
- **[Gut](https://github.com/bitwes/Gut)**: also Godot-native, also mature. Roughly equivalent feature set; we picked GdUnit4 for the `SceneRunner` ergonomics. Either would work.
- **Native `godot --script script.gd`**: too low-level for >10 tests. Re-implementing test discovery, suite hooks, fixture cleanup is busywork.

Install with `git clone --branch v6.1.3 https://github.com/MikeSchulze/gdUnit4 addons/gdUnit4`, then enable in Project Settings → Plugins. Vendor it (commit `addons/gdUnit4/` in full) so the port is hermetic — no `git submodule` chase.

### 1.4 Test Harness Setup

Stand up the test harness *before* writing game code. The five-tier model (unit / integration / camera-rendering / playtest / informal smoke) is documented in §15 of this doc; this subsection is the **bootstrap checklist** for getting the harness running on day one.

1. **Install GdUnit4** per §1.3. Confirm `addons/gdUnit4/bin/GdUnitCmdTool.gd` exists in your tree.

2. **Drop `runtests.sh` at the repo root.** Stargate's wrapper is reproducible:

   ```bash
   #!/usr/bin/env bash
   # Wrapper around GdUnit4's CLI runner.
   #   ./runtests.sh                        # everything, headless
   #   ./runtests.sh tests/unit             # subset
   #   ./runtests.sh --windowed tests/playtest   # opens a window (needed for screenshots)
   set -e
   cd "$(dirname "$0")"
   GODOT_BIN="${GODOT_BIN:-$(command -v godot)}"
   [ -z "$GODOT_BIN" ] && { echo "godot not on PATH"; exit 1; }

   WINDOWED=0; FILTERED=()
   while [ $# -gt 0 ]; do
       case "$1" in
           --windowed) WINDOWED=1; shift;;
           *) FILTERED+=("$1"); shift;;
       esac
   done
   [ ${#FILTERED[@]} -eq 0 ] && FILTERED=("tests")

   HEADLESS=(); EXTRA=()
   if [ $WINDOWED -eq 0 ]; then
       HEADLESS=(--headless --audio-driver Dummy)
       # GdUnit4 refuses input-simulating tests in headless mode by default.
       EXTRA=(--ignoreHeadlessMode)
   fi

   "$GODOT_BIN" "${HEADLESS[@]}" --path . -s -d --remote-debug tcp://127.0.0.1:0 \
       res://addons/gdUnit4/bin/GdUnitCmdTool.gd "${EXTRA[@]}" -a "${FILTERED[@]}"
   ```

   Make it executable: `chmod +x runtests.sh`. The `--ignoreHeadlessMode` flag is the non-obvious bit — without it, any test using `Input.action_press` errors out.

3. **Write one smoke test** in `tests/unit/test_smoke.gd`:

   ```gdscript
   extends GdUnitTestSuite

   func test_smoke() -> void:
       assert_int(1).is_equal(1)
   ```

   Confirm `./runtests.sh tests/unit` exits 0. If it doesn't, you have a setup problem to fix before you write any game code.

4. **Re-import on every new `class_name`** — `godot --headless --import` (see pitfall §12.11). Until you do, `Identifier "Foo" not declared` errors will show in tests.

5. **Read these two docs before writing your first playtest:**
   - **[`docs/playtest-guide.md`](playtest-guide.md)** — the SceneRunner playbook. Documents the headless quirks (frame-ratio, input-state pollution, screenshot caveats, `_process` timing) that took an afternoon to derive during the Stargate port. **Don't re-derive these from scratch** — they're the hard-won knowledge that makes the playtest tier viable.
   - **[`docs/TESTDRIVE.md`](TESTDRIVE.md)** — the per-checkpoint manual-playtest pattern. Pairs with the automated playtest tier to fulfill rule §0 rule 10 ("manual playtest is a hard gate").

The five-tier breakdown, what each tier asserts, and the orphan-cleanup pattern are all in **§15** of this doc. Read it once at the start; refer back as you add tests.

---

## 2. Language Construct Mapping

### 2.1 Primitive Types

| Monkey 2          | GDScript 2                    | Notes                                                     |
|-------------------|--------------------------------|-----------------------------------------------------------|
| `Bool`            | `bool`                         | `true` / `false` are lowercase in GDScript                |
| `Byte`, `UByte`   | `int`                          | GDScript has no narrow int types — everything is 64-bit   |
| `Short`, `UShort` | `int`                          | Same                                                       |
| `Int`, `UInt`     | `int`                          | Same                                                       |
| `Long`, `ULong`   | `int`                          | Same                                                       |
| `Float`           | `float`                        | GDScript `float` is 64-bit (double precision)             |
| `Double`          | `float`                        | Same as above                                              |
| `String`          | `String`                       | GDScript strings are UTF-32; behavior matches conceptually|
| `Object`          | `Object`                       | Root of the engine's reference-type hierarchy             |
| `Void`            | `void` (return type only)      | `func foo() -> void:`                                     |

**Implication:** all the integer-width pickiness in the Monkey 2 source (e.g., `UByte`, `UShort` for cell counters in `life`) collapses to plain `int` in GDScript. Don't try to preserve narrow types — there's no benefit.

### 2.2 Variables

```python
# GDScript — function-local
var count: int = 0
var name: String = "Bunny"
var bunnies: Array[Bunny] = []

# Module-level (top of a .gd file) — equivalent to Monkey 2 file-scope Global
var high_score: int = 0      # mutable
const MAX_BUNNIES: int = 10_000   # compile-time constant
```

Mapping:

| Monkey 2                                | GDScript                             |
|------------------------------------------|--------------------------------------|
| `Local x:Int = 0`                       | `var x: int = 0` (inside a function) |
| `Local x := 0`                          | `var x = 0` (untyped) or `var x: int = 0` |
| `Global g:Int` (file scope)             | `var g: int = 0` (top of .gd file)   |
| `Global g:Int` (class scope)            | Use an autoload or `static var`      |
| `Field f:Int` (instance variable)       | `var f: int = 0` (top of class body) |
| `Const C:Int = 5`                       | `const C: int = 5`                   |

GDScript module-level vars (top of file) and class-level `var` declarations are actually the same thing — there's no separate "module scope" because each `.gd` file is implicitly a class.

For **truly global state** (the Monkey 2 file-scope `Global` pattern used heavily in `game.monkey2`), use Godot **Autoloads**. An autoload is a singleton scene or script accessible by name from anywhere:

```python
# globals/GameState.gd — autoload
extends Node

var score: int = 0
var lives: int = 3
var attack_wave: int = 0
var difficulty: float = 0.0
var scroll_x: float = 0.0
var active_humanoids: int = 0
# ... rest of the game.monkey2 globals
```

Then from any script: `GameState.score += 100`. Add `globals/GameState.gd` under Project → Autoload with the name `GameState`.

### 2.3 Type Inference

Monkey 2's `:=` for type inference maps to GDScript's `:=`. Yes — exact same syntax, identical semantics:

```python
var bunnies := []                # GDScript infers Array
var pos := Vector2(10, 20)       # infers Vector2
var n := 42                      # infers int
```

The form `var x: Type = value` works as the explicit alternative.

### 2.4 Classes

Monkey 2 has explicit `Class … End`. GDScript has script-as-class — every `.gd` file is a class:

```python
# actors/lander/Lander.gd
class_name Lander
extends Actor

var i_velocity: Vector2 = Vector2.ZERO
var hover_h: float = 0.0
var humanoid: Humanoid = null

func _ready() -> void:
    anim_speed = 0.5
    position = Vector2(randf() * World.PLANET_WIDTH,
                       randf() * World.PLANET_HEIGHT / 3.0 + World.PLANET_HEIGHT / 9.0)
    var v1 := Vector2(randf_range(0.5, 1), randf_range(0.5, 1))
    var v2 := Vector2(randf_range(2, 3), randf_range(2, 3))
    i_velocity = v1.lerp(v2, GameState.difficulty)
    if randf() >= 0.5: i_velocity.x = -i_velocity.x
    velocity = i_velocity
    hover_h = randf_range(48, 96)
    set_fire_timer(150, 50)
    implode()
```

Mapping:

| Monkey 2                              | GDScript                                |
|----------------------------------------|------------------------------------------|
| `Class C Extends Base`                | `class_name C` <br> `extends Base`      |
| `Field x:Int`                         | `var x: int`                            |
| `Method foo()`                        | `func foo() -> void:`                   |
| `Method foo:Int(arg:Int)`             | `func foo(arg: int) -> int:`            |
| `Method New(...)`                     | `func _init(...)` (constructor)         |
| `Method New()` + `_ready` setup       | Use `_ready()` (called when added to tree) |
| `Self.x`                              | `self.x` (lowercase; usually omittable) |
| `Super.New(args)`                     | `super._init(args)`                     |
| `Super.OnRender(canvas)`              | `super.method_name(args)` or `super(args)` |
| `Method foo() Virtual`                | (all methods are virtual by default)    |
| `Method foo() Override`               | (just redefine the method)              |
| `Method foo() Abstract`               | No direct equivalent — see below        |
| `Method foo() Final`                  | No direct equivalent — convention only  |
| `Class C Final`                       | No direct equivalent                    |

**Constructor differences worth knowing:**
- Monkey 2 `Method New()` runs as soon as `New ClassName()` is called.
- GDScript `_init()` runs at object construction.
- GDScript also has `_ready()`, which runs when the node enters the scene tree. **For Actor classes that derive from `Node2D` or `Area2D`, prefer `_ready()` over `_init()`** — that's where you can safely call into the tree (set position, look up siblings, access `World` autoload via the scene).

**Abstract methods** can be simulated by `assert(false, "Override me!")` in the base implementation, or you can just rely on convention.

**Method overloading** doesn't exist in GDScript — each function name is unique within a class. If Monkey 2 source has multiple `Method New(...)` overloads, fold them into a single `_init()` with default parameters or use static factory functions:

```python
# Monkey 2:
#   Method New()
#   Method New( lander:Lander )

# GDScript: use a single _init with optional arg
func _init(lander: Lander = null) -> void:
    if lander != null:
        position = lander.position
    else:
        position = World.random_position()
```

Or use static factory methods:

```python
static func from_lander(lander: Lander) -> Mutant:
    var m := Mutant.new()
    m.position = lander.position
    return m
```

### 2.5 Structs — No Direct Equivalent

GDScript has no value-type user-defined structs. There are two ways to translate Monkey 2 `Struct`:

1. **For tiny aggregate data (the Stargate `Brick`-like case):** use a `Dictionary` or a plain `class`-without-extends. Both are reference types in GDScript, but the GC overhead is negligible for typical game-object counts.
2. **For math primitives (`Vec2f`, `Color`):** Godot already provides them as built-in value types (`Vector2`, `Color`). Use those directly — they have value semantics in GDScript (pass-by-copy in function arguments).

The Monkey 2 `Struct Vec2f` from the Stargate source becomes literally `Vector2` everywhere. Don't define your own.

For non-math structs like the Stargate `Star` struct (color + x + y):

```python
# In a Starfield.gd or wherever
class Star:
    var color: Color
    var x: float
    var y: float
```

This is an **inner class** — defined inside another script. Access as `Starfield.Star.new()` or, if you're inside `Starfield.gd`, just `Star.new()`. Inner classes are reference types (passed by reference), but for star data that's never mutated after creation, the difference is invisible.

For arrays of small data, you can also just use a plain `Array` of `Dictionary`:

```python
var stars: Array[Dictionary] = []
for i in NUM_STARS:
    stars.append({
        "color": Color(randf(), randf(), randf()).normalized(),
        "x": randf() * VIEW_WIDTH,
        "y": randf() * VIEW_HEIGHT,
    })
```

Dictionary access via string keys is slightly slower than typed fields, but readable.

### 2.6 Interfaces — No Direct Equivalent

GDScript has no `interface` keyword. There are three idiomatic workarounds:

1. **Duck typing.** If you only need `update(dt)` to exist, just call it — `actor.update(dt)`. If the actor doesn't have it, you get a runtime error.
2. **Base class with empty methods.** Define an `Actor` base script with stub methods (`func on_update() -> void: pass`), and subclasses override. This is what we'll use throughout.
3. **`has_method(name)` checks.** Use `if actor.has_method("update"): actor.update(dt)` for optional behavior.

For Stargate-style code, option 2 fits naturally — the Monkey 2 `Actor` base class already has all the virtual hooks we need.

### 2.7 Generics

GDScript has **typed Arrays and Dictionaries** but not user-defined generics:

```python
var bunnies: Array[Bunny] = []                       # typed array
var scores: Dictionary[String, int] = {}             # typed dictionary (Godot 4.4+)
```

The Monkey 2 generic `Stack<T>` becomes `Array[T]` — Godot Arrays have all the operations you need:

| Monkey 2 `Stack<T>`         | GDScript `Array[T]`                |
|------------------------------|------------------------------------|
| `s.Push(value)`              | `s.append(value)` or `s.push_back(value)` |
| `s.Pop()`                    | `s.pop_back()`                     |
| `s.Top`                      | `s.back()`                         |
| `s.Length`                   | `s.size()`                         |
| `s.Get(i)` / `s[i]`          | `s[i]`                             |
| `s.Set(i, v)` / `s[i] = v`   | `s[i] = v`                         |
| `s.Clear()`                  | `s.clear()`                        |
| `s.Resize(n)`                | `s.resize(n)`                      |
| `s.Contains(v)`              | `s.has(v)` or `v in s`             |
| `s.Remove(v)`                | `s.erase(v)` (removes first match) |
| `s.RemoveEach(v)`            | Use a loop with `erase`            |
| `s.Sort()`                   | `s.sort()` / `s.sort_custom(cmp)`  |
| `s.Slice(a, b)`              | `s.slice(a, b)`                    |

For Monkey 2 `List<T>` (doubly-linked list), GDScript doesn't ship one. In practice, the Stargate code uses `List<T>` to allow safe mid-iteration removal — in GDScript you achieve the same with an `Array` and the "iterate-backwards" pattern:

```python
for i in range(actors.size() - 1, -1, -1):   # walk in reverse
    var actor: Actor = actors[i]
    if actor.is_dead:
        actors.remove_at(i)                   # safe because we're going backwards
        continue
    actor.update()
```

Or the **compaction pattern** (faster, used in Stargate's actor.monkey2):

```python
var put := 0
for get in actors.size():
    var actor: Actor = actors[get]
    if not actor.state: continue
    actor.update()
    if not actor.state: continue
    actors[put] = actor
    put += 1
actors.resize(put)
```

This translates almost verbatim. Use it for hot loops.

For `Map<K,V>`, use Godot's `Dictionary`:

| Monkey 2 `Map<String, Int>`       | GDScript                          |
|------------------------------------|-----------------------------------|
| `Local m := New Map<String, Int>` | `var m: Dictionary[String, int] = {}` |
| `m.Set("key", 5)`                 | `m["key"] = 5`                    |
| `m.Get("key")`                    | `m["key"]` or `m.get("key", 0)`   |
| `m.Contains("key")`               | `m.has("key")` or `"key" in m`    |
| `m.Remove("key")`                 | `m.erase("key")`                  |

### 2.8 Properties

Monkey 2 has explicit `Property name:Type() / Setter (value:Type)` blocks. GDScript has `get`/`set` syntax inline on a variable:

```python
# Monkey 2:
# Property Dead:Bool()
#     Return _dead
# Setter (value:Bool)
#     _dead = value
# End

# GDScript:
var dead: bool = false:
    get:
        return dead
    set(value):
        dead = value
```

For a property backed by a different field (the Monkey 2 idiom of having `_dead` and `Property Dead`), GDScript can just use the variable directly:

```python
var dead: bool = false
# ...other code reads/writes dead directly
```

If you need side effects on set:

```python
var dead: bool = false:
    set(value):
        dead = value
        if value: emit_signal("killed")    # for example
```

GDScript also has a shorthand for backing-store-with-side-effects:

```python
@onready var _hp_bar: ProgressBar = $HPBar
var hp: int = 100:
    set(value):
        hp = clamp(value, 0, 100)
        _hp_bar.value = hp
```

### 2.9 Enums

Monkey 2 `Enum` becomes GDScript `enum`:

```python
# Monkey 2:
# Enum GameState
#     Title
#     Playing
#     Won
#     Over
# End

# GDScript:
enum GameState { TITLE, PLAYING, WON, OVER }
```

Access: `GameState.TITLE`. GDScript enums are just named ints — same as Monkey 2. You can give explicit values:

```python
enum HumanoidState { IDLE = 1, UNDER_ATTACK = 2, PICKED_UP = 3, FALLING = 4, RESCUED = 5 }
```

Note GDScript convention is `SCREAMING_SNAKE_CASE` for enum values, vs Monkey 2's `PascalCase`.

### 2.10 Operators

Most operators are identical:

| Monkey 2     | GDScript    |
|--------------|-------------|
| `+ - * /`    | `+ - * /`   |
| `Mod`        | `%`         |
| `Shl`        | `<<`        |
| `Shr`        | `>>`        |
| `&`          | `&`         |
| `\|`         | `\|`        |
| `~` (XOR)    | `^`         |
| `~` (unary complement) | `~` |
| `=` (equality) | `==`      |
| `<>`         | `!=`        |
| `Not`        | `not` or `!`|
| `And`        | `and` or `&&` |
| `Or`         | `or` or `\|\|` |
| `?Else` (Elvis) | no direct equiv. — use `if x != null else y` |
| `?.` (safe access) | no direct equiv. — use `if obj: obj.field` |
| `Cast<T>(v)` | `v as T`    |
| `Typeof(v)`  | `typeof(v)` (returns int enum) or `is T` for type check |
| `Varptr x`   | not applicable — GDScript has no pointers |

**Critical:** Monkey 2 uses `=` for both assignment and equality (the parser disambiguates by context). GDScript uses `=` for assignment and `==` for equality, like every other modern language. **When porting, every `=` inside a condition must become `==`.**

**Hex literals:** Monkey 2 `$FF` becomes GDScript `0xFF`. Both work fine.

**String escapes:** Monkey 2 uses `~` for escapes (`~n`, `~q`, `~t`, `~r`). GDScript uses `\` (`\n`, `\"`, `\t`, `\r`). When porting strings with escapes, convert each `~X` to `\X`.

### 2.11 Operator Overloading

GDScript **does not support operator overloading**. The Monkey 2 `Operator+:Vec2(...)` patterns disappear. Where the original code does `v1 + v2` on a custom struct, you'll either:

- Use Godot's `Vector2` instead (which has `+`, `-`, `*`, `/`, `.normalized()`, `.length()`, `.lerp()`, etc. built in), or
- Call a method explicitly: `v1.plus(v2)` instead of `v1 + v2`.

In practice, almost every Monkey 2 operator overload in the Stargate source is on a vector or color type — both already exist in Godot, so the issue rarely surfaces.

### 2.12 Lambdas and Function Values

Monkey 2 lambdas with capture map cleanly to GDScript lambdas:

```python
# Monkey 2:
# For Local i := 0 Until 10
#     Test( Lambda()
#         Print i
#     End )
# Next

# GDScript:
for i in 10:
    test(func(): print(i))
```

GDScript's `func(...)` literal captures variables by reference (different from Monkey 2's by-copy capture — beware in loops where you want the captured value, not the variable). To force a copy in GDScript:

```python
for i in 10:
    var captured := i
    test(func(): print(captured))    # captures `captured`, not `i`
```

Functions as first-class values become `Callable`:

```python
# Pass a function as argument
func tester(fn: Callable) -> void:
    fn.call()

tester(test1)                        # or tester(self.test1)
tester(func(): print("hi"))
```

Methods bound to objects use `Callable(obj, "method_name")` or just reference `obj.method_name`.

### 2.13 Comments

| Monkey 2          | GDScript          |
|-------------------|-------------------|
| `' single line`   | `# single line`   |
| `#Rem … #End`     | `"""block"""` (a string used as a comment) |

GDScript has no native block comment syntax — convention is to use multi-line strings as block comments, or just prefix each line with `#`.

---

## 3. Framework Mapping — Mojo → Godot

### 3.1 Boot Sequence

Monkey 2:
```
Function Main()
    New AppInstance
    New Stargate            ' the Window subclass
    App.Run()
End
```

Godot:
```
project.godot specifies "run/main_scene" = "res://main/Main.tscn"
```

There is no `Main` function. Godot finds the main scene from `project.godot` and instantiates it. Replace `Main()` with whatever setup code goes into `Main.gd`'s `_ready()`.

### 3.2 The Window Class

Monkey 2's `Window` (a subclass of `View`) is the toplevel container. In Godot, the toplevel is the **main scene**, and within it there's an implicit `Window` (the OS window) managed by the engine. You don't subclass `Window` — you build a scene tree that uses the window's viewport.

The Monkey 2 `Stargate` class (the toplevel `Window` in `stargate.monkey2`) translates to a `Main` scene with this structure:

```
Main (Node)
├── PlayView (Control)
│   ├── GameView (Node2D)          ' renders planet + actors
│   │   ├── Camera2D
│   │   ├── Planet (Node2D)
│   │   ├── Stars (Node2D)
│   │   └── ActorContainer (Node2D)
│   ├── Scanner (Control)          ' top-center minimap
│   ├── StatsViewLeft (Control)    ' top-left score
│   └── StatsViewRight (Control)   ' top-right
├── TitleScreen (Control)          ' shown initially
└── DialogOverlay (CanvasLayer)    ' for "WAVE COMPLETE" etc.
```

The "swap `ContentView`" pattern (Stargate: `ContentView = titlePage` / `ContentView = playView`) becomes setting `visible = true/false` on subtrees of the main scene, or using `change_scene_to_file` for a hard scene change.

### 3.3 The Game Loop

Monkey 2 Stargate uses `New Timer(60, OnUpdate)` for a fixed 60 Hz logic tick. Godot has this built in: any node receiving `_physics_process(delta)` is called at the project's physics tick rate (default 60 Hz, configurable):

```python
extends Node

func _physics_process(delta: float) -> void:
    GameState.tick()                 # advance game logic
    # rendering happens automatically by the scene tree
```

Mapping:

| Monkey 2                                | Godot 4                                |
|------------------------------------------|----------------------------------------|
| `New Timer(60, OnUpdate)`                | Use `_physics_process(delta)` everywhere |
| Game-logic tick                           | `_physics_process(delta)`             |
| Render request (`App.RequestRender`)      | Automatic — every node is redrawn by the engine each frame |
| Per-actor update                          | Per-actor `_physics_process(delta)`   |
| Custom timed callbacks (single-shot)      | `await get_tree().create_timer(seconds).timeout` |
| Repeated timed callbacks                  | `Timer` node configured one-shot=false |

`_process(delta)` is the rendering-rate variant (called every frame, variable rate). `_physics_process(delta)` is the fixed-rate variant (60 Hz default).

**Important:** `delta` in `_physics_process` is always `1.0 / physics_tick_rate` (typically `1/60 ≈ 0.0167`). To keep Stargate's "per-tick velocity" values working unchanged:

```python
# Monkey 2: position += velocity (per-tick at 60Hz)
# Godot: same thing, since _physics_process is also 60Hz
position += velocity

# But for correctness when ticks miss or skip:
position += velocity * (delta * 60.0)   # multiply by 60 so velocity stays in per-tick units
```

Either approach is valid. For maximum fidelity to the original game feel, **don't multiply** — accept that the simulation is locked to 60 Hz and trust the engine.

### 3.4 Canvas Drawing

Monkey 2 has a single `Canvas` you draw into during `OnRender`. Godot has two options:

**Option A — Scene nodes (idiomatic).** Use `Sprite2D`, `AnimatedSprite2D`, `Line2D`, `Polygon2D`, etc. Each node renders itself. Most actors should be `Sprite2D` or `AnimatedSprite2D` children of `Node2D`.

**Option B — Immediate drawing via `_draw()`.** Override `_draw()` on a `Node2D`/`Control` and call `draw_*` methods inside. Equivalent to Monkey 2's `OnRender(canvas)`. Use this for procedural drawing like the mountains, the stars, the minimap, and the implode/explode effect.

Method mapping (`_draw()` API):

| Monkey 2 `canvas.X`            | Godot `draw_X` (inside `_draw()`)         |
|---------------------------------|-------------------------------------------|
| `canvas.DrawRect(x, y, w, h)`  | `draw_rect(Rect2(x, y, w, h), color)`     |
| `canvas.DrawLine(x1, y1, x2, y2)` | `draw_line(Vector2(x1, y1), Vector2(x2, y2), color, width)` |
| `canvas.DrawOval(x, y, w, h)`  | `draw_circle(center, radius, color)` (only circles, no ovals natively) |
| `canvas.DrawTriangle(...)`     | `draw_polygon(PackedVector2Array, PackedColorArray)` |
| `canvas.DrawPoly(verts)`       | `draw_polygon(PackedVector2Array, PackedColorArray)` |
| `canvas.DrawText(s, x, y)`     | `draw_string(font, Vector2(x, y), s)`     |
| `canvas.DrawImage(img, x, y)`  | `draw_texture(texture, Vector2(x, y))`    |
| `canvas.DrawImage(img, x, y, rot, sx, sy)` | `draw_texture_rect(...)` or use Transform2D and `draw_set_transform_matrix` |
| `canvas.DrawPoint(x, y)`       | `draw_circle(pos, 0.5, color)` or set a pixel via Image |
| `canvas.Color = c`             | Pass `color` to each `draw_*` call        |
| `canvas.Alpha = a`             | `Color(r, g, b, a)` in the color argument |
| `canvas.LineWidth = w`         | `width` argument to `draw_line`           |
| `canvas.Font = f`              | `font` argument to `draw_string`          |
| `canvas.PushMatrix()`          | `draw_set_transform_matrix(...)`          |
| `canvas.Translate(x, y)`       | `draw_set_transform(Vector2(x, y), rot, scale)` |
| `canvas.Rotate(r)`             | Combine into `draw_set_transform`         |
| `canvas.Scale(sx, sy)`         | Combine into `draw_set_transform`         |
| `canvas.PopMatrix()`           | `draw_set_transform_matrix(Transform2D.IDENTITY)` |
| `canvas.Scissor = rect`        | `RID_clip` or `Control.clip_contents`     |
| `canvas.Clear(color)`          | Set the parent's `ClearColor` or fill a `draw_rect` |
| `canvas.BlendMode = mode`      | Set on the node's `CanvasItem.material` or use `BackBufferCopy` |
| `canvas.Flush()`               | Not needed — Godot batches automatically  |

To trigger a redraw of a `_draw()` method, call `queue_redraw()` on the node.

For most actors, **prefer scene nodes** (Sprite2D + child colliders) over `_draw()` — they're easier to reason about, support the editor preview, and the engine optimizes them better. Use `_draw()` only for the planet terrain, stars, minimap, and the implode effect.

### 3.5 Input

Monkey 2 polls global devices: `Keyboard.KeyDown(Key.X)`, `Mouse.X`, `Mouse.Y`, `Keyboard.KeyHit(Key.Space)`.

Godot's idiomatic approach is the **InputMap**: define named actions in Project Settings, then poll them:

```python
# Define actions in project.godot:
# input/thrust = "key Period"
# input/reverse = "key LeftAlt"
# input/fire = "key Slash"
# input/pitch_up = "key A"
# input/pitch_down = "key Z"
# input/start_game = "key Space"

# In your scripts:
if Input.is_action_pressed("thrust"):
    velocity.x += (direction * 10.0 - velocity.x) * 0.025

if Input.is_action_just_pressed("fire"):      # one-shot — equivalent to KeyHit
    spawn_lazer()
```

Mapping:

| Monkey 2                            | Godot 4                                       |
|--------------------------------------|-----------------------------------------------|
| `Keyboard.KeyDown(Key.X)`           | `Input.is_action_pressed("action_name")`      |
| `Keyboard.KeyHit(Key.X)`            | `Input.is_action_just_pressed("action_name")` |
| `Keyboard.KeyReleased(Key.X)`       | `Input.is_action_just_released("action_name")`|
| `Mouse.X`, `Mouse.Y`                | `get_viewport().get_mouse_position()` (returns Vector2) |
| `Mouse.ButtonDown(MouseButton.Left)`| `Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)` |
| `OnKeyEvent(event)`                 | `func _input(event: InputEvent):` or `_unhandled_input` |
| `OnMouseEvent(event)`               | Same — both keyboard and mouse come through `_input` |

The big win is **InputMap** lets users (or you) remap controls without touching code. Always use named actions, not raw key codes.

#### Multi-bind every action (added 2026-05-25)

Modifier keys (LeftAlt/Option, LeftShift, LeftCtrl/Cmd) are **unreliable across platforms**: macOS Option can be intercepted by the OS, some Linux WMs grab Alt for window dragging, and Godot's `location` constraint (`KEY_LOCATION_LEFT` vs `KEY_LOCATION_RIGHT`) tightens the match in surprising ways. After hitting this with `reverse`-on-LeftAlt during the Stargate port, the safe pattern is: **always bind the original key plus at least one non-modifier backup**.

```
reverse = Alt (location 0 = any)  +  Shift (location 0)  +  X
```

In `project.godot` this is just three event entries in the action's `events` array. `Input.is_action_pressed("reverse")` returns true if *any* of them are pressed. Apply to every action with a known platform-flaky binding (essentially any modifier key).

### 3.6 Audio

Monkey 2: `Sound.Load("asset::boom.wav")`, then `sound.Play()`. Godot uses `AudioStreamPlayer` (or `AudioStreamPlayer2D` for positional 2D audio):

```python
# Preload (loads at scene load time)
const BOOM := preload("res://assets/sounds/explosion.wav")

@onready var sfx: AudioStreamPlayer = $SFX

func explode() -> void:
    sfx.stream = BOOM
    sfx.play()
```

For a global SFX pool, make an autoload singleton:

```python
# globals/Audio.gd — autoload
extends Node

const SOUNDS := {
    "explosion": preload("res://assets/sounds/explosion.wav"),
    "lazer": preload("res://assets/sounds/lazer.wav"),
    "powerup": preload("res://assets/sounds/powerup.wav"),
}

var _players: Array[AudioStreamPlayer] = []

func _ready() -> void:
    for i in 8:    # pool of 8 simultaneous voices
        var p := AudioStreamPlayer.new()
        add_child(p)
        _players.append(p)

func play(name: String, volume_db: float = 0.0) -> void:
    for p in _players:
        if not p.playing:
            p.stream = SOUNDS[name]
            p.volume_db = volume_db
            p.play()
            return
```

Then anywhere: `Audio.play("explosion")`. This solves the "audio playback was commented out everywhere in the original" issue cleanly.

For music (Monkey 2 `Audio.PlayMusic`), use a dedicated `AudioStreamPlayer` with looping enabled, or set the import format to OGG and configure looping in the import inspector.

### 3.7 Assets

Monkey 2 imports assets via `#Import "asset::xxx"` and the compiler bundles them. Godot uses **`res://`** paths — anything in the project folder is automatically available:

```python
# Monkey 2:
# #Import "stargatesprites.png"
# sprites = Image.Load( "asset::stargatesprites.png" )

# Godot:
const SPRITES := preload("res://assets/sprites/stargatesprites.png") as Texture2D
# or load at runtime:
var sprites: Texture2D = load("res://assets/sprites/stargatesprites.png")
```

Mapping:

| Monkey 2                                  | Godot 4                                            |
|--------------------------------------------|----------------------------------------------------|
| `#Import "foo.png"` + `Image.Load("asset::foo.png")` | `preload("res://path/foo.png")`         |
| `#Import "foo.wav"` + `Sound.Load(...)`    | `preload("res://path/foo.wav")`                    |
| `#Import "foo.ttf"` + `Font.Load(...)`     | `preload("res://path/foo.ttf")`                    |
| `#Import "foo.html"` + `LoadString(...)`   | `FileAccess.get_file_as_string("res://path/foo.html")` |
| `#Import "images/"` (folder import)        | All files in the folder are auto-imported          |

`preload` happens at parse time (faster), `load` happens at runtime (lazier, allows dynamic paths).

### 3.8 Sprite Atlas → AtlasTexture / SpriteFrames

The Stargate atlas approach (`New Image(sprites, x, y, w, h)`) maps to **AtlasTexture** in Godot. Create a `.tres` file per sub-sprite, or build them in code:

```python
# In ActorInit or similar
var atlas := preload("res://assets/sprites/stargatesprites.png") as Texture2D

func grab_image(x: int, y: int, w: int, h: int) -> AtlasTexture:
    var at := AtlasTexture.new()
    at.atlas = atlas
    at.region = Rect2(x, y, w, h)
    return at

func grab_anim(x: int, y: int, w: int, h: int, count: int, pitch: int) -> Array[AtlasTexture]:
    var frames: Array[AtlasTexture] = []
    for i in count:
        frames.append(grab_image(x + i * pitch, y, w, h))
    return frames
```

For **animated sprites** (the Monkey 2 `anim:Image[]` pattern), use `AnimatedSprite2D` with a `SpriteFrames` resource. You can build a `SpriteFrames` in code:

```python
var frames := SpriteFrames.new()
frames.add_animation("default")
frames.set_animation_speed("default", 12.0)   # 12 fps
for tex in grab_anim(204, 169, 18, 16, 4, 60):
    frames.add_frame("default", tex)

$AnimatedSprite2D.sprite_frames = frames
$AnimatedSprite2D.play("default")
```

For atlases where you want to set the "handle" (Monkey 2's `image.Handle = Vec2f(.5, .5)` for center anchoring), Godot has `Sprite2D.centered` (boolean, default true) and `Sprite2D.offset` (Vector2). With `centered = true` (default), the sprite is centered on its node position — equivalent to Monkey 2's `Handle = (.5, .5)`.

### 3.9 Pixmap → Image

Monkey 2 `Pixmap` (procedural pixel buffers) maps to Godot's `Image`:

```python
# Monkey 2:
# Local pm := New Pixmap( w, h )
# pm.SetPixelARGB( x, y, $ff884400 )
# Local img := New Image( pm )

# Godot:
var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
img.set_pixel(x, y, Color(0x88/255.0, 0x44/255.0, 0.0, 1.0))
var tex := ImageTexture.create_from_image(img)
```

Or use `Color.hex` (e.g. `Color.hex(0xff884400)` — Godot uses RGBA order, so adapt).

### 3.10 Color

Monkey 2 `Color(r, g, b, a)` with components in 0..1 → Godot `Color(r, g, b, a)` with components in 0..1. Identical.

Predefined colors: Monkey 2 `Color.White`, `Color.Red` etc. → Godot `Color.WHITE`, `Color.RED` etc. (uppercase).

---

## 4. Math Type Mapping

### 4.1 Vectors

| Monkey 2     | Godot 4    |
|--------------|------------|
| `Vec2f`      | `Vector2`  |
| `Vec2i`      | `Vector2i` |
| `Vec3f`      | `Vector3`  |
| `Vec3i`      | `Vector3i` |
| `Vec4f`      | `Vector4`  |

Method mapping for `Vector2`:

| Monkey 2 `Vec2f.X`              | Godot `Vector2.X`                           |
|----------------------------------|---------------------------------------------|
| `v.Normalize()`                 | `v.normalized()` (returns new, doesn't mutate) |
| `v.Length()`                    | `v.length()`                                |
| `v.LengthSquared()`             | `v.length_squared()`                        |
| `v.Dot(other)`                  | `v.dot(other)`                              |
| `v.Distance(other)`             | `v.distance_to(other)`                      |
| `v.Blend(other, t)`             | `v.lerp(other, t)`                          |
| `v + v2`, `v - v2`, `v * s`     | Same — operators work                       |
| `v.X`, `v.Y`                    | `v.x`, `v.y` (lowercase)                    |

Godot's `Vector2` also has many extras: `angle()`, `rotated(rad)`, `clamp(min, max)`, `move_toward(target, delta)`, `direction_to(other)`, etc.

### 4.2 Rectangles

| Monkey 2     | Godot 4   |
|--------------|-----------|
| `Rectf`      | `Rect2`   |
| `Recti`      | `Rect2i`  |

```python
# Monkey 2: Recti(x0, y0, x1, y1)  // top-left to bottom-right
# Godot:    Rect2(position, size)  // top-left and size
var r1 := Rect2(10, 20, 100, 50)            # position (10,20), size (100,50)
var r2 := Rect2(Vector2(10, 20), Vector2(100, 50))
```

Methods:

| Monkey 2 `Recti`              | Godot `Rect2`                          |
|--------------------------------|----------------------------------------|
| `r.Intersects(other)`         | `r.intersects(other)`                  |
| `r.Width`, `r.Height`         | `r.size.x`, `r.size.y`                 |
| `r.Top`, `r.Left`             | `r.position.y`, `r.position.x`         |
| `r.Bottom`, `r.Right`         | `r.end.y`, `r.end.x`                   |
| `r.TopLeft`                   | `r.position`                           |

### 4.3 Math Functions

| Monkey 2          | GDScript / Godot          |
|-------------------|---------------------------|
| `Sin(x)`, `Cos(x)`, `Tan(x)` | `sin(x)`, `cos(x)`, `tan(x)` (radians) |
| `ASin`, `ACos`, `ATan`, `ATan2` | `asin`, `acos`, `atan`, `atan2`  |
| `Sqrt(x)`         | `sqrt(x)`                 |
| `Pow(x, y)`       | `pow(x, y)` or `x ** y`   |
| `Abs(x)`          | `abs(x)`                  |
| `Min(a, b)`, `Max(a, b)` | `min(a, b)`, `max(a, b)` |
| `Clamp(v, lo, hi)`| `clamp(v, lo, hi)` (or `clampi` for ints) |
| `Floor(x)`, `Ceil(x)`, `Round(x)` | `floor(x)`, `ceil(x)`, `round(x)` |
| `Rnd()`           | `randf()` (0..1) — call `randomize()` once at start |
| `Rnd(max)`        | `randf() * max` or `randi() % int(max)` |
| `Rnd(min, max)`   | `randf_range(min, max)` or `randi_range(min, max)` |
| `SeedRnd(s)`      | `seed(s)`                 |
| `Pi`              | `PI`                      |
| `TwoPi`           | `TAU` (Godot's idiomatic constant for 2π) |

---

## 5. The Actor System Translation

This is the heart of the Stargate port. The original uses a type-tagged registry with parallel global arrays. The clean Godot translation uses **groups** and **collision layers**.

### 5.1 The Actor Base Class

```python
# actors/Actor.gd
class_name Actor
extends Node2D

enum State { FRAGGING = -1, DEAD = 0, ALIVE = 1 }

# Behavior flags (kept as bitflags for direct portability from Monkey 2 source)
const FLAG_WRAP_Y       := 1
const FLAG_CLAMP_Y      := 2
const FLAG_AUTODESTROY  := 4
const FLAG_X_FLIP_IMAGE := 8

@export var actor_type: StringName = &""   # e.g. "lander", "mutant" — used for groups
@export var blip_color: Color = Color.WHITE
@export var points: int = 0

var state: int = State.ALIVE
var flags: int = 0

var velocity: Vector2 = Vector2.ZERO
var in_view: bool = false
var render_x: float = 0.0
var coll_rect: Rect2 = Rect2()

# Animation
var anim: Array[AtlasTexture] = []
var anim_time: float = 0.0
var anim_speed: float = 0.0

# Implode/explode state
var frag_texture: AtlasTexture = null
var frag_time: float = 0.0
var frag_speed: float = 0.0
var frag_scale: float = 0.0

# Auto-fire
var fire_timer: int = 0
var fire_min: int = 0
var fire_max: int = 0
var destroy_timer: int = 0

func _ready() -> void:
    # Register in the group for this actor type — replaces ActorStacks[tag]
    if actor_type != &"":
        add_to_group(actor_type)
    add_to_group(&"actors")    # all actors

func _physics_process(_delta: float) -> void:
    if state == State.FRAGGING:
        _advance_frag()
        return
    on_update()
    if state <= 0: return
    if destroy_timer > 0:
        destroy_timer -= 1
        if destroy_timer <= 0:
            destroy()
            return
    if in_view and fire_timer > 0:
        fire_timer -= 1
        if fire_timer <= 0:
            _spawn_bullet()
            fire_timer = randi_range(fire_min, fire_max)

# Override in subclasses
func on_update() -> void:
    _apply_velocity()

func on_collide(other: Actor) -> void:
    other.on_killed()
    explode()

func on_killed() -> void:
    explode()

func explode() -> void:
    if state > 0: ActorRegistry.decrement(actor_type)
    state = State.FRAGGING
    frag_time = 0.0
    frag_speed = 0.01
    frag_scale = 50.0
    # Audio.play("explosion")

func implode() -> void:
    state = State.FRAGGING
    frag_time = 1.0
    frag_speed = -0.01
    frag_scale = 50.0

func destroy() -> void:
    if state > 0: ActorRegistry.decrement(actor_type)
    state = State.DEAD
    queue_free()

func _apply_velocity() -> void:
    position += velocity
    position.x = World.wrap_x(position.x)
    if flags & FLAG_CLAMP_Y:
        position.y = clampf(position.y, 0, World.VIEW_HEIGHT)
    elif flags & FLAG_WRAP_Y:
        if position.y < 0: position.y += World.VIEW_HEIGHT
        elif position.y >= World.VIEW_HEIGHT: position.y -= World.VIEW_HEIGHT

func set_fire_timer(easy: int, hard: int) -> void:
    fire_min = 0
    fire_max = int((hard - easy) * GameState.difficulty + easy)
    fire_timer = randi_range(fire_min, fire_max)
```

### 5.2 The Actor Registry (Replacing Global Arrays)

```python
# globals/ActorRegistry.gd — autoload
extends Node

# Replaces Monkey 2: ActorStacks[], ActiveActors[], Collisions[], BlipColors[], ActorPoints[]

# Counts by actor_type (replacing ActiveActors[])
var counts: Dictionary[StringName, int] = {}

# Collision matrix: which actor_types each type can hit (replacing Collisions[])
var collision_matrix: Dictionary[StringName, Array] = {}

func _ready() -> void:
    # Register collisions as in lazer.monkey2, player.monkey2 InitX functions
    collision_matrix[&"player"] = [&"lander", &"bullet", &"mutant", &"bomber", &"bomb", &"baiter"]
    collision_matrix[&"lazer"]  = [&"humanoid", &"lander", &"mutant", &"bomber", &"pod", &"swarmer", &"baiter"]
    collision_matrix[&"humanoid"] = [&"player"]

func register(actor_type: StringName) -> void:
    counts[actor_type] = counts.get(actor_type, 0) + 1

func decrement(actor_type: StringName) -> void:
    counts[actor_type] = max(0, counts.get(actor_type, 0) - 1)

func count(actor_type: StringName) -> int:
    return counts.get(actor_type, 0)

func get_all(actor_type: StringName) -> Array[Node]:
    return get_tree().get_nodes_in_group(actor_type)

func find_random(actor_type: StringName, with_state: int = Actor.State.ALIVE) -> Actor:
    var candidates := get_all(actor_type)
    if candidates.is_empty(): return null
    var start := randi() % candidates.size()
    for i in candidates.size():
        var a := candidates[(start + i) % candidates.size()] as Actor
        if a and a.state == with_state:
            return a
    return null
```

The `get_tree().get_nodes_in_group(name)` call is Godot's equivalent of iterating `ActorStacks[tag]`. Groups are nearly free to query — Godot maintains them internally.

### 5.3 Collision — Manual AABB (Verbatim) vs Area2D (Polish-Pass Option)

> **Correction (2026-05-25):** the original draft of this section pushed Area2D as the only sensible choice. After implementing through Step 7 with manual AABB, the trade-offs are clearer — **for a verbatim port, manual AABB is the better choice**; Area2D is the optional upgrade. The recommendation below is reversed.

#### Recommended: Manual AABB matching source

The Monkey 2 `actor.monkey2:313-346` `CollideActors()` function is short, explicit, and uses an **asymmetric collision matrix**: Player's matrix includes Lander, but Lander's matrix does *not* include Player — only one side of each pair fires `on_collide`. This asymmetry isn't incidental; it's how the source decides who scores, who explodes, and who calls whose `on_killed()`. Replicating it in Godot is straightforward:

```gdscript
# In Main.gd — called every _physics_process
func _collide_actors() -> void:
    for actor_type in ActorRegistry.collision_matrix.keys():
        var targets: Array = ActorRegistry.collision_matrix[actor_type]
        var attackers := get_tree().get_nodes_in_group(
            ActorRegistry._group_name_for(actor_type))
        for a_node in attackers:
            var a := a_node as Actor
            if a == null or a.state <= 0: continue
            for target_type in targets:
                var defenders := get_tree().get_nodes_in_group(
                    ActorRegistry._group_name_for(target_type))
                for t_node in defenders:
                    var t := t_node as Actor
                    if t == null or t.state <= 0: continue
                    if a.coll_rect.intersects(t.coll_rect):
                        a.on_collide(t)
                        if a.state <= 0: break
```

The matrix is registered once at game start (port of the various `InitX` functions):

```gdscript
ActorRegistry.collision_matrix[Actor.TYPE_PLAYER] = [
    Actor.TYPE_LANDER, Actor.TYPE_BULLET, Actor.TYPE_MUTANT,
    Actor.TYPE_BOMBER, Actor.TYPE_BOMB, Actor.TYPE_BAITER]
ActorRegistry.collision_matrix[Actor.TYPE_LAZER] = [
    Actor.TYPE_HUMANOID, Actor.TYPE_LANDER, Actor.TYPE_MUTANT,
    Actor.TYPE_BOMBER, Actor.TYPE_POD, Actor.TYPE_SWARMER, Actor.TYPE_BAITER]
ActorRegistry.collision_matrix[Actor.TYPE_HUMANOID] = [Actor.TYPE_PLAYER]
```

Each `Actor.coll_rect` is rebuilt every tick in `Actor._apply_motion` (port of `actor.monkey2:212-215`). The implementation is ~30 lines of GDScript total, matches the source 1:1, and tests cleanly because it's pure logic on `Rect2.intersects()`.

#### Why not Area2D for the initial port

- **Forces .tscn files for every actor**. Manual AABB lets you instantiate via `Actor.new()` in code, which is faster to iterate and trivially testable. Area2D needs `CollisionShape2D` children, which needs scenes.
- **Asymmetric collisions are awkward**. Layer/mask bitmasks fire `area_entered` on both bodies, so you'd need either a "who's allowed to react" check inside each handler, or split each actor into two Area2Ds (attacker + defender). Either way you reinvent the matrix, just with more nodes.
- **Editor debugging benefit is marginal at this scale**. Stargate has ≤100 actors and 1000 collision checks per tick. Manual AABB is plenty fast and easier to log.

#### When Area2D makes sense

Switch to Area2D in a later polish pass *if* you (a) add hundreds more actors, (b) want shapes other than rectangles (`CircleShape2D`, `CapsuleShape2D`), or (c) want the physics engine to compute swept collisions for very fast bullets. None of those are required for verbatim parity.

---

## 6. Camera Model

The Stargate port's camera setup is a screen-space anchor pattern that's specific to horizontal-scrolling shooters with a cylindrical world. §6.0 covers the generic camera-model choices; §6.1 covers cylindrical-world wrap math; §6.2 is the Stargate-specific anchor-camera setup as a worked example.

### 6.0 Picking a camera model

Three patterns cover most 2D games:

| Pattern | When to use | Implementation |
|---|---|---|
| **Free camera, no follow** | Fixed-screen games (single-screen platformer like *Bubble Bobble*, top-down arena like *Robotron*) | `Camera2D` at the viewport center; never moves. Actors live at screen coords. |
| **Follow camera** | Side-scrollers / platformers / metroidvanias where the player should drift around a region of the screen | `Camera2D` as a child of the player, with `position_smoothing_enabled = true` and `drag_margin_*` set. Built-in behavior; minimal code. |
| **Anchor camera** | Screen-space games where the player should sit at a fixed screen X (Defender, Stargate, *R-Type*-style scrollers) | `Camera2D` as a **sibling** of the player, position updated each tick from `player.position`. See §6.2. |

**Generic Camera2D pitfalls** (regardless of pattern):

- **Don't make Camera2D a child of Player unless you want both-axis follow.** A child camera inherits the parent's transform, which defeats any per-axis lock you might want. If you need "follow X, lock Y" or any asymmetric behavior, the camera must be a sibling so you control the transform directly. *(The Stargate port hit this — a child camera glued the ship to viewport-center.)*
- **`Camera2D.position_smoothing_enabled` lags one frame.** Fine for most games; surprising if you're trying to assert "actor at screen-x = N" in a playtest. Disable for tests, enable for play.
- **Multiple Camera2Ds**: only the one with `enabled = true` and highest priority renders. Call `camera.make_current()` after add_child to be explicit.

### 6.1 Cylindrical World Wrapping (generic)

Godot doesn't have built-in toroidal worlds, but the wrap is easy. Store all positions in `[0, PLANET_WIDTH)`, apply `World.wrap_x()` after every move. The camera sees the modular position; the renderer just renders. Applies to any side-scroller with a looping world.

```python
# globals/World.gd — autoload
extends Node

const PLANET_WIDTH: float = 3680.0
const PLANET_HEIGHT: float = 460.0
const VIEW_WIDTH: float = 960.0
const VIEW_HEIGHT: float = 460.0

func wrap_x(x: float) -> float:
    return fposmod(x, PLANET_WIDTH)

func delta_x(from_x: float, to_x: float) -> float:
    var t := to_x - from_x
    if t >= PLANET_WIDTH * 0.5: return t - PLANET_WIDTH
    if t < -PLANET_WIDTH * 0.5: return t + PLANET_WIDTH
    return t

func random_position() -> Vector2:
    return Vector2(randf() * PLANET_WIDTH,
                   randf() * (PLANET_HEIGHT * 0.5) + PLANET_HEIGHT * 0.25)

func random_velocity(magnitude: float = 1.0) -> Vector2:
    var an := randf() * TAU
    return Vector2(cos(an), sin(an)) * magnitude
```

`fposmod` is Godot's "always-positive modulo" — `fposmod(-10, 100) == 90`, exactly what a `WrapX` needs.

For **rendering across the seam**, draw actors twice when within one viewport width of either edge — once at `x` and once at `x ± PLANET_WIDTH`. Or rely on Godot's `Parallax2D` with the `repeat` mode set, which handles this automatically.

### 6.2 Stargate-style anchor camera (worked example)

> **Correction (2026-05-25):** the original draft of this section claimed the `ScrollX` trick was unnecessary and recommended a simple "Camera2D as Player child, follows automatically." That setup *looks* right in the editor but produces three subtle bugs in play: (1) the ship is glued to the viewport center instead of anchored at screen x≈144 as in the source; (2) the camera follows in Y so pitching up/down yanks the whole world up/down instead of moving the ship within the frame; (3) actors and mountains drawn at camera-relative coordinates appear stationary while only parallaxed elements (stars) seem to scroll. The corrected model is below.

The original Stargate renders entirely in **screen space**: the player draws at `renderx` (an X coord in `[0, ViewWidth)`), and `ScrollX` is *derived* from `player.position.x - renderx - ViewX`. There's no camera abstraction in the source.

The cleanest Godot equivalent is a `Camera2D` that is **a sibling of the actors**, **manually positioned each physics tick**, with **Y locked at the viewport center**:

```
Main (Node2D)
├── Planet (Node2D)        # renders mountains at absolute world coords in [0, PLANET_WIDTH)
├── Actors (Node2D)        # all actors (including Player) as children, at planet coords
├── Camera2D               # sibling, NOT a child of Player
└── HUD (CanvasLayer)
```

Actors live at their planet coordinates (`position.x` in `[0, PLANET_WIDTH)`, `position.y` in `[0, VIEW_HEIGHT]`). The camera is anchored such that the player appears at screen x = `render_x`:

```gdscript
# In Main.gd
func _update_camera() -> void:
    camera.global_position = Vector2(
        player.position.x - player.render_x + World.VIEW_WIDTH * 0.5,
        World.VIEW_HEIGHT * 0.5 - World.SCANNER_HEIGHT * 0.5)
```

- X term: anchors the ship at screen x = `render_x` (≈144 from the left when facing right). As `render_x` drifts forward with velocity (per `player.monkey2:75-83`), the ship shifts visibly within the frame.
- Y term: `VIEW_HEIGHT * 0.5 - SCANNER_HEIGHT * 0.5`. This locks the camera at the **playfield centre** so world Y=0 (top of playfield) maps to screen Y=SCANNER_HEIGHT and the playfield never overlaps the minimap/scanner CanvasLayer above it. Don't simplify to `VIEW_HEIGHT * 0.5` — see the correction callout below.

The Player updates its own `render_x` field in `on_update()` (port of `player.monkey2:75-83`); Main reads it when positioning the camera. The Actor base no longer needs to derive `GameState.scroll_x` from `position.x - render_x - ViewX` — that field is computed where it's actually needed (Lazer setup, Minimap drawing) directly from the camera position.

**Don't make Camera2D a child of Player.** A child camera follows in both axes and inherits the parent's transform, which defeats both the X-anchor and the Y-lock. Always sibling + manual position.

> **Correction (2026-05-26) — scanner overlap:** the original draft of this section used `camera.y = VIEW_HEIGHT * 0.5` (230 in this geometry). That centres the playfield in the *viewport*, leaving 40 px of padding on top *and* bottom — and the top 40 px gets eaten by the minimap CanvasLayer (which has an opaque background). Sprites in the upper playfield disappear under the scanner. The Monkey 2 sample sidesteps this by using **mojox layout views** (`stargate.monkey2:30-99` — `GameView` with `Gravity=(0,1)` plus `ScannerView` with `Gravity=(.5,0)`), which allocate disjoint screen rectangles so the playfield and scanner never overlap. A single Godot viewport has no such layout mechanism, so the camera Y must be offset by half the scanner height to push the playfield into the band below the scanner. **For any port that uses a CanvasLayer overlay for the scanner/minimap, use `camera.y = VIEW_HEIGHT * 0.5 - SCANNER_HEIGHT * 0.5` — not just `VIEW_HEIGHT * 0.5`.** Pin the contract with a test like `tests/integration/test_camera.gd::test_world_y_zero_maps_to_screen_y_scanner_height` so a future refactor can't silently regress it.

---

## 7. Worked Examples (Stargate)

> The patterns in this section are **illustrative** — the *techniques* (heightmap as `PackedFloat32Array`, minimap as a procedural Control, frag-as-`_draw`-override, two-anchor segment rendering) are reusable, but the *specifics* (mountain terrain, Stargate's minimap, the implode-then-explode visual, Stargate's 1-second screen-wide lazer beam) are not. Skim for the technique that matches your game; if none does, skip the section.

### 7.1 The Mountain Heightmap

Monkey 2 stores `Mountains:Float[]` and reads `Mountains[x]`. In Godot, use a `PackedFloat32Array` (fast, cache-friendly):

```python
# world/Planet.gd
extends Node2D

var mountains: PackedFloat32Array

func _ready() -> void:
    generate_mountains()

func generate_mountains() -> void:
    mountains.resize(int(World.PLANET_WIDTH))
    var h := 160.0
    var y0 := World.PLANET_HEIGHT - h
    var y1 := World.PLANET_HEIGHT - 16.0
    var y := y1
    var dy := -1.0
    for x in int(World.PLANET_WIDTH) - int(h):
        mountains[x] = y - 1
        var t := 0.99 if x < int(World.PLANET_WIDTH * 0.5) else 0.9
        if randf() > t: dy = -dy
        y += dy
        if y < y0 or y > y1:
            dy = -dy
            y += dy
    # ...smoothing tail as in planet.monkey2

func get_height(x: float) -> float:
    return mountains[int(World.wrap_x(x))]

# CORRECTION (2026-05-25): the original example here drew mountains at SCREEN-X
# coordinates (`Rect2(x, ...)`), which only works if Planet is on a CanvasLayer
# that bypasses the camera transform. With the corrected camera setup in §6
# (Camera2D follows in X, locked in Y), mountains must be drawn at their
# ABSOLUTE WORLD coordinates so the camera scrolls them naturally. Draw a
# viewport-wide window around the camera, with a wrap duplicate near the seam.
func _draw() -> void:
    var cam := get_viewport().get_camera_2d()
    var cam_x: float = cam.global_position.x if cam else 0.0
    var half_w := World.VIEW_WIDTH * 0.5 + 8.0
    for x in range(int(cam_x - half_w), int(cam_x + half_w)):
        var px := int(World.wrap_x(float(x)))
        draw_rect(Rect2(x, mountains[px], 2, 2), Color(0.75, 0.25, 0))

func _process(_delta: float) -> void:
    queue_redraw()    # camera moves every frame; redraw the visible mountain window
```

### 7.2 The Minimap

The Monkey 2 pre-rendered double-width `MiniMountains:Image` becomes a child node with its own `_draw()`:

```python
# ui/Minimap.gd
extends Control

@export var scanner_width: int = 640
@export var scanner_height: int = 80

func _draw() -> void:
    var scale_x := scanner_width / World.PLANET_WIDTH
    var scale_y := scanner_height / World.PLANET_HEIGHT
    var scroll_x := %Player.position.x   # adjust to your camera ref

    # Mountains
    for x in scanner_width:
        var planet_x := int(fposmod(x / scale_x + scroll_x, World.PLANET_WIDTH))
        var y := %Planet.mountains[planet_x] * scale_y
        draw_rect(Rect2(x, y, 1, 1), Color(0xff/255.0, 0x88/255.0, 0x44/255.0))

    # Blips
    for actor_type in [&"player", &"lander", &"mutant", &"humanoid", &"bomber", &"pod", &"swarmer", &"baiter"]:
        for actor in get_tree().get_nodes_in_group(actor_type):
            if not (actor is Actor) or (actor as Actor).state <= 0: continue
            var bx := fposmod((actor.position.x - scroll_x) * scale_x, scanner_width)
            var by := actor.position.y * scale_y
            draw_rect(Rect2(bx - 1, by - 1, 3, 3), actor.blip_color)

func _process(_delta: float) -> void:
    queue_redraw()
```

### 7.3 The Implode/Explode Frag Effect

Translate the 3×3-chunks-scattered-by-noise drawing literally — it's a one-shot effect that doesn't fit Godot's particle system well. Override `_draw()` on the actor:

```python
# In Actor.gd
const FRAG_NOISE_SIZE := 4096
static var frag_noise: PackedFloat32Array = _init_frag_noise()

static func _init_frag_noise() -> PackedFloat32Array:
    var arr := PackedFloat32Array()
    arr.resize(FRAG_NOISE_SIZE)
    for i in FRAG_NOISE_SIZE: arr[i] = randf_range(1.0, 1.5)
    return arr

func _draw() -> void:
    if state != State.FRAGGING: return
    if frag_texture == null: return
    var region := frag_texture.region
    var i := 0
    var iy := 1
    while iy < region.size.y - 1:
        var ix := 1
        while ix < region.size.x - 1:
            var t := frag_noise[i % FRAG_NOISE_SIZE] * frag_scale * frag_time + 1.0
            var src_rect := Rect2(region.position.x + ix - 1, region.position.y + iy - 1, 3, 3)
            var dst_rect := Rect2(
                (ix - region.size.x * 0.5) * t - 1,
                (iy - region.size.y * 0.5) * t - 1,
                3, 3)
            draw_texture_rect_region(frag_texture.atlas, dst_rect, src_rect)
            i += 1
            ix += 3
        iy += 3

func _advance_frag() -> void:
    frag_time += frag_speed
    if frag_time >= 1.0:
        state = State.DEAD
        queue_free()
    elif frag_time <= 0.0 and frag_speed < 0:
        state = State.ALIVE   # implode complete
    queue_redraw()
```

### 7.4 The Player Lazer Beam

The lazer is two render-X anchors, one trailing — translate verbatim:

```python
# actors/lazer/Lazer.gd
class_name Lazer
extends Actor

var render_x0: float = 0.0
var render_x1: float = 0.0
var render_vx: float = 0.0
var owner_player: Player = null

func setup(player: Player) -> void:
    owner_player = player
    actor_type = &"lazer"
    add_to_group(&"lazer")
    position.x = player.position.x + player.direction * 6
    position.y = player.position.y + 2
    render_x0 = World.render_x(position.x)
    render_x1 = render_x0
    render_vx = player.direction * 16.0

func on_update() -> void:
    render_x0 += render_vx
    if render_x0 < 0 or render_x0 >= World.VIEW_WIDTH:
        destroy(); return
    position.x = World.planet_x(render_x0)
    render_x1 += render_vx * 0.7
    # collision: update the area2D's shape extents to span the beam
    _update_beam_shape()

func _draw() -> void:
    var x0 := min(render_x0, render_x1)
    var x1 := max(render_x0, render_x1)
    draw_rect(Rect2(x0 - global_position.x, 0, x1 - x0, 2), Color.YELLOW)
```

For collision on a moving line-segment, dynamically resize the `Area2D`'s `RectangleShape2D` every tick — `shape.size = Vector2(x1 - x0, 2)`. Or use `intersect_ray` from the physics server for a true line-segment hit test.

---

## 8. State Machines

GDScript has no native FSM construct. Two clean options for the Stargate enemy AI states:

### 8.1 Inline State Machine (Match-Based)

For simple cases (Humanoid, Lander), a single `enum` + `match` statement is clearest:

```python
# actors/humanoid/Humanoid.gd
class_name Humanoid
extends Actor

enum State { IDLE = 1, UNDER_ATTACK = 2, PICKED_UP = 3, FALLING = 4, RESCUED = 5 }

func on_update() -> void:
    match state:
        State.IDLE:
            position.y = %Planet.get_height(position.x)
            velocity = i_velocity
        State.UNDER_ATTACK:
            velocity = Vector2.ZERO
        State.PICKED_UP:
            velocity = Vector2(0, -lander.i_velocity.y)
        State.FALLING:
            if position.y >= %Planet.get_height(position.x):
                position.y = %Planet.get_height(position.x)
                velocity = i_velocity
                state = State.IDLE
            else:
                if velocity.y < 0: velocity.y = 0
                velocity.y += 0.01
        State.RESCUED:
            # ...
            pass
    super.on_update()
```

### 8.2 Per-State Functions

For complex AI (Lander), split each state into a method:

```python
func _state_idle() -> void: ...
func _state_homing() -> void: ...
func _state_attacking() -> void: ...

func on_update() -> void:
    match state:
        State.IDLE: _state_idle()
        State.HOMING: _state_homing()
        State.ATTACKING: _state_attacking()
    super.on_update()
```

Godot also has a built-in `StateChart` addon (Godot Engine project on the asset library) if you want visual FSMs in the editor. For Stargate's complexity, plain `match` is sufficient and faster to write.

---

## 9. UI — Replacing `mojox`

The `mojox` views in Stargate (title page, dialog overlays, HUD) map directly to Godot Controls:

| Monkey 2 `mojox`    | Godot 4 equivalent                              |
|----------------------|------------------------------------------------|
| `View`              | `Control` (base UI class)                       |
| `Window`            | The main scene root + project window settings   |
| `HtmlView`          | `RichTextLabel` with BBCode (not HTML, but similar) |
| `TextDialog`        | A custom Control + `AcceptDialog` for modal     |
| `Style`             | `StyleBox` (StyleBoxFlat, StyleBoxTexture, etc.) |
| `Layout="float"` + `Gravity` | `Control.layout_mode` + anchor presets |
| `Layout="stretch"`  | Anchor preset "Full Rect"                       |
| `ContentView = X`   | `child.visible = true` / `child.visible = false` to swap |

**Title screen:** create `ui/TitleScreen.tscn` with a `Control` root. Use `RichTextLabel` for text with BBCode formatting (much easier than HTML). For an HTML title screen, either rewrite as BBCode (recommended) or use `HTTPRequest` + an embedded WebView (overkill).

**Dialog overlays** ("WAVE COMPLETE", "GAME OVER"): use `AcceptDialog` for a modal popup, or a custom `Control` with a `ColorRect` background + `Label`. Animate with a `Tween`:

```python
@onready var dialog: Control = $DialogOverlay
@onready var dialog_label: Label = $DialogOverlay/Label

func show_dialog(text: String, duration: float = 2.0) -> void:
    dialog_label.text = text
    dialog.modulate.a = 0.0
    dialog.visible = true
    var tween := create_tween()
    tween.tween_property(dialog, "modulate:a", 1.0, 0.3)
    tween.tween_interval(duration)
    tween.tween_property(dialog, "modulate:a", 0.0, 0.3)
    tween.tween_callback(func(): dialog.visible = false)
```

**HUD:** create `ui/HUD.tscn` with `Label`s for score and lives. Update from the player's signals or by polling `GameState` in `_process`.

---

## 10. Side-by-Side Pattern Cheatsheet

### 10.1 Bitflags

```python
# Monkey 2:           # GDScript:
flags |= ACTOR_AUTODESTROY     # flags |= FLAG_AUTODESTROY
flags &= ~ACTOR_AUTODESTROY    # flags &= ~FLAG_AUTODESTROY
flags ~= ACTOR_AUTODESTROY     # flags ^= FLAG_AUTODESTROY
If flags & ACTOR_X ...         # if flags & FLAG_X: ...
```

`~=` (Monkey 2 toggle/XOR-assign) becomes `^=` in GDScript — GDScript uses `^` for XOR, not `~`.

### 10.2 Difficulty-Interpolated Constants

```python
# Monkey 2:                                           # GDScript:
Local v1 := New Vec2f(Rnd(.5, 1), Rnd(.5, 1))         var v1 := Vector2(randf_range(0.5, 1), randf_range(0.5, 1))
Local v2 := New Vec2f(Rnd(2, 3), Rnd(2, 3))           var v2 := Vector2(randf_range(2, 3), randf_range(2, 3))
ivelocity = v1.Blend(v2, Difficulty)                  i_velocity = v1.lerp(v2, GameState.difficulty)
```

### 10.3 Fire Timer

```python
# Monkey 2:                            # GDScript:
SetFireTimer(150, 50)                  set_fire_timer(150, 50)
# inside Actor:
# fireMax = (hard-easy)*Difficulty+easy   fire_max = int((hard - easy) * GameState.difficulty + easy)
# fireTimer = Rnd(fireMin, fireMax)        fire_timer = randi_range(fire_min, fire_max)
```

### 10.4 Spawn on Death (Pod → 8 Swarmers)

```python
# Monkey 2:                                # GDScript:
Method OnKilled() Override                  func on_killed() -> void:
    For Local i:=0 Until 8                      for i in 8:
        New Swarmer(Self)                           var s := preload("res://actors/swarmer/Swarmer.tscn").instantiate() as Swarmer
                                                    s.position = position
                                                    get_parent().add_child(s)
    End                                         super.on_killed()
    Super.OnKilled()
End
```

### 10.5 Iterate-and-Compact

```python
# Monkey 2:                              # GDScript:
Local put := 0                            var put := 0
For Local get := 0 Until actors.Length    for get in actors.size():
    Local actor := actors[get]                var actor := actors[get] as Actor
    If Not actor.state Continue               if not actor.state: continue
    actor.Update()                            actor.on_update()
    If Not actor.state Continue               if not actor.state: continue
    actors[put] = actor                       actors[put] = actor
    put += 1                                  put += 1
Next
actors.Resize(put)                        actors.resize(put)
```

When using groups + `queue_free()`, this manual compaction goes away — Godot handles it.

---

## 11. Naming Conventions

The biggest stylistic adjustment from Monkey 2 to GDScript is **naming**:

| Monkey 2 (PascalCase) | GDScript (snake_case)      |
|-----------------------|----------------------------|
| `Method OnUpdate()`   | `func on_update():`        |
| `Method GetCell:Cell` | `func get_cell() -> Cell:` |
| `Field someField`     | `var some_field`           |
| `Global ActiveLanders`| `var active_landers` (in autoload) |
| `Const MaxLives`      | `const MAX_LIVES`          |
| `Enum GameState { Title, Playing }` | `enum GameState { TITLE, PLAYING }` |

Classes stay PascalCase (e.g., `class_name Player`, not `class_name player`).

**Files**: GDScript files use `snake_case.gd` by Godot convention, but matching the class name is also accepted. Scene files use `PascalCase.tscn` to match the root node name.

---

## 12. Pitfalls When Porting

Items 1-19 + 22-23 are **engine-level pitfalls** that apply to any Monkey 2 → Godot 4 port. Items 20-21 are **source-quirk examples** illustrating the verbatim policy from §0.1 — preserving Stargate-specific behavior that *looks* like a bug but is the intended source semantics. When you do your own port, expect to encounter your own equivalents of 20-21; that's not a sign the port is wrong, it's a sign verbatim policy is in effect.

Things that bite people:

1. **`=` vs `==`.** Monkey 2 uses `=` for equality inside `If`/`While`. GDScript requires `==`. Search every `If` and `While` body for `=` and convert.
2. **Index range semantics.** Monkey 2 `For i := 0 Until 10` is GDScript `for i in 10`. Monkey 2 `For i := 0 To 10` (inclusive) is GDScript `for i in range(0, 11)` — note the +1.
3. **String char codes.** `str[0]` in Monkey 2 returns an int code; in GDScript it returns a single-character String. Use `str.unicode_at(0)` for the int.
4. **Float division.** `5 / 2` in Monkey 2 is `2.5` if either operand is Float, else `2` (Int). In GDScript `5 / 2` is `2` (int division when both ints) — explicitly cast: `5.0 / 2` or `float(5) / 2` → `2.5`.
5. **`Mod`** is `%` in GDScript — but `%` on negative numbers behaves like C (sign-of-dividend). For "mathematical modulo" (always positive) use `posmod(a, b)` or `fposmod(a, b)`.
6. **Captures in lambdas.** Monkey 2 captures by value (a copy at lambda-creation time). GDScript captures by reference. In a loop, every lambda sees the final loop variable value unless you make a local copy first.
7. **`null` checks.** Monkey 2 uses `If x` implicitly for "non-null". GDScript also accepts `if x:` for non-null on Objects, but for safety prefer `if x != null:`.
8. **Constructor → `_ready` migration.** A lot of setup code in Monkey 2 `Method New()` actually needs the scene tree (e.g., it reads global state, accesses other actors). Move that into `_ready()`. Pure data init stays in `_init()`.
9. **`queue_free` is deferred.** Setting `state = DEAD` in Monkey 2 immediately makes the actor invisible. In Godot, `queue_free()` only takes effect at the end of the current frame. If you need immediate disappearance, also `visible = false` or `set_physics_process(false)`.
10. **The pixel-perfect look.** Monkey 2 with no anti-aliasing has a crisp pixel look. In Godot, set Project Settings → Rendering → Textures → Default Texture Filter to "Nearest" (no filtering) to preserve this.
11. **`class_name` requires a re-import.** Adding a new `class_name Foo` to a `.gd` file makes it referenceable as a global type from any script — but only *after* Godot regenerates its class registry. From the CLI: `godot --headless --import` before running tests. Without it you'll see `Identifier "Foo" not declared in the current scope`, which masks the real problem. This bit me ~5 times during the Stargate port.
12. **GdUnit4 orphan errors from spawned siblings.** Tests that instantiate Actor A via `add_child(a)` + `auto_free(a)` work fine — but if A's behavior spawns Actor B as a *sibling* (Player → Lazer, Humanoid → Bonus, Lander → Mutant), B is parented to the test suite without being tracked by `auto_free`. GdUnit4 reports "orphans" and the test fails even though all assertions passed. Pattern:
    ```gdscript
    func after_test() -> void:
        for child in get_children():
            if child is Lazer or child is Bonus or child is Mutant:
                remove_child(child)
                child.free()    # synchronous; queue_free() runs too late for the orphan check
    ```
13. **`_init()` vs `_ready()` for autoload field reads.** `_init()` runs at object construction — autoloads aren't guaranteed available yet. `_ready()` runs after the node enters the tree, by which time autoloads are usable. If your `_init()` reads `GameState.x` or `World.x`, move it to `_ready()` or accept that it'll see the autoload's default values.
14. **GdUnit4 `simulate_frames(N)` MUST be awaited.** It returns a coroutine; without `await`, the call advances zero frames and the test sees the initial state. Same applies to `simulate_action_pressed`. The signature `func ... -> GdUnitSceneRunner` is misleading — every method that internally awaits anything is async.
15. **`simulate_frames(N)` ≠ N physics ticks in headless mode.** Observed ratio is ~0.4 — i.e., 100 simulate_frames triggers ~40 `_physics_process` calls. Use `PlaytestHelper.wait_for(predicate, timeout=3000)` to wait for outcomes rather than baking exact frame counts. `simulate_frames(2)` is too aggressive for any state transition; use `simulate_frames(8)` minimum.
16. **`Input.action_press()` is state-based, not event-based.** It sets `is_action_pressed` to true but doesn't dispatch an `InputEventAction`. So `_input(event)` callbacks don't fire. Poll `Input.is_action_pressed` in `_physics_process` (with rising-edge tracking via held flags) instead of relying on `event.is_action_pressed` for input that may come from tests. Pattern: `_start_game_held` / `_pause_held` / `Player.fire_held` / `reverse_held`.
17. **Rising-edge trackers must be reset on state transitions.** A held key during a mode change carries the "already pressed" bit across the transition. Example bug: `_start_game_held` set during initial title→play press, never reset, so after GAME OVER → TITLE the next press silently no-ops. Reset in `_enter_<state>()`: `_start_game_held = Input.is_action_pressed(&"start_game")` so the *current* held state becomes the new baseline.
18. **macOS window focus theft when tests open a window.** Default GdUnit4 invocation (no `--headless`) opens a real Godot window during the test run; on macOS that grabs keyboard focus from whatever app you were in. Always run headless: `--headless --audio-driver Dummy --ignoreHeadlessMode` (the `--ignoreHeadlessMode` is GdUnit4's own override; its `runtest.sh` refuses headless by default because real InputEvents don't transport in headless). Our `runtests.sh` wrapper adds these automatically.
19. **Camera2D Y must be locked manually for screen-space-style games.** Stargate's player draws at fixed `renderx` (screen-X) with a free Y. Default Camera2D follows in both axes — that yanks the world up/down when the player pitches, which is wrong. Set the camera's Y to a constant (`World.VIEW_HEIGHT * 0.5`) each tick and only update X. See §6 correction.
20. **(Source-quirk example, illustrating §0.1 verbatim policy.)** Stargate's `RestartGame` decrements lives at game start. `StartNewGame` sets `PlayerKilled = True` then calls `RestartGame`, which sees `PlayerKilled` and decrements `lives` (default 3) to 2. So the HUD shows `LIVES 2` from the very first frame. This is verbatim — don't "fix" it. The lesson is generic: source semantics that produce surprising initial state belong in `# Source: file.monkey2:LINE — RestartGame quirk` comments at the point of preservation, not in "fix-me" issues.
21. **(Source-quirk example, illustrating §0.1 verbatim policy.)** Mountains have no collision in Defender/Stargate. The player and lazer pass through terrain. Source: `player.monkey2:116` and `lazer.monkey2:67` collision matrices don't include any mountain reference, and `actor.monkey2:189-197` clamps Y to the viewport (not the heightmap). Only Humanoids read `Mountains[x]` for their own ground reference. Don't add ship/lazer ↔ mountain collision unless explicitly asked. The lesson is generic: a missing-but-expected interaction (terrain collision, friendly-fire, gravity for projectiles) is often a deliberate source omission — verify before adding.
22. **State-correct ≠ layout-correct.** Automated tests that assert "label.text contains 'HIGH SCORES'" verify logical state, not visible layout. You can have green tests and a UI where critical text is rendered off-screen or under another element. Add layout assertions with `RichTextLabel.get_content_height() <= control.size.y` (or equivalent for other controls). This caught the high-score overlap during the polish pass — see §15 for the technique.
23. **`_process` is not driven 1:1 by `runner.simulate_frames`.** `simulate_frames(N)` awaits N `process_frame` signals, but `_process(delta)` callbacks may not align with that count under SceneRunner (especially in headless). For tests that depend on `_process`-driven timing (animation, attract-mode cycles, fade timers), either drive the timing yourself by calling `node._process(huge_delta)` directly, or move the timer into `_physics_process` where simulate_frames timing is more predictable. The `playtest_title_layout.gd::test_cycles_to_high_scores_after_phase_duration` test uses the direct-call pattern.

---

## 13. Porting Workflow

§13.1 is the **generic 7-phase template** that should work for any Monkey 2 → Godot 4 port. §13.2 is **Stargate's concrete 14-step instantiation** of that template — useful as a worked example, but the step contents are specific to Stargate's mechanics.

### 13.1 Generic 7-phase template

Each phase is "compile + run + verify" before moving on. Phases that touch camera/rendering/UI/input end with a **manual playtest gate** (§0 rule 10).

1. **Scaffold** — directory layout (§1.1), project settings (§1.2), test harness (§1.4). One smoke test green via `./runtests.sh` before any game code.

2. **Autoloads + math** — file-scope globals from the source become Godot autoloads. World coord helpers (wrap, delta, view-relative) go in `globals/World.gd`. Per-run state (score, lives, wave) in `globals/GameState.gd`. Test-first: pure-logic tests against the math functions.

3. **World geometry** — terrain, tiles, level layout. Stateless generators (`static func`) are testable without a scene tree; write their data into `World.<field>` for consumers.

4. **Actor base class** — `actors/Actor.gd` from §5.1. Includes type-tag, FRAGGING/DEAD/ALIVE states, common timers. Expose `tick()` so tests can drive the actor without a scene tree. Use `debug_color` (or equivalent) as a "no sprite yet" fallback.

5. **Player + first gameplay loop** — input (state-based polling, see §12.16), camera (§6), and the smallest end-to-end loop that proves the engine is working. **Manual playtest gate before continuing.**

6. **Remaining content actors** — port enemies/items/projectiles in order of dependency, not file alphabetical order. Pair actors that fire/spawn each other (a cannon and its bullet, a parent and its spawned children). Preserve source quirks (§0.1).

7. **Wave/level system + UI + wrap-up** — wave/level manager (often a Node, not autoload, so it lives in the active scene), title screen, HUD, dialog overlays. Final integration: full smoke run, all five test tiers green, manual playtest of every dialog transition.

The dependency-aware ordering in phase 6 is the big lesson from Stargate (see §13.2 step 8): Bullets came late in the original draft, but they need to ship with Mutant (which fires them) or Mutant's fire timer is dead code. Audit your source for "who spawns/calls whom" before sequencing.

### 13.2 Stargate's 14-step instantiation (worked example)

> **Workflow correction (2026-05-25):** the workflow below reflects the actual order shipped, with corrections from the journey. A few notable deviations from the original draft: **Bullet must come with Mutant (not later)** because Mutant fires bullets so its fire timer would be dead code otherwise. **Each visible step ends with a manual playtest gate** — the user opens Godot and confirms the visual behavior. See §15 "Testing Infrastructure" for the test discipline that enforces this; §16 for the polish-pass items shipped *after* the verbatim port.

For an agent doing the port, do it in this order. Each step should compile and run before moving on — and for any step touching camera/rendering/UI/input, the manual playtest gate is **mandatory** before moving to the next step.

1. **Scaffold the project + GdUnit4.** Create the directory layout from §1.1. Configure project settings (§1.2). Install GdUnit4 v6+ under `addons/gdUnit4/`. Create a one-line smoke test that runs via `./runtests.sh` (see §15). Confirm the editor opens at 960×540.

2. **Set up autoloads.** Create `globals/World.gd`, `globals/GameState.gd`, `globals/ActorRegistry.gd`. Add `Audio.gd` skeleton (dormant — see §16). Test-first: write `test_world.gd` against the wrap/delta/render math from `game.monkey2:55-92`.

3. **Port the Planet** as a `static` mountain generator on `world/Planet.gd::generate_mountains()` (testable), wiring the result into `World.mountains` so other actors read via `World.mountain_y(x)`. Test-first: assert size, value range, seam-smooth match. Manual playtest gate: scroll camera left/right, confirm the mountain band tiles seamlessly across the wrap.

4. **Port the Actor base class** (`actors/Actor.gd`) from §5.1. Use a `tick()` public method called from `_physics_process` so tests can drive it without a scene tree. Add `debug_color` fallback for the "no sprite yet" phase.

5. **Port the Player.** Implement input (via state-based polling, not `_input` callbacks — see pitfall §12.16), smoothed velocity, the camera-anchor formula (§6 corrected), and `add_points` extra-life-at-10k. **Manual playtest gate**: fly the ship, confirm scrolling, confirm reverse and fire debounce. Don't trust automated tests for "feels right".

6. **Port the Lazer.** Screen-spanning beam (§7.4). Procedural `_draw()` matching `lazer.monkey2:52-62`. No atlas use.

7. **Port the Humanoid + Lander pair.** Smallest gameplay-meaningful loop. Manual playtest gate: rescue a falling humanoid (the "70% of the game's feel" milestone).

8. **Port the Mutant + Bullet together.** Mutant fires Bullets via `Actor.set_fire_timer(50, 10)`; without Bullet, the timer is dead code. Add `GameState.current_player` so enemy AI can find the player (replaces source's `PlayerUp` global). Manual playtest gate.

9. **Port the remaining enemies in this order**: Bomber + Bomb (paired — Bomber drops Bomb on burst), Pod + Swarmer (paired — Pod spawns 8 Swarmers on kill, preserve the source's duplicate-velocity quirk per §12.20-style verbatim policy), Baiter. Each is shorter than the Lander.

10. **Port the wave/difficulty system** from `game.monkey2:94-232`. Add as `world/WaveManager.gd` *Node* (added to Main, not autoload — see §16 for why). Pure-logic mutator `compute_for_wave(N)` is unit-testable. Note the verbatim quirk: `StartNewGame` → `RestartGame` decrements lives at boot (lives shows 2 from the very first frame — pitfall §12.20). Manual playtest gate: clear wave 1, see "ATTACK WAVE 1 COMPLETE" dialog, watch wave 2 start.

11. **Port the UI** — TitleScreen (BBCode `RichTextLabel` mirroring `titlepage.html`), HUD with `Label`s, DialogOverlay with a ColorRect + Label and a Main-driven tick (don't let DialogOverlay own its own `_physics_process` timer — SceneRunner doesn't drive it reliably; see pitfall §12.14-style). Death-with-lives is INSTANT restart, NO dialog, per `stargate.monkey2:277-279`. Game-over dialog → return to TITLE per `stargate.monkey2:250-256`. **Manual playtest gate**: die, see game-over, return to title, press Space, fresh game starts.

12. **Port the minimap.** Top-center 640×80 Control. Brown mountain dots + 3×3 blips per non-transparent `BlipColors[]` type. Source omits Bullet/Bomb/Bonus/Lazer — match that. Manual playtest gate: blips track the actors.

13. **Audio scaffold (verbatim path).** Set up the `Audio` autoload from §3.6. Leave every `# Audio.play(...)` call commented in the ported actor code. The wavs are copied into `assets/sounds/` for future use. (Enabling audio is a §16 polish-pass item.)

14. **Final smoke + integration runs.** Headless smoke (`godot --headless --quit-after 600 res://main/Main.tscn`) exits 0. Full GdUnit4 suite green. Manual play session of 3+ waves with no console errors.

**Verbatim port is now complete.** Optional polish-pass items follow in §16: sprite atlas, audio enable, pause, gamepad, high-score persistence. None of these are in the original Monkey 2 source (or were intentionally disabled), so they're additive deviations — document them in your CLAUDE.md "polish passes shipped" list.

---

## 14. Final Glossary (Quick Reference)

| Monkey 2                          | Godot 4 / GDScript                          |
|------------------------------------|---------------------------------------------|
| `Namespace foo`                    | Implicit per file; use folder structure     |
| `#Import "<std>"`, `Using std..`   | Built-in; no import needed                  |
| `Function Main()`                  | Scene's `_ready()` in `Main.tscn`           |
| `New AppInstance` + `App.Run()`    | Godot bootstraps automatically              |
| `Class C Extends D`                | `class_name C` + `extends D`                |
| `Method New(...)`                  | `func _init(...)` or `_ready()`             |
| `Method foo:T() Override`          | `func foo() -> T:`                          |
| `Field f:T = v`                    | `var f: T = v`                              |
| `Local x := ...`                   | `var x := ...`                              |
| `Global g:T` (file scope)          | Autoload or `static var`                    |
| `Const C := v`                     | `const C := v`                              |
| `Property P:T() / Setter`          | `var p: T: get: ... set(v): ...`            |
| `Enum E { A, B, C }`               | `enum E { A, B, C }`                        |
| `Stack<T>`                         | `Array[T]`                                  |
| `List<T>`                          | `Array[T]` + iterate-in-reverse pattern     |
| `Map<K, V>`                        | `Dictionary[K, V]`                          |
| `Vec2f`, `Vec3f`, `Color`, `Rectf` | `Vector2`, `Vector3`, `Color`, `Rect2`      |
| `For i := 0 Until n`               | `for i in n:`                               |
| `For i := 0 To n`                  | `for i in range(0, n + 1):`                 |
| `For x := Eachin coll`             | `for x in coll:`                            |
| `If x = y`                         | `if x == y:`                                |
| `Select / Case`                    | `match`                                     |
| `?Else` (Elvis)                    | `if x != null else y` (no shorthand)        |
| `?.` (safe access)                 | Explicit `if x: x.field` check              |
| `Cast<T>(v)`                       | `v as T` (yields null on failure)           |
| `Typeof(v)`                        | `typeof(v)` or `v is T`                     |
| `Lambda() … End`                   | `func(): ...`                               |
| `Print x`                          | `print(x)`                                  |
| `Millisecs()`                      | `Time.get_ticks_msec()`                     |
| `Rnd()`, `Rnd(max)`, `Rnd(a, b)`   | `randf()`, `randf() * max`, `randf_range(a, b)` |
| `SeedRnd(s)`                       | `seed(s)`                                   |
| `mojo.Window`                      | The main scene root (engine-managed)        |
| `mojo.View.OnRender(canvas)`       | `_draw()` on a Node2D / Control             |
| `canvas.DrawRect/Line/...`         | `draw_rect/line/...` (inside `_draw`)       |
| `Image.Load(path)`                 | `load("res://...")` or `preload(...)`       |
| `New Image(parent, x, y, w, h)`    | `AtlasTexture` with region rect             |
| `Sound.Load(path)` + `.Play()`     | `AudioStreamPlayer.stream = ...` + `.play()`|
| `Font.Load(path, size)`            | `FontFile` resource or `SystemFont`         |
| `Pixmap`                           | `Image` + `ImageTexture`                    |
| `Keyboard.KeyDown(k)`              | `Input.is_action_pressed("name")`           |
| `Keyboard.KeyHit(k)`               | `Input.is_action_just_pressed("name")`     |
| `Mouse.X`, `Mouse.Y`               | `get_viewport().get_mouse_position()`       |
| `New Timer(60, OnUpdate)`          | `_physics_process(delta)`                   |
| `App.RequestRender()`              | `queue_redraw()` (per node)                 |
| `App.FPS`                          | `Engine.get_frames_per_second()`            |
| `App.Terminate()`                  | `get_tree().quit()`                         |
| `mojox.View`                       | `Control`                                   |
| `mojox.HtmlView`                   | `RichTextLabel` (BBCode, not HTML)          |
| `mojox.TextDialog`                 | `AcceptDialog` or custom Control            |
| `mojox.Style`                      | `StyleBox` resource                         |
| `WindowFlags.Resizable` etc.       | Project Settings → Display → Window         |
| `Color.None`                       | `Color(0, 0, 0, 0)` or `Color.TRANSPARENT`  |
| `flags \|= X`, `&= ~X`, `~= X`     | `flags \|= X`, `&= ~X`, `^= X`              |

---

## 15. Testing Infrastructure (added 2026-05-25 after the port)

What worked, what didn't, and the toolchain quirks that ate the most time. The full guide lives in `docs/playtest-guide.md` (sibling to this doc) — this section is the abbreviated, doc-internal reference.

### Five test tiers

| Tier | Path | What it asserts |
|---|---|---|
| Unit | `tests/unit/` | Pure logic — math, FSM transitions, scoring, wave-progression formulas. No scene tree. <1s for the whole tier. |
| Integration | `tests/integration/` | Single-actor or paired-actor behavior driven by direct `actor.tick()` calls. Spawn one Lander + one Humanoid, simulate, assert state. ~2s. |
| Camera/rendering | `tests/integration/test_camera*.gd` / `test_render_*.gd` | Visual contracts: "given player at world x=1840 with render_x=144, camera world x = 2176". Added *after* the Step 7 incident where mountains visually clamped to the camera and the ship was glued to viewport center — automated tests caught nothing. |
| **Playtest** | `tests/playtest/` | Full-scene end-to-end. Loads `Main.tscn` via GdUnit4's `GdUnitSceneRunner`, simulates input + frames, asserts on dialog state, wave transitions, cross-actor wiring. ~10s for the whole tier. Found 3 real source-fidelity bugs the other tiers missed. |
| Smoke | (informal) | `godot --headless --quit-after N res://main/Main.tscn` proves no crash. NOT visual correctness. |

### GdUnit4 setup

- Install v6+ under `addons/gdUnit4/` (git clone the release tag).
- Re-import after adding any new `class_name` script (`godot --headless --import`), or tests can't see the class.
- The CLI invocation that actually works in CI/headless without window focus theft (macOS) is:
  ```
  godot --headless --audio-driver Dummy --path . -s -d \
        --remote-debug tcp://127.0.0.1:0 \
        res://addons/gdUnit4/bin/GdUnitCmdTool.gd --ignoreHeadlessMode -a tests/
  ```
  `--ignoreHeadlessMode` is GdUnit4's override for its own "headless not supported" guard. Wrap this in a `runtests.sh` so you don't retype it. Pass `--windowed` for the screenshot path (the dummy renderer in headless can't produce images).

### Async tests — the most painful pitfall

`runner.simulate_frames(N)`, `runner.simulate_action_pressed`, `runner.await_signal` — all coroutines. `await` is mandatory. Without it the function returns immediately and your test asserts on the initial state. Frame ratio in headless is ~0.4 physics ticks per simulate_frames call, so prefer:

```gdscript
var fired := await PlaytestHelper.wait_for(runner,
    func(): return main.mode == Main.GameMode.DIALOG)
assert_bool(fired).is_true()
```

over baking in fixed frame counts.

### Cleanup patterns

- **Spawned siblings** (Player → Lazer, Humanoid → Bonus, Lander → Mutant, Mutant → Bullet, Pod → Swarmer): `auto_free()` doesn't track them. Use `after_test()` to walk `get_children()` and `remove_child + free()` (synchronous; `queue_free` runs too late for the orphan check).
- **Input state pollution**: `Input.action_press()` modifies a process-wide singleton. A test that fails between press/release leaves the action stuck. Reset in `before_test()` or in the first line of helpers (`PlaytestHelper.reset_input_state()`).
- **Rising-edge trackers**: any "held" flag in your state machine needs explicit reset on state transitions — see pitfall §12.17.

### Manual playtest as a hard gate

Automated tests verify code correctness, not feature correctness. The Step 7 incident proved this (mountains+camera bugs shipped with 100% green tests). For any step touching camera/rendering/UI/input, the step is **not done** until the user opens the editor and confirms visually. Call out what to look for; never assume "tests green → it works".

### Layout-overflow verification

A subset of "feature correctness" *can* be automated: catching when content silently overflows its container. The pattern:

```gdscript
func test_phase_content_fits_within_viewport() -> void:
    var runner := scene_runner(MAIN_SCENE)
    await runner.simulate_frames(4)
    var title: TitleScreen = (runner.scene() as Main).title_screen
    # ... force the state that triggered the bug ...
    await runner.simulate_frames(4)
    var rendered_h: float = title.content.get_content_height()
    var available_h: float = title.content.size.y
    assert_float(rendered_h).is_less_equal(available_h)
```

This caught the high-score overlay bug during the polish pass — the previous version added a separate Label that overlapped the controls table at runtime. The state-only assertion ("text contains 'HIGH SCORES'") passed; the layout-overflow assertion would have failed loudly. Apply to any `RichTextLabel`, `Label`, or `Container` that's added dynamically. See pitfall §12.22.

### When SceneRunner's `_process` timing is unreliable

`simulate_frames(N)` awaits render frames; `_process(delta)` callbacks may not fire in lockstep. For tests of `_process`-driven timing (animation, fade timers, attract-mode cycles), drive the callback directly:

```gdscript
title._process(TitleScreen.PHASE_DURATION_SEC + 0.1)
assert_int(title.phase).is_equal(TitleScreen.Phase.HIGH_SCORES)
```

This is the pattern in `playtest_title_layout.gd`. Don't await frames for `_process`-timer outcomes — call the method with a `delta` argument big enough to trigger the transition. See pitfall §12.23.

---

## 16. Polish Pass Items (post-verbatim)

After the verbatim port, the original Monkey 2 sample typically has known TODOs that are easy wins in Godot (audio enablement, gamepad bindings, pause, save state, attract-mode features). The subsections below are **reusable recipes** illustrated with Stargate's specific polish list — substitute your own game's omissions:

- **Sprite atlas integration** (§16.1) — `preload + static var` pattern for atlas resources, applies to any sprite-sheet pipeline.
- **3×3 frag scatter** (§16.2) — `draw_texture_rect_region` chunking, applies to any pixel-art explosion / shatter effect.
- **Audio playback** (§16.3) — `AudioStreamPlayer` pooling + `.5`-amplitude → `-6 dB` volume conversion, applies to any port from a system that uses linear amplitudes.
- **Pause** (§16.4) — `Engine.time_scale` vs hard-pause via mode switch, applies to any game state machine.
- **Gamepad** (§16.5) — multi-bind `InputEventJoypadButton` to existing actions; zero code changes since `Input.is_action_pressed` is input-source-agnostic.
- **High-score / save persistence** (§16.6) — `ConfigFile` round-trip at `user://`, applies to any "remember this between runs" data.
- **Attract-mode title cycling** (§16.6) — RichTextLabel content-swap on a phase timer, applies to any cycling info screen.

Each recipe is a **deliberate deviation from source** — note your applied polish passes in `CLAUDE.md` under "Polish passes shipped" so future maintainers (and re-doers attempting a strict-verbatim port) can tell which behaviors are source-faithful vs layered on. The Stargate port's list is in `CLAUDE.md` "Polish passes shipped".

### 16.1 Sprite atlas integration

Source loads `stargatesprites.png` once and extracts sub-images via `GrabImage(x, y, w, h)` / `GrabAnim(x, y, w, h, count, pitch)` (see `assets.monkey2`). The migration:

- Copy `stargatesprites.png` from `bananas/stargate/src/` to `assets/sprites/`.
- Create `actors/Sprites.gd` as a **static class** (not autoload — preload + static vars give the same singleton-ness without the registration overhead):

  ```gdscript
  class_name Sprites
  extends Object
  const ATLAS: Texture2D = preload("res://assets/sprites/stargatesprites.png")
  
  static func grab_image(x: int, y: int, w: int, h: int) -> AtlasTexture: ...
  static func grab_anim(x: int, y: int, w: int, h: int, count: int, pitch: int) -> Array[AtlasTexture]: ...
  
  static var PLAYER_ANIM: Array[AtlasTexture] = grab_anim( 44,  27, 30, 12, 1, 0)
  # ... eleven more, coordinates straight from each InitX() in source
  ```

- Each Actor subclass adds `anim = Sprites.X_ANIM` in `_init()`.
- `Actor._draw()` picks `anim[int(anim_time) % anim.size()]` and draws via `draw_texture_rect_region(frame.atlas, dest_rect, frame.region)`.
- `FLAG_X_FLIP_IMAGE` is honored via **negative-width Rect2**: `Rect2(offset.x + size.x, offset.y, -size.x, size.y)`. Godot's `draw_texture_rect_region` treats negative width as horizontal mirror — that's how source's `xscale=-1` translates.
- Keep `debug_color` field as a fallback for actors not yet wired (during incremental rollout).

### 16.2 Frag scatter (the implode/explode visual)

Source `actor.monkey2:227-242` breaks the sprite into 3×3-pixel chunks that fly outward by a noise-weighted scale. Direct port — see this doc's §7.3 for the full code. Key details:

- Capture `frag_atlas: AtlasTexture` at the start of `explode()` / `implode()` — that locks in the frame being shown at death.
- `frag_noise` is a `static PackedFloat32Array` of size 4096 with values in `[1.0, 1.5]`, initialized once via a static initializer.
- The offset per block is `t = frag_noise[i] * frag_scale * frag_time + 1.0`, applied to `(ix - w/2, iy - h/2)`.

### 16.3 Audio playback

Source has every `PlaySound(...)` call commented out — verbatim policy preserves the commented form. The polish step:

1. Build the `Audio` autoload from §3.6.
2. Call `Audio.init_sounds()` from `Main._ready` after the actor registry is initialized.
3. Uncomment `# Audio.play("...")` call sites in `Actor.explode`, `Player._spawn_lazer`, `Lander.STATE_ATTACKING → PICKINGUP transition`.
4. Volume conversion: source's `.5` amplitude ≈ `-6 dB`; `.75` ≈ `-3 dB`. Pass these as the second arg to `Audio.play("name", volume_db)`.

### 16.4 Pause

Source has no pause. Polish addition:

- New `pause` input action — bind to **Esc + P + gamepad Start (button 6)**.
- Add `GameMode.PAUSED` to your state machine; track `_pause_resume_mode` so unpause returns to `PLAYING` or `DIALOG`.
- In `_physics_process`, `PAUSED` branch is empty (no `wave_manager.update_game`, no camera update, no dialog tick).
- Show a "PAUSED" overlay using the existing `DialogOverlay` infrastructure with a fixed alpha (not the fade-in).
- Rising-edge tracker `_pause_held` — same pattern as §12.17.
- Manual playtest gate: pause clears the action queue but actors stay visible.

### 16.5 Gamepad support

Bind a `InputEventJoypadButton` event to each existing action in `project.godot`'s `[input]` section. **No code changes needed** — `Input.is_action_pressed` is input-source-agnostic. Standard mapping:

| Action | Gamepad button |
|---|---|
| `thrust` | A (button 0) + R1 (button 7) |
| `reverse` | B (button 1) |
| `fire` | X (button 2) + L1 (button 10) |
| `pitch_up` | D-pad up (button 11) |
| `pitch_down` | D-pad down (button 12) |
| `start_game` | Start (button 6) + A (button 0) |
| `pause` | Start (button 6) |

Button indices follow Godot's joypad numbering — see `@GlobalScope.JoyButton`. Unit-test it with `InputMap.action_get_events(action)` — assert at least one `InputEventJoypadButton` per action.

### 16.6 High-score persistence

Top-N scores in `user://highscores.cfg` via `ConfigFile`. Pattern:

- `globals/HighScores.gd` autoload with an `Array[int] scores` member sorted descending.
- `add_score(value: int) -> bool` returns true if the value made the top-N list; inserts, sorts, trims, saves.
- Loaded once in `_ready`; saved on every successful insertion.
- Update on game-over (call `HighScores.add_score(player.score)` in your `_enter_dialog(GAME_OVER)` handler).
- Display on the title screen — but **don't add a separate Label overlay**. A free-floating Label will overlap the controls table at any reasonable position on a 960×540 viewport (this bit during the polish pass). Use attract-mode cycling instead — see §16.7.
- Unit-test load/save round-trip, top-N truncation, rejection of non-positive values.

### 16.7 Attract-mode title cycling

Williams' arcade Defender (1980) and Stargate (1981) cabinets cycled the title attract mode through several screens: STARGATE info → HIGH SCORE TABLE → demo gameplay → repeat, every few seconds. The Monkey 2 sample dropped the attract mode (it's a static HTML page), but on a 960×540 viewport you don't have room for *both* an info panel and a score table without overlap — so cycling is the natural answer.

Pattern:

```gdscript
enum Phase { INFO, HIGH_SCORES }
const PHASE_DURATION_SEC: float = 5.0
var phase: int = Phase.INFO
var _phase_timer: float = PHASE_DURATION_SEC

func _process(delta: float) -> void:
    if not visible: return
    if HighScores.scores.is_empty(): return    # no list → no cycle, stay on INFO
    _phase_timer -= delta
    if _phase_timer <= 0.0:
        phase = Phase.HIGH_SCORES if phase == Phase.INFO else Phase.INFO
        _phase_timer = PHASE_DURATION_SEC
        _render_current_phase()

func _render_current_phase() -> void:
    content.text = (_build_high_scores_bbcode() if phase == Phase.HIGH_SCORES
                                                else INFO_BBCODE)
```

Notes:

- On returning from game-over → TITLE, reset `phase = INFO` so the user always sees the info first.
- The cycle is suppressed when the high-score list is empty (fresh install, after `clear()`). Don't show an empty table.
- Both phases include the "Press Space to start" line — input is independent of which phase is on screen.
- Test via direct `_process(delta)` calls — see §15 "When SceneRunner's `_process` timing is unreliable".

### 16.8 Where to stop

Items deliberately *not* in scope of this guide (and not in source either):

- Screen shake on explosion.
- Background music.
- Particle systems replacing the frag scatter (the source's chunky pixel scatter is the intended retro aesthetic — don't fix what isn't broken).
- High-score name entry.

---

## 17. One Final Thing — The Project Is Yours

The Stargate source is licensed zlib/libpng, which lets you do essentially anything with it. The Godot port can be MIT-licensed, GPL, commercial, whatever — there's no contagion. If you're rewriting from scratch using this doc as guidance, the resulting code is original work; if you copy code verbatim, mention the original somewhere in your credits.

When you ship, the original sample's TODOs are addressed in §16 above — sprite atlas, audio enable, pause, gamepad, high-score persistence are all written up there as recipes.

Good luck with the port.
