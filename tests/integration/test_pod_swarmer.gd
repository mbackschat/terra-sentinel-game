extends GdUnitTestSuite

# Verifies Pod + Swarmer per pod.monkey2 and swarmer.monkey2.
# The Pod is a slow drifter that bursts into 8 Swarmers on death — the most dangerous
# kill in the game.


func before_test() -> void:
	GameState.scroll_x = 0.0
	GameState.difficulty = 0.0
	ActorRegistry.reset()


func after_test() -> void:
	# Pods spawn Swarmer siblings on death. Free anything stray.
	for child in get_children():
		if child is Swarmer:
			remove_child(child)
			child.free()


# --- Pod ----------------------------------------------------------------

func test_pod_has_wrap_y_flag() -> void:
	# Source: flags = ACTOR_WRAPY (pod.monkey2:13)
	var p := Pod.new()
	add_child(p)
	auto_free(p)
	assert_int(p.flags & Actor.FLAG_WRAP_Y).is_equal(Actor.FLAG_WRAP_Y)


func test_pod_velocity_x_visible_drift() -> void:
	# Defender pods meander visibly. velocity.x stays within ±0.5 px/tick and across
	# spawns reaches a clearly-visible magnitude. The old verbatim ±0.002 was
	# ~7 px/minute — invisible — so we assert at least one sample exceeds 0.05.
	var any_visible := false
	for i in 50:
		var p := Pod.new()
		add_child(p)
		auto_free(p)
		assert_float(p.velocity.x).is_between(-0.5, 0.5)
		if absf(p.velocity.x) > 0.05:
			any_visible = true
	assert_bool(any_visible).is_true()


func test_pod_velocity_y_visible_drift() -> void:
	# Same contract on the vertical axis. The upstream Monkey 2 source had a
	# duplicate velocity.x assignment (pod.monkey2:18-19) that left velocity.y at 0,
	# so pods only drifted horizontally; we give them a real, visible 2D drift.
	var any_visible := false
	for i in 50:
		var p := Pod.new()
		add_child(p)
		auto_free(p)
		assert_float(p.velocity.y).is_between(-0.5, 0.5)
		if absf(p.velocity.y) > 0.05:
			any_visible = true
	assert_bool(any_visible).is_true()


func test_pod_killed_spawns_exactly_eight_swarmers() -> void:
	# Source pod.monkey2:23-31 — `For Local i:=0 Until 8` → 8 Swarmers, then Super.OnKilled (Explode).
	var p := Pod.new()
	add_child(p)
	auto_free(p)
	p.position = Vector2(500, 200)
	p.on_killed()
	var swarmer_count := 0
	for child in get_children():
		if child is Swarmer:
			swarmer_count += 1
	assert_int(swarmer_count).is_equal(8)


func test_pod_killed_transitions_to_fragging() -> void:
	# Super.OnKilled in Actor calls Explode which sets state to STATE_FRAGGING.
	var p := Pod.new()
	add_child(p)
	auto_free(p)
	p.on_killed()
	assert_int(p.state).is_equal(Actor.STATE_FRAGGING)


# --- Swarmer ------------------------------------------------------------

func test_swarmer_has_wrap_y_flag() -> void:
	# Source: flags = ACTOR_WRAPY (swarmer.monkey2:11)
	var s := Swarmer.new()
	add_child(s)
	auto_free(s)
	assert_int(s.flags & Actor.FLAG_WRAP_Y).is_equal(Actor.FLAG_WRAP_Y)


func test_swarmer_inherits_pod_position_when_given() -> void:
	# Source: If pod, position = pod.position (swarmer.monkey2:15-19).
	var p := Pod.new()
	add_child(p)
	auto_free(p)
	p.position = Vector2(1234, 56)
	var s := Swarmer.new()
	s.setup(p)
	add_child(s)
	auto_free(s)
	assert_vector(s.position).is_equal_approx(Vector2(1234, 56), Vector2(0.001, 0.001))


func test_swarmer_has_unit_magnitude_velocity() -> void:
	# Source: velocity = RndVelocity() (default magnitude 1.0) — swarmer.monkey2:21.
	var s := Swarmer.new()
	s.setup(null)
	add_child(s)
	auto_free(s)
	assert_float(s.velocity.length()).is_equal_approx(1.0, 0.01)


func test_swarmer_random_position_when_no_pod() -> void:
	var s := Swarmer.new()
	s.setup(null)
	add_child(s)
	auto_free(s)
	assert_float(s.position.x).is_between(0.0, float(World.PLANET_WIDTH))
