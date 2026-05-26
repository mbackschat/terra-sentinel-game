class_name Planet
extends Node2D

# Terrain + starfield + minimap source. Port of planet.monkey2.
#
# The mountains array stores the surface Y at every planet-X column.
# Generated once with a constrained 1-D random walk (planet.monkey2:18-48).

const NUM_STARS: int = 100

# Mountain explosion (Williams Defender 1980 planet-destroyed transition).
# When GameState.in_space_mode flips on we capture the current mountain row and
# scatter the columns outward via the standard frag pattern. Defender's planet
# visibly explodes before the screen settles into the starfield — we replicate
# that rather than just blinking the mountains away.
const MOUNTAIN_EXPLODE_SECONDS: float = 1.5
const MOUNTAIN_FRAG_SCALE: float = 240.0   # max outward drift in pixels at t=1
const MOUNTAIN_FRAG_GRAVITY: float = 180.0 # downward bias (pixels at t=1) — chunks fall

var mountains: PackedFloat32Array
var stars: Array[Dictionary] = []  # {color: Color, x: float, y: float}
var mountain_explode_time: float = -1.0     # -1 = not exploding, 0..N = animation running
var mountain_frag_dirs: PackedVector2Array  # per-column unit-ish scatter direction
var _was_in_space_mode: bool = false


func _ready() -> void:
	mountains = generate_mountains()
	World.mountains = mountains
	stars = generate_stars()
	mountain_frag_dirs = _init_frag_dirs(mountains.size())
	set_process(true)


func _process(delta: float) -> void:
	# Detect the planet-explode rising edge and start the animation.
	if GameState.in_space_mode and not _was_in_space_mode:
		mountain_explode_time = 0.0
	elif not GameState.in_space_mode and _was_in_space_mode:
		# Restock wave restored the planet — drop the animation state.
		mountain_explode_time = -1.0
	_was_in_space_mode = GameState.in_space_mode

	if mountain_explode_time >= 0.0 and mountain_explode_time < MOUNTAIN_EXPLODE_SECONDS:
		mountain_explode_time += delta

	queue_redraw()


static func _init_frag_dirs(size: int) -> PackedVector2Array:
	# One scatter direction per column. Bias upward + outward so the explosion
	# reads as "the planet blew apart" rather than "the planet sank".
	var arr := PackedVector2Array()
	arr.resize(size)
	for i in size:
		var angle: float = randf_range(-PI, 0.0)    # upper hemisphere
		var speed: float = randf_range(0.6, 1.4)
		arr[i] = Vector2(cos(angle), sin(angle)) * speed
	return arr


func _draw() -> void:
	# Mountains live at absolute world coordinates in [0, PLANET_WIDTH). The Camera2D
	# (child of Player) handles the scrolling automatically — drawing at fixed world
	# positions means the surface scrolls past the camera as the player moves.
	# We cull to a viewport-wide window around the camera and draw a wrap duplicate
	# on either side so the cylindrical seam stays seamless.
	var cam_x: float = 0.0
	var cam := get_viewport().get_camera_2d()
	if cam != null:
		cam_x = cam.global_position.x
	var half_w: float = float(World.VIEW_WIDTH) * 0.5 + 8.0

	# Background fill — extends well past the viewport edge to cover any aspect-ratio
	# letterboxing or transient camera lag. Sky color is near-black with a hint of blue.
	draw_rect(Rect2(cam_x - half_w, -World.VIEW_HEIGHT, 2.0 * half_w, 3.0 * World.VIEW_HEIGHT),
			  Color(0, 0, 0.05), true)

	var start_x: int = int(cam_x - half_w)
	var end_x: int = int(cam_x + half_w)

	# Mountain rendering has three states:
	#   1. Normal — draw the row as a flat band of brown 2×2 pixels.
	#   2. Exploding — Williams Defender 1980 planet-destroyed transition. Each column's
	#      pixel scatters outward + falls + fades over MOUNTAIN_EXPLODE_SECONDS.
	#   3. Destroyed — nothing drawn (starfield only).
	# Stars render the same way in all three, but skip the behind-mountain cull when
	# mountains aren't drawn so the full sky lights up.
	var brown := Color(0.75, 0.25, 0.0)
	var mountains_visible_for_cull: bool = false
	if mountain_explode_time >= 0.0 and mountain_explode_time < MOUNTAIN_EXPLODE_SECONDS:
		# Exploding — draw scattered chunks.
		var t: float = mountain_explode_time / MOUNTAIN_EXPLODE_SECONDS  # 0 → 1
		var alpha: float = 1.0 - t
		var col := Color(brown.r, brown.g, brown.b, alpha)
		for x in range(start_x, end_x):
			var px: int = int(World.wrap_x(float(x)))
			var dir: Vector2 = mountain_frag_dirs[px]
			var dx: float = dir.x * MOUNTAIN_FRAG_SCALE * t
			var dy: float = dir.y * MOUNTAIN_FRAG_SCALE * t + MOUNTAIN_FRAG_GRAVITY * t * t
			draw_rect(Rect2(float(x) + dx, mountains[px] + dy, 2, 2), col, true)
	elif not GameState.in_space_mode:
		# Normal — solid mountain row, also blocks stars behind it.
		mountains_visible_for_cull = true
		for x in range(start_x, end_x):
			var px: int = int(World.wrap_x(float(x)))
			draw_rect(Rect2(x, mountains[px], 2, 2), brown, true)
	# else: in_space_mode and explode animation done — draw nothing.

	# Stars at fixed world positions, tiled across the camera window.
	# Each star repeats every VIEW_WIDTH world units to give a tiled parallax-ish look.
	var tile_origin: int = int(floor(cam_x / float(World.VIEW_WIDTH)))
	for tile in range(tile_origin - 1, tile_origin + 2):
		var base_x: float = float(tile) * float(World.VIEW_WIDTH)
		for s in stars:
			var sx: float = base_x + s["x"]
			if sx < cam_x - half_w or sx > cam_x + half_w:
				continue
			var ry: float = s["y"]
			if mountains_visible_for_cull:
				# Skip stars that would render behind a mountain peak.
				var ground: float = mountains[int(World.wrap_x(sx))]
				if ry >= ground:
					continue
			draw_rect(Rect2(sx, ry, 1, 1), s["color"], true)


# --- static generators (kept static so they're testable without the scene tree) ---

static func generate_mountains() -> PackedFloat32Array:
	var m := PackedFloat32Array()
	m.resize(World.PLANET_WIDTH)

	var h := 160
	var y0 := World.PLANET_HEIGHT - h        # 300
	var y1 := World.PLANET_HEIGHT - 16       # 444

	var y := float(y1)
	var dy := -1.0

	for x in range(0, World.PLANET_WIDTH - h):
		m[x] = y - 1.0
		var t := 0.99
		if x > World.PLANET_WIDTH / 2:
			t = 0.9
		if randf() > t:
			dy = -dy
		y += dy
		if y < y0 or y > y1:
			dy = -dy
			y += dy

	# Tail ramps y back to y1 so Mountains[0] and Mountains[PLANET_WIDTH-1] match (seam-smooth).
	for x in range(World.PLANET_WIDTH - h, World.PLANET_WIDTH):
		m[x] = y - 1.0
		if y < y1:
			y += 1.0

	return m


static func generate_stars() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for i in NUM_STARS:
		var v := Vector3(randf(), randf(), randf()).normalized()
		arr.append({
			"color": Color(v.x, v.y, v.z),
			"x": randf() * World.VIEW_WIDTH,
			"y": randf() * World.VIEW_HEIGHT,
		})
	return arr
