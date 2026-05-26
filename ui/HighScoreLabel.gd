class_name HighScoreLabel
extends Label

# Polish-pass HUD widget: shows "HI <top>" on the right side of the HUD band,
# mirroring the Williams Defender 1980 single-player layout (per
# docs/vendor/defender-arcade.md §1.3). Reads HighScores.top_score() each frame
# — the autoload is the source of truth; the label is a thin display wrapper.


const PREFIX: String = "HI "


func _ready() -> void:
	set_process(true)
	_refresh()


func _process(_delta: float) -> void:
	_refresh()


func _refresh() -> void:
	var top: int = HighScores.top_score()
	var next_text: String = PREFIX + str(top)
	if text != next_text:
		text = next_text
