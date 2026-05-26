# Monkey 2 — A Practical Developer's Guide

> A hands-on tour of the Monkey 2 programming language and the Mojo framework, with a small Breakout-style game walkthrough that exercises most of the language.

Source code and Examples of Monkey 2 are available at https://github.com/blitz-research/monkey2 

See for more Docs at https://turdus.be/monkey2docs/docs/  .


This guide is written for developers who already know one or more mainstream languages (C#, Java, C++, Swift, Python, …) and want a working mental model of Monkey 2 fast — including the *why*, not only the *how*. All code samples are taken from, or directly verified against, the official Monkey 2 source tree (`blitz-research/monkey2`), in particular the in-tree language reference under `modules/monkey/newdocs/language/` and the example projects in `bananas/`.

---

## 1. What Monkey 2 Is, and Why It Exists

Monkey 2 ("mx2") is an open-source, BASIC-style, cross-platform programming language created by Mark Sibly — the author of Blitz Basic, BlitzMax, and the original Monkey ("Monkey X"). Monkey 2 is the spiritual successor to BlitzMax: same designer, same readable BASIC syntax (`Function … End`, `If … Then … End`, `For … Next`), but with a modern type system bolted on. Compared to Monkey 1, the most important shift is the backend: Monkey 1 transpiled to many target languages (C++, Java, JavaScript, C#, …); Monkey 2 compiles directly to native code via **MinGW-w64 / Clang** producing C++ as an intermediate language, which makes it considerably faster and a better fit for serious games. The license is **zlib/libpng**, meaning you can ship commercial titles with no royalty obligations.

It targets **Windows, macOS, Linux, Android, iOS, and Emscripten** (i.e. WebAssembly/JavaScript in the browser). The same `.monkey2` source can produce binaries for all of them. Active development by the original author tapered off around 2018, but the language and ecosystem are mature, stable, and still in occasional community use.

Three things distinguish Monkey 2 from the wider BASIC family:

1. **It looks like BASIC but behaves like a modern statically-typed language.** You get generic classes (`Stack<T>`, `List<T>`), interfaces, structs with value semantics, lambdas with closures, operator overloading, properties, class extensions, optional reflection, and a mostly-incremental garbage collector. Bridges to native C/C++ are first-class (`Extern`, `Ptr`, `Cast`).
2. **It ships with Mojo**, a lightweight 2D framework (window, canvas, input, audio, asset packaging) layered directly on SDL2/OpenGL, and **Mojo3D** for 3D. You don't need to glue together separate libraries to build a game — `New AppInstance; New MyWindow; App.Run()` is the entire boot sequence.
3. **The IDE (`Ted2go`) is itself written in Monkey 2.** It's a working demonstration that the language can build non-trivial GUI applications and not just toy games.

If you've used **BlitzBasic, BlitzMax, PureBasic, or Monkey-X**, the syntax will feel like coming home. If you're coming from **C# or Swift**, think "BASIC keywords on top of an Object Pascal / early-C# type system, plus structs that work like in C#".

---

## 2. Getting Set Up

The simplest path is to download a **prebuilt binary** from the project's itch.io page (`https://blitzresearch.itch.io/monkey2`) — these are available for Windows and macOS and include the **Ted2go** IDE, the `mx2cc` command-line compiler, all standard modules, and the `bananas/` example projects in one bundle. Launch the bundled `Monkey2 (Windows)` or `Monkey2.app` executable to open Ted2go.

If you want to build from source (necessary on Linux, optional elsewhere), clone `https://github.com/blitz-research/monkey2` and run `scripts/rebuildall` (Windows) or `scripts/rebuildall.sh` (macOS/Linux). On macOS you'll need the Xcode command-line tools (`xcode-select --install`); on Windows you'll need MinGW-w64. The result is a working Ted2go binary in the repo root.

Building and running a single file from the command line looks like this:

```
mx2cc makeapp -run mygame.monkey2
```

`mx2cc` is the compiler driver. `makeapp` builds an executable, `-run` launches it after a successful build, `makemods` rebuilds modules. There's also a `-target=` flag for cross-compilation (`-target=emscripten` produces a browser build).

Inside Ted2go, hitting **F5** builds and runs the active file, and the file panel on the left lets you browse the `bananas/` examples — `bunnymark`, `monkeyroids`, `gridshooter`, `life`, `shoot-out` are particularly worth opening to see idiomatic Monkey 2.

---

## 3. The Shape of a Monkey 2 Program

Every Monkey 2 application is a single file (or a tree of files) that exports a `Main` function. The smallest possible **graphical** program looks like this:

```monkey2
Namespace helloapp

#Import "<std>"
#Import "<mojo>"

Using std..
Using mojo..

Class MyWindow Extends Window

    Method OnRender( canvas:Canvas ) Override
        canvas.DrawText( "Hello Monkey 2!", Width/2, Height/2, 0.5, 0.5 )
    End

End

Function Main()
    New AppInstance
    New MyWindow
    App.Run()
End
```

There's a lot packed into ten lines and most of it generalizes, so let's unpack it before going deeper.

`Namespace helloapp` declares which logical scope all the identifiers below belong to. Namespaces are hierarchical (dot-separated, like `myapp.utils.io`) and serve roughly the same purpose as `package` in Java or `namespace` in C++. If you omit `Namespace`, your file ends up in an anonymous default namespace — usable, but identifiers there are invisible to other files, so it's a bad idea for any real project.

`#Import "<std>"` and `#Import "<mojo>"` pull in modules. The **angle brackets** mean "this is an installed module under `modules/`", as opposed to a relative file path like `#Import "src/player.monkey2"` or a single asset like `#Import "images/hero.png"`. `std` contains collections, file I/O, math, geometry, audio data, etc.; `mojo` is the 2D framework.

`Using std..` (note the **double dot**) opens the `std` namespace *and all of its child namespaces recursively* so you don't have to write `std.collections.Stack` everywhere. Single-dot `Using std.collections` only opens one specific child. Picking the right form is a small style decision: large projects with name clashes typically prefer single-dot to keep things explicit.

`Class MyWindow Extends Window` is straight class inheritance. `Window` comes from `mojo.app`. `Method OnRender( canvas:Canvas ) Override` is the render callback — you must mark it `Override` explicitly when overriding a virtual base method (the compiler enforces this, similar to C# `override`).

The boot sequence in `Main()` is always the same three steps: create an `AppInstance` (this also initializes the global `App` reference), instantiate at least one `Window`, and call `App.Run()`. Internally, `App.Run()` enters an event loop that pumps OS events, calls registered idle handlers, and — when you've called `App.RequestRender()` — invokes your `OnRender` callbacks. `App.RequestRender()` is the explicit "please redraw now" signal: rendering is **not** done in a fixed-rate game loop by default; you ask for it.

---

## 4. Language Fundamentals

### 4.1 File-level Directives

`Namespace`, `#Import`, and `Using` all live at the very top of the file, before any declaration. `Namespace` may appear at most once. `#Import` and `Using` can be repeated freely.

A useful detail about `#Import`: it does triple duty. With a **module name in angle brackets** (`#Import "<std>"`) it imports a library. With a **relative path to another `.monkey2` file** (`#Import "src/player.monkey2"`) it pulls that source into your build. With a **relative path to a non-source file** (`#Import "images/hero.png"` or `#Import "fonts/Roboto.ttf"`) it bundles the asset and makes it loadable via the `asset::` prefix (covered in section 12).

### 4.2 Built-in Types

Monkey 2's primitive types are the standard set you'd expect, named in the BASIC tradition:

| Type     | Width / Meaning                                |
|----------|------------------------------------------------|
| `Void`   | No type (return type for procedures)           |
| `Bool`   | Boolean                                        |
| `Byte`   | 8-bit signed integer                           |
| `UByte`  | 8-bit unsigned integer                         |
| `Short`  | 16-bit signed integer                          |
| `UShort` | 16-bit unsigned integer                        |
| `Int`    | 32-bit signed integer (the default integer)    |
| `UInt`   | 32-bit unsigned integer                        |
| `Long`   | 64-bit signed integer                          |
| `ULong`  | 64-bit unsigned integer                        |
| `Float`  | 32-bit IEEE floating point                     |
| `Double` | 64-bit IEEE floating point                     |
| `String` | Immutable UTF-16 sequence of 16-bit characters |
| `Object` | Root of the class hierarchy                    |

Compound types are built syntactically: `Int[]` is a 1-D array of `Int`, `Float[,]` a 2-D float array, `String Ptr` a pointer to a `String`, and `Int( arg:Float )` a function type taking a `Float` and returning an `Int`. Arrays may have any number of dimensions — `Cell[,]` (2-D) shows up in the Conway's Game of Life example in `bananas/life/`.

Implicit conversions are pragmatic: any numeric type converts to `Bool` (non-zero is true), any numeric type converts to `String` (`Print 42` works), `Bool` converts to `String` (yields `"True"`/`"False"`). Object references convert to their base class or to `Bool` (non-null is true). Anything more exotic — `Int` to `Float`-shrinking-back-to-`Int`, downcasts, conversions involving pointers — requires the `Cast<T>(value)` operator. Floating-to-integer conversions **truncate**, they do not round.

### 4.3 Variables: Local, Global, Const

There are three declaration keywords and they map closely to scope:

```monkey2
Local count:Int = 0          ' stack-allocated, function-scoped
Local name:String = "Bunny"
Global highScore:Int          ' lives for the lifetime of the program
Const MaxBunnies:Int = 10000  ' compile-time constant, cannot be reassigned
```

`Global` declarations at file scope are essentially module-level static variables. `Global` declarations inside a class body are class-level statics (one per class, not one per instance), and `Field` is the instance-level counterpart — we'll meet `Field` in the class section.

`Const` is genuinely constant — it must have an initializer, can't be modified afterwards, and the initializer must be evaluable at compile time. The compiler treats `Const` values as folding candidates, so they're efficient.

### 4.4 Type Inference with `:=`

The colon-equals operator `:=` infers the type from the right-hand side. This is the idiomatic style and you'll see it everywhere in the standard library:

```monkey2
Local count := 0                       ' inferred Int
Local name := "Bunny"                  ' inferred String
Local bunnies := New Stack<Bunny>      ' inferred Stack<Bunny>
Local pos := New Vec2f( 10, 20 )       ' inferred Vec2f
```

Both forms — `Local x:Int = 5` and `Local x := 5` — are legal and identical in effect. Use `:Type` when you want documentation value (or when the right-hand side has an ambiguous type), and `:=` when the type is obvious.

### 4.5 Conditional Statements

The `If`/`ElseIf`/`Else` family looks straight out of QuickBASIC. The optional `Then` keyword is purely cosmetic. `End`, `End If`, or `EndIf` are interchangeable terminators (so you'll see all three in different code bases).

```monkey2
If player.health <= 0 Then
    state = GameState.Over
ElseIf player.health < 25 Then
    canvas.Color = Color.Red
Else
    canvas.Color = Color.Green
End
```

A single-line form skips the terminator entirely: `If hp <= 0 Then state = GameState.Over Else state = GameState.Playing`.

`Select`/`Case` is Monkey 2's switch statement. Each `Case` can list multiple values separated by commas; `Default` handles the fallthrough case. There is **no fall-through between cases** — each case is its own block, and you don't need `Break`:

```monkey2
Select event.Type
    Case EventType.KeyDown
        HandleKeyDown( event )
    Case EventType.MouseDown, EventType.MouseUp
        HandleMouseClick( event )
    Default
        Super.OnEvent( event )
End
```

The ternary-style **`?` `Else`** operator is the equivalent of `cond ? a : b` from C-family languages:

```monkey2
Local size := count > 100 ? "large" Else "small"
```

The closely-named **`?Else`** operator (no space) is the **Elvis operator** — it returns its left-hand side unless that side is `Null`, in which case it returns its right-hand side. The two operators sound the same in speech but are distinct in syntax:

```monkey2
Local name := user.Name ?Else "Anonymous"   ' nil-coalesce
Local x := player ?. position.X             ' safe member access via ?.
```

`?.` is the **safe member access operator**: if the left side is `Null`, the whole expression evaluates to a null of the appropriate type instead of crashing. Useful for chaining accesses where any link might be `Null`.

### 4.6 Loops

There are three loop constructs (`While`, `Repeat`, `For`) and one collection-traversal form (`For Eachin`):

```monkey2
' --- While: tests at the top, may execute zero times
While alive
    Step()
Wend     ' or: End, or: End While

' --- Repeat: tests at the bottom, always executes at least once
Repeat
    AskUser()
Until done       ' or: ... Forever (no condition, runs until Exit/Return)

' --- For (numeric): 'To' is inclusive, 'Until' is exclusive
For Local i := 0 Until bunnies.Length    ' i = 0, 1, ..., Length-1
    bunnies[i].Update()
Next                                      ' or: End, or: End For

For Local i := 1 To 10 Step 2             ' i = 1, 3, 5, 7, 9
    Print i
Next

' --- For Eachin: iterates a collection (array, string, or anything
'                 implementing std.collections.IContainer)
For Local bunny := Eachin bunnies
    bunny.Update( canvas )
Next
```

The distinction between **`To`** (inclusive) and **`Until`** (exclusive) is worth burning into muscle memory — `For i := 0 To 9` runs ten times, `For i := 0 Until 10` also runs ten times, but `For i := 0 To 10` runs **eleven** times. `Exit` breaks out of the current loop, `Continue` jumps to the next iteration.

A note on `For Eachin` over collections that you're modifying mid-iteration: don't. Use the iterator API instead — `Bullet.list.All()` returns an iterator with `.Current`, `.AtEnd`, `.Bump()`, and crucially `.Erase()` for safely removing the current element. This pattern appears in the `monkeyroids` example for bullet expiry:

```monkey2
Local it := list.All()
While Not it.AtEnd
    Local b:Bullet = it.Current
    b.Update()
    If b.life <= 0
        it.Erase()       ' removes & advances safely
    Else
        it.Bump()        ' just advances
    End
End
```

### 4.7 Operators

Monkey 2's operator set is conventional with a few BASIC-flavoured choices:

- **Arithmetic:** `+ - * /` and **`Mod`** for modulo (not `%`).
- **Bitwise:** **`Shl`** (shift left), **`Shr`** (shift right), `&` (and), `|` (or), `~` (xor — yes, `~` is bitwise XOR, not unary complement; the unary complement is also `~` but in prefix position).
- **Comparison:** `=` (equality, **not** assignment), `<>` (inequality), `<`, `>`, `<=`, `>=`, plus the C++/Perl-style three-way compare **`<=>`** which yields -1, 0, or 1.
- **Boolean:** `Not`, `And`, `Or` (short-circuiting).
- **Assignment:** `=` for plain assignment plus compound forms `+=`, `-=`, `*=`, `/=`, `Mod=`, `Shl=`, `Shr=`, `&=`, `|=`, `~=`. There is **no** `==` operator — `=` works in both contexts and the parser figures out which is which from position.
- **Special:** `?Else` (Elvis), `?.` (safe member access), `? … Else …` (ternary), `Cast<T>(x)` (explicit type conversion), `Typeof(x)` / `Typeof<T>` (reflection), `Varptr x` (take address), `[]` (indexing), `[]=` (indexed assignment, for overloading).

Hexadecimal literals use the BASIC-style **`$`** prefix: `$FF`, `$DEADBEEF`. Tilde escapes inside strings replace the more common backslash form: `~q` is a literal `"`, `~n` is newline, `~t` is tab, `~r` is carriage return, `~~` is a literal tilde, `~z` is null. This is also a legacy from BlitzMax.

---

## 5. User-Defined Types

### 5.1 Classes — Reference Types

`Class` declares a heap-allocated, garbage-collected, reference-typed user type. Assigning one class variable to another copies the reference, not the object:

```monkey2
Class Bunny

    ' Class-level statics (one per class):
    Global gravity := 0.1
    Global border := 32.0

    ' Instance fields (one per instance):
    Field x:Float, y:Float
    Field xspeed:Float, yspeed:Float
    Field image:Image

    ' The constructor is just a method literally named "New":
    Method New( x:Float, y:Float, image:Image )
        Self.x = x
        Self.y = y
        xspeed = Rnd( -10, 10 )
        Self.image = image
    End

    Method Update( canvas:Canvas )
        yspeed += gravity
        x += xspeed
        y += yspeed
        canvas.DrawImage( image, x, y )
    End

End
```

A few things worth flagging:

- **`Method New(...)` is the constructor.** A class can have multiple `New` methods (overloads on parameters) and the compiler picks the right one based on the arguments to `New SomeClass(...)`. A class with no explicit `New` gets an implicit zero-argument default constructor.
- **`Self`** is Monkey 2's `this`. You only need it when a local or parameter shadows a field (as with `Self.x = x` above), or for clarity.
- **`Super`** refers to the base class — `Super.New( title, width, height )` calls a base constructor; `Super.OnRender( canvas )` calls the base implementation of an overridden method.
- **Methods are `Final` by default** — they can't be overridden unless you opt in with `Virtual` or `Abstract`. This is the **opposite** of Java's default and matches C#'s `sealed`-by-default mindset.

Inheritance and virtual dispatch:

```monkey2
Class Sprite                                    ' base class
    Field x:Float, y:Float, rotation:Float
    Method Update() Virtual                     ' subclasses may override
    End
    Method Draw( canvas:Canvas ) Abstract       ' subclasses must override
End

Class Player Extends Sprite
    Method Update() Override                    ' must say Override explicitly
        ' ... read keyboard, apply movement
    End
    Method Draw( canvas:Canvas ) Override
        canvas.DrawImage( image, x, y, rotation )
    End
End
```

`Abstract` on a method means "no body, derived classes must implement it"; an `Abstract` method makes its enclosing class abstract (un-instantiable with `New`). `Virtual` on a method means "may be overridden"; on a derived method, `Override` is **required** when overriding, and `Override Final` lets you override-and-seal in one step.

### 5.2 Structs — Value Types

`Struct` looks almost identical to `Class` but with crucial semantics differences:

```monkey2
Struct Vec2f
    Field x:Float, y:Float

    Method New( x:Float, y:Float )
        Self.x = x
        Self.y = y
    End

    Operator+:Vec2f( rhs:Vec2f )
        Return New Vec2f( x + rhs.x, y + rhs.y )
    End
End
```

Differences from `Class` to remember:

- **Value semantics.** Assigning a struct copies it. Passing a struct to a function copies it. Returning a struct copies it. There's no garbage collection involved — structs live on the stack (or inline inside their owning object).
- **No `Virtual`/`Abstract`/`Override` for methods.** Struct methods are always statically dispatched.
- **No `Extends`.** Structs cannot inherit (though they can implement interfaces).

The standard library uses structs heavily for math primitives — `Vec2f` (a 2-D float vector), `Vec2i` (2-D int), `Vec3f`, `Color`, `Rect`, `Recti`, `Mat3`, `Mat4`, `Quaternion`. The performance win versus heap-allocated alternatives is real, especially in tight rendering loops where you'd otherwise be allocating thousands of tiny objects per frame.

### 5.3 Interfaces

`Interface` declares a contract — all members are implicitly abstract:

```monkey2
Interface IUpdatable
    Method Update( dt:Float )
    Property IsAlive:Bool()
End

Class Goblin Implements IUpdatable
    Method Update( dt:Float )
        ' ...
    End
    Property IsAlive:Bool()
        Return _hp > 0
    End
End
```

A class can `Extends` exactly one base class but `Implements` any number of interfaces. Interfaces can themselves `Extends` other interfaces. The `std.collections` library defines `IContainer<T>` as the contract that makes a type work with `For Eachin` — building your own iterable collections means implementing that interface.

### 5.4 Properties

Properties combine field-like syntax with method-like control. A read/write property looks like this:

```monkey2
Class Cell

    Field _dead:Bool

    Property Dead:Bool()           ' getter — note the empty ()
        Return _dead
    Setter ( value:Bool )          ' setter — same name, different signature
        _dead = value
        If _dead Then OnKilled()
    End
End
```

Callers use the property as if it were a field: `cell.Dead = True`, `If cell.Dead Then ...`. A read-only property simply omits the `Setter` block; a write-only property omits the getter. In the `life` example from `bananas/`, properties wrap nearly every field of `Cell` — this is the standard idiom for encapsulating mutable state.

### 5.5 Generics

Classes, structs, interfaces, methods, and functions can all take type parameters in angle brackets:

```monkey2
Struct Rect<T>
    Field x0:T, y0:T
    Field x1:T, y1:T
End

Function Main()
    Local r:= New Rect<Float>
End

Class Pool<T>
    Field _items:= New Stack<T>
    Method Borrow:T()
        Return _items.Length > 0 ? _items.Pop() Else New T
    End
    Method Return( item:T )
        _items.Push( item )
    End
End
```

This isn't a templating trick à la C++ macros — it's proper parametric polymorphism with single instantiation per type-argument set, similar to C# generics. The standard collections (`Stack<T>`, `List<T>`, `Map<K,V>`, `Deque<T>`) are all generic. Type parameters can also be constrained via `Where`:

```monkey2
Method Append<C>( values:C ) Where C Implements IContainer<T>
```

(Constraint syntax shown above is from `std.collections.Stack` itself.)

### 5.6 Class Extensions

This is one of Monkey 2's most useful features for working with code you don't own. **`Extension`** lets you bolt new methods, functions, and properties onto an existing class or struct:

```monkey2
Struct Foo
    Field i:Int = 0
End

' Later, possibly in a different file, possibly without modifying Foo:
Struct Foo Extension
    Method Increment()
        i += 1
    End
End
```

It's the same idea as C# extension methods or Swift extensions, with the same restrictions: you cannot add new fields (only methods/functions/properties), and you cannot access `Private` members. Mojo uses extensions heavily — for example, `String` gets a long tail of extension methods for parsing and formatting, none of which clutter the core `String` definition.

### 5.7 Operator Overloading

Operators are defined as methods named with the operator they overload. The full set you can overload is generous: the unary `+ -` and `~`, the binary arithmetic and bitwise operators, comparisons, indexing (`[]` and `[]=`), and compound assignment, plus a special **conversion operator** `Operator To:T()` that defines how your type implicitly turns into another type.

```monkey2
Struct Vec2
    Field x:Float, y:Float

    Method New( x:Float, y:Float )
        Self.x = x
        Self.y = y
    End

    Operator+:Vec2( rhs:Vec2 )
        Return New Vec2( x + rhs.x, y + rhs.y )
    End

    Operator+=( rhs:Vec2 )         ' if omitted, the compiler derives it from +
        x += rhs.x
        y += rhs.y
    End

    Operator[]:Float( index:Int )
        Return index = 0 ? x Else y
    End

    Operator[]=( index:Int, value:Float )
        If index = 0 Then x = value Else y = value
    End

    Operator To:String()           ' conversion operator → string
        Return "Vec2(" + x + "," + y + ")"
    End
End

Function Main()
    Local a := New Vec2( 1, 2 )
    Local b := New Vec2( 3, 4 )
    Print a + b              ' uses Operator+ and Operator To:String
    Print a[0]               ' uses Operator[]
End
```

What you **cannot** overload are `=` (plain assignment), `And`, `Or`, and `Not`. The reasoning is that allowing those to mean something user-defined makes ordinary control flow unpredictable.

### 5.8 Encapsulation

There are four access levels, defined as **section markers** rather than per-declaration keywords — once you write `Protected`, every declaration below it (until the next marker) is protected. This is a BASIC-style decision and surprises C#/Java programmers.

| Marker      | Visible to                                                                  |
|-------------|------------------------------------------------------------------------------|
| `Public`    | Everyone. The default.                                                       |
| `Internal`  | Code within the same module.                                                 |
| `Protected` | The class itself, derived classes, and extensions; also same-file code.      |
| `Private`   | The class itself, plus other code in the same file.                          |

```monkey2
Class Foo
    Field publicX:Int             ' Public by default

    Protected
    Field someProtectedThing:Int
    Method DoSomething()
        Print "Doing"
    End

    Private
    Field secret:Int
End
```

`Private` "also same-file code" is more permissive than Java/C# `private`. Two classes declared in the same `.monkey2` file can freely poke each other's private state, which is convenient for tight cooperation but also means file organization matters.

---

## 6. Functions, Lambdas, Closures

A free function is just `Function`:

```monkey2
Function Distance:Float( x1:Float, y1:Float, x2:Float, y2:Float )
    Return Sqrt( (x1-x2)*(x1-x2) + (y1-y2)*(y1-y2) )
End
```

The `:Float` after the name is the return type. Omitting it is equivalent to writing `:Void`. Parameters can have defaults: `Function Spawn( x:Float = 0, y:Float = 0 )`.

Functions are **first-class values** in Monkey 2 — you can store them in variables, pass them around, and return them. The type of a function is written as `ReturnType(ParameterTypes)`:

```monkey2
Function Test1()
    Print "Test1"
End

Function Test2()
    Print "Test2"
End

Function Tester( test:Void() )      ' parameter type: function returning Void
    test()
End

Function Main()
    Tester( Test1 )
    Tester( Test2 )
End
```

**Lambdas** — anonymous in-place functions — use the `Lambda` keyword and **capture surrounding locals by copy**. Lambdas must appear inside an expression (e.g. as an argument):

```monkey2
Function Run( fn:Void() )
    fn()
End

Function Main()
    For Local i := 0 Until 10
        Run( Lambda()
            Print i        ' captures the current value of i
        End )
    Next
End
```

Because captures are by copy, the loop above prints `0, 1, 2, ... 9` — each lambda has its own snapshot of `i`. If you want by-reference capture, wrap the state in an object: a lambda inside a method also captures `Self`, so it can read and write the object's fields.

---

## 7. Arrays, Strings, Collections

### 7.1 Arrays

Arrays are 0-indexed, reference-typed, and can be multi-dimensional. Declaration alone does **not** allocate — you must `New` the array:

```monkey2
Local ints:Int[] = New Int[10]                       ' 10-element int array, all 0
Local flts := New Float[]( 1.0, 3, 5.1, 7, 9.2 )     ' value-initialized
Local map := New Cell[gridCols, gridRows]            ' 2-D array
```

You can iterate with `For Eachin`:

```monkey2
Local arr := New Int[]( 1, 3, 5, 7, 9 )
For Local i := Eachin arr
    Print i
Next
```

One-dimensional arrays have a `.Slice( from, to )` method (returning a copy of a subrange) and a `.Resize( newLength )` method (returning a resized copy — the original is not mutated). Multi-dimensional arrays don't support slicing or resizing. `arr.Length` returns the element count for 1-D arrays; multi-D arrays use `arr.Width` / `arr.Height` for 2-D, etc.

### 7.2 Strings

`String` is immutable UTF-16. Concatenation uses `+`, length is `.Length`, indexing yields the **character code as an `Int`**:

```monkey2
Local s := "Hello World"
Print s.Length          ' 11
Print s[0]              ' 72  (the integer code for 'H', not "H")
For Local chr := Eachin "Hello"
    Print chr           ' 72, 101, 108, 108, 111
Next
```

Useful methods include `.Slice(start, end)`, `.Find(needle)`, `.Replace(old, new)`, `.Split(separator)` (returns a `String[]`), `.ToUpper()`, `.ToLower()`, `.Trim()`. To convert numbers to strings, just concatenate or `Print` — implicit numeric→string conversion is built in. Multi-line string literals are supported by simply embedding newlines inside the quotation marks.

### 7.3 Collections — `std.collections`

The standard collection types are generic and feel familiar:

| Type           | Purpose                                                        |
|----------------|----------------------------------------------------------------|
| `Stack<T>`     | Resizable array — push/pop, indexed access, iteration          |
| `List<T>`      | Doubly-linked list — fast insertion/removal anywhere           |
| `Map<K,V>`     | Ordered key→value map (red-black tree under the hood)          |
| `Deque<T>`     | Double-ended queue                                             |

`Stack<T>` is the workhorse — most game examples use it to hold "all the active bullets" or "all the bunnies". A representative excerpt of its interface:

```monkey2
Class Stack<T> Implements IContainer<T>
    Method Push( value:T )
    Method Pop:T()
    Property Top:T()
    Property Length:Int()
    Method Get:T( index:Int )
    Method Set( index:Int, value:T )
    Method Clear()
    Method Remove:Bool( value:T )
    Method RemoveEach:Int( value:T )
    Method Contains:Bool( value:T )
    Method Sort( ascending:Int = True )
    Method Sort( compareFunc:Int(x:T, y:T) )
    Method Slice:Stack( index1:Int, index2:Int )
    Method All:Iterator()
End
```

You can also index a `Stack` directly with `[]` because of operator overloading — `bunnies[i]` and `bunnies.Get(i)` mean the same thing.

`List<T>` exposes an iterator with `.All()` that supports safe in-place removal (`.Erase()`) and re-traversal (`.Bump()`), which is exactly what the `monkeyroids` example uses for its bullet pool.

---

## 8. Error Handling

Exceptions follow the now-universal pattern: `Throw` an instance, `Try` a block of code, `Catch` it by type. Exceptions must derive from the built-in `Throwable` class.

```monkey2
#Import "<std>"
Using std..

Class FileMissingError Extends Throwable
    Field path:String
    Method New( path:String )
        Self.path = path
    End
End

Function LoadLevel( path:String )
    If Not FileSystem.FileExists( path )
        Throw New FileMissingError( path )
    End
    ' ... read the file
End

Function Main()
    Try
        LoadLevel( "level1.txt" )
    Catch err:FileMissingError
        Print "Missing level file: " + err.path
    Catch err:Throwable
        Print "Unknown failure: " + err   ' Throwable.ToString returns the message
    End
End
```

Multiple `Catch` clauses run in order; the first one whose declared type matches the thrown object's type handles it. Uncaught exceptions terminate the program. Exceptions are intentionally **not** the primary error-reporting mechanism for hot paths — they cost performance, and in games most "errors" are anticipated states better handled via return values or state flags.

---

## 9. The Preprocessor

Monkey 2's preprocessor is conditional-compilation only — there's no macro substitution. The directives are `#If`, `#ElseIf`, `#Else`, `#EndIf`, plus `#Rem … #End` for multi-line comments and `#Import` for module/asset inclusion.

A small set of predefined symbols controls per-platform builds:

| Symbol               | Type    | Meaning                                                                       |
|----------------------|---------|--------------------------------------------------------------------------------|
| `__TARGET__`         | String  | `"windows"`, `"macos"`, `"linux"`, `"android"`, `"ios"`, or `"emscripten"`      |
| `__CONFIG__`         | String  | `"debug"` or `"release"`                                                      |
| `__DESKTOP_TARGET__` | Bool    | True on Windows/macOS/Linux                                                   |
| `__MOBILE_TARGET__`  | Bool    | True on Android/iOS                                                           |
| `__WEB_TARGET__`     | Bool    | True on Emscripten                                                            |
| `__DEBUG__`          | Bool    | True for debug builds                                                         |
| `__RELEASE__`        | Bool    | True for release builds                                                       |

A common idiom for platform-specific bootstrap:

```monkey2
#If __MOBILE_TARGET__
    Layout = "letterbox"
    Const TextScale := 2.0
#Else
    Const TextScale := 1.0
#Endif

#If __DEBUG__
    Print "Bunny count: " + bunnies.Length
#Endif
```

Note that **comments** in Monkey 2 use a single quote `'` for line comments (BASIC tradition), and `#Rem … #End` for block comments. C-style `//` and `/* */` are not recognized.

---

## 10. Reflection (Optional)

Reflection is opt-in: `#Import "<reflection>"` and the `Typeof` operator become available, returning `TypeInfo` objects you can introspect at runtime:

```monkey2
#Import "<reflection>"

Class C
    Method Update( msg:String )
        Print "C.Update : msg=" + msg
    End
End

Function Main()
    Local c := New C
    Local type := Typeof( c )           ' from an expression
    Print type
    Local decl := type.GetDecl( "Update" )
    decl.Invoke( c, "Hello!" )          ' dynamic dispatch by name
End
```

There are two `Typeof` syntaxes — `Typeof( expression )` operates on a value, `Typeof< Int >` operates on a type. `TypeInfo.GetDecls()` returns all member declarations; each `DeclInfo` has `.Get`, `.Set`, and `.Invoke` methods that accept and return values as `Variant` (Monkey 2's boxed-any type). Reflection is genuinely useful for serialization, scripting, and editor tooling, but the compiler may strip type info during linking for performance — touch `Typeof<MyClass>` somewhere in `Main()` to keep it alive, or set `MX2_WHOLE_ARCHIVE=1` in `bin/env_*.txt` to disable stripping entirely.

---

## 11. The Mojo Framework

Mojo is a deliberately small 2D framework on top of SDL2 and OpenGL. It exposes four namespaces — `mojo.app` for windowing and the event loop, `mojo.graphics` for drawing, `mojo.input` for keyboard/mouse/touch, `mojo.audio` for sound. `Using mojo..` (note the double dot) pulls everything in at once.

The lifecycle is consistent for every Mojo app:

1. `New AppInstance` initializes the framework and the global `App` reference. There's exactly one `AppInstance` per process.
2. `New MyWindow` (or `New MyView`) creates at least one window. A window is itself a `View`, so it gets `OnRender`, `OnMouseEvent`, `OnKeyEvent`, etc. as overridable methods.
3. `App.Run()` enters the event loop. Internally Mojo pumps OS events, dispatches them to view callbacks, calls any `OnIdle` handlers, and (when you've called `App.RequestRender()`) invokes `OnRender` on the views that need redrawing.
4. `App.Terminate()` exits cleanly.

A `Canvas` is your handle to the backbuffer for a frame. You receive one as the argument to `OnRender`, you keep it only for the lifetime of that single call, and you don't manage its lifecycle. The Canvas API mirrors most 2D canvases you know — `DrawRect`, `DrawLine`, `DrawOval`, `DrawTriangle`, `DrawPoly`, `DrawText`, `DrawImage`, `DrawPoint` for drawing, and state-setters `Color`, `Alpha`, `BlendMode`, `Font`, `LineWidth`, `LineSmoothing`. There's also a transformation stack — `PushMatrix`, `Translate`, `Rotate`, `Scale`, `PopMatrix` — and a scissor/viewport rectangle for clipping.

**Drawing is queued, not immediate.** Mojo batches drawing operations to minimize GPU state changes; the queue flushes automatically when `OnRender` returns, or you can call `canvas.Flush()` manually (rare, mostly needed when you're drawing into an off-screen `Image`).

For input you can either *poll* via the global `Keyboard`, `Mouse`, and `Touch` objects, or *react* by overriding `OnKeyEvent` / `OnMouseEvent` / `OnTouchEvent`. Polling is simpler for game loops; events are better for menus and text entry. The two styles compose freely.

A complete minimal Mojo app demonstrating the canonical structure looks like this:

```monkey2
#Import "<std>"
#Import "<mojo>"

Using std..
Using mojo..

Class MyWindow Extends Window

    Method New()
        Super.New( "Demo", 640, 480 )
        ClearColor = Color.Black
    End

    Method OnRender( canvas:Canvas ) Override
        App.RequestRender()              ' ask for another frame
        canvas.Color = Color.White
        canvas.DrawText( "FPS: " + App.FPS, 10, 10 )
        canvas.DrawRect( Mouse.X-10, Mouse.Y-10, 20, 20 )
    End

End

Function Main()
    New AppInstance
    New MyWindow
    App.Run()
End
```

Two patterns to internalize from that snippet: the **first line** of `OnRender` is almost always `App.RequestRender()` for any continuously animated app — without it the window only redraws on demand (resize, expose, etc.); and the `ClearColor` property on `Window` sets the colour Mojo clears the framebuffer to before each frame, removing the need for a manual `canvas.Clear`.

A useful related feature is **virtual resolution / letterbox layout**. Override `OnMeasure` to return a fixed virtual resolution and set `Layout = "letterbox"`, and Mojo will scale your drawing operations to fit the actual window while preserving the aspect ratio (with black bars if necessary):

```monkey2
Const VirtualSize := New Vec2i( 320, 240 )

Method New()
    Super.New( "Retro", 640, 480, WindowFlags.Resizable )
    Layout = "letterbox"
End

Method OnMeasure:Vec2i() Override
    Return VirtualSize
End
```

There's also `"letterbox-int"` (integer scaling for pixel-art crispness) and `"fill"` (stretch to fit, distorting aspect ratio).

---

## 12. Asset Management

Assets are imported with `#Import` and accessed through the `asset::` URI prefix:

```monkey2
#Import "images/hero.png"
#Import "fonts/Roboto-Regular.ttf"
#Import "sounds/explosion.wav"

' Later:
Local heroImage := Image.Load( "asset::hero.png" )
Local titleFont := Font.Load( "asset::Roboto-Regular.ttf", 32 )
Local boom := Sound.Load( "asset::explosion.wav" )
```

You can import an **entire directory** by ending the path with `/`:

```monkey2
#Import "images/"            ' all files in images/, flat
#Import "audio/@/sfx/"       ' all files in audio/, but loadable under "asset::sfx/..."
```

The `@/path/` syntax lets you remap the runtime asset namespace independently of how files are organized on disk. This is useful when assets come from third-party packs but you want a uniform internal naming scheme.

At runtime, the asset:: URI resolves to a bundled, platform-appropriate location: an embedded resource in the executable on desktop, an APK asset on Android, an iOS bundle resource, an Emscripten preloaded virtual file. You don't have to think about it.

---

## 13. Walkthrough — Building "MonkeyBreaker"

Time to put the language to work. We'll build a small Breakout clone, layer by layer. Each step introduces one or two new language features at a time and ends with running code. The final project will exercise: a `Window` subclass, both `Class` and `Struct`, a generic `Stack<T>`, mouse + keyboard input, primitive drawing, simple physics, collision detection, state machine via `Select`, asset-free pure-shape rendering (so you can paste-and-run with zero external files), and game over/restart flow.

### 13.1 Project Layout

For a single-file project, just create `monkeybreaker.monkey2` anywhere. Larger projects typically use:

```
monkeybreaker/
├── monkeybreaker.monkey2     ' Main and Window class
├── src/
│   ├── ball.monkey2
│   ├── paddle.monkey2
│   └── brick.monkey2
└── assets/
    └── (none for this walkthrough)
```

For pedagogy we'll keep everything in one file so each step is a self-contained, runnable program.

### 13.2 Step 1 — A Window That Opens

```monkey2
Namespace monkeybreaker

#Import "<std>"
#Import "<mojo>"

Using std..
Using mojo..

Const VWIDTH := 480
Const VHEIGHT := 640

Class Game Extends Window

    Method New()
        Super.New( "MonkeyBreaker", VWIDTH, VHEIGHT )
        ClearColor = New Color( 0.05, 0.05, 0.1 )    ' near-black with a hint of blue
    End

    Method OnRender( canvas:Canvas ) Override
        App.RequestRender()
        canvas.Color = Color.White
        canvas.DrawText( "MonkeyBreaker — Step 1", VWIDTH/2, VHEIGHT/2, 0.5, 0.5 )
    End

End

Function Main()
    New AppInstance
    New Game
    App.Run()
End
```

What's worth noticing here: we're calling `Super.New(...)` with positional arguments to invoke `Window`'s 3-argument constructor (title, width, height). `ClearColor` is a `Property` on `Window` — we're using property assignment syntax. `DrawText( s, x, y, hAlign, vAlign )` takes alignment factors in 0..1 where `0.5, 0.5` means centered.

### 13.3 Step 2 — The Paddle

Now we add the player paddle. The paddle is a single object with state and behaviour, so a `Class` is the right fit (not a `Struct` — there's no reason for value semantics and the paddle benefits from `Virtual`/`Override` later if we want to extend).

```monkey2
Class Paddle

    Field x:Float, y:Float
    Field width:Float = 80
    Field height:Float = 12

    Method New( x:Float, y:Float )
        Self.x = x
        Self.y = y
    End

    Method Draw( canvas:Canvas )
        canvas.Color = New Color( 0.9, 0.9, 1.0 )
        canvas.DrawRect( x - width/2, y - height/2, width, height )
    End

End
```

And we wire it into `Game`:

```monkey2
Class Game Extends Window

    Field paddle:Paddle

    Method New()
        Super.New( "MonkeyBreaker", VWIDTH, VHEIGHT )
        ClearColor = New Color( 0.05, 0.05, 0.1 )
        paddle = New Paddle( VWIDTH/2, VHEIGHT - 40 )
    End

    Method OnRender( canvas:Canvas ) Override
        App.RequestRender()
        paddle.Draw( canvas )
    End

End
```

Run it — there's now a small white bar sitting near the bottom of the window.

### 13.4 Step 3 — Mouse + Keyboard Control

Mojo gives us two ways to read input. **Polling** (read the current state every frame from `Mouse.X`, `Keyboard.KeyDown(Key.Left)`, etc.) suits game loops. **Events** (override `OnMouseEvent`, `OnKeyEvent`) suit menus. We'll poll for movement.

```monkey2
Class Paddle

    Field x:Float, y:Float
    Field width:Float = 80
    Field height:Float = 12
    Field speed:Float = 8

    Method New( x:Float, y:Float )
        Self.x = x
        Self.y = y
    End

    Method Update()
        ' Keyboard: left/right arrows, or A/D
        If Keyboard.KeyDown( Key.Left )  Or Keyboard.KeyDown( Key.A )
            x -= speed
        End
        If Keyboard.KeyDown( Key.Right ) Or Keyboard.KeyDown( Key.D )
            x += speed
        End

        ' Mouse: if the user moves the mouse, snap to it
        If Mouse.X > 0 And Mouse.X < VWIDTH
            x = Mouse.X
        End

        ' Clamp inside the window
        x = Clamp( x, width/2, Float(VWIDTH) - width/2 )
    End

    Method Draw( canvas:Canvas )
        canvas.Color = New Color( 0.9, 0.9, 1.0 )
        canvas.DrawRect( x - width/2, y - height/2, width, height )
    End

End
```

And in `Game.OnRender`:

```monkey2
Method OnRender( canvas:Canvas ) Override
    App.RequestRender()
    paddle.Update()
    paddle.Draw( canvas )
End
```

`Clamp(value, min, max)` is from `std.math` — note that the third argument is explicitly cast with `Float(VWIDTH)` because mixing `Int` and `Float` in arithmetic with `Clamp` would otherwise force the loop body into integer math.

A design note: I'm intentionally running game logic from `OnRender`. This is the pragmatic choice in Mojo because there's no separate fixed-tick game loop — when you call `App.RequestRender()` in `OnRender`, you get called back as soon as Mojo can repaint. For deterministic physics you'd want to factor frame time into your velocity calculations (multiply by `Delta` or compute against `Millisecs()`); for a small Breakout, frame-rate-coupled movement is fine.

### 13.5 Step 4 — The Ball

The ball is also a class — it has position, velocity, a radius, and motion methods:

```monkey2
Class Ball

    Field x:Float, y:Float
    Field vx:Float, vy:Float
    Field radius:Float = 8

    Method New( x:Float, y:Float )
        Self.x = x
        Self.y = y
        Reset()
    End

    Method Reset()
        x = VWIDTH/2
        y = VHEIGHT/2
        ' Start moving downward at a random horizontal angle.
        vx = Rnd( -3, 3 )
        If Abs(vx) < 1 Then vx = vx < 0 ? -1 Else 1   ' avoid near-vertical starts
        vy = 4
    End

    Method Update()
        x += vx
        y += vy
        ' Bounce off walls (left, right, top)
        If x - radius < 0
            x = radius
            vx = -vx
        ElseIf x + radius > VWIDTH
            x = VWIDTH - radius
            vx = -vx
        End
        If y - radius < 0
            y = radius
            vy = -vy
        End
    End

    Method Draw( canvas:Canvas )
        canvas.Color = Color.Yellow
        canvas.DrawOval( x - radius, y - radius, radius*2, radius*2 )
    End

End
```

`Rnd(min, max)` is from `std.random` (transitively visible thanks to `Using std..`). `Color.Yellow` is one of many predefined `Color` constants in `mojo.graphics`. `DrawOval(x, y, w, h)` draws an axis-aligned ellipse inscribed in the given rectangle — for our purposes (`w = h`) that's a circle.

`Game` gets a field and wires it up:

```monkey2
Field paddle:Paddle
Field ball:Ball

' in Method New():
ball = New Ball( VWIDTH/2, VHEIGHT/2 )

' in Method OnRender:
paddle.Update()
ball.Update()
paddle.Draw( canvas )
ball.Draw( canvas )
```

Run it — a yellow ball bounces around the upper part of the screen, ignoring the paddle for now.

### 13.6 Step 5 — The Bricks

Bricks are interesting modelling-wise. Each brick has only a position, a color, and an "alive" flag — that's tiny, immutable-after-construction-shaped data. This is the **textbook case for a `Struct`**: many small instances, no inheritance, no polymorphism, low allocation overhead. Let's use a `Struct`:

```monkey2
Struct Brick
    Field x:Float, y:Float
    Field width:Float, height:Float
    Field color:Color
    Field alive:Bool

    Method New( x:Float, y:Float, w:Float, h:Float, color:Color )
        Self.x = x
        Self.y = y
        Self.width = w
        Self.height = h
        Self.color = color
        Self.alive = True
    End

    Method Draw( canvas:Canvas )
        If Not alive Return
        canvas.Color = color
        canvas.DrawRect( x, y, width-2, height-2 )    ' -2 = visible gap between bricks
    End
End
```

Bricks live in a `Stack<Brick>` — note that we're putting **value types** in a generic container; the stack stores them inline, no heap allocation per brick:

```monkey2
Class Game Extends Window

    Field paddle:Paddle
    Field ball:Ball
    Field bricks:Stack<Brick>

    Method New()
        Super.New( "MonkeyBreaker", VWIDTH, VHEIGHT )
        ClearColor = New Color( 0.05, 0.05, 0.1 )
        paddle = New Paddle( VWIDTH/2, VHEIGHT - 40 )
        ball = New Ball( VWIDTH/2, VHEIGHT/2 )
        bricks = New Stack<Brick>
        BuildLevel()
    End

    Method BuildLevel()
        Const COLS := 10
        Const ROWS := 6
        Const PADDING_X := 16.0
        Const PADDING_TOP := 60.0
        Const BRICK_W := (VWIDTH - PADDING_X*2) / COLS
        Const BRICK_H := 24.0
        Local rowColors := New Color[](
            New Color(1.0, 0.3, 0.3),
            New Color(1.0, 0.6, 0.2),
            New Color(1.0, 0.9, 0.2),
            New Color(0.3, 1.0, 0.4),
            New Color(0.3, 0.6, 1.0),
            New Color(0.7, 0.4, 1.0) )
        For Local r := 0 Until ROWS
            For Local c := 0 Until COLS
                Local bx := PADDING_X + c * BRICK_W
                Local by := PADDING_TOP + r * BRICK_H
                bricks.Push( New Brick( bx, by, BRICK_W, BRICK_H, rowColors[r] ) )
            Next
        Next
    End

End
```

A subtle but important point: `bricks.Push( New Brick(...) )` works even though `Brick` is a `Struct`. `New` on a struct allocates it on the stack (as a temporary), then `Push` copies it into the stack's internal storage. We never end up with a heap-allocated `Brick`.

Drawing the bricks in `OnRender`:

```monkey2
For Local i := 0 Until bricks.Length
    bricks[i].Draw( canvas )
Next
```

Why an index loop and not `For Local b := Eachin bricks`? Because `Brick` is a value type and `Eachin` would copy each brick on each iteration. For drawing-only that's harmless, but in the **next** step we'll need to *mutate* `alive`, and modifying a copy obtained from `Eachin` would silently no-op. Indexing returns a reference into the stack's storage, so mutation persists. This is the kind of distinction value-type-aware languages force you to think about.

### 13.7 Step 6 — Collision Detection

Three collision checks: ball vs paddle, ball vs brick, ball vs bottom-of-screen (which costs a life).

We'll use **axis-aligned bounding-box vs circle** for ball/rectangle tests. The classic technique is to find the closest point on the rectangle to the circle centre, then check whether the distance from the circle centre to that point is less than the circle's radius:

```monkey2
Function CircleHitsRect:Bool( cx:Float, cy:Float, cr:Float, rx:Float, ry:Float, rw:Float, rh:Float )
    Local closestX := Clamp( cx, rx, rx + rw )
    Local closestY := Clamp( cy, ry, ry + rh )
    Local dx := cx - closestX
    Local dy := cy - closestY
    Return (dx*dx + dy*dy) <= (cr*cr)
End
```

Wiring it in — we'll add a `CheckCollisions` method to `Game`:

```monkey2
Method CheckCollisions()
    ' --- Ball vs paddle
    If CircleHitsRect( ball.x, ball.y, ball.radius,
                       paddle.x - paddle.width/2,
                       paddle.y - paddle.height/2,
                       paddle.width, paddle.height )
        ' Bounce up, plus add some horizontal "english" based on where it hit.
        Local hitOffset := (ball.x - paddle.x) / (paddle.width/2)
        ball.vy = -Abs( ball.vy )
        ball.vx = hitOffset * 5
    End

    ' --- Ball vs bricks (indexed loop so we can mutate alive in place)
    For Local i := 0 Until bricks.Length
        If Not bricks[i].alive Continue
        Local b := bricks[i]                ' copy out, but only for reading
        If CircleHitsRect( ball.x, ball.y, ball.radius, b.x, b.y, b.width, b.height )
            bricks[i].alive = False         ' mutate the storage element
            ' Decide whether this was a vertical or horizontal hit, by looking
            ' at how the ball's centre relates to the brick's centre.
            Local bcx := b.x + b.width/2
            Local bcy := b.y + b.height/2
            Local dx := ball.x - bcx
            Local dy := ball.y - bcy
            If Abs(dx) * b.height > Abs(dy) * b.width
                ball.vx = -ball.vx          ' came in from the side
            Else
                ball.vy = -ball.vy          ' came in from top/bottom
            End
            score += 10
            Exit                            ' one brick per frame to avoid double-hits
        End
    Next

    ' --- Ball lost off the bottom
    If ball.y - ball.radius > VHEIGHT
        lives -= 1
        If lives > 0 Then ball.Reset() Else state = GameState.Over
    End
End
```

There's a fair amount packed into that, so let's annotate the design choices. The ball/paddle bounce includes an *English-style* horizontal kick proportional to where the ball hit the paddle (centre = no kick, edges = strong kick). That single line turns a boring straight-line Breakout into a game where the player has actual aiming control, and it's the kind of small touch that exists in every commercial Breakout. The `Exit` after handling a brick collision prevents one ball from clearing several bricks in a single frame, which would otherwise happen when the ball is moving fast or hits a corner.

The condition `Abs(dx) * b.height > Abs(dy) * b.width` is a cheap way to decide whether the impact axis was horizontal or vertical without invoking the actual brick-edge normal — it compares the ratio of `dx`/`dy` against the brick's aspect ratio. For square-ish bricks it works well; for very thin bricks you'd want a proper SAT (separating axis theorem) implementation.

### 13.8 Step 7 — Game States

Real games have screens — title, playing, paused, won, lost. The clean way is a finite state machine driven by `Select`/`Case`. Enums make the state values self-documenting:

```monkey2
Enum GameState
    Title
    Playing
    Won
    Over
End

Class Game Extends Window
    Field state:GameState = GameState.Title
    Field score:Int
    Field lives:Int = 3
    ' ... paddle, ball, bricks as before
End
```

Update/draw both branch on the state:

```monkey2
Method OnRender( canvas:Canvas ) Override
    App.RequestRender()

    ' --- Update phase
    Select state
        Case GameState.Title
            If Keyboard.KeyHit( Key.Space ) Then StartGame()
        Case GameState.Playing
            paddle.Update()
            ball.Update()
            CheckCollisions()
            If AllBricksDestroyed() Then state = GameState.Won
        Case GameState.Won, GameState.Over
            If Keyboard.KeyHit( Key.Space ) Then StartGame()
    End

    ' --- Render phase
    paddle.Draw( canvas )
    ball.Draw( canvas )
    For Local i := 0 Until bricks.Length
        bricks[i].Draw( canvas )
    Next
    DrawHUD( canvas )

    Select state
        Case GameState.Title
            DrawCenteredText( canvas, "MONKEYBREAKER",       VHEIGHT/2 - 40, 1.4 )
            DrawCenteredText( canvas, "Press SPACE to play", VHEIGHT/2 + 20, 1.0 )
        Case GameState.Won
            DrawCenteredText( canvas, "YOU WIN!",                VHEIGHT/2 - 20, 1.6 )
            DrawCenteredText( canvas, "Press SPACE to restart",  VHEIGHT/2 + 30, 1.0 )
        Case GameState.Over
            DrawCenteredText( canvas, "GAME OVER",               VHEIGHT/2 - 20, 1.6 )
            DrawCenteredText( canvas, "Press SPACE to restart",  VHEIGHT/2 + 30, 1.0 )
    End
End
```

`Keyboard.KeyHit(key)` is true only on the *frame* the key was pressed (i.e. it returns `True` once per press, unlike `KeyDown` which is true for the duration). This is exactly what menu navigation wants.

The helper methods are straightforward:

```monkey2
Method StartGame()
    score = 0
    lives = 3
    BuildLevel()
    paddle = New Paddle( VWIDTH/2, VHEIGHT - 40 )
    ball.Reset()
    state = GameState.Playing
End

Method AllBricksDestroyed:Bool()
    For Local i := 0 Until bricks.Length
        If bricks[i].alive Return False
    Next
    Return True
End

Method DrawHUD( canvas:Canvas )
    canvas.Color = Color.White
    canvas.DrawText( "Score: " + score, 10, 10 )
    canvas.DrawText( "Lives: " + lives, VWIDTH - 10, 10, 1, 0 )    ' right-aligned
End

Method DrawCenteredText( canvas:Canvas, text:String, y:Float, scale:Float )
    canvas.Color = Color.White
    canvas.PushMatrix()
    canvas.Translate( VWIDTH/2, y )
    canvas.Scale( scale, scale )
    canvas.DrawText( text, 0, 0, 0.5, 0.5 )
    canvas.PopMatrix()
End
```

`DrawCenteredText` shows the **transformation stack**: push the current matrix, translate to the target position, scale, draw at the origin (the matrix already moved it), then pop to restore. This is identical in spirit to OpenGL fixed-pipeline transforms, and Mojo provides exactly that minimum.

### 13.9 Step 8 — Full Source Listing

Here's the complete, runnable game as one file. Drop it into Ted2go (or save as `monkeybreaker.monkey2` and `mx2cc makeapp -run monkeybreaker.monkey2`) and it just runs — no external assets required.

```monkey2
Namespace monkeybreaker

#Import "<std>"
#Import "<mojo>"

Using std..
Using mojo..

Const VWIDTH := 480
Const VHEIGHT := 640

Enum GameState
    Title
    Playing
    Won
    Over
End

' ----------------------------------------------------------------------
' Paddle — reference type. Lives long, has logic, no value semantics needed.

Class Paddle

    Field x:Float, y:Float
    Field width:Float = 80
    Field height:Float = 12
    Field speed:Float = 8

    Method New( x:Float, y:Float )
        Self.x = x
        Self.y = y
    End

    Method Update()
        If Keyboard.KeyDown( Key.Left )  Or Keyboard.KeyDown( Key.A )
            x -= speed
        End
        If Keyboard.KeyDown( Key.Right ) Or Keyboard.KeyDown( Key.D )
            x += speed
        End
        If Mouse.X > 0 And Mouse.X < VWIDTH
            x = Mouse.X
        End
        x = Clamp( x, width/2, Float(VWIDTH) - width/2 )
    End

    Method Draw( canvas:Canvas )
        canvas.Color = New Color( 0.9, 0.9, 1.0 )
        canvas.DrawRect( x - width/2, y - height/2, width, height )
    End

End

' ----------------------------------------------------------------------
' Ball — reference type.

Class Ball

    Field x:Float, y:Float
    Field vx:Float, vy:Float
    Field radius:Float = 8

    Method New( x:Float, y:Float )
        Self.x = x
        Self.y = y
        Reset()
    End

    Method Reset()
        x = VWIDTH/2
        y = VHEIGHT/2
        vx = Rnd( -3, 3 )
        If Abs(vx) < 1 Then vx = vx < 0 ? -1 Else 1
        vy = 4
    End

    Method Update()
        x += vx
        y += vy
        If x - radius < 0
            x = radius
            vx = -vx
        ElseIf x + radius > VWIDTH
            x = VWIDTH - radius
            vx = -vx
        End
        If y - radius < 0
            y = radius
            vy = -vy
        End
    End

    Method Draw( canvas:Canvas )
        canvas.Color = Color.Yellow
        canvas.DrawOval( x - radius, y - radius, radius*2, radius*2 )
    End

End

' ----------------------------------------------------------------------
' Brick — value type (Struct). Many, small, no inheritance, no GC pressure.

Struct Brick
    Field x:Float, y:Float
    Field width:Float, height:Float
    Field color:Color
    Field alive:Bool

    Method New( x:Float, y:Float, w:Float, h:Float, color:Color )
        Self.x = x
        Self.y = y
        Self.width = w
        Self.height = h
        Self.color = color
        Self.alive = True
    End

    Method Draw( canvas:Canvas )
        If Not alive Return
        canvas.Color = color
        canvas.DrawRect( x, y, width-2, height-2 )
    End
End

' ----------------------------------------------------------------------
' Free function: circle vs axis-aligned-rectangle hit test.

Function CircleHitsRect:Bool( cx:Float, cy:Float, cr:Float,
                              rx:Float, ry:Float, rw:Float, rh:Float )
    Local closestX := Clamp( cx, rx, rx + rw )
    Local closestY := Clamp( cy, ry, ry + rh )
    Local dx := cx - closestX
    Local dy := cy - closestY
    Return (dx*dx + dy*dy) <= (cr*cr)
End

' ----------------------------------------------------------------------
' Game — the Window subclass that owns everything.

Class Game Extends Window

    Field state:GameState = GameState.Title
    Field score:Int
    Field lives:Int = 3

    Field paddle:Paddle
    Field ball:Ball
    Field bricks:Stack<Brick>

    Method New()
        Super.New( "MonkeyBreaker", VWIDTH, VHEIGHT )
        ClearColor = New Color( 0.05, 0.05, 0.1 )
        paddle = New Paddle( VWIDTH/2, VHEIGHT - 40 )
        ball = New Ball( VWIDTH/2, VHEIGHT/2 )
        bricks = New Stack<Brick>
        BuildLevel()
    End

    Method BuildLevel()
        bricks.Clear()
        Const COLS := 10
        Const ROWS := 6
        Const PADDING_X := 16.0
        Const PADDING_TOP := 60.0
        Local brickW := (Float(VWIDTH) - PADDING_X*2) / COLS
        Const BRICK_H := 24.0
        Local rowColors := New Color[](
            New Color(1.0, 0.3, 0.3),
            New Color(1.0, 0.6, 0.2),
            New Color(1.0, 0.9, 0.2),
            New Color(0.3, 1.0, 0.4),
            New Color(0.3, 0.6, 1.0),
            New Color(0.7, 0.4, 1.0) )
        For Local r := 0 Until ROWS
            For Local c := 0 Until COLS
                Local bx := PADDING_X + c * brickW
                Local by := PADDING_TOP + r * BRICK_H
                bricks.Push( New Brick( bx, by, brickW, BRICK_H, rowColors[r] ) )
            Next
        Next
    End

    Method StartGame()
        score = 0
        lives = 3
        BuildLevel()
        ball.Reset()
        state = GameState.Playing
    End

    Method AllBricksDestroyed:Bool()
        For Local i := 0 Until bricks.Length
            If bricks[i].alive Return False
        Next
        Return True
    End

    Method CheckCollisions()
        ' Ball vs paddle
        If CircleHitsRect( ball.x, ball.y, ball.radius,
                           paddle.x - paddle.width/2,
                           paddle.y - paddle.height/2,
                           paddle.width, paddle.height )
            Local hitOffset := (ball.x - paddle.x) / (paddle.width/2)
            ball.vy = -Abs( ball.vy )
            ball.vx = hitOffset * 5
        End

        ' Ball vs bricks
        For Local i := 0 Until bricks.Length
            If Not bricks[i].alive Continue
            Local b := bricks[i]
            If CircleHitsRect( ball.x, ball.y, ball.radius, b.x, b.y, b.width, b.height )
                bricks[i].alive = False
                Local bcx := b.x + b.width/2
                Local bcy := b.y + b.height/2
                Local dx := ball.x - bcx
                Local dy := ball.y - bcy
                If Abs(dx) * b.height > Abs(dy) * b.width
                    ball.vx = -ball.vx
                Else
                    ball.vy = -ball.vy
                End
                score += 10
                Exit
            End
        Next

        ' Ball off bottom
        If ball.y - ball.radius > VHEIGHT
            lives -= 1
            If lives > 0 Then ball.Reset() Else state = GameState.Over
        End
    End

    Method DrawHUD( canvas:Canvas )
        canvas.Color = Color.White
        canvas.DrawText( "Score: " + score, 10, 10 )
        canvas.DrawText( "Lives: " + lives, VWIDTH - 10, 10, 1, 0 )
    End

    Method DrawCenteredText( canvas:Canvas, text:String, y:Float, scale:Float )
        canvas.Color = Color.White
        canvas.PushMatrix()
        canvas.Translate( VWIDTH/2, y )
        canvas.Scale( scale, scale )
        canvas.DrawText( text, 0, 0, 0.5, 0.5 )
        canvas.PopMatrix()
    End

    Method OnRender( canvas:Canvas ) Override
        App.RequestRender()

        ' --- Update
        Select state
            Case GameState.Title
                If Keyboard.KeyHit( Key.Space ) Then StartGame()
            Case GameState.Playing
                paddle.Update()
                ball.Update()
                CheckCollisions()
                If AllBricksDestroyed() Then state = GameState.Won
            Case GameState.Won, GameState.Over
                If Keyboard.KeyHit( Key.Space ) Then StartGame()
        End

        ' --- Draw
        paddle.Draw( canvas )
        ball.Draw( canvas )
        For Local i := 0 Until bricks.Length
            bricks[i].Draw( canvas )
        Next
        DrawHUD( canvas )

        Select state
            Case GameState.Title
                DrawCenteredText( canvas, "MONKEYBREAKER",       VHEIGHT/2 - 40, 1.4 )
                DrawCenteredText( canvas, "Press SPACE to play", VHEIGHT/2 + 20, 1.0 )
            Case GameState.Won
                DrawCenteredText( canvas, "YOU WIN!",               VHEIGHT/2 - 20, 1.6 )
                DrawCenteredText( canvas, "Press SPACE to restart", VHEIGHT/2 + 30, 1.0 )
            Case GameState.Over
                DrawCenteredText( canvas, "GAME OVER",              VHEIGHT/2 - 20, 1.6 )
                DrawCenteredText( canvas, "Press SPACE to restart", VHEIGHT/2 + 30, 1.0 )
        End
    End

End

Function Main()
    New AppInstance
    New Game
    App.Run()
End
```

That single file exercises classes, structs, generics (`Stack<Brick>`), enums, properties (via `ClearColor`), method overriding (`OnRender`), free functions, polling input (`Keyboard`, `Mouse`), drawing primitives, transformation stack, the canvas color/font state, the rendering event loop, and a small finite state machine — most of what you need to know to ship a 2D game in Monkey 2.

---

## 14. Where to Go Next

For deeper exploration, three concrete resources matter most. **The `bananas/` directory** in the Monkey 2 source tree is the single best reference for idiomatic code — `bunnymark` for performance patterns, `monkeyroids` for full-arcade-game structure, `gridshooter` for the actor/component pattern with multiple source files, `life` for clean class design with properties, `shoot-out` for sprite systems and collision. **The in-tree language reference** under `modules/monkey/newdocs/language/` is the source-of-truth for syntax (this guide is derived from it). **The Mojo3D module** opens up the entire 3D side that wasn't covered here — meshes, PBR materials, scenes, cameras, Bullet physics integration — and uses the same language surface you've already learned.

A few practical extensions to MonkeyBreaker that would be worth trying next as exercises: adding **audio** (use `Sound.Load("asset::bounce.wav")` and `sound.Play()` on each paddle hit — see `bananas/audiotest`), introducing **frame-rate-independent motion** by multiplying velocity by `(now - lastFrame) / targetFrameTime` so the game plays the same on a 144 Hz display as on 60 Hz, layering on **particle effects** for brick explosions (a `Stack<Particle>` where each particle is a `Struct` with position/velocity/life, drawn as small alpha-blended quads), and porting the game to **Emscripten** with `mx2cc makeapp -target=emscripten` to get a browser-playable build with literally zero code changes.

---

A. How does Mojo's rendering compare to using OpenGL directly — what does `Canvas` actually do under the hood, and when would I drop down to `gles20`?

B. What's the recommended pattern for frame-rate-independent timing in Monkey 2 (the `Delta` class in monkeyroids is a stub) — should I be using `App.FPS`, `Millisecs()`, or something else?

C. Can you show how to extend MonkeyBreaker with audio: loading WAV/OGG files, the `Sound`/`Channel` API, and what the difference is between `Sound.Play()` and `Audio.PlayMusic()`?

D. How does generic constraint syntax (`Where T Implements IFoo`) work in practice — could you walk through writing a custom generic collection that supports `For Eachin`?

E. What does multi-file project structure look like in Monkey 2 — specifically how `#Import "src/player.monkey2"` interacts with `Namespace` declarations across files, and what the conventions are around one-class-per-file?
