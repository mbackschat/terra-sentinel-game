class_name DialogOverlay
extends Control

# Port of the dialog-fade behavior from stargate.monkey2:236-244.
# Source: `dialogStyle.BackgroundColor = New Color(0, 0, 0, 1 - dialogTimer)`
# where dialogTimer goes from 1.0 → 0.0 over 200 ticks. The black background
# fades IN over the dialog's lifetime (so the play area gradually disappears).

signal expired

const DEFAULT_DURATION: int = 200

@onready var background: ColorRect = $Background
@onready var text_label: Label = $TextLabel
# Used by Main's pause overlay — RichTextLabel so the controls listing can use
# the same [table=2] BBCode layout as TitleScreen's INFO panel. Hidden by default;
# Main._enter_pause flips visibility (and hides text_label) while paused.
@onready var pause_text: RichTextLabel = $PauseText

var timer: int = 0
var duration: int = DEFAULT_DURATION
var active: bool = false


func _ready() -> void:
	visible = false


func show_dialog(text: String, dur: int = DEFAULT_DURATION) -> void:
	text_label.text = text
	duration = dur
	timer = dur
	active = true
	visible = true
	background.color = Color(0, 0, 0, 0)   # start fully transparent


# Called by Main during DIALOG mode each physics tick. We don't drive the timer
# in our own _physics_process because Control nodes inside a CanvasLayer don't
# reliably tick when scenes are driven by GdUnit4's SceneRunner — owning the
# countdown in Main keeps the state machine in one testable place.
func tick() -> void:
	if not active:
		return
	timer -= 1
	# Source: alpha = 1 - dialogTimer where dialogTimer goes 1.0 → 0.0.
	# Our `timer` counter is in ticks (duration → 0), so the normalized progress is
	# 1.0 - (timer / duration).
	var progress: float = 1.0 - float(timer) / float(duration)
	background.color = Color(0, 0, 0, clampf(progress, 0.0, 1.0))
	if timer <= 0:
		active = false
		visible = false
		expired.emit()
