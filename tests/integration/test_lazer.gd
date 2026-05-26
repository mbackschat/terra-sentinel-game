extends GdUnitTestSuite

# Verifies the Lazer beam per lazer.monkey2.
# Spawned at player position+direction*6, leading edge moves ±16 px/tick,
# trailing edge at 70% speed (creates the stretched-beam visual).


func before_test() -> void:
	GameState.scroll_x = 0.0
	ActorRegistry.reset()


func _make_player(dir: float = 1.0) -> Player:
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.restart()
	p.direction = dir
	# After restart, render_x is the default anchor — recompute via World math for tests.
	return p


func _make_lazer(player: Player) -> Lazer:
	var lz := Lazer.new()
	lz.setup(player)
	add_child(lz)
	auto_free(lz)
	return lz


# --- Spawn positioning ---------------------------------------------------

func test_lazer_spawns_six_units_ahead_of_player() -> void:
	var p := _make_player(1.0)
	p.position = Vector2(1500, 200)
	var lz := _make_lazer(p)
	assert_float(lz.position.x).is_equal_approx(1506.0, 0.001)
	assert_float(lz.position.y).is_equal_approx(202.0, 0.001)


func test_lazer_inherits_player_direction_in_vx() -> void:
	var p := _make_player(-1.0)
	var lz := _make_lazer(p)
	assert_float(lz.render_vx).is_equal_approx(-16.0, 0.001)


# --- Per-tick advance ----------------------------------------------------

func test_lazer_leading_edge_advances_at_16_per_tick() -> void:
	var p := _make_player(1.0)
	p.position = Vector2(1360 + World.VIEW_X, 200)   # render_x = 1360 with scroll=0... see below
	# Actually just put player so render_x is well inside viewport
	p.position = Vector2(1500, 200)
	var lz := _make_lazer(p)
	var before: float = lz.render_x0
	lz.tick()
	assert_float(lz.render_x0).is_equal_approx(before + 16.0, 0.001)


func test_lazer_trailing_edge_advances_at_11_2_per_tick() -> void:
	var p := _make_player(1.0)
	p.position = Vector2(1500, 200)
	var lz := _make_lazer(p)
	var before: float = lz.render_x1
	lz.tick()
	assert_float(lz.render_x1).is_equal_approx(before + 16.0 * 0.7, 0.001)


# --- Off-view destruction -----------------------------------------------

func test_lazer_destroys_when_leading_edge_off_right() -> void:
	var p := _make_player(1.0)
	p.position = Vector2(1500, 200)
	var lz := _make_lazer(p)
	# Manually push the leading edge past the viewport so the next tick destroys it.
	lz.render_x0 = float(World.VIEW_WIDTH) + 1.0
	lz.tick()
	assert_int(lz.state).is_equal(Actor.STATE_DEAD)


func test_lazer_destroys_when_leading_edge_off_left() -> void:
	var p := _make_player(-1.0)
	p.position = Vector2(1500, 200)
	var lz := _make_lazer(p)
	lz.render_x0 = -1.0
	lz.tick()
	assert_int(lz.state).is_equal(Actor.STATE_DEAD)


# --- Collision rect spans the beam --------------------------------------

func test_lazer_coll_rect_height_is_two_pixels() -> void:
	var p := _make_player(1.0)
	p.position = Vector2(1500, 200)
	var lz := _make_lazer(p)
	lz.tick()
	assert_float(lz.coll_rect.size.y).is_equal_approx(2.0, 0.001)
