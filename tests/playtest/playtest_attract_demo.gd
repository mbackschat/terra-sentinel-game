extends GdUnitTestSuite

# Playtests for the attract-mode demo. See docs/plans/attract-demo-plan.md.
#
# All tests shorten DEMO_IDLE_THRESHOLD_SEC to 0.1 so the idle-trigger fires in a
# handful of physics ticks instead of ~10 wallclock seconds. Headless simulate_frames
# advances ~0.4 physics ticks per call, so 0.1s ≈ 6 ticks ≈ 15 sim_frames.

const MAIN_SCENE: String = "res://main/Main.tscn"
const DEMO_THRESHOLD_TEST: float = 0.1


func before_test() -> void:
	PlaytestHelper.reset_input_state()


# Helper — boot Main, shorten the idle threshold, wait for DEMO entry.
func _start_demo(runner) -> Main:
	await runner.simulate_frames(4)
	var main: Main = runner.scene() as Main
	main.DEMO_IDLE_THRESHOLD_SEC = DEMO_THRESHOLD_TEST
	var entered: bool = await PlaytestHelper.wait_for(
		runner, func() -> bool: return main.mode == Main.GameMode.DEMO, 300)
	assert_bool(entered).is_true()
	return main


func test_demo_enters_after_idle_timeout() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	assert_int(main.mode).is_equal(Main.GameMode.DEMO)
	assert_bool(main.player.is_bot()).is_true()
	assert_bool(main.player.invincible).is_true()
	assert_bool(GameState.demo_active).is_true()
	assert_bool(Audio.demo_mute).is_true()
	# Title overlay stays visible at 30% during demo (Step 3 polish).
	assert_bool(main.title_screen.visible).is_true()
	assert_float(main.title_screen.modulate.a).is_between(0.25, 0.35)


func test_demo_exits_on_start_game_pressed() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	# Press start_game while in DEMO.
	Input.action_press("start_game")
	await runner.simulate_frames(12)
	Input.action_release("start_game")
	await runner.simulate_frames(8)
	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)
	assert_bool(main.player.is_bot()).is_false()
	assert_bool(GameState.demo_active).is_false()
	assert_bool(Audio.demo_mute).is_false()
	assert_int(main.player.score).is_equal(0)
	# Lives: _reset_player_state sets 3; start_new_game then decrements via
	# the player_killed flag for its first restart, leaving 2. Same as a
	# normal title → playing transition.
	assert_int(main.player.lives).is_equal(2)
	assert_int(main.player.smart_bombs).is_equal(Player.SMART_BOMB_START_COUNT)


func test_demo_bot_fires_lazers_periodically() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	var before: int = main.player.lazers_fired
	# 3 seconds of physics. Step 2's AI only fires when aligned, so the count
	# varies with spawn RNG. Assert >= 1 to robustly verify the bot fires at
	# all; the unit test covers cadence math.
	await runner.simulate_frames(450)
	assert_int(main.player.lazers_fired - before).is_greater_equal(1)


func test_demo_bot_does_not_die() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	# Run ~5 seconds of physics. Bot is invincible so STATE_ALIVE should hold.
	await runner.simulate_frames(750)
	assert_int(main.player.state).is_equal(Actor.STATE_ALIVE)


func test_demo_does_not_enter_space_mode() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	# Nuke every humanoid in one frame — would normally trigger Space mode.
	for node in main.get_tree().get_nodes_in_group(ActorRegistry._group_name_for(Actor.TYPE_HUMANOID)):
		var h: Humanoid = node as Humanoid
		if h != null and h.state > 0:
			h.explode()
	# Give WaveManager a few ticks to respawn replacements.
	await runner.simulate_frames(300)
	assert_bool(GameState.in_space_mode).is_false()
	assert_int(GameState.active_humanoids).is_greater_equal(10)


# --- Step 2: heuristic AI + lead firing --------------------------------

