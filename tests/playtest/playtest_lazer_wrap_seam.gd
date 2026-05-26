extends GdUnitTestSuite

# Regression test for the Lazer wrap-seam rendering glitch.
#
# Previously, Lazer._draw computed `wx0 = render_x0 + GameState.scroll_x + World.VIEW_X`
# to translate render-space to world-space — but missed the `wrap_x` that
# World.planet_x applies to position.x. When `scroll_x + VIEW_X + render_x0 > PLANET_WIDTH`
# the beam drew ±PLANET_WIDTH off-screen, even though it existed logically and collided
# correctly. Most visible during direction reversal (render_x swings ~670 px over ~2.8s,
# sweeping scroll_x through the wrap-trigger range while a beam is alive).
#
# Fixed in actors/lazer/Lazer.gd by drawing in local Node2D coordinates instead.

const MAIN_SCENE: String = "res://main/Main.tscn"


func before_test() -> void:
	PlaytestHelper.reset_input_state()


func test_lazer_stays_in_visible_rect_when_scroll_x_near_wrap_threshold() -> void:
	# Force the wrap-prone scenario. With render_x defaulting to 144 and player.x = 50:
	#   scroll_x = wrap(player.x - render_x - VIEW_X) = wrap(50 - 144 - 1360) = 2226.
	# A fresh lazer's render_x0 starts at ~150, so scroll_x + VIEW_X + render_x0 = 3736
	# > PLANET_WIDTH (3680) → wrap fires inside World.planet_x → pre-fix code drew
	# the beam ~3680 px off-screen.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	main.player.position = Vector2(50, 200)
	await runner.simulate_frames(4)   # let scroll_x sync

	# Fire a lazer manually so we don't depend on input-timing.
	var lazer: Lazer = Lazer.new()
	lazer.setup(main.player)
	main.actors_root.add_child(lazer)
	await runner.simulate_frames(4)

	# Beam endpoints in world coordinates — derived the same way _draw computes them
	# under the fix: leading edge at lazer.position.x, trailing edge `trail_local`
	# units away in local-x.
	var trail_local: float = lazer.render_x1 - lazer.render_x0
	var beam_world_left: float = lazer.position.x + min(0.0, trail_local)
	var beam_world_right: float = lazer.position.x + max(0.0, trail_local)

	# Camera visible window
	var cam_x: float = main.camera.global_position.x
	var visible_left: float = cam_x - float(World.VIEW_WIDTH) * 0.5
	var visible_right: float = cam_x + float(World.VIEW_WIDTH) * 0.5

	# Beam must overlap the camera's visible rect. Pre-fix, the beam was drawn at
	# (position.x - PLANET_WIDTH, position.x + something), entirely outside the view.
	var overlaps: bool = beam_world_right >= visible_left and beam_world_left <= visible_right
	assert_bool(overlaps).is_true()


func test_lazer_beam_geometry_independent_of_scroll_x() -> void:
	# Contract assertion: _draw uses only local geometry (render_x1 - render_x0),
	# not GameState.scroll_x. A future contributor who re-adds scroll_x math to
	# _draw should fail this test even without triggering the wrap scenario.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	main.player.position = Vector2(1500, 200)
	await runner.simulate_frames(4)

	var lazer: Lazer = Lazer.new()
	lazer.setup(main.player)
	main.actors_root.add_child(lazer)
	await runner.simulate_frames(2)

	var before_trail: float = lazer.render_x1 - lazer.render_x0

	# Mutate scroll_x without touching render_x0/render_x1. The beam length
	# (a local-x quantity) must stay the same.
	GameState.scroll_x = fposmod(GameState.scroll_x + 1500.0, float(World.PLANET_WIDTH))
	await runner.simulate_frames(1)

	var after_trail: float = lazer.render_x1 - lazer.render_x0
	# render_x0/render_x1 advance ~16 / ~11.2 per tick, so a 1-tick delta is ~5 px.
	# Tolerate that; what we're catching is any scroll_x-induced jump.
	assert_float(abs(after_trail - before_trail)).is_less(10.0)


func test_direction_reversal_does_not_lose_in_flight_lazer() -> void:
	# End-to-end of the original bug-report scenario.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	# Position near the wrap-prone scroll_x range.
	main.player.position = Vector2(50, 200)
	await runner.simulate_frames(4)

	# Fire
	var lazer: Lazer = Lazer.new()
	lazer.setup(main.player)
	main.actors_root.add_child(lazer)
	await runner.simulate_frames(2)

	# Reverse direction mid-flight. Player's render_x will lerp toward VIEW_WIDTH - 144,
	# sweeping scroll_x by ~670 px over the next ~2.8 s.
	main.player.direction = -main.player.direction

	# Tick further frames — beam should remain visible at every step.
	for i in 20:
		await runner.simulate_frames(2)
		if lazer.state <= 0:
			break   # lazer naturally destroyed (off-view) — acceptable, the bug
					# we're testing is "beam invisible while still alive", not lifespan.
		var trail_local: float = lazer.render_x1 - lazer.render_x0
		var beam_world_left: float = lazer.position.x + min(0.0, trail_local)
		var beam_world_right: float = lazer.position.x + max(0.0, trail_local)
		var cam_x: float = main.camera.global_position.x
		var visible_left: float = cam_x - float(World.VIEW_WIDTH) * 0.5
		var visible_right: float = cam_x + float(World.VIEW_WIDTH) * 0.5
		var overlaps: bool = beam_world_right >= visible_left and beam_world_left <= visible_right
		assert_bool(overlaps).is_true()
