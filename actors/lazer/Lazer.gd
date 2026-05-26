class_name Lazer
extends Actor

# Port of lazer.monkey2. Screen-spanning beam that fires across the view in ~60 ticks.
# Two render-X anchors: render_x0 leads, render_x1 trails at 70% speed,
# producing a stretched-rectangle look on screen.

var player: Player = null
var render_x0: float = 0.0
var render_x1: float = 0.0
var render_vx: float = 0.0


func _init() -> void:
	actor_type = TYPE_LAZER
	sprite_size = Vector2(0, 2)   # 2-pixel-tall beam
	sprite_loaded = true
	debug_color = Color.YELLOW


func setup(p: Player) -> void:
	player = p
	position.x = p.position.x + p.direction * 6.0
	position.y = p.position.y + 2.0
	render_x0 = World.render_x(position.x)
	render_x1 = render_x0
	render_vx = p.direction * 16.0


func on_update() -> void:
	render_x0 += render_vx
	if render_x0 < 0.0 or render_x0 >= float(World.VIEW_WIDTH):
		destroy()
		return

	position.x = World.planet_x(render_x0)

	render_x1 += render_vx * 0.7

	var x0: float = min(render_x0, render_x1)
	var x1: float = max(render_x0, render_x1)

	# Source builds collRect in planet coordinates between planet_x(x0) and planet_x(x1).
	# We keep it in render-space-derived planet positions; the actual collision happens
	# via Area2D at the scene level (added in later steps).
	var px0: float = World.planet_x(x0)
	var px1: float = World.planet_x(x1)
	coll_rect = Rect2(min(px0, px1), position.y, abs(px1 - px0), 2.0)


func on_collide(other: Actor) -> void:
	other.on_killed()
	if player != null:
		player.add_points(ActorRegistry.actor_points.get(other.actor_type, 0))
	destroy()


# Custom draw: the beam is procedural, not sprite-based. Source: lazer.monkey2:52-62.
#
# We draw in local Node2D coordinates, NOT in world coordinates. The Node's position.x
# is already the world position of the leading edge (set every tick by
# World.planet_x(render_x0)). The trailing edge sits `render_x1 - render_x0` units away
# in screen-space — negative for a right-bound beam, positive for left-bound.
#
# Earlier versions of this method computed `wx0 = render_x0 + GameState.scroll_x +
# View_X` to convert render-space to world-space, then drew at `wx0 - position.x`.
# That math missed the `wrap_x` that `World.planet_x` applies to position.x, so when
# `scroll_x + VIEW_X + render_x0 > PLANET_WIDTH` the beam rendered ±PLANET_WIDTH
# off-screen. See tests/playtest/playtest_lazer_wrap_seam.gd for the regression test.
#
# Defender 1980's beam is a multi-segment pulse — three bright dashes with thin gaps
# along the firing direction, leading dash 2× longer and brighter (Williams' CRT-era
# "streak" look). See docs/vendor/defender-arcade.md §2 and docs/plans/done/defender-quick-wins.md §5.

const _DASH_COUNT: int = 3
const _GAP_PX: float = 6.0
const _LEADING_LENGTH_RATIO: float = 2.0
# Color.YELLOW (1,1,0) is already saturated, so we DIM the trailing dashes to land
# the requested 1.3× leading-vs-trailing brightness ratio: trailing = 1/1.3.
const _BEAM_COLOR: Color = Color.YELLOW
const _TRAILING_COLOR: Color = Color(0.77, 0.77, 0.0)
# Below this beam width, the dash pattern can't fit cleanly — fall back to a
# single solid bar so the freshly-spawned beam (still building length) still reads
# as visible during its first few ticks.
const _MIN_DASH_WIDTH: float = 14.0


func _draw() -> void:
	if state == STATE_DEAD or state == STATE_FRAGGING:
		return
	var trail_local: float = render_x1 - render_x0
	var width: float = abs(trail_local)
	if width < _MIN_DASH_WIDTH:
		var left: float = min(0.0, trail_local)
		draw_rect(Rect2(left, -1, width, 2), _BEAM_COLOR)
		return
	# 3 dashes (1 leading at 2s + 2 trailing at s each) plus 2 gaps fill the beam:
	#   total = LEADING_RATIO * s + (DASH_COUNT - 1) * s + (DASH_COUNT - 1) * GAP
	# Solving for s yields the trailing-dash length.
	var trailing_count: int = _DASH_COUNT - 1
	var s: float = (width - float(trailing_count) * _GAP_PX) / (_LEADING_LENGTH_RATIO + float(trailing_count))
	var step_sign: float = signf(trail_local)   # -1 right-bound (trail to the left), +1 left-bound
	var cursor: float = 0.0
	# Leading dash sits at the head of the beam (local x = 0).
	var leading_len: float = s * _LEADING_LENGTH_RATIO
	_draw_dash(cursor, leading_len, step_sign, _BEAM_COLOR)
	cursor += step_sign * (leading_len + _GAP_PX)
	for i in trailing_count:
		_draw_dash(cursor, s, step_sign, _TRAILING_COLOR)
		cursor += step_sign * (s + _GAP_PX)


func _draw_dash(start_x_local: float, length: float, step_sign: float, color: Color) -> void:
	var x_left: float = start_x_local if step_sign > 0.0 else start_x_local - length
	draw_rect(Rect2(x_left, -1, length, 2), color)
