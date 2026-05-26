class_name SmartBombIcons
extends Control

# HUD widget — one icon per remaining Smart Bomb, drawn below LivesIcons.
# Mirrors `ui/LivesIcons.gd`'s pattern; differs only in the source sprite and
# in reading `current_player.smart_bombs` instead of `lives`.
#
# Sprite choice: reuses `Sprites.BOMB_ANIM[0]` (the stationary lander-dropped
# bomb sprite, 6×6 from atlas region 542,1). It reads as "bomb" and is already
# loaded; carve a dedicated atlas region later if a more on-brand icon turns
# up in the 1981 Stargate ROM artwork.

const SCALE: float = 2.0
const PADDING: float = 4.0


func _ready() -> void:
	set_process(true)


func _process(_delta: float) -> void:
	queue_redraw()


func _draw() -> void:
	if GameState.current_player == null:
		return
	var bombs: int = max(GameState.current_player.smart_bombs, 0)
	if bombs == 0:
		return
	var icon: AtlasTexture = Sprites.BOMB_ANIM[0]
	var src: Rect2 = icon.region
	var w: float = src.size.x * SCALE
	var h: float = src.size.y * SCALE
	var spacing: float = (src.size.x + PADDING) * SCALE
	# Left-anchored: matches LivesIcons. Leftmost bomb hugs x=0 and the row
	# grows rightward; the widget now lives in the left HUD column under lives.
	for i in bombs:
		var dest_rect := Rect2(i * spacing, 0.0, w, h)
		draw_texture_rect_region(icon.atlas, dest_rect, src)
