extends GdUnitTestSuite

# Verifies Bomber pursuit + bomb-drop burst, and the stationary Bomb actor,
# per bomber.monkey2 and bomb.monkey2.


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
	# Bombers spawn Bomb siblings via Actor.spawn pattern. Clean them up.
	for child in get_children():
		if child is Bomb:
			remove_child(child)
			child.free()


func _make_player(pos: Vector2 = Vector2(500, 200)) -> Player:
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.position = pos
	GameState.current_player = p
	return p


func _make_bomber(pos: Vector2 = Vector2(400, 200)) -> Bomber:
	var b := Bomber.new()
	add_child(b)
	auto_free(b)
	b.position = pos
	return b


# --- Bomber setup -------------------------------------------------------

func test_bomber_has_wrap_y_flag() -> void:
	# Source: flags = ACTOR_WRAPY (bomber.monkey2:14)
	var b := _make_bomber()
	assert_int(b.flags & Actor.FLAG_WRAP_Y).is_equal(Actor.FLAG_WRAP_Y)


func test_bomber_initial_velocity_x_is_one_to_two() -> void:
	# Source: velocity = Vec2f(Rnd(1,2), 0) — easy difficulty (bomber.monkey2:21)
	var b := _make_bomber()
	assert_float(abs(b.velocity.x)).is_between(1.0, 2.0)


# --- Altitude pursuit ---------------------------------------------------

func test_velocity_y_climbs_toward_player_when_player_below() -> void:
	# Source: dy = player.y - position.y. If dy>0 (player below), velocity.y = min(velocity.y + .01, 1.0)
	_make_player(Vector2(500, 300))
	var b := _make_bomber(Vector2(400, 200))
	b.velocity.y = 0.0
	b.tick()
	assert_float(b.velocity.y).is_equal_approx(0.01, 0.001)


func test_velocity_y_climbs_toward_player_when_player_above() -> void:
	# Source: If dy<0 (player above), velocity.y = max(velocity.y - .01, -1.0)
	_make_player(Vector2(500, 100))
	var b := _make_bomber(Vector2(400, 200))
	b.velocity.y = 0.0
	b.tick()
	assert_float(b.velocity.y).is_equal_approx(-0.01, 0.001)


func test_velocity_y_clamps_at_one_easy() -> void:
	# Easy difficulty caps velocity.y at ±1.0
	_make_player(Vector2(500, 1000))   # very far below
	var b := _make_bomber(Vector2(400, 200))
	b.velocity.y = 1.0
	b.tick()
	assert_float(b.velocity.y).is_equal_approx(1.0, 0.001)


# --- Bombing burst ------------------------------------------------------

func test_no_bomb_burst_when_player_vertically_far() -> void:
	# Source line 49: bombing starts only if inview AND abs(dy) < 32
	_make_player(Vector2(500, 500))           # 300 below the bomber
	var b := _make_bomber(Vector2(400, 200))
	b.in_view = true
	b.tick()
	assert_int(b.bombing).is_equal(0)


func test_bomb_burst_starts_when_player_within_32_vertical() -> void:
	# Source: bombing = Rnd(1,4) when inview AND abs(dy) < 32. Bomber's `in_view`
	# is recomputed from its render_x during _apply_motion, so the bomber must be
	# placed at a planet x that maps inside [0, VIEW_WIDTH). With scroll_x=0 and
	# VIEW_X=1360, x=1500 → render_x = 140 (within viewport).
	_make_player(Vector2(1500, 210))          # dy = 10, |dy| < 32
	var b := _make_bomber(Vector2(1500, 200))
	b.tick()
	assert_int(b.bombing).is_between(1, 4)


func test_bombing_does_not_start_when_not_in_view() -> void:
	_make_player(Vector2(500, 210))
	var b := _make_bomber(Vector2(400, 200))
	b.in_view = false                          # off-screen
	b.tick()
	assert_int(b.bombing).is_equal(0)


func test_bomb_is_spawned_when_bomb_timer_hits_zero() -> void:
	_make_player(Vector2(500, 210))
	var b := _make_bomber(Vector2(400, 200))
	b.in_view = true
	b.bombing = 2
	b.bomb_timer = 1
	b.tick()
	var bomb_count := 0
	for child in get_children():
		if child is Bomb:
			bomb_count += 1
	assert_int(bomb_count).is_equal(1)


func test_bomb_burst_drops_correct_number_then_stops() -> void:
	# bombing = 3 → drops 3 bombs in total, then bombing returns to 0.
	_make_player(Vector2(500, 210))
	var b := _make_bomber(Vector2(400, 200))
	b.in_view = true
	b.bombing = 3
	b.bomb_timer = 0
	# Run a generous number of ticks; bombs drop on bomb_timer-hit-zero.
	for i in 200:
		b.tick()
	assert_int(b.bombing).is_equal(0)
	var bomb_count := 0
	for child in get_children():
		if child is Bomb:
			bomb_count += 1
	assert_int(bomb_count).is_equal(3)


# --- Bomb actor ---------------------------------------------------------

func test_bomb_is_stationary() -> void:
	# Bomb has no OnUpdate override — uses Actor base, velocity stays at zero.
	var b := _make_bomber()
	var bomb := Bomb.new()
	bomb.setup(b)
	add_child(bomb)
	auto_free(bomb)
	assert_vector(bomb.velocity).is_equal_approx(Vector2.ZERO, Vector2(0.001, 0.001))


func test_bomb_destroys_after_300_ticks() -> void:
	# Source: Destroy(300) in constructor (bomb.monkey2:16) — schedules self-destruct.
	var b := _make_bomber()
	var bomb := Bomb.new()
	bomb.setup(b)
	add_child(bomb)
	auto_free(bomb)
	assert_int(bomb.destroy_timer).is_equal(300)


func test_bomb_inherits_bomber_position() -> void:
	var b := _make_bomber(Vector2(1234, 56))
	var bomb := Bomb.new()
	bomb.setup(b)
	add_child(bomb)
	auto_free(bomb)
	assert_vector(bomb.position).is_equal_approx(Vector2(1234, 56), Vector2(0.001, 0.001))
