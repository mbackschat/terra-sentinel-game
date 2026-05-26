# Monkey 2 Guide — Addendum

> Things discovered while reverse-engineering the `bananas/stargate/` sample that weren't covered in the main guide. Append this to your reference of `monkey2-guide.md`.

The main guide covered the language core, the `mojo` 2D framework, and a full Breakout walkthrough. Working through the Stargate codebase surfaced several techniques and APIs that are common in real Monkey 2 projects but didn't come up in the simpler MonkeyBreaker example. This addendum fills those gaps.

---

## 1. Fixed-Rate Game Loops with `Timer`

The biggest single difference between MonkeyBreaker and Stargate is that **Stargate runs its game logic at a deterministic 60 Hz via a `Timer`, not from within `OnRender`**.

`Timer` lives in `mojo.app`. You construct one with a frequency in Hz and a callback:

```monkey2
New Timer( 60, OnUpdate )      ' fires OnUpdate 60 times per second
```

Where `OnUpdate` is a method on `Self` (the surrounding class, in Stargate's case the main `Window` subclass). The Timer keeps a strong reference to its callback target as long as it's alive, and there's no `Stop()` call in the sample — the Timer lives for the lifetime of the window.

This pattern has three practical advantages over running logic from `OnRender`:

1. **Determinism.** With logic at a fixed rate, velocities expressed as "per-tick" values produce identical behavior across machines — no need for delta-time multiplication, no float-drift in long sessions. This is exactly how the original 1980s arcade hardware worked.
2. **Decoupled rendering.** You can drop frames without affecting gameplay timing. If render takes 25 ms on a slow GPU, the next render skips ahead, but the simulation still ticks at 60 Hz behind it.
3. **Pause-friendly.** Showing a dialog mid-game without freezing animation in the background just means continuing to call `UpdateGame()` from inside the dialog branch — which is exactly what Stargate does.

The pattern in full:

```monkey2
Class MyGame Extends Window

    Method New()
        Super.New( "Game", 960, 540 )
        New Timer( 60, OnUpdate )
        SwapInterval = 1                  ' vsync on
    End

    Method OnUpdate()                     ' game logic, 60 Hz
        App.RequestRender()               ' ask for a redraw
        UpdateActors()
        CheckCollisions()
    End

    Method OnRender( canvas:Canvas ) Override   ' rendering, render-rate
        DrawWorld( canvas )
        DrawActors( canvas )
    End

End
```

When porting velocity values that come from such a codebase, remember they're in **pixels per 60 Hz tick** — to convert to pixels-per-second multiply by 60.

---

## 2. The `mojox` Module — GUI Widgets

`mojo` provides drawing and input but no GUI widget set. **`mojox`** is the companion module that supplies a CSS-flavored widget toolkit on top. Stargate imports it for two things: the HTML-rendered title screen and the modal "WAVE COMPLETE" / "GAME OVER" dialogs.

```monkey2
#Import "<mojox>"
Using mojox..
```

### 2.1 Views, Layout, and Gravity

A `View` in `mojox` is a rectangular region with measurement, layout, and rendering. Every view has these properties beyond what `mojo`'s plain `View` offers:

| Property      | What it does                                                                    |
|---------------|---------------------------------------------------------------------------------|
| `Frame:Recti` | The view's current rectangle inside its parent                                  |
| `Layout:String` | Layout mode, one of `"float"`, `"stretch"`, `"letterbox"`, `"fill"`, `"row"`, `"column"` |
| `Gravity:Vec2f` | Anchor inside the parent when `Layout = "float"`. `(0,0)` = top-left, `(.5,.5)` = center, `(1,1)` = bottom-right |
| `Style:Style`   | A `Style` object that holds colors, fonts, padding etc.                       |

A small example from Stargate's stats views — placing one at top-left and another at top-right:

```monkey2
statsView1 = New StatsView
statsView1.Gravity = New Vec2f( 0, 0 )    ' anchored top-left
statsView2 = New StatsView
statsView2.Gravity = New Vec2f( 1, 0 )    ' anchored top-right
```

`OnMeasure:Vec2i()` is overridden to return the view's desired size in pixels. `OnLayout()` is called when the parent decides where children go.

### 2.2 `ContentView` — swapping the entire screen

A `Window` has a `ContentView` property that takes a single `View`. Assigning to it replaces what's drawn inside the window. Stargate uses this to swap between a title page and the gameplay views:

```monkey2
ContentView = titlePage    ' show title
' ... later ...
ContentView = playView     ' switch to gameplay
```

This is the cleanest way to implement screen transitions — no global "currentScreen" enum needed.

### 2.3 `HtmlView` — HTML rendering

`mojox.HtmlView` renders HTML inside a view. Set its `HtmlSource` property to the markup string. Stargate uses this for the title page:

```monkey2
titlePage = New HtmlView
titlePage.HtmlSource = LoadString( "asset::titlepage.html" )
```

It supports a useful subset of HTML/CSS (built on `litehtml` underneath) — enough for menus, instructions, credits screens, and end cards. For complex menus this is dramatically less work than coding the UI by hand.

### 2.4 `TextDialog` and `Style`

A `TextDialog` is a modal dialog with a title and text body. Open it with `.Open()`, close with `.Close()`. Styling is via a `Style` object:

```monkey2
Local dialogStyle := New Style
dialogStyle.BackgroundColor = New Color( 0, 0, 0, 0.5 )

dialogView = New TextDialog
dialogView.Title = "Stargate"
dialogView.Style = dialogStyle
dialogView.Text  = "ATTACK WAVE 3 COMPLETE"
dialogView.Open()
```

The dialog appears as an overlay, suspends interaction with the views beneath, and stays until you call `.Close()`. Stargate animates the dialog's fade by mutating `dialogStyle.BackgroundColor` over time and calling `dialogView.InvalidateStyle()` to force a redraw.

---

## 3. Bitflag Patterns

Stargate uses an integer `flags` field with bit constants — a pattern not shown in the main guide but extremely common in C-flavoured BASIC dialects:

```monkey2
Const ACTOR_WRAPY       := 1
Const ACTOR_CLAMPY      := 2
Const ACTOR_AUTODESTROY := 4
Const ACTOR_XFLIPIMAGE  := 8
```

The four idioms you need:

| Operation              | Monkey 2 syntax                                  |
|------------------------|--------------------------------------------------|
| Set a flag             | `flags \|= ACTOR_AUTODESTROY`                    |
| Clear a flag           | `flags &= ~ACTOR_AUTODESTROY`                    |
| Toggle a flag          | `flags ~= ACTOR_AUTODESTROY` (bitwise XOR)       |
| Test a flag            | `If flags & ACTOR_AUTODESTROY ...`               |

Note that **`~` is bitwise XOR in Monkey 2**, not bitwise complement. The unary complement is also `~` (parsed by position). This is the same convention BlitzMax uses. The `&=`, `|=`, `~=` compound assignment operators all work as you'd expect.

`If flags & SOMETHING` works directly because non-zero integers convert implicitly to `Bool` (covered in the main guide's type conversion section, but worth re-emphasizing).

---

## 4. Vector and Geometry Methods

`Vec2f` (and friends) have several methods that didn't come up in MonkeyBreaker but are everywhere in Stargate:

| Method                          | Returns                                                |
|---------------------------------|--------------------------------------------------------|
| `.Normalize():Vec2f`            | Same direction, length 1                               |
| `.Length():Float`               | Magnitude                                              |
| `.LengthSquared():Float`        | Magnitude squared (faster, no sqrt)                    |
| `.Dot( other ):Float`           | Dot product                                            |
| `.Blend( other:Vec2f, t:Float ):Vec2f` | Linear interpolation. `t=0` returns self, `t=1` returns other |
| `.Distance( other ):Float`      | Distance to other point                                |

The `Blend` method is a clean way to express difficulty curves and other interpolations:

```monkey2
' From lander.monkey2 — interpolate between easy and hard velocities by Difficulty
Local v1 := New Vec2f( Rnd(.5,1), Rnd(.5,1) )    ' easy parameters
Local v2 := New Vec2f( Rnd(2,3),  Rnd(2,3)  )    ' hard parameters
ivelocity = v1.Blend( v2, Difficulty )            ' Difficulty is 0..1
```

Operators are overloaded: `v1 + v2`, `v1 - v2`, `v1 * scalar`, `-v1` all work. Combined with the methods above, vector code reads naturally.

`Rectf` and `Recti` have a key collision-test method:

```monkey2
If actor.collRect.Intersects( actor2.collRect ) ...
```

`Intersects(other)` returns `True` if the two AABBs overlap (touching counts).

---

## 5. Image Handles and Bounds

The main guide showed `Image.Load(path)` and `canvas.DrawImage(image, x, y)`. Stargate uses two more `Image` properties that change how the draw position is interpreted:

### 5.1 `Image.Handle:Vec2f` — the anchor point

The **handle** is the relative point inside the image that `DrawImage(image, x, y)` aligns to `(x, y)`. By default the handle is `(0, 0)` — top-left. Setting it to `(.5, .5)` centers the image on the draw position:

```monkey2
image = Image.Load( "asset::wabbit.png" )
image.Handle = New Vec2f( .5, .5 )           ' center the sprite on its draw position
canvas.DrawImage( image, x, y )              ' draws image centered at (x,y)
```

This is the standard idiom in Stargate — every sprite has `.Handle = (.5, .5)` set in the atlas extraction helper. Without it, all the actor positions would have to subtract half-width and half-height manually.

### 5.2 `Image.Bounds:Recti` — the actual extents

After you set a handle, the image's drawing bounds shift. `Image.Bounds` is a `Recti` giving `(Left, Top, Right, Bottom)` offsets from the handle. For a centered handle on a 30×12 image, `Bounds = (-15, -6, 15, 6)`.

This is critical for clamping logic:

```monkey2
' From actor.monkey2 — clamp Y so the image stays inside the viewport
position.y = Clamp( position.y, -image.Bounds.Top, ViewHeight - image.Bounds.Bottom )
```

When the handle is at the center, `Bounds.Top` is negative (e.g., -6), so `-image.Bounds.Top` gives the minimum Y where the sprite is fully on-screen (6). Likewise for the bottom edge.

For off-screen culling:

```monkey2
inview = renderx + image.Bounds.Right > 0 And renderx + image.Bounds.Left < ViewWidth
```

This checks "is the right edge past 0" AND "is the left edge before ViewWidth" — i.e., the sprite overlaps the visible region.

---

## 6. Texture Atlases — Sub-Images

The main guide loaded images individually with `Image.Load(path)`. For 2D games, you almost always want a single atlas image with many sub-sprites. Monkey 2 supports this directly:

```monkey2
New Image( parentImage, x, y, width, height )
```

This creates a new `Image` that shares the GPU texture of `parentImage` but presents only a `(width × height)` window starting at `(x, y)` in atlas coordinates. No data is copied. `canvas.DrawImage(subImage, ...)` draws just that sub-region.

Stargate's atlas helpers in `assets.monkey2`:

```monkey2
Function GrabImage:Image( x:Int, y:Int, w:Int, h:Int )
    Local image := New Image( sprites, x, y, w, h )
    image.Handle = New Vec2f( .5, .5 )
    Return image
End

Function GrabAnim:Image[]( x:Int, y:Int, w:Int, h:Int, count:Int, x_pitch:Int )
    Local images := New Image[count]
    For Local i := 0 Until count
        images[i] = GrabImage( x, y, w, h )
        x += x_pitch
    Next
    Return images
End
```

`GrabAnim` builds an animation frame array by stepping across the atlas at a fixed pitch. Per-enemy initialization then becomes one line:

```monkey2
landerAnim = GrabAnim( 204, 169, 18, 16, 4, 60 )    ' 4 frames, 18×16 each, 60px apart
```

For animation playback, `Actor.OnUpdate()` advances `animTime` and indexes into the array:

```monkey2
animTime = (animTime + animSpeed) Mod anim.Length
image = anim[animTime]
```

`animTime` is a `Float` — note the implicit truncation to `Int` when indexing `anim[animTime]`. `animSpeed` is fractional (e.g., `0.05` means a new frame every 20 ticks).

---

## 7. `Pixmap` — Procedural Image Generation

`Pixmap` (in `std.graphics`) is a CPU-side pixel buffer that can be filled programmatically and then uploaded to a GPU `Image`. Stargate uses it to build the mini-mountains overlay once at startup:

```monkey2
Local pm := New Pixmap( ScannerWidth * 2, ScannerHeight )
pm.ClearARGB( $ff000000 )                          ' opaque black
For Local x := 0 Until ScannerWidth
    Local y := Mountains[ x * PlanetWidth / ScannerWidth ]
    y = Clamp( y * ScannerHeight / PlanetHeight, 0.0, Float(ScannerHeight-1) )
    pm.SetPixelARGB( x, y, $ff884400 )             ' brown
    pm.SetPixelARGB( x + ScannerWidth, y, $ff884400 )   ' duplicate for seamless scrolling
Next
MiniMountains = New Image( pm )                    ' upload to GPU
```

Methods on `Pixmap` include `.ClearARGB(uint)`, `.SetPixelARGB(x, y, uint)`, `.GetPixelARGB(x, y):UInt`, `.Width:Int`, `.Height:Int`, and constructors that take an existing image or a width/height (with optional `PixelFormat`).

Colors as `UInt` are in ARGB byte order — `$ff884400` is fully opaque (`ff`), red `88`, green `44`, blue `00`. Note the `$` hexadecimal literal prefix from BASIC.

Useful for: procedurally generated tiles, noise textures, mini-maps, font glyphs, screenshot/save functionality, runtime image editors.

---

## 8. Loading Text Assets — `LoadString`

The main guide covered `Image.Load`, `Sound.Load`, `Font.Load`. For arbitrary text assets there's `LoadString:String(path)`:

```monkey2
titlePage.HtmlSource = LoadString( "asset::titlepage.html" )
```

`LoadString` returns the file's contents as a `String`. Useful for HTML pages, JSON config, level files (if you roll your own format), shaders. There's also `SaveString` for the reverse direction (writing to filesystem at runtime — not for asset writes, since `asset::` is read-only).

For JSON specifically, `std.json` provides a parser — `JsonObject.Load(path)` for a file or `JsonObject.Parse(text)` for a string.

---

## 9. Explicit Type Casting with `Cast<T>`

The main guide showed `Cast<T>(value)` for value-type conversion. In Stargate it's used for **safe object downcasting**:

```monkey2
humanoid = Cast<Humanoid>( FindRandomActor( ACTOR_HUMANOID, HUMANOID_IDLE ) )
```

`FindRandomActor` returns an `Actor` (the base class). `Cast<Humanoid>(...)` either succeeds (returning the typed reference) or returns `Null` if the runtime type doesn't match. So this is `as` in C# or `dynamic_cast` in C++, not a hard assertion cast.

This makes the subsequent guard idiomatic:

```monkey2
If humanoid                       ' implicit Null check
    state = LANDER_HOMING
End
```

Combined with `?.` (safe member access) and `?Else` (Elvis) from the main guide, downcasting in Monkey 2 is friendly to fallible flows.

---

## 10. Constructor Overloading (`Method New`)

The main guide mentioned multiple `New` methods are allowed, but didn't show the pattern in action. Stargate uses it throughout:

```monkey2
' From Sprite in shoot-out, similar patterns in Stargate's Mutant, Swarmer, etc.
Class Mutant Extends Actor
    Method New()                          ' default constructor — random position
        ' ...
    End
    Method New( lander:Lander )           ' spawn-from-lander constructor
        ' ...
    End
End

' Callers pick by argument count and type
New Mutant                                ' default
New Mutant( deadLander )                  ' spawn at lander's death position
```

The compiler picks the overload based on argument types. There's no shared "init" method — each `New` is independent (you can call one from another with `Self.New(...)` if needed).

A subtle pattern in Stargate's Actor system: the `Actor` base class has `Method New(type:Int)` that registers the actor in the global tag-bucketed registries. Subclasses call it with their type tag:

```monkey2
Class Lander Extends Actor
    Method New()
        Super.New( ACTOR_LANDER )         ' registers in ActorStacks[ACTOR_LANDER]
        ' ...
    End
End
```

The `Player` class uses `Super.New(0)` (the special "don't register" value) because the player is added separately by `RestartGame()` via `AddActor(PlayerUp, ACTOR_PLAYER)`. The base class checks `If type AddActor(Self, type)` so passing 0 skips registration.

---

## 11. Iterating with Compact-on-Skip

The main guide showed `For Eachin` and the `List.All()` iterator pattern. Stargate's actor system uses a third pattern that's worth knowing — **in-place compaction during iteration**:

```monkey2
Local put := 0
For Local get := 0 Until actors.Length
    Local actor := actors[get]
    If Not actor.state Continue           ' skip dead
    actor.Update()
    If Not actor.state Continue           ' might have died during Update
    actors[put] = actor
    put += 1
Next
actors.Resize( put )                      ' trim trailing dead entries
```

The `put` cursor lags behind `get`, writing only live actors. After the loop, `actors.Resize(put)` truncates the stack. Result: dead actors are removed in O(n) with one pass, and the array stays compact. This is the standard idiom for fixed-allocation actor pools in performance-sensitive code.

The alternative — `actors.RemoveEach(deadOnes)` — would walk the array a second time. For tight game loops this matters; for menu/UI code where lists are small, the simpler `RemoveEach` is fine.

---

## 12. Globals as a Lightweight ECS

Stargate's actor system shows a Monkey 2 pattern that's neither pure OO nor pure ECS but borrows from both:

```monkey2
' Globals as the "world" — accessed by type tag from anywhere
Global ActorStacks  : Stack<Actor>[] = New Stack<Actor>[32]
Global ActiveActors : Int[]          = New Int[32]
Global Collisions   : Int[][]        = New Int[][32]
Global BlipColors   : Vec4f[]        = New Vec4f[32]
Global ActorPoints  : Int[]          = New Int[32]
```

Each `Init*()` function (one per actor subclass) populates its slice of these globals — declares what it collides with, what color its blip is, how many points it's worth. This decouples per-type metadata from the per-type class definitions, which keeps the classes focused on behavior and makes balance tweaks (point values, collision pairings) easy to find — all in one block per file.

This style trades some compile-time safety for ergonomics. Engines like Unity provide the same thing via Layers + ScriptableObjects. For a self-contained Monkey 2 game it works very well at the project size of Stargate (~2k lines).

---

## 13. Two-Argument `Image.DrawImage` Variants

The main guide showed `canvas.DrawImage(image, x, y)`. Stargate uses the longer form with rotation, scale, and tint:

```monkey2
canvas.DrawImage( image, renderx, position.y, rotation, xScale, yScale )
```

The full signatures available on `Canvas`:

| Call                                                                  | Effect                                          |
|-----------------------------------------------------------------------|-------------------------------------------------|
| `DrawImage( image, x, y )`                                            | Plain blit at (x,y) respecting Handle           |
| `DrawImage( image, x, y, rotation )`                                  | Rotated around Handle, radians                  |
| `DrawImage( image, x, y, rotation, scale )`                           | Rotated and uniformly scaled                    |
| `DrawImage( image, x, y, rotation, xScale, yScale )`                  | Rotated and non-uniformly scaled (negative scales flip) |
| `DrawImage( image, Vec2f position )` etc.                             | Vec2f variants for each                         |

Stargate uses negative `xScale` to flip the player sprite when facing left:

```monkey2
Local xscale := 1
If flags & ACTOR_XFLIPIMAGE xscale = -1
canvas.DrawImage( image, renderx, position.y, 0, xscale, 1 )
```

The same `DrawRect` family has an extended form that draws a sub-region of an image as a rectangle:

```monkey2
canvas.DrawRect( dstX, dstY, dstW, dstH, srcImage, srcX, srcY, srcW, srcH )
```

This is what the implode/explode effect uses to draw 3×3 pixel chunks of the original sprite at scattered positions.

---

## 14. Other Small Things

A grab bag of minor APIs and idioms that surfaced in the source:

- **`SwapInterval:Int`** on `Window` — set to `1` for vsync, `0` to disable. Defaults to whatever the platform default is.
- **`WindowFlags`** — bitflag enum for window construction: `Center`, `Resizable`, `Fullscreen`, `HighDPI`, `Hidden`, etc. Combine with `|`.
- **`canvas.PushMatrix() / PopMatrix()`** — save and restore the transformation state. The main guide used these in MonkeyBreaker; the Stargate stats view shows them combined with `Translate` + `Scale` for self-contained drawing.
- **`InvalidateStyle()`** on a view — call after mutating a `Style` object to force a re-paint with the new style. The dialog fade-in animation uses this.
- **`Color.None`** — a sentinel value (often `Color(0,0,0,0)`) used to mean "no color set" / "transparent". The dialog code clears its background to `Color.None` after dismissal.
- **`App.DefaultMonoFontName`** — string with the default monospace font path. Useful when you want a code-style font without hunting for one.
- **`App.FPS:Float`** — current rendering frame rate, useful for HUD displays.
- **`Millisecs():ULong`** — milliseconds since program start. Use for time-based effects independent of frame rate.

---

## 15. Architectural Pattern: Type-Bucketed Actor System

This is more of a meta-pattern than a language feature, but it's worth calling out because it works very well in Monkey 2 and reappears across many of the `bananas/` examples.

The recipe:

1. Define an `Actor` base class with `Field type:Int`, `Field state:Int`, `Field position:Vec2f`, virtual `OnUpdate()` and `OnRender(canvas)`.
2. Declare module-level globals: `Global ActorStacks:Stack<Actor>[]`, plus parallel arrays for any per-type metadata (collision pairings, colors, score values).
3. Register subclasses in their `Method New()` constructors by calling `Super.New(MY_TYPE_TAG)` which pushes onto `ActorStacks[MY_TYPE_TAG]`.
4. Each subclass has an `Init*()` free function called once at startup that populates its slice of the metadata globals.
5. Top-level `UpdateActors()`, `CollideActors()`, `RenderActors()` walk the per-type stacks.

The advantages over a single big `Stack<Actor>`:

- **Cache-friendly** — iterating one type's stack is a tight loop.
- **Collision filtering for free** — pair only the type buckets that actually need to collide.
- **Per-type metadata is concise** — no `Switch` over type at runtime, just an array lookup.

The disadvantages:

- Type tags must be hand-allocated and globally unique within the project.
- Adding a new actor type touches several files (the class, its `Init*`, and possibly the collision matrix).

For Stargate's scale (12 active actor types), this is the right tradeoff. For projects with hundreds of distinct entity types, you'd want to generate the type-id mapping or move to a real ECS.

---

A. How does `mojox`'s layout system compare to a modern flexbox model — can I do something equivalent to `display: flex; justify-content: space-between` declaratively?

B. The `Pixmap` API supports manual pixel writes — is there a faster bulk path for generating procedural textures (e.g., for noise-based terrain generation in larger projects)?

C. When using `Timer` for fixed-rate updates, how does it behave under heavy CPU load — does it catch up on missed ticks, drop them, or run at the OS's available rate?

D. The actor system uses `Cast<T>()` for downcasts which can return `Null`. Is there a way to do a "must succeed" downcast that throws if it fails, similar to `as!` in Swift?

E. Are there any standard or community modules that provide a higher-level scene-graph or ECS on top of the `Actor`/`Stack` pattern, or is the recipe in section 15 the de-facto convention?
