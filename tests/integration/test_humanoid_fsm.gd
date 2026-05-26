extends GdUnitTestSuite

# Verifies the Humanoid 5-state FSM per humanoid.monkey2.


# A minimal mock Lander so we don't depend on Lander class for Humanoid tests.
class MockLander:
	extends Node
	var i_velocity: Vector2 = Vector2(1, 1)


func before_test() -> void:
	GameState.scroll_x = 0.0
	ActorRegistry.reset()
	# Flat mountains so y math is predictable. Ground at y=400 everywhere.
	var m := PackedFloat32Array()
	m.resize(World.PLANET_WIDTH)
	for i in m.size():
		m[i] = 400.0
	World.mountains = m


func after_test() -> void:
	# Humanoid._spawn_bonus adds Bonus nodes as siblings. Clean them up synchronously.
	for child in get_children():
		if child is Bonus:
			remove_child(child)
			child.free()


func _make_humanoid() -> Humanoid:
	var h := Humanoid.new()
	add_child(h)
	auto_free(h)
	h.position = Vector2(100, 300)
	return h


# --- IDLE ----------------------------------------------------------------

func test_idle_snaps_position_y_to_mountain_height() -> void:
	var h := _make_humanoid()
	h.state = Humanoid.STATE_IDLE
	h.tick()
	assert_float(h.position.y).is_equal_approx(400.0, 0.001)


func test_idle_velocity_matches_ivelocity() -> void:
	var h := _make_humanoid()
	h.state = Humanoid.STATE_IDLE
	h.i_velocity = Vector2(0.05, 0.0)
	h.tick()
	assert_float(h.velocity.x).is_equal_approx(0.05, 0.001)


# --- UNDER_ATTACK --------------------------------------------------------

func test_under_attack_zero_velocity() -> void:
	var h := _make_humanoid()
	h.state = Humanoid.STATE_UNDER_ATTACK
	h.velocity = Vector2(5, 5)   # should be overridden
	h.tick()
	assert_float(h.velocity.x).is_equal_approx(0.0, 0.001)
	assert_float(h.velocity.y).is_equal_approx(0.0, 0.001)


# --- PICKED_UP -----------------------------------------------------------

func test_picked_up_rises_at_landers_speed() -> void:
	var h := _make_humanoid()
	var lander := MockLander.new()
	add_child(lander)
	auto_free(lander)
	lander.i_velocity = Vector2(2.0, 1.5)
	h.lander = lander
	h.state = Humanoid.STATE_PICKED_UP
	h.position = Vector2(100, 300)
	h.tick()
	# velocity.y = -lander.i_velocity.y per source line 48
	assert_float(h.velocity.x).is_equal_approx(0.0, 0.001)
	assert_float(h.velocity.y).is_equal_approx(-1.5, 0.001)


# --- FALLING -------------------------------------------------------------

func test_falling_applies_gravity() -> void:
	var h := _make_humanoid()
	h.state = Humanoid.STATE_FALLING
	h.position = Vector2(100, 200)
	h.velocity = Vector2.ZERO
	h.tick()
	# Source: velocity.y += .01 each frame in FALLING
	assert_float(h.velocity.y).is_equal_approx(0.01, 0.001)


func test_falling_resets_upward_velocity_to_zero_before_gravity() -> void:
	# Source: If velocity.y < 0 velocity.y = 0
	var h := _make_humanoid()
	h.state = Humanoid.STATE_FALLING
	h.position = Vector2(100, 200)
	h.velocity = Vector2(0, -5)
	h.tick()
	# After resetting -5 to 0 then adding 0.01:
	assert_float(h.velocity.y).is_equal_approx(0.01, 0.001)


func test_falling_lands_back_to_idle() -> void:
	var h := _make_humanoid()
	h.state = Humanoid.STATE_FALLING
	h.position = Vector2(100, 410)   # below mountain (400)
	h.velocity = Vector2.ZERO
	h.tick()
	assert_int(h.state).is_equal(Humanoid.STATE_IDLE)
	assert_float(h.position.y).is_equal_approx(400.0, 0.001)


# --- RESCUED -------------------------------------------------------------

func test_rescued_rides_under_player() -> void:
	var h := _make_humanoid()
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.position = Vector2(500, 300)
	h.player = p
	h.state = Humanoid.STATE_RESCUED
	h.tick()
	# Should snap to player's x. y is player.y + offsets.
	assert_float(h.position.x).is_equal_approx(p.position.x, 0.001)


func test_rescued_on_ground_returns_to_idle_and_awards_bonus() -> void:
	var h := _make_humanoid()
	var p := Player.new()
	add_child(p)
	auto_free(p)
	var score_before: int = p.score
	# Position player such that humanoid.position.y >= ground (400)
	p.position = Vector2(500, 500)
	h.player = p
	h.state = Humanoid.STATE_RESCUED
	h.tick()
	assert_int(h.state).is_equal(Humanoid.STATE_IDLE)
	# Bonus.setup awarded 500 points to player
	assert_int(p.score).is_equal(score_before + 500)


# --- OnCollide (FALLING + player) ---------------------------------------

func test_falling_humanoid_caught_by_player_becomes_rescued() -> void:
	var h := _make_humanoid()
	var p := Player.new()
	add_child(p)
	auto_free(p)
	var score_before: int = p.score
	h.state = Humanoid.STATE_FALLING
	h.on_collide(p)
	assert_int(h.state).is_equal(Humanoid.STATE_RESCUED)
	# First bonus is awarded on rescue (per source line 87)
	assert_int(p.score).is_equal(score_before + 500)


func test_collide_when_not_falling_does_nothing() -> void:
	var h := _make_humanoid()
	var p := Player.new()
	add_child(p)
	auto_free(p)
	h.state = Humanoid.STATE_IDLE
	h.on_collide(p)
	assert_int(h.state).is_equal(Humanoid.STATE_IDLE)
