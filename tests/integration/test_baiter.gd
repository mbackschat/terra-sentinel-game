extends GdUnitTestSuite

# Verifies Baiter pursuit per baiter.monkey2.
# Baiters are pressure-mechanic enemies — they recompute their velocity vector
# every 60-120 ticks, normalizing the direction to the player and adding target-lead.


func before_test() -> void:
	GameState.scroll_x = 0.0
	GameState.difficulty = 0.0
	ActorRegistry.reset()


func _make_player(pos: Vector2 = Vector2(500, 200), vel: Vector2 = Vector2.ZERO) -> Player:
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.position = pos
	p.velocity = vel
	GameState.current_player = p
	return p


func _make_baiter(pos: Vector2 = Vector2(300, 100)) -> Baiter:
	var b := Baiter.new()
	add_child(b)
	auto_free(b)
	b.state = Actor.STATE_ALIVE   # bypass spawn implode for FSM testing
	b.position = pos
	return b


# --- Setup --------------------------------------------------------------

func test_baiter_has_wrap_y_flag() -> void:
	# Source: flags = ACTOR_WRAPY (baiter.monkey2:16)
	var b := _make_baiter()
	assert_int(b.flags & Actor.FLAG_WRAP_Y).is_equal(Actor.FLAG_WRAP_Y)


func test_baiter_starts_with_implode_state() -> void:
	# Source: Implode() at end of constructor (baiter.monkey2:22). State should be FRAGGING
	# right after spawn, before tests override it.
	var b := Baiter.new()
	add_child(b)
	auto_free(b)
	assert_int(b.state).is_equal(Actor.STATE_FRAGGING)


# --- Velocity recompute on timer expiry --------------------------------

func test_velocity_recomputes_when_timer_hits_zero() -> void:
	# Source baiter.monkey2:27-42. When timer<=0 AND inview, recompute velocity targeting player.
	_make_player(Vector2(500, 200))
	var b := _make_baiter(Vector2(300, 100))
	b.in_view = true
	b.timer = 1                                # next tick will hit zero
	b.velocity = Vector2.ZERO                  # known starting state
	b.tick()
	assert_float(b.velocity.length()).is_greater(0.0)


func test_velocity_normalized_to_speed_two_plus_player_velocity_x() -> void:
	# Source: velocity = Vec2f(dx, dy).Normalize() * 2.0, then velocity.x += player.velocity.x
	# With player at (500, 200) moving at (3, 0), baiter at (300, 200):
	# dx = delta_x(300, 500) = 200, dy = 0. Normalize → (1, 0). * 2 → (2, 0). Then +3 → (5, 0).
	_make_player(Vector2(500, 200), Vector2(3, 0))
	var b := _make_baiter(Vector2(300, 200))
	b.in_view = true
	b.timer = 1
	b.tick()
	assert_float(b.velocity.x).is_equal_approx(5.0, 0.1)
	assert_float(b.velocity.y).is_equal_approx(0.0, 0.1)


func test_recompute_interval_is_60_to_120_ticks() -> void:
	# Source line 40: timer = Rnd(60, 120).
	_make_player()
	var b := _make_baiter()
	b.in_view = true
	b.timer = 1
	b.tick()
	# After tick, timer is reset into the [60, 120] band.
	assert_int(b.timer).is_between(60, 120)


func test_does_not_recompute_when_not_in_view() -> void:
	# Source line 30: the recompute is gated on `If inview`. Even when timer hits zero,
	# if not in view the velocity stays untouched. The timer still resets though.
	_make_player()
	var b := _make_baiter()
	b.in_view = false
	b.velocity = Vector2(0.1, 0.2)
	b.timer = 1
	b.tick()
	# Velocity should be unchanged
	assert_float(b.velocity.x).is_equal_approx(0.1, 0.001)
	assert_float(b.velocity.y).is_equal_approx(0.2, 0.001)


func test_does_not_recompute_while_timer_still_positive() -> void:
	# When timer > 1, after tick timer is still positive and velocity unchanged.
	_make_player()
	var b := _make_baiter()
	b.in_view = true
	b.velocity = Vector2(0.5, 0.5)
	b.timer = 30
	b.tick()
	assert_int(b.timer).is_equal(29)
	assert_float(b.velocity.x).is_equal_approx(0.5, 0.001)


# --- Fire timer ---------------------------------------------------------

func test_baiter_has_fire_timer() -> void:
	# Source: SetFireTimer(150, 15) — baiter.monkey2:20. At difficulty 0, fire_max = 150.
	var b := _make_baiter()
	# Re-setup the fire timer at difficulty 0 (tests' before_test sets it).
	b.set_fire_timer(150, 15)
	assert_int(b.fire_max).is_equal(150)
