extends GdUnitTestSuite

# Playtest: Pod → 8 Swarmers burst on kill (Step 9).
# The most dangerous trade in the game — a Pod is worth 1000 points but
# spawns 8 Swarmers that wrap top/bottom and persist until killed.

const MAIN_SCENE: String = "res://main/Main.tscn"


func test_killing_a_pod_spawns_exactly_8_swarmers() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	# Spawn a Pod and immediately kill it. The Pod's on_killed runs the swarmer burst.
	var pod := PlaytestHelper.spawn_into(main.actors_root, Pod) as Pod
	pod.position = Vector2(1500, 200)
	await runner.simulate_frames(2)

	# Verify pre-kill state
	assert_int(PlaytestHelper.count_actors(Actor.TYPE_POD)).is_equal(1)
	assert_int(PlaytestHelper.count_actors(Actor.TYPE_SWARMER)).is_equal(0)

	# Trigger on_killed (equivalent to a lazer hit). Source: pod.monkey2:23-31.
	pod.on_killed()
	await runner.simulate_frames(2)

	assert_int(PlaytestHelper.count_actors(Actor.TYPE_SWARMER)).is_equal(8)
	PlaytestHelper.take_screenshot(main.get_viewport(), "pod_burst_swarmers")


func test_swarmers_inherit_pod_position_at_burst_time() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	var pod := PlaytestHelper.spawn_into(main.actors_root, Pod) as Pod
	pod.position = Vector2(1234, 56)
	pod.on_killed()
	await runner.simulate_frames(1)

	# Each Swarmer starts at the Pod's position before its random velocity kicks in.
	# After one tick they may have moved by ~1px, so we check approximate match.
	var swarmers := PlaytestHelper.find_all_actors(get_tree(), Actor.TYPE_SWARMER)
	for s_node in swarmers:
		var s := s_node as Swarmer
		assert_float(s.position.x).is_between(1232.0, 1236.0)
		assert_float(s.position.y).is_between(54.0, 58.0)


func test_swarmers_have_unit_magnitude_velocity() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	var pod := PlaytestHelper.spawn_into(main.actors_root, Pod) as Pod
	pod.on_killed()
	await runner.simulate_frames(1)

	var swarmers := PlaytestHelper.find_all_actors(get_tree(), Actor.TYPE_SWARMER)
	for s_node in swarmers:
		var s := s_node as Swarmer
		# Source: velocity = RndVelocity() = unit vector. Tolerance for tick drift.
		assert_float(s.velocity.length()).is_equal_approx(1.0, 0.05)


func test_pod_velocity_integrates_into_position() -> void:
	# A pod's drift velocity must actually move it in the real physics loop (proves
	# the meander is observable in-game, not just stored). Fix the velocity to a
	# known 0.5 px/tick and confirm the pod travels a clearly-visible distance.
	# (simulate_frames is not 1:1 with physics ticks — see docs/playtest-guide.md —
	# so we assert a visible threshold rather than an exact px count.)
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	var pod := PlaytestHelper.spawn_into(main.actors_root, Pod) as Pod
	pod.position = Vector2(1500, 200)
	pod.velocity = Vector2(0.4, 0.3)    # speed 0.5 px/tick
	var start := pod.position
	await runner.simulate_frames(120)   # ~2 s at 60 Hz
	assert_float((pod.position - start).length()).is_greater(5.0)
