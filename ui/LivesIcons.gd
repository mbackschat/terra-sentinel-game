class_name LivesIcons
extends Control

# Port of stargate.monkey2:75-78 — the StatsView draws each remaining life as a
# scaled-down (.75) copy of the player ship sprite, spaced (image.Width + 4) px
# apart. We replicate that exactly.

const SCALE: float = 0.75
const PADDING: float = 4.0


func _ready() -> void:
	set_process(true)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if GameState.current_player == null:
		return
	var lives: int = max(GameState.current_player.lives, 0)
	if lives == 0:
		return
	var icon: AtlasTexture = Sprites.PLAYER_ANIM[0]
	var src: Rect2 = icon.region
	var w: float = src.size.x * SCALE          # 30 * 0.75 = 22.5
	var h: float = src.size.y * SCALE          # 12 * 0.75 = 9
	var spacing: float = (src.size.x + PADDING) * SCALE   # (30 + 4) * 0.75 = 25.5
	# Left-anchored: leftmost icon hugs x=0 and the row grows rightward. The
	# widget now lives in the left HUD column (next to the score), per Williams
	# Defender 1980's single-player layout (docs/vendor/defender-arcade.md §1.3).
	for i in lives:
		var dest_rect := Rect2(i * spacing, 0.0, w, h)
		draw_texture_rect_region(icon.atlas, dest_rect, src)
