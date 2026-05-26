extends GdUnitTestSuite

# Tier 2 — Smart Bomb: screen-clearing panic mechanic ported from Williams
# Defender (1980). One press destroys every in-view non-humanoid enemy, awards
# their points, and decrements the counter. +1 awarded on every 10,000-point
# band crossing (same threshold as the +1 life). Starts at 3.
# See docs/waves.md §8.6 step 4.


const _ALL_ACTIONS: Array[StringName] = [
	&"thrust", &"reverse", &"fire", &"pitch_up", &"pitch_down", &"start_game",
	&"hyperspace", &"smart_bomb",
]


func _make_player() -> Player:
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.restart()
	p.tick()
	GameState.current_player = p
	# Ensure the player itself is registered so we can `count(TYPE_PLAYER)` below if needed.
	ActorRegistry.register(Actor.TYPE_PLAYER)
	return p


func _spawn_lander() -> Lander:
	var l := Lander.new()
	add_child(l)
	auto_free(l)
	l.in_view = true
	return l


func _spawn_mutant() -> Mutant:
	var m := Mutant.new()
	m.setup(null)
	add_child(m)
	auto_free(m)
	m.in_view = true
	return m


func _spawn_humanoid() -> Humanoid:
	var h := Humanoid.new()
	add_child(h)
	auto_free(h)
	h.in_view = true
	return h


func before_test() -> void:
	GameState.scroll_x = 0.0
	GameState.difficulty = 0.0
	GameState.current_player = null
	ActorRegistry.reset()
	for a in _ALL_ACTIONS:
		if Input.is_action_pressed(a):
			Input.action_release(a)
	# Install the points table so kill scoring works.
	var main := Main.new()
	main._install_actor_points()
	main.free()


func after_test() -> void:
	# Player._spawn_lazer adds Lazer nodes as siblings; smart bomb doesn't spawn
	# but a Mutant->Bullet path could. Be defensive.
	for child in get_children():
		if child is Lazer or child is Bonus or child is Bullet or child is Mutant:
			remove_child(child)
			child.free()


# --- Starting state ----------------------------------------------------

func test_player_starts_with_three_smart_bombs() -> void:
	var p := _make_player()
	assert_int(p.smart_bombs).is_equal(3)


func test_restart_persists_smart_bombs_across_waves() -> void:
	# Defender 1980 keeps Smart Bombs across wave transitions and player respawns.
	# Only a brand-new game resets the count (handled by Main._start_playing).
	var p := _make_player()
	p.smart_bombs = 1
	p.restart()
	assert_int(p.smart_bombs).is_equal(1)


func test_restart_persists_zero_smart_bombs() -> void:
	# Symmetric to the above: if you used them all up, restart doesn't grant any.
	var p := _make_player()
	p.smart_bombs = 0
	p.restart()
	assert_int(p.smart_bombs).is_equal(0)


# --- Kill behaviour ----------------------------------------------------

func test_fire_smart_bomb_kills_in_view_enemies() -> void:
	var p := _make_player()
	var l := _spawn_lander()
	p.fire_smart_bomb()
	assert_int(l.state).is_equal(Actor.STATE_FRAGGING)


func test_fire_smart_bomb_kills_lander_in_homing_state() -> void:
	# Regression: Lander uses a subclass state machine (STATE_IDLE=1, STATE_HOMING=2,
	# STATE_ATTACKING=3, STATE_PICKINGUP=4). A naive `state == STATE_ALIVE` filter
	# would only kill IDLE landers and spare every dangerous abductor — exactly the
	# opposite of what a panic button should do.
	var p := _make_player()
	var l := _spawn_lander()
	l.state = Lander.STATE_HOMING
	p.fire_smart_bomb()
	assert_int(l.state).is_equal(Actor.STATE_FRAGGING)


func test_fire_smart_bomb_kills_lander_in_pickingup_state() -> void:
	var p := _make_player()
	var l := _spawn_lander()
	l.state = Lander.STATE_PICKINGUP
	p.fire_smart_bomb()
	assert_int(l.state).is_equal(Actor.STATE_FRAGGING)


