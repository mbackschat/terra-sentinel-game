class_name Minimap
extends Control

# Port of planet.monkey2:60-76 (MiniMountains pre-rendering) and actor.monkey2:363-389
# (RenderBlips). The source pre-renders the mountain outline as a Pixmap once at
# startup and blits it each frame at -ScrollX offset. Our port draws live every
# frame — at 640 columns this is trivial cost on modern hardware (migration doc §7.2).
#
# Scanner sits top-center of the window, 640×80 pixels, with 160px margins.

# Types that get a non-transparent blip color in the source (per InitX functions).
const _BLIP_DRAW_ORDER: Array[int] = [
	Actor.TYPE_HUMANOID, Actor.TYPE_LANDER, Actor.TYPE_MUTANT,
	Actor.TYPE_BOMBER, Actor.TYPE_POD, Actor.TYPE_SWARMER, Actor.TYPE_BAITER,
	Actor.TYPE_PLAYER,
]


# --- Static helpers (pure functions, testable without a scene tree) ----

# Planet-X → Scanner pixel X. Source: x = ScannerX(planet_x) * (SCANNER_WIDTH/PLANET_WIDTH).
static func planet_to_scanner_x(planet_x: float) -> float:
	return World.scanner_x(planet_x) * float(World.SCANNER_WIDTH) / float(World.PLANET_WIDTH)


# Actor-Y → Scanner pixel Y. Source: y = actor.position.y * (SCANNER_HEIGHT/PLANET_HEIGHT).
static func planet_to_scanner_y(planet_y: float) -> float:
	return planet_y * float(World.SCANNER_HEIGHT) / float(World.PLANET_HEIGHT)


# Scanner pixel X → Planet-X for the mountain column to sample at that pixel.
static func scanner_to_planet_x(scanner_pixel_x: int) -> float:
	var step: float = float(World.PLANET_WIDTH) / float(World.SCANNER_WIDTH)
	return World.wrap_x(GameState.scroll_x + float(scanner_pixel_x) * step)


# Returns the arcade-fidelity view-indicator rectangle — the white outline
# showing the player's visible slice of the planet on the scanner (see
# docs/vendor/defender-arcade.md §1.2). The scanner shows ~3.7× the visible
# playfield width as "look-ahead/behind" context; the indicator marks where
# the actual visible band sits in that wider view.
#
# The rectangle is INVARIANT (no parameters) because `scroll_x` is derived in
# `Actor.gd::_apply_motion` to land the visible band at the same scanner
# coordinates regardless of the player's planet position — the scanner CONTENT
# scrolls under this fixed indicator as the player moves. Computed from
# (VIEW_X, VIEW_WIDTH, SCANNER_WIDTH, PLANET_WIDTH) constants only.
static func view_indicator_rect() -> Rect2:
	var scale: float = float(World.SCANNER_WIDTH) / float(World.PLANET_WIDTH)
	var left_sx: float = float(World.VIEW_X) * scale
	var width: float = float(World.VIEW_WIDTH) * scale
	return Rect2(left_sx, 0, width, float(World.SCANNER_HEIGHT))


# --- Rendering ----------------------------------------------------------

func _ready() -> void:
	# Position at top-center: (window_width - scanner_width) / 2 = (960 - 640) / 2 = 160.
	position = Vector2(160, 0)
	size = Vector2(World.SCANNER_WIDTH, World.SCANNER_HEIGHT)


func _process(_delta: float) -> void:
	queue_redraw()


# Williams Defender 1980's scanner outline is dark blue-purple, not cyan.
# See docs/vendor/defender-arcade.md §1.4 colour palette.
const _SCANNER_BORDER_COLOR: Color = Color(0.22, 0.10, 0.78)


func _draw() -> void:
	# Background.
	draw_rect(Rect2(0, 0, World.SCANNER_WIDTH, World.SCANNER_HEIGHT), Color.BLACK, true)

	# Defender-fidelity outline: the arcade scanner sits inside a thin dark
	# blue-purple rectangle. The Monkey 2 sample dropped this; we draw it here.
	# 1 px stroke inset by half a pixel so both edges land inside the control rect.
	draw_rect(Rect2(0.5, 0.5, World.SCANNER_WIDTH - 1, World.SCANNER_HEIGHT - 1),
		_SCANNER_BORDER_COLOR, false, 1.0)

	# Mountain outline. Brown 1-pixel dot at each scanner column (planet.monkey2:71).
	if not World.mountains.is_empty():
		var brown := Color(1.0, 0.53, 0.27)   # source: $ff884400
		var sy: float = float(World.SCANNER_HEIGHT) / float(World.PLANET_HEIGHT)
		for sx_pixel in World.SCANNER_WIDTH:
			var px: int = int(scanner_to_planet_x(sx_pixel))
			if px >= World.mountains.size():
				px = px % World.mountains.size()
			var y: float = clampf(World.mountains[px] * sy, 0.0, float(World.SCANNER_HEIGHT) - 1.0)
			draw_rect(Rect2(sx_pixel, y, 1, 1), brown, true)

	# Blips: 3×3 rect per live actor of any blip-colored type (actor.monkey2:375-384).
	for actor_type in _BLIP_DRAW_ORDER:
		var color: Color = ActorRegistry.blip_colors.get(actor_type, Color.TRANSPARENT)
		if color.a <= 0.0:
			continue
		var group_name: StringName = ActorRegistry._group_name_for(actor_type)
		for n in get_tree().get_nodes_in_group(group_name):
			var a := n as Actor
			if a == null or a.state <= 0:
				continue
			var bx: float = planet_to_scanner_x(a.position.x)
			var by: float = planet_to_scanner_y(a.position.y)
			draw_rect(Rect2(bx - 1.0, by - 1.0, 3.0, 3.0), color, true)


	# View-indicator: two open brackets (top + bottom) marking the visible slice
	# of the planet inside the scanner's wider look-ahead view. The arcade
	# Defender shape is a rotated `[` and `]` — short vertical stubs at each
	# end of the top and bottom horizontals, with the side edges left open.
	_draw_view_indicator()


const _VIEW_INDICATOR_STUB_HEIGHT: float = 10.0


func _draw_view_indicator() -> void:
	var r := view_indicator_rect()
	var col := Color.WHITE
	var x0: float = r.position.x
	var x1: float = r.position.x + r.size.x
	var y0: float = r.position.y
	var y1: float = r.position.y + r.size.y - 1.0
	var stub: float = _VIEW_INDICATOR_STUB_HEIGHT
	# Top bracket — horizontal + two downward stubs.
	draw_line(Vector2(x0, y0), Vector2(x1, y0), col, 1.0)
	draw_line(Vector2(x0, y0), Vector2(x0, y0 + stub), col, 1.0)
	draw_line(Vector2(x1, y0), Vector2(x1, y0 + stub), col, 1.0)
	# Bottom bracket — horizontal + two upward stubs.
	draw_line(Vector2(x0, y1), Vector2(x1, y1), col, 1.0)
	draw_line(Vector2(x0, y1 - stub), Vector2(x0, y1), col, 1.0)
	draw_line(Vector2(x1, y1 - stub), Vector2(x1, y1), col, 1.0)
