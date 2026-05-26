extends GdUnitTestSuite

# Verifies the Actor base class ported from actor.monkey2:42-267.
# Actor.tick() is the public entry point (Monkey 2's Method Update).
# on_update() is the virtual hook (Monkey 2's Method OnUpdate Virtual).


func _make() -> Actor:
	var a := Actor.new()
	add_child(a)
	auto_free(a)
	a.actor_type = Actor.TYPE_BULLET  # innocuous, no group side-effects
	a.state = Actor.STATE_ALIVE
	# Give it a 10x10 sprite so visibility/clamp/wrap math has dimensions
	a.sprite_size = Vector2(10, 10)
	a.sprite_offset = Vector2(-5, -5)   # centered handle, like Monkey 2 Handle=(.5,.5)
	a.sprite_loaded = true
	return a


# --- Velocity application + horizontal wrap -----------------------------

func test_velocity_advances_position() -> void:
	var a := _make()
	a.position = Vector2(100, 100)
	a.velocity = Vector2(10, 5)
	a.tick()
	assert_float(a.position.x).is_equal_approx(110.0, 0.001)
	assert_float(a.position.y).is_equal_approx(105.0, 0.001)


func test_velocity_wraps_x_at_seam() -> void:
	var a := _make()
	a.position = Vector2(3675, 100)
	a.velocity = Vector2(10, 0)
	a.tick()
	assert_float(a.position.x).is_equal_approx(5.0, 0.001)


# --- FLAG_CLAMP_Y --------------------------------------------------------

func test_clamp_y_keeps_actor_in_viewport() -> void:
	var a := _make()
	a.flags = Actor.FLAG_CLAMP_Y
	a.position = Vector2(0, -100)
	a.tick()
	# Source: position.y = clamp(y, -bounds.top, VIEW_HEIGHT - bounds.bottom)
	# Sprite offset y=-5 (top), size 10 so end.y=5. Min = 5, Max = VIEW_HEIGHT - 5 = 455.
	assert_float(a.position.y).is_equal_approx(5.0, 0.001)


func test_clamp_y_keeps_actor_above_bottom() -> void:
	var a := _make()
	a.flags = Actor.FLAG_CLAMP_Y
	a.position = Vector2(0, 1000)
	a.tick()
	assert_float(a.position.y).is_equal_approx(455.0, 0.001)


# --- FLAG_WRAP_Y ---------------------------------------------------------

func test_wrap_y_wraps_below_zero() -> void:
	var a := _make()
	a.flags = Actor.FLAG_WRAP_Y
	a.position = Vector2(0, -10)
	a.tick()
	assert_float(a.position.y).is_equal_approx(World.VIEW_HEIGHT - 10, 0.001)


func test_wrap_y_wraps_above_view_height() -> void:
	var a := _make()
	a.flags = Actor.FLAG_WRAP_Y
	a.position = Vector2(0, World.VIEW_HEIGHT + 5)
	a.tick()
	assert_float(a.position.y).is_equal_approx(5.0, 0.001)


# --- FLAG_AUTODESTROY ----------------------------------------------------

func test_autodestroy_kills_actor_when_offscreen() -> void:
	GameState.scroll_x = 0.0
	var a := _make()
	a.flags = Actor.FLAG_AUTODESTROY
	# Place far off-view (planet x near 0 with scroll_x=0 → render_x = -1360)
	a.position = Vector2(0, 100)
	a.velocity = Vector2.ZERO
	a.tick()
	assert_int(a.state).is_equal(Actor.STATE_DEAD)


func test_autodestroy_lets_visible_actor_live() -> void:
	GameState.scroll_x = 0.0
	var a := _make()
	a.flags = Actor.FLAG_AUTODESTROY
	# planet_x where render_x = 100 → planet_x = scroll_x + VIEW_X + 100 = 1460
	a.position = Vector2(1460, 100)
	a.velocity = Vector2.ZERO
	a.tick()
	assert_int(a.state).is_equal(Actor.STATE_ALIVE)


# --- destroy_timer -------------------------------------------------------

func test_destroy_timer_counts_down() -> void:
	var a := _make()
	a.destroy_timer = 3
	a.tick()
	assert_int(a.destroy_timer).is_equal(2)
	assert_int(a.state).is_equal(Actor.STATE_ALIVE)
	a.tick()
	assert_int(a.destroy_timer).is_equal(1)
	a.tick()
	# After third tick, destroy_timer hits 0 → destroy() → state == DEAD
	assert_int(a.state).is_equal(Actor.STATE_DEAD)


# --- frag (explode/implode) state machine --------------------------------

func test_explode_transitions_to_fragging() -> void:
	var a := _make()
	a.sprite_size = Vector2(10, 10)   # need a "frag source"; we mark with sprite_loaded flag
	a.sprite_loaded = true
	a.explode()
	assert_int(a.state).is_equal(Actor.STATE_FRAGGING)
	assert_float(a.frag_time).is_equal_approx(0.0, 0.001)
	assert_float(a.frag_speed).is_equal_approx(0.01, 0.001)


func test_explode_ticks_advance_frag_to_dead() -> void:
	var a := _make()
	a.sprite_loaded = true
	a.explode()
	# After 100 ticks of frag_speed=0.01, frag_time reaches 1.0 → DEAD
	for i in 100:
		a.tick()
		if a.state == Actor.STATE_DEAD: break
	assert_int(a.state).is_equal(Actor.STATE_DEAD)


func test_implode_starts_at_frag_time_1_with_negative_speed() -> void:
	var a := _make()
	a.sprite_loaded = true
	a.implode()
	assert_int(a.state).is_equal(Actor.STATE_FRAGGING)
	assert_float(a.frag_time).is_equal_approx(1.0, 0.001)
	assert_float(a.frag_speed).is_equal_approx(-0.01, 0.001)


func test_implode_returns_to_alive_after_completion() -> void:
	var a := _make()
	a.sprite_loaded = true
	a.implode()
	for i in 200:
		a.tick()
		if a.state == Actor.STATE_ALIVE: break
	assert_int(a.state).is_equal(Actor.STATE_ALIVE)
