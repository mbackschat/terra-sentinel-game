extends GdUnitTestSuite

# Verifies the Lander 4-state FSM per lander.monkey2.


func before_test() -> void:
	GameState.scroll_x = 0.0
	GameState.difficulty = 0.0
	ActorRegistry.reset()
	# Flat mountains at y=400.
	var m := PackedFloat32Array()
	m.resize(World.PLANET_WIDTH)
	for i in m.size():
		m[i] = 400.0
	World.mountains = m


func after_test() -> void:
	# Lander spawns a Mutant when it completes a pickup. Clean those up synchronously.
	for child in get_children():
		if child is Mutant or child is Bonus:
			remove_child(child)
			child.free()


func _make_lander() -> Lander:
	var l := Lander.new()
	add_child(l)
	auto_free(l)
	l.state = Actor.STATE_ALIVE   # bypass implode for FSM testing
	l.position = Vector2(500, 200)
	l.i_velocity = Vector2(1.0, 1.0)
	return l


func _make_humanoid(state: int = Humanoid.STATE_IDLE, pos: Vector2 = Vector2(550, 400)) -> Humanoid:
	var h := Humanoid.new()
	add_child(h)
	auto_free(h)
	h.state = state
	h.position = pos
	return h


# --- IDLE / HOMING transition --------------------------------------------

func test_lander_stays_idle_when_no_humanoids() -> void:
	var l := _make_lander()
	l.state = Lander.STATE_IDLE
	l.tick()
	assert_int(l.state).is_equal(Lander.STATE_IDLE)


func test_lander_transitions_to_homing_when_humanoid_present() -> void:
	var h := _make_humanoid(Humanoid.STATE_IDLE)
	var l := _make_lander()
	l.state = Lander.STATE_IDLE
	l.tick()
	assert_int(l.state).is_equal(Lander.STATE_HOMING)
	assert_that(l.humanoid).is_equal(h)


# --- HOMING / ATTACKING transition ---------------------------------------

func test_homing_transitions_to_attacking_when_close_enough_in_x() -> void:
	var h := _make_humanoid(Humanoid.STATE_IDLE, Vector2(500.5, 400))
	var l := _make_lander()
	l.position = Vector2(500.0, 200)
	l.i_velocity = Vector2(1.0, 1.0)
	l.humanoid = h
	l.state = Lander.STATE_HOMING
	# delta_x = 0.5 < i_velocity.x = 1.0 → ATTACKING
	l.tick()
	assert_int(l.state).is_equal(Lander.STATE_ATTACKING)
	assert_int(h.state).is_equal(Humanoid.STATE_UNDER_ATTACK)


func test_homing_aborts_if_humanoid_no_longer_idle() -> void:
	var h := _make_humanoid(Humanoid.STATE_UNDER_ATTACK)  # somebody else grabbed it
	var l := _make_lander()
	l.humanoid = h
	l.state = Lander.STATE_HOMING
	l.tick()
	assert_int(l.state).is_equal(Lander.STATE_IDLE)
	assert_that(l.humanoid).is_null()


# --- ATTACKING / PICKINGUP transition ------------------------------------

func test_attacking_transitions_to_pickingup_when_close_enough_in_y() -> void:
	# Source: position.y + image.Bounds.Bottom >= humanoid.position.y + humanoid.image.Bounds.Top - 4
	# Lander bounds.bottom = +8 (16-tall centered). Humanoid bounds.top = -8.
	# So check is: lander.y + 8 >= humanoid.y - 8 - 4 → lander.y >= humanoid.y - 20
	var h := _make_humanoid(Humanoid.STATE_UNDER_ATTACK, Vector2(500, 400))
	var l := _make_lander()
	l.position = Vector2(500, 390)  # 390 + 8 = 398 >= 400 - 8 - 4 = 388 ✓
	l.humanoid = h
	l.state = Lander.STATE_ATTACKING
	l.tick()
	assert_int(l.state).is_equal(Lander.STATE_PICKINGUP)
	assert_int(h.state).is_equal(Humanoid.STATE_PICKED_UP)


# --- PICKINGUP → spawn Mutant -------------------------------------------

func test_pickingup_at_top_of_screen_spawns_mutant_and_explodes_lander() -> void:
	var h := _make_humanoid(Humanoid.STATE_PICKED_UP, Vector2(500, 100))
	var l := _make_lander()
	l.position = Vector2(500, 5)   # near the top — sprite bounds.top = -8, so +bounds.top = -3 ≤ 0
	l.humanoid = h
	l.state = Lander.STATE_PICKINGUP
	# Move humanoid to top (position.y + bounds.top <= 0). Bounds.top for humanoid = -8.
	h.position.y = 5
	l.tick()
	# Lander should be in FRAGGING (explode) or DEAD; mutant count should be 1
	assert_int(ActorRegistry.count(Actor.TYPE_MUTANT)).is_equal(1)
	# Lander's explode() set state to FRAGGING
	assert_int(l.state).is_equal(Actor.STATE_FRAGGING)


# --- Lander dies mid-state, humanoid is released ------------------------

func test_killed_attacker_releases_humanoid_to_idle() -> void:
	var h := _make_humanoid(Humanoid.STATE_UNDER_ATTACK)
	var l := _make_lander()
	l.humanoid = h
	l.state = Lander.STATE_ATTACKING
	l.on_killed()
	assert_int(h.state).is_equal(Humanoid.STATE_IDLE)
	assert_that(h.lander).is_null()


func test_killed_pickup_drops_humanoid_into_falling() -> void:
	var h := _make_humanoid(Humanoid.STATE_PICKED_UP)
	var l := _make_lander()
	l.humanoid = h
	l.state = Lander.STATE_PICKINGUP
	l.on_killed()
	assert_int(h.state).is_equal(Humanoid.STATE_FALLING)