func test_fire_smart_bomb_skips_already_dead_or_fragging() -> void:
	# Doubly-killing an actor would double-score it. Make sure already-dying enemies
	# (STATE_FRAGGING = -1) and dead enemies (STATE_DEAD = 0) are skipped.
	var p := _make_player()
	var l := _spawn_lander()
	l.state = Actor.STATE_FRAGGING
	var score_before := p.score
	p.fire_smart_bomb()
	# Lander stays in fragging (we didn't change its state) and no points were awarded for it.
	assert_int(p.score).is_equal(score_before)


func test_fire_smart_bomb_does_not_kill_off_view_enemies() -> void:
	var p := _make_player()
	var l := _spawn_lander()
	l.in_view = false   # off-screen — should survive
	p.fire_smart_bomb()
	assert_int(l.state).is_equal(Actor.STATE_ALIVE)


func test_fire_smart_bomb_does_not_kill_humanoids() -> void:
	var p := _make_player()
	var h := _spawn_humanoid()
	p.fire_smart_bomb()
	assert_int(h.state).is_not_equal(Actor.STATE_FRAGGING)
	assert_int(h.state).is_not_equal(Actor.STATE_DEAD)


func test_fire_smart_bomb_awards_points_per_kill() -> void:
	var p := _make_player()
	_spawn_lander()    # 150 pts
	_spawn_mutant()    # 150 pts
	var score_before := p.score
	p.fire_smart_bomb()
	assert_int(p.score).is_equal(score_before + 150 + 150)


# --- Counter & no-op ---------------------------------------------------

func test_fire_smart_bomb_decrements_counter() -> void:
	var p := _make_player()
	var before := p.smart_bombs
	_spawn_lander()
	p.fire_smart_bomb()
	assert_int(p.smart_bombs).is_equal(before - 1)


func test_fire_smart_bomb_noop_when_count_zero() -> void:
	var p := _make_player()
	p.smart_bombs = 0
	var l := _spawn_lander()
	p.fire_smart_bomb()
	assert_int(p.smart_bombs).is_equal(0)
	assert_int(l.state).is_equal(Actor.STATE_ALIVE)


# --- 10k band crossing restocks both life and bomb ----------------------

func test_add_points_grants_smart_bomb_on_10k_crossing() -> void:
	var p := _make_player()
	p.score = 9_900
	var bombs_before := p.smart_bombs
	var lives_before := p.lives
	p.add_points(150)   # crosses 10,000
	assert_int(p.smart_bombs).is_equal(bombs_before + 1)
	assert_int(p.lives).is_equal(lives_before + 1)


func test_add_points_no_smart_bomb_when_band_unchanged() -> void:
	var p := _make_player()
	p.score = 100
	var bombs_before := p.smart_bombs
	p.add_points(150)   # 100 -> 250, no band crossing
	assert_int(p.smart_bombs).is_equal(bombs_before)


# --- Input wiring -------------------------------------------------------

func test_smart_bomb_action_triggers_on_press() -> void:
	var p := _make_player()
	var l := _spawn_lander()
	Input.action_press(&"smart_bomb")
	# Tick once to register the rising edge.
	for _i in 3:
		p.tick()
	Input.action_release(&"smart_bomb")
	assert_int(l.state).is_equal(Actor.STATE_FRAGGING)
	assert_int(p.smart_bombs).is_equal(2)


func test_smart_bomb_held_does_not_chain_fire() -> void:
	var p := _make_player()
	# Hold down smart_bomb and tick many times — should fire once on rising edge,
	# then stop, leaving 2 bombs remaining (not 0).
	Input.action_press(&"smart_bomb")
	for _i in 10:
		_spawn_lander()
		p.tick()
	Input.action_release(&"smart_bomb")
	assert_int(p.smart_bombs).is_equal(2)