# Helper — clear the playfield to a clean single-target scenario.
func _clear_for_targeted_test(main: Main) -> void:
	PlaytestHelper.clear_all_enemies(main.actors_root)
	GameState.landers_to_warp = 0
	# Temporarily disable demo top-up so test-scoped enemies aren't joined by respawns.
	GameState.demo_active = false


func test_bot_kills_lander_in_view_within_5_seconds() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	_clear_for_targeted_test(main)
	var lander := PlaytestHelper.spawn_into(main.actors_root, Lander) as Lander
	lander.position = Vector2(main.player.position.x + 200, main.player.position.y)
	lander.velocity = Vector2.ZERO
	lander.state = Lander.STATE_IDLE
	# weakref avoids the "Lambda capture freed" stderr log: a direct lambda
	# capture holds a strong reference that turns into "passed null instead"
	# when the lander is freed mid-wait. WeakRef.get_ref() returns null cleanly.
	var lander_ref: WeakRef = weakref(lander)
	var killed: bool = await PlaytestHelper.wait_for(
		runner,
		func() -> bool:
			var l: Lander = lander_ref.get_ref() as Lander
			return l == null or l.state <= 0,
		1500)
	assert_bool(killed).is_true()


func test_bot_intercepts_falling_humanoid() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	_clear_for_targeted_test(main)
	# Use an existing humanoid (the demo spawns 10 at start) — convert one to FALLING.
	var humanoid: Humanoid = PlaytestHelper.find_first_actor(
		main.get_tree(), Actor.TYPE_HUMANOID) as Humanoid
	assert_object(humanoid).is_not_null()
	humanoid.position = Vector2(main.player.position.x + 80, main.player.position.y - 40)
	humanoid.velocity = Vector2(0, 1)
	humanoid.state = Humanoid.STATE_FALLING
	# Wait for any terminal state — RESCUED (caught), IDLE (delivered), or destroyed.
	# weakref avoids the "Lambda capture freed" stderr noise; see kills_lander test.
	var humanoid_ref: WeakRef = weakref(humanoid)
	var done: bool = await PlaytestHelper.wait_for(
		runner,
		func() -> bool:
			var h: Humanoid = humanoid_ref.get_ref() as Humanoid
			if h == null:
				return true
			return h.state == Humanoid.STATE_RESCUED \
				or h.state == Humanoid.STATE_IDLE \
				or h.state <= 0,
		1500)
	assert_bool(done).is_true()


func test_bot_select_target_prefers_pickingup_lander_over_closer_idle() -> void:
	# Direct _select_target test — deterministic. Without priority, the closer
	# IDLE would win on distance; the priority queue overrides that. PICKINGUP
	# needs a linked humanoid in PICKED_UP state to satisfy Lander.on_update.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	_clear_for_targeted_test(main)
	var lander_idle := PlaytestHelper.spawn_into(main.actors_root, Lander) as Lander
	lander_idle.position = Vector2(main.player.position.x + 50, main.player.position.y)
	lander_idle.velocity = Vector2.ZERO
	lander_idle.state = Lander.STATE_IDLE
	var lander_pickup := PlaytestHelper.spawn_into(main.actors_root, Lander) as Lander
	lander_pickup.position = Vector2(main.player.position.x + 800, main.player.position.y)
	lander_pickup.velocity = Vector2.ZERO
	# Link a humanoid in PICKED_UP state so the lander's on_update doesn't crash.
	var pickup_target: Humanoid = PlaytestHelper.find_first_actor(
		main.get_tree(), Actor.TYPE_HUMANOID) as Humanoid
	assert_object(pickup_target).is_not_null()
	pickup_target.position = Vector2(main.player.position.x + 800, main.player.position.y + 50)
	pickup_target.velocity = Vector2.ZERO
	pickup_target.state = Humanoid.STATE_PICKED_UP
	pickup_target.lander = lander_pickup
	lander_pickup.humanoid = pickup_target
	lander_pickup.state = Lander.STATE_PICKINGUP
	# One tick so group membership settles.
	await runner.simulate_frames(8)
	var selected: Actor = main.player.bot_controller._select_target(main.player)
	assert_object(selected).is_equal(lander_pickup)


