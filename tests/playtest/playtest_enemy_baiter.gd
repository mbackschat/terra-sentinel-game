extends GdUnitTestSuite

# Playtest: Baiter pursuit recompute every 60-120 ticks (Step 9).
# Source: baiter.monkey2:25-46. Velocity recomputes to point at the player +
# player.velocity.x (target-leading). Recompute is gated on in_view.

const MAIN_SCENE: String = "res://main/Main.tscn"


func test_baiter_velocity_recomputes_toward_player_on_timer_expiry() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	main.player.position = Vector2(1500, 200)
	main.player.velocity = Vector2.ZERO
	var b := PlaytestHelper.spawn_into(main.actors_root, Baiter) as Baiter
	b.position = Vector2(1500, 100)
	b.state = Actor.STATE_ALIVE                # bypass implode
	b.timer = 60                               # not firing yet
	# First, let a few ticks run so _apply_motion computes in_view = true based on the
	# baiter's planet position (within VIEW_WIDTH of the camera). The Baiter's on_update
	# checks in_view BEFORE _apply_motion, so in_view from the prior tick is what gates
	# the recompute.
	await runner.simulate_frames(8)
	# Now set timer to 1 and trigger the recompute on the next tick.
	b.timer = 1
	await runner.simulate_frames(8)

	# Player is 100 below baiter → velocity should point downward (+y), magnitude near 2.
	assert_float(b.velocity.y).is_greater(0.0)
	assert_float(b.velocity.length()).is_greater(1.5)
	assert_float(b.velocity.length()).is_less(3.0)


func test_baiter_recompute_interval_in_60_to_120_ticks() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	main.player.position = Vector2(1500, 200)
	var b := PlaytestHelper.spawn_into(main.actors_root, Baiter) as Baiter
	b.position = Vector2(1500, 100)
	b.state = Actor.STATE_ALIVE
	b.timer = 60                               # avoid premature trigger before in_view ready
	await runner.simulate_frames(8)
	# Drive exactly one update so the recompute fires, then assert immediately. Using
	# simulate_frames here flakes: it runs a non-deterministic number of physics ticks
	# (~0.4/frame — see playtest-guide.md "simulate_frames ≠ physics ticks"), each of which
	# decrements the freshly-reset timer, so a low draw near 60 lands below the band before
	# the assert (CI hit 59). The [60, 120] reset contract lives in Baiter.on_update.
	b.timer = 1
	b.on_update()
	# After recompute, timer is reset into [60, 120].
	assert_int(b.timer).is_between(60, 120)
	PlaytestHelper.take_screenshot(main.get_viewport(), "baiter_in_pursuit")
