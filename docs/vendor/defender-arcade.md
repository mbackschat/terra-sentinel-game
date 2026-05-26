# Williams Defender (1980) — Arcade Reference

Research notes on the original Williams *Defender* arcade game, focused on three aspects of the visual and audio design: the heads-up display, the laser visual, and the game-start sounds. This document captures arcade behaviour only — it makes no assumptions about any implementation, port, or related sample.

Primary sources:

- Sam Dicker's Defender sound ROM source `VSNDRM1.SRC` (Oct 1980, Williams Electronics) — authoritative for every sound effect via cycle-exact synthesis code.
- Sean Riddle's Williams sound archive ([seanriddle.com/willy2.html](https://seanriddle.com/willy2.html)) — actual WAV captures from a working cabinet.
- The arcade manual *Defender — 1980 — Williams, Inc.*.
- Wikipedia and arcade-museum entries for cross-referencing.
- Arcade screenshots and MAME captures (visual reference).

---

## 1. The status area above the playfield

The arcade displays the playfield bounded by a thin **dark-purple frame**. The full screen is 292 × 240 (Defender's native resolution); the playfield band sits roughly y=24 through y=232, with status content above it. A short horizontal dark-purple line typically runs along the bottom of the status strip, separating it visually from the playfield.

### 1.1 Left side (left of the scanner)

Top-to-bottom, smallest-to-largest:

1. **Lives icons** — small ship sprites stacked horizontally. Maximum displayed is the actual life count (the original game caps the visual at some N to prevent the row growing past the score area; sources differ on whether the cap is 5, 6, or unlimited within the column).
2. **Score** — yellow digits, large font (~2× the rest of the HUD). No leading zeros. Updates per-kill.
3. **Smart bomb count** — small chevron / diamond glyphs, one per bomb remaining. Originally rendered to the right of the score on the same baseline; alternately stacked depending on screenshot.

### 1.2 Centre — the long-range scanner

A thumbnail of the entire planet, roughly **1/3 of screen width** — proportionally ~98 × 30 in the native resolution. Visible features:

- Black interior, dark-purple outline rectangle.
- **Mountain outline** rendered as a single-pixel curve along the bottom.
- **Coloured dots / blips** for each on-planet actor (humanoids magenta, landers green, mutants dark-green, bombers pink, pods light-pink, swarmers orange, baiters cyan, player white).
- **White view-indicator** showing which slice of the scanner content is the actual visible playfield. The shape is **not a closed rectangle** — it's a pair of "rotated `[` and `]`" brackets: a top horizontal line with short downward stubs at its ends, mirrored by a bottom horizontal line with short upward stubs. The vertical sides are **open**. Visually it frames the visible band like two opposing corner-bracket pairs.

The scanner content scrolls under a fixed view-indicator as the player traverses the planet; the indicator marks a constant slice of the scanner that always corresponds to the currently-rendered playfield band.

### 1.3 Right side

In **single-player mode** the right side typically shows the high score: an `HI` label followed by the top score in yellow digits.

In **two-player alternating mode** the right side shows the second player's lives + score + smart-bomb count mirrored from the left, and the centre/top alternates a "1UP / 2UP" indicator above whichever player is currently active.

The exact layout varies between Defender revisions (early 1980 production vs later) and is not fully consistent across screenshots. The most reliable answer from the arcade manual: right side shows the **second player's status** in two-player mode and the **high score** in single-player mode.

### 1.4 Colour palette (HUD)

| Element | Hex (approx) | Notes |
|---|---|---|
| Playfield frame / separator | `#3818A0` to `#5028C8` (dark blue-purple) | Distinct from cyan; varies by CRT calibration. |
| Score digits | `#FFFF00` (yellow) | Large font (~2× HUD body). |
| Lives icon | sprite-coloured (cyan ship) | Smaller than playfield ship sprite. |
| Scanner outline | dark purple, 1 px | Matches playfield frame. |
| Scanner view indicator | `#FFFFFF` (white), 1 px outline | Open brackets framing the visible band. |
| Scanner mountain trace | `#FF8800` (amber/brown) | Single-pixel curve along the bottom. |

---

## 2. The laser shot visual

The arcade laser is **not a thin straight line.**

### 2.1 Reference behaviour

From frame-by-frame inspection of Defender gameplay captures:

- **Colour:** bright saturated yellow (`#FFFF00` ish), no gradient.
- **Shape:** a *multi-segment* beam — a few bright dashes separated by thin gaps along the firing direction. Visually reads as a "stretched pulse" rather than a continuous bar.
- **Motion:** the entire beam translates horizontally at very high speed (~16 px/tick in game-space). The leading-edge dash is slightly longer and brighter than the trailing dashes.
- **Multiple shots:** several lasers can occupy the screen simultaneously — the player can fire while a previous shot is still in flight. Each shot is its own multi-dash pulse.
- **Lifetime:** a single shot crosses the entire visible width in roughly 8–12 frames.

The **dashed appearance is a deliberate Williams visual style** (also visible in their later titles — Stargate, Joust). On CRTs it took advantage of phosphor persistence: the dashes blended into a streaking blur at speed, which read as a more dramatic laser than a solid line.

### 2.2 Reproducing the look

The pattern reproduces well with three small choices when drawing a laser:

1. Split the leading-edge → trailing-edge span into **3–5 segments** with a small gap between them (~6 px at native resolution).
2. Make the leading dash **~2× longer and ~1.3× brighter** than the trailing dashes.
3. Render each dash as a filled rectangle (no per-pixel gradient); keep the per-tick translate.

Collision can stay as a single horizontal strip spanning the full beam — the dashes are a render-only effect.

---

## 3. Game-start sounds and background ambience

Defender's sound design is the work of Sam Dicker (Williams Electronics). The cabinet runs a Motorola 6808 sound CPU at 894 kHz driving an 8-bit DAC; there is **no PCM playback** — every sound is synthesised live by one of nine engines: GWAVE (sample-loop), VARI (variable-duty square), NOISE (LFSR), FNOISE (filtered-noise), RADIO (LUT replay), HYPER (phase-modulation), SCREAM (additive), ORGAN (self-modifying-code), plus background dispatch. The dispatch table holds 31 live command codes total.

**Talking ROM:** Defender's main sound ROM probes for a "talking ROM" trampoline at `$EFFD` and `$EFFA` (lines 930–933 of `VSNDRM1.SRC`). When present, the talking ROM provides speech samples; when absent, the game falls back silently. Production cabinets had the talking ROM by default; it's what plays the iconic spoken phrases. The exact phrases at game-start vary by ROM revision — the most-cited line is **"The humanoids must be protected"** at the wave-start, with **"DEFENDER"** spoken at attract-mode transitions.

### 3.1 Sounds Defender plays at game-start

In order of occurrence when a coin is dropped and Start is pressed:

| # | Event | Source ROM symbol | Engine | Approximate effect |
|---|---|---|---|---|
| 1 | Coin insert | n/a | (n/a) | Discrete coin-mech "thunk" — hardware, not software. |
| 2 | Game-start swell | `STDV` (cmd `$02`, "Start Distorto") | GWAVE | 1.5 s rising-then-falling chord swell on a 72-step sine (`GS72`), heavily pre-decayed. Iconic Defender intro. |
| 3 | Speech (if talking ROM present) | external | Talking ROM trampoline | "DEFENDER" or wave-relevant phrase. |
| 4 | Wave-1 fanfare | `ORGANT` cmd `$1B` + tune 2 (Taccata) | ORGAN | 34-note arpeggio sequence (A3/G2/A3/E2/F2/CS2/D2/A2/G1/A2/E1/F1/CS1/D1/CS1/E1/G1/BF2/CS2/E2/G3/BF3/CS3/E4/G4/BF4/CS4/D1/BF2/A2/G1/F1/CS1/D1). About 2–3 s of melodic ascent. |
| 5 | Ship materialise | `APPEAR` (cmd `$15`) | LITEN (LFSR noise) | Falling 16-bit-LFSR sweep, ~0.4 s. Plays as each player ship spawns at the start of a life. |
| 6 | Continuous backgrounds | `BG1` (cmd `$0F`) and `BG2` family (cmd `$10/$12/$13`) | FNOISE / GWAVE | Low pulsing heartbeat (`BG1`) under all gameplay, plus a turbine spool-up (`BG2`) layered during certain wave moments. |

### 3.2 Two heartbeats — one-shot vs continuous

Defender has **two distinct heartbeat-like sounds** that are easy to confuse:

| Sound | ROM cmd | Engine | Character | When it plays |
|---|---|---|---|---|
| **HBDV** ("Heart-Beat Distorto") | `$01` | GWAVE (8 echoes × 22-step pattern on hard-square `GSQ22`) | Loud, melodic, echoey — a "ba-DUM ba-DUM ba-DUM" cadence that lasts ~1.2 s and then ends. A *cue*. | **One-shot at game start** (and certain other dramatic moments). |
| **BG1** | `$0F` | FNOISE (filtered-noise slope walker) | Low rumbling pulse, no melody, no echo — a continuous "throbbing engine room" texture. Subliminal — sits under everything. | **Continuous background** during gameplay. Persists by re-entering every IRQ tail (lines 954–962 of `VSNDRM1.SRC`); only silenced by `BGEND` (cmd `$13`) at game-over or dialog start. |

`BG2` (cmd `$10`, GWAVE turbine-V) is a third layer — a turbine spool-up whose pitch advances per wave via `BG2INC`. Optional polish; not central to the iconic Defender feel.

### 3.3 The standard sound effects

| Likely role | ROM symbol | Engine | Notes |
|---|---|---|---|
| Laser fire | `CANNON` (cmd `$17`) | FNOISE | Distorted FNOISE with 1000-sample-count target reseed and full-range `FMAX`. |
| Player / enemy explosion | `SCREAM` (cmd `$1A`) | SCREAM | 4-voice additive frequency drop. Also used for the planet-destroyed cue. |
| Bonus / Smart Bomb | `BONV` / `BON2` (cmd `$12`) | — | Bonus #2 — descending tone series, retrigger-friendly. |
| Free-man / +500 humanoid rescue | `XBV` (cmd `$04`) or free-man variant | — | Awarded on every 10,000-point band crossing. |