func test_bot_kills_moving_mutant() -> void:
	# Mutant has live pursuit AI — velocity changes each tick. Bot's lead-firing
	# math needs to handle a non-static target. Generous timeout because the
	# heuristic isn't perfect.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	_clear_for_targeted_test(main)
	var mutant := PlaytestHelper.spawn_into(main.actors_root, Mutant) as Mutant
	mutant.position = Vector2(main.player.position.x + 250, main.player.position.y - 30)
	mutant.velocity = Vector2(0, 2)
	mutant.state = Actor.STATE_ALIVE
	# weakref avoids the "Lambda capture freed" stderr noise; see kills_lander test.
	var mutant_ref: WeakRef = weakref(mutant)
	var killed: bool = await PlaytestHelper.wait_for(
		runner,
		func() -> bool:
			var m: Mutant = mutant_ref.get_ref() as Mutant
			return m == null or m.state <= 0,
		2500)
	assert_bool(killed).is_true()


# --- Step 3: humanoid rescue priority + title overlay polish -----------

func test_bot_select_target_prefers_falling_humanoid_over_attacking_lander() -> void:
	# Step 3 bumps Humanoid STATE_FALLING above Lander STATE_ATTACKING in the
	# priority queue. Set both up — FALLING humanoid far, ATTACKING lander close.
	# Without the priority bump, the closer lander would win; with the bump, the
	# falling rescue takes precedence.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	_clear_for_targeted_test(main)
	# ATTACKING lander needs a linked humanoid in UNDER_ATTACK to be valid.
	var lander_attacking := PlaytestHelper.spawn_into(main.actors_root, Lander) as Lander
	lander_attacking.position = Vector2(main.player.position.x + 50, main.player.position.y)
	lander_attacking.velocity = Vector2.ZERO
	var attack_target: Humanoid = PlaytestHelper.find_first_actor(
		main.get_tree(), Actor.TYPE_HUMANOID) as Humanoid
	attack_target.position = Vector2(main.player.position.x + 50, main.player.position.y + 60)
	attack_target.velocity = Vector2.ZERO
	attack_target.state = Humanoid.STATE_UNDER_ATTACK
	attack_target.lander = lander_attacking
	lander_attacking.humanoid = attack_target
	lander_attacking.state = Lander.STATE_ATTACKING
	# FALLING humanoid far away — would lose on distance, wins on priority.
	var humanoids: Array = main.get_tree().get_nodes_in_group(
		ActorRegistry._group_name_for(Actor.TYPE_HUMANOID))
	var falling_humanoid: Humanoid = null
	for h_node in humanoids:
		var h: Humanoid = h_node as Humanoid
		if h != null and h != attack_target and h.state == Humanoid.STATE_IDLE:
			falling_humanoid = h
			break
	assert_object(falling_humanoid).is_not_null()
	falling_humanoid.position = Vector2(main.player.position.x + 800, main.player.position.y - 30)
	falling_humanoid.velocity = Vector2(0, 1)
	falling_humanoid.state = Humanoid.STATE_FALLING
	await runner.simulate_frames(8)
	var selected: Actor = main.player.bot_controller._select_target(main.player)
	assert_object(selected).is_equal(falling_humanoid)


func test_title_overlay_dimmed_during_demo() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await _start_demo(runner)
	# Title stays visible at 30% opacity while demo runs.
	assert_bool(main.title_screen.visible).is_true()
	assert_float(main.title_screen.modulate.a).is_between(0.25, 0.35)
	assert_bool(main.title_screen.demo_overlay).is_true()
	# Press start_game; on exit the overlay is restored to full opacity.
	Input.action_press("start_game")
	await runner.simulate_frames(12)
	Input.action_release("start_game")
	await runner.simulate_frames(8)
	assert_float(main.title_screen.modulate.a).is_equal_approx(1.0, 0.01)
	assert_bool(main.title_screen.demo_overlay).is_false()
