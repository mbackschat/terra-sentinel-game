class_name ScreenFlash
extends ColorRect

# Full-screen white flash triggered on dramatic events. Currently used by the
# planet-destroyed "Space" mode entry per docs/waves.md §8.6 step 5 — pairs
# with the Audio.play("explosion") cue and Planet's mountain-frag scatter to
# announce the planet's destruction.
#
# Polls GameState.in_space_mode itself so it stays decoupled from Main; rising
# edge → flash. Falling edge (restock-wave restore) is silent.

const FLASH_DURATION_SEC: float = 0.35

var _flash_time: float = -1.0
var _was_in_space_mode: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	color = Color(1.0, 1.0, 1.0, 0.0)
	set_process(true)


func _process(delta: float) -> void:
	if GameState.in_space_mode and not _was_in_space_mode:
		flash()
	_was_in_space_mode = GameState.in_space_mode

	if _flash_time < 0.0:
		return
	_flash_time += delta
	if _flash_time >= FLASH_DURATION_SEC:
		_flash_time = -1.0
		color = Color(1.0, 1.0, 1.0, 0.0)
	else:
		# Linear fade — could ease but a sharp linear drop reads as arcade-flash.
		var alpha: float = 1.0 - (_flash_time / FLASH_DURATION_SEC)
		color = Color(1.0, 1.0, 1.0, alpha)


func flash() -> void:
	_flash_time = 0.0
	color = Color(1.0, 1.0, 1.0, 1.0)
