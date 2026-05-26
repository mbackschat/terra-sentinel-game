extends GdUnitTestSuite

# Verifies the Mutant pursuit AI per mutant.monkey2.


func before_test() -> void:
	GameState.scroll_x = 0.0
	GameState.difficulty = 0.0
	ActorRegistry.reset()
	var m := PackedFloat32Array()
	m.resize(World.PLANET_WIDTH)
	for i in m.size():
		m[i] = 400.0
	World.mountains = m


func after_test() -> void:
	# Mutant fires Bullets via Actor.spawn_bullet which adds them as siblings of self.
	# Tests don't auto_free those bullets — clean up here.
	for child in get_children():
		if child is Bullet:
			remove_child(child)
			child.free()


func _make_player(pos: Vector2 = Vector2(500, 200), vel: Vector2 = Vector2.ZERO, dir: float = 1.0) -> Player:
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.position = pos
	p.velocity = vel
	p.direction = dir
	GameState.current_player = p
	return p


func _make_mutant(pos: Vector2 = Vector2(400, 200)) -> Mutant:
	var m := Mutant.new()
	m.setup(null)              # use null-lander branch so we control the position
	add_child(m)
	auto_free(m)
	m.position = pos
	m.i_velocity = Vector2(2.0, 1.0)
	return m


# --- Spawn from Lander vs random ----------------------------------------

func test_mutant_position_inherits_from_lander() -> void:
	var lander := Lander.new()
	add_child(lander)
	auto_free(lander)
	lander.position = Vector2(1234, 56)
	var m := Mutant.new()
	m.setup(lander)
	add_child(m)
	auto_free(m)
	assert_vector(m.position).is_equal_approx(Vector2(1234, 56), Vector2(0.001, 0.001))


func test_mutant_position_random_when_no_lander() -> void:
	# Just assert the position is within the planet bounds — exact value is RNG-dependent.
	var m := Mutant.new()
	m.setup(null)
	add_child(m)
	auto_free(m)
	assert_float(m.position.x).is_between(0.0, float(World.PLANET_WIDTH))


# --- Velocity sign tracks delta to player ------------------------------

func test_velocity_x_positive_when_player_to_the_right() -> void:
	_make_player(Vector2(500, 200))
	var m := _make_mutant(Vector2(400, 200))   # player to the right (delta_x = +100)
	m.tick()
	assert_float(m.velocity.x).is_greater(0.0)


func test_velocity_x_negative_when_player_to_the_left() -> void:
	_make_player(Vector2(300, 200))
	var m := _make_mutant(Vector2(400, 200))   # player to the left (delta_x = -100)
	m.tick()
	assert_float(m.velocity.x).is_less(0.0)


func test_velocity_y_positive_when_player_below() -> void:
	_make_player(Vector2(500, 300))
	var m := _make_mutant(Vector2(400, 200))   # player below
	m.tick()
	assert_float(m.velocity.y).is_greater(0.0)


func test_velocity_y_negative_when_player_above() -> void:
	_make_player(Vector2(500, 100))
	var m := _make_mutant(Vector2(400, 200))   # player above
	m.tick()
	assert_float(m.velocity.y).is_less(0.0)


# --- Anti-cheese: when player approaches horizontally, mutant inverts Y --

func test_anticheese_inverts_y_when_player_approaches_horizontally() -> void:
	# Source: facing = (player.direction>0) <> (dx>0). True means player heading toward mutant.
	# When |dx| > |dy|, invert velocity.y so the mutant dodges the head-on approach.
	# Player at (500, 210), facing left (direction = -1), mutant at (600, 200).
	# delta_x(mutant, player) = -100 → dx>0 is false. player.direction>0 is false.
	# false <> false = false → facing = false. NO inversion.
	# Make player face right while still being to the left → facing = true.
	_make_player(Vector2(500, 210), Vector2.ZERO, 1.0)   # facing right
	var m := _make_mutant(Vector2(600, 200))
	# delta_x ≈ -100, dy = 10 → |dx| > |dy| AND facing → invert Y
	# Without inversion: dy > 0 → vy = +i_velocity.y = +1. With inversion: vy = -1.
	m.tick()
	# Assert the inversion happened
	assert_float(m.velocity.y).is_less(0.0)


func test_no_anticheese_when_vertical_distance_exceeds_horizontal() -> void:
	# |dx| < |dy| → no inversion even if facing == true.
	_make_player(Vector2(500, 400), Vector2.ZERO, 1.0)   # player far below
	var m := _make_mutant(Vector2(550, 100))             # 50 horizontal, 300 vertical
	m.tick()
	# dy > 0 → vy = +i_velocity.y, NOT inverted
	assert_float(m.velocity.y).is_greater(0.0)


# --- Difficulty-blended velocity ----------------------------------------

func test_easy_difficulty_velocity_range() -> void:
	# Source: v1 = (Rnd(2,4), Rnd(1,2)); v2 = (Rnd(3,5), Rnd(2,3)); ivelocity = v1.Blend(v2, diff).
	# Difficulty = 0 → ivelocity = v1: x in [2,4], y in [1,2].
	GameState.difficulty = 0.0
	var m := Mutant.new()
	m.setup(null)
	add_child(m)
	auto_free(m)
	assert_float(m.i_velocity.x).is_between(2.0, 4.0)
	assert_float(m.i_velocity.y).is_between(1.0, 2.0)


func test_hard_difficulty_velocity_range() -> void:
	# Difficulty = 1 → ivelocity = v2: x in [3,5], y in [2,3].
	GameState.difficulty = 1.0
	var m := Mutant.new()
	m.setup(null)
	add_child(m)
	auto_free(m)
	assert_float(m.i_velocity.x).is_between(3.0, 5.0)
	assert_float(m.i_velocity.y).is_between(2.0, 3.0)


# --- Fire timer ---------------------------------------------------------

func test_mutant_has_fast_fire_timer() -> void:
	# Source: SetFireTimer(50, 10). At difficulty 0, fire_max = 50.
	GameState.difficulty = 0.0
	var m := Mutant.new()
	m.setup(null)
	add_child(m)
	auto_free(m)
	# fire_max = (hard-easy)*difficulty + easy = (10-50)*0 + 50 = 50
	assert_int(m.fire_max).is_equal(50)


func test_mutant_fires_bullet_when_timer_hits_zero() -> void:
	_make_player()
	var m := _make_mutant(Vector2(1500, 200))
	# Force the mutant to be in_view and at fire_timer=1 so the next tick fires.
	m.in_view = true
	m.fire_timer = 1
	m.fire_min = 50
	m.fire_max = 50
	m.tick()
	# After tick, a Bullet should exist among siblings of the mutant
	var found_bullet := false
	for child in get_children():
		if child is Bullet:
			found_bullet = true
			break
	assert_bool(found_bullet).is_true()
