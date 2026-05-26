extends GdUnitTestSuite

# Verifies Player input + scoring per player.monkey2.
# Inputs are simulated via Input.action_press/release, then we call tick().

const _ALL_ACTIONS: Array[StringName] = [
	&"thrust", &"reverse", &"fire", &"pitch_up", &"pitch_down", &"start_game",
]


func _make() -> Player:
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.restart()   # initializes position, velocity, direction, debounce flags
	# Source quirk: restart() sets reverse_held=true and fire_held=true to swallow any
	# key held at game start. Run one tick with no input to clear them so press events
	# register as rising edges from this point forward.
	p.tick()
	return p


func before_test() -> void:
	GameState.scroll_x = 0.0
	GameState.difficulty = 0.0
	ActorRegistry.reset()
	# Make sure no stale action presses linger between tests
	for a in _ALL_ACTIONS:
		if Input.is_action_pressed(a):
			Input.action_release(a)


func after_test() -> void:
	# Player._spawn_lazer adds Lazer nodes as siblings of Player. They aren't
	# tracked by auto_free, so collect and free them here. Synchronous free()
	# is required because GdUnit4 counts orphans before deferred queue_free runs.
	for child in get_children():
		if child is Lazer or child is Bonus:
			remove_child(child)
			child.free()


# --- Thrust --------------------------------------------------------------

func test_thrust_accelerates_velocity_x() -> void:
	var p := _make()
	Input.action_press(&"thrust")
	for i in 60:
		p.tick()
	Input.action_release(&"thrust")
	# direction=1, target=10, lerp 0.025/frame. After 60 frames velocity is well above 0
	# but still well below 10.
	assert_float(p.velocity.x).is_greater(0.5)
	assert_float(p.velocity.x).is_less(10.0)


func test_thrust_release_decays_velocity_x() -> void:
	var p := _make()
	p.velocity.x = 5.0
	p.tick()   # one tick with no input -> velocity *= 0.99
	assert_float(p.velocity.x).is_equal_approx(5.0 * 0.99, 0.01)


# --- Pitch ---------------------------------------------------------------

func test_pitch_up_lerps_velocity_y_to_minus_4() -> void:
	var p := _make()
	Input.action_press(&"pitch_up")
	for i in 30:
		p.tick()
	Input.action_release(&"pitch_up")
	# 0.2 lerp toward -4 — converges quickly
	assert_float(p.velocity.y).is_less(-3.0)


func test_pitch_down_lerps_velocity_y_to_plus_4() -> void:
	var p := _make()
	Input.action_press(&"pitch_down")
	for i in 30:
		p.tick()
	Input.action_release(&"pitch_down")
	assert_float(p.velocity.y).is_greater(3.0)


func test_pitch_release_decays_velocity_y_fast() -> void:
	var p := _make()
	p.velocity.y = 4.0
	p.tick()
	assert_float(p.velocity.y).is_equal_approx(4.0 * 0.3, 0.01)


# --- Reverse (debounced rising edge) -------------------------------------

func test_reverse_press_flips_direction_once() -> void:
	var p := _make()
	assert_float(p.direction).is_equal(1.0)
	Input.action_press(&"reverse")
	p.tick()
	assert_float(p.direction).is_equal(-1.0)
	# Hold reverse a few more frames — must NOT flip back
	p.tick()
	p.tick()
	assert_float(p.direction).is_equal(-1.0)
	Input.action_release(&"reverse")


func test_reverse_release_then_press_flips_again() -> void:
	var p := _make()
	Input.action_press(&"reverse")
	p.tick()
	Input.action_release(&"reverse")
	p.tick()
	Input.action_press(&"reverse")
	p.tick()
	assert_float(p.direction).is_equal(1.0)
	Input.action_release(&"reverse")


func test_reverse_toggles_x_flip_image_flag() -> void:
	var p := _make()
	assert_int(p.flags & Actor.FLAG_X_FLIP_IMAGE).is_equal(0)
	Input.action_press(&"reverse")
	p.tick()
	assert_int(p.flags & Actor.FLAG_X_FLIP_IMAGE).is_equal(Actor.FLAG_X_FLIP_IMAGE)
	Input.action_release(&"reverse")


# --- Fire (debounced) ----------------------------------------------------

func test_fire_press_increments_lazer_count() -> void:
	var p := _make()
	var before: int = p.lazers_fired
	Input.action_press(&"fire")
	p.tick()
	assert_int(p.lazers_fired).is_equal(before + 1)
	Input.action_release(&"fire")


func test_fire_hold_only_fires_once() -> void:
	var p := _make()
	Input.action_press(&"fire")
	for i in 30:
		p.tick()
	assert_int(p.lazers_fired).is_equal(1)
	Input.action_release(&"fire")


func test_fire_release_then_press_fires_again() -> void:
	var p := _make()
	Input.action_press(&"fire")
	p.tick()
	Input.action_release(&"fire")
	p.tick()
	Input.action_press(&"fire")
	p.tick()
	assert_int(p.lazers_fired).is_equal(2)
	Input.action_release(&"fire")


# --- Scoring + extra life every 10k --------------------------------------

func test_add_points_increments_score() -> void:
	var p := _make()
	p.add_points(150)
	assert_int(p.score).is_equal(150)


func test_add_points_below_10k_no_extra_life() -> void:
	var p := _make()
	var lives_before: int = p.lives
	p.add_points(9_999)
	assert_int(p.lives).is_equal(lives_before)


func test_add_points_crossing_10k_grants_extra_life() -> void:
	var p := _make()
	p.score = 9_990
	var lives_before: int = p.lives
	p.add_points(150)   # 10_140 — crosses the 10_000 boundary
	assert_int(p.lives).is_equal(lives_before + 1)


func test_add_points_within_same_10k_band_no_extra_life() -> void:
	var p := _make()
	p.score = 10_140
	var lives_before: int = p.lives
	p.add_points(150)   # still within 10k-20k band
	assert_int(p.lives).is_equal(lives_before)


func test_add_points_huge_jump_grants_one_life_per_10k() -> void:
	# Per source: lives += 1 if score/10000 changes. Single increment per add_points call,
	# not multiple, but the band can change by more than one.
	var p := _make()
	p.score = 0
	var lives_before: int = p.lives
	p.add_points(25_000)
	assert_int(p.lives).is_equal(lives_before + 1)
