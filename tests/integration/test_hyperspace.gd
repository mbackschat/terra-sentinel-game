extends GdUnitTestSuite

# Tier 2 — Hyperspace: random-teleport panic mechanic ported from Williams Defender (1980).
# Player.hyperspace() randomises position, zeros velocity, and starts a 60-tick
# invuln window (separate from the F1 debug `invincible` flag so neither clobbers
# the other). See docs/waves.md §8.6 step 3 and docs/plans/defender-fidelity-plan.md.


const _ALL_ACTIONS: Array[StringName] = [
	&"thrust", &"reverse", &"fire", &"pitch_up", &"pitch_down", &"start_game",
	&"hyperspace",
]


func _make() -> Player:
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.restart()
	p.tick()
	return p


func before_test() -> void:
	GameState.scroll_x = 0.0
	GameState.difficulty = 0.0
	ActorRegistry.reset()
	for a in _ALL_ACTIONS:
		if Input.is_action_pressed(a):
			Input.action_release(a)


func after_test() -> void:
	# Mirror test_player.gd cleanup — hyperspace doesn't spawn siblings but be safe.
	for child in get_children():
		if child is Lazer or child is Bonus:
			remove_child(child)
			child.free()


# --- Position change ----------------------------------------------------

func test_hyperspace_changes_player_position() -> void:
	var p := _make()
	# Restart drops the player at center; hyperspace should pick a new random spot.
	var start := p.position
	# Repeat-fire a few times in case randf happens to land on the start (vanishingly
	# rare, but deterministic guards beat flake later).
	var moved := false
	for i in 5:
		p.hyperspace()
		if p.position != start:
			moved = true
			break
	assert_bool(moved).is_true()


func test_hyperspace_zeroes_velocity() -> void:
	var p := _make()
	p.velocity = Vector2(10.0, -3.0)
	p.hyperspace()
	assert_vector(p.velocity).is_equal(Vector2.ZERO)


# --- Invulnerability window --------------------------------------------

func test_hyperspace_starts_invuln_counter() -> void:
	var p := _make()
	assert_int(p.hyperspace_invuln_ticks).is_equal(0)
	p.hyperspace()
	assert_int(p.hyperspace_invuln_ticks).is_equal(Player.HYPERSPACE_INVULN_TICKS)


func test_hyperspace_invuln_counts_down_per_tick() -> void:
	var p := _make()
	p.hyperspace()
	var before := p.hyperspace_invuln_ticks
	p.tick()
	assert_int(p.hyperspace_invuln_ticks).is_equal(before - 1)


func test_hyperspace_invuln_expires_after_window() -> void:
	var p := _make()
	p.hyperspace()
	for _i in Player.HYPERSPACE_INVULN_TICKS + 10:
		p.tick()
	assert_int(p.hyperspace_invuln_ticks).is_equal(0)


# --- F1 debug invincibility is independent ------------------------------

func test_hyperspace_does_not_clobber_debug_invincible() -> void:
	# Critical: the F1 debug toggle and the hyperspace invuln window must not
	# interact. If you toggled debug invincibility on, hyperspacing must NOT
	# turn it off when the window expires.
	var p := _make()
	p.invincible = true   # simulate F1 toggle ON
	p.hyperspace()
	for _i in Player.HYPERSPACE_INVULN_TICKS + 10:
		p.tick()
	assert_bool(p.invincible).is_true()


# --- Collision uses the combined invuln ---------------------------------

func test_hyperspace_invuln_prevents_explode_on_collision() -> void:
	# During the hyperspace window the player should survive collisions.
	var p := _make()
	p.hyperspace()
	var lander := Lander.new()
	add_child(lander)
	auto_free(lander)
	p.on_collide(lander)
	assert_int(p.state).is_equal(Actor.STATE_ALIVE)


func test_player_explodes_after_hyperspace_invuln_expires() -> void:
	# Sanity: post-window the player is mortal again.
	var p := _make()
	p.hyperspace()
	for _i in Player.HYPERSPACE_INVULN_TICKS + 5:
		p.tick()
	var lander := Lander.new()
	add_child(lander)
	auto_free(lander)
	p.on_collide(lander)
	assert_int(p.state).is_not_equal(Actor.STATE_ALIVE)


# --- Input wiring -------------------------------------------------------

func test_hyperspace_action_triggers_on_press() -> void:
	# Rising-edge poll in on_update — pressing hyperspace should call hyperspace().
	var p := _make()
	var start := p.position
	Input.action_press(&"hyperspace")
	# A few ticks of held input should produce exactly ONE teleport (rising-edge).
	for _i in 5:
		p.tick()
	Input.action_release(&"hyperspace")
	assert_bool(p.position != start or p.hyperspace_invuln_ticks > 0).is_true()


func test_hyperspace_held_does_not_chain_fire() -> void:
	# Holding the key should not retrigger hyperspace until released and pressed again.
	var p := _make()
	Input.action_press(&"hyperspace")
	p.tick()                          # first rising edge — fires
	var ticks_after_first := p.hyperspace_invuln_ticks
	for _i in 10:                     # still held — should NOT fire again
		p.tick()
	Input.action_release(&"hyperspace")
	# If chaining happened, the counter would be reset to the max each tick.
	# With proper rising-edge debounce it just counts down.
	assert_int(p.hyperspace_invuln_ticks).is_less(ticks_after_first)
