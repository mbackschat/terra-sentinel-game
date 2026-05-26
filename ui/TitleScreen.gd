class_name TitleScreen
extends Control

# Port of titlepage.html, with attract-mode cycling for the high-score table.
#
# Original Williams Defender (1980) / Stargate (1981) arcade cabinets cycled the
# title attract mode through: title info → HIGH SCORE TABLE → demo gameplay →
# repeat, every few seconds. The Monkey 2 sample dropped the attract mode (it's
# just a static HTML page), but cycling between INFO and HIGH_SCORES gives us
# room for both without overlapping content on a 960×540 viewport.
#
# Input is handled by `Main` (matching the source's stargate.monkey2:223-234
# top-level OnUpdate check), not here — keeps the state machine in one place
# and is easier to drive from playtests.

enum Phase { INFO, HIGH_SCORES }

const PHASE_DURATION_SEC: float = 5.0

# Minimal "wordmark only" content shown while the attract-mode demo plays under
# the title overlay. Skips the controls table + intro text so the gameplay
# behind the 30%-opacity overlay stays readable.
const DEMO_OVERLAY_BBCODE: String = "[center][font_size=56][color=#ffff00]T[/color][color=#ff8800]E[/color][color=#ffff00]R[/color][color=#ff8800]R[/color][color=#ffff00]A[/color] [color=#ff8800]S[/color][color=#ffff00]E[/color][color=#ff8800]N[/color][color=#ffff00]T[/color][color=#ff8800]I[/color][color=#ffff00]N[/color][color=#ff8800]E[/color][color=#ffff00]L[/color][/font_size][/center]


[center][color=#ffff00][font_size=24]Press [code]Space[/code] to start[/font_size][/color][/center]"

const INFO_BBCODE: String = "[center][font_size=56][color=#ffff00]T[/color][color=#ff8800]E[/color][color=#ffff00]R[/color][color=#ff8800]R[/color][color=#ffff00]A[/color] [color=#ff8800]S[/color][color=#ffff00]E[/color][color=#ff8800]N[/color][color=#ffff00]T[/color][color=#ff8800]I[/color][color=#ffff00]N[/color][color=#ff8800]E[/color][color=#ffff00]L[/color][/font_size][/center]
[center][color=#00ccff]Protect the humanoids from abduction by landers.
If all are lost, you face the peril of [color=#ff0000]SPACE![/color][/color][/center]

[center][color=#00ff00][font_size=22]CONTROLS[/font_size][/color][/center]
[center][color=#00ccff][table=2]
[cell][right][code]A[/code][/right][/cell][cell]  Move Up[/cell]
[cell][right][code]Z[/code][/right][/cell][cell]  Move Down[/cell]
[cell][right][code]Alt[/code] / [code]Shift[/code] / [code]X[/code][/right][/cell][cell]  Reverse[/cell]
[cell][right][code].[/code][/right][/cell][cell]  Thrust[/cell]
[cell][right][code]/[/code][/right][/cell][cell]  Fire[/cell]
[cell][right][code]H[/code][/right][/cell][cell]  Hyperspace[/cell]
[cell][right][code]S[/code][/right][/cell][cell]  Smart Bomb[/cell]
[cell][right][code]P[/code][/right][/cell][cell]  Pause[/cell]
[cell][right][code]Q[/code][/right][/cell][cell]  Quit to title (while paused)[/cell]
[cell][right][code]F[/code][/right][/cell][cell]  Fullscreen[/cell]
[/table][/color][/center]
[center][color=#ffff00][font_size=22]Press [code]Space[/code] to start[/font_size][/color][/center]"

@onready var content: RichTextLabel = $Content

var phase: int = Phase.INFO
var _phase_timer: float = PHASE_DURATION_SEC
# Set true by Main while DEMO is active. Switches _render_current_phase to the
# minimal wordmark-only content and suppresses INFO ↔ HIGH_SCORES cycling.
var demo_overlay: bool = false


func _ready() -> void:
	_render_current_phase()


func _process(delta: float) -> void:
	if not visible:
		return
	# During demo overlay the content is fixed (wordmark) — don't cycle.
	if demo_overlay:
		return
	# Don't cycle if there are no high scores to show — just stay on INFO.
	if HighScores.scores.is_empty():
		return
	_phase_timer -= delta
	if _phase_timer <= 0.0:
		phase = Phase.HIGH_SCORES if phase == Phase.INFO else Phase.INFO
		_phase_timer = PHASE_DURATION_SEC
		_render_current_phase()


# Called externally each time we enter the title (after game-over). Resets to the
# INFO phase so the user sees the title first, with the cycle picking up after.
func refresh_high_scores() -> void:
	phase = Phase.INFO
	_phase_timer = PHASE_DURATION_SEC
	_render_current_phase()


func _render_current_phase() -> void:
	if content == null:
		return
	if demo_overlay:
		content.text = DEMO_OVERLAY_BBCODE
	elif phase == Phase.HIGH_SCORES and not HighScores.scores.is_empty():
		content.text = _build_high_scores_bbcode()
	else:
		content.text = INFO_BBCODE


func _build_high_scores_bbcode() -> String:
	var lines: PackedStringArray = [
		"[center][font_size=56][color=#ffff00]T[/color][color=#ff8800]E[/color][color=#ffff00]R[/color][color=#ff8800]R[/color][color=#ffff00]A[/color] [color=#ff8800]S[/color][color=#ffff00]E[/color][color=#ff8800]N[/color][color=#ffff00]T[/color][color=#ff8800]I[/color][color=#ffff00]N[/color][color=#ff8800]E[/color][color=#ffff00]L[/color][/font_size][/center]",
		"",
		"",
		"[center][color=#00ff00][font_size=32]HIGH SCORES[/font_size][/color][/center]",
		"",
	]
	for i in HighScores.scores.size():
		lines.append("[center][color=#ffff00][font_size=24]%d.       %d[/font_size][/color][/center]" % [i + 1, HighScores.scores[i]])
	lines.append("")
	lines.append("")
	lines.append("")
	lines.append("[center][color=#ffff00][font_size=24]Press [code]Space[/code] to start[/font_size][/color][/center]")
	return "\n".join(lines)
