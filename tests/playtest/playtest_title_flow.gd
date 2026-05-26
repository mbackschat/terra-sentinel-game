extends GdUnitTestSuite

# Playtest: title screen → press Space → playing wave 1.
# Covers Step 11 UI bootstrap + the source's stargate.monkey2:223-234 flow.
#
# Notes for the playtest tier:
#   - All `runner.simulate_*` calls are async. They MUST be awaited or the call is
#     a no-op (the function returns the coroutine without advancing frames).
#   - GdUnit4 refuses to run input-simulating tests in headless mode unless
#     --ignoreHeadlessMode is passed. Our runtests.sh adds that flag automatically
#     when running headless. Real InputEvents still don't transport in headless,
#     so playtest_*.gd tests use Input.action_press() directly (state-based) and
#     Main polls with is_action_pressed + manual edge tracking.


const MAIN_SCENE: String = "res://main/Main.tscn"


func test_starts_on_title_screen() -> void:
	var runner := scene_runner(MAIN_SCENE)
	await runner.simulate_frames(2)
	var main: Main = runner.scene() as Main
	assert_int(main.mode).is_equal(Main.GameMode.TITLE)
	assert_bool(main.title_screen.visible).is_true()
	assert_bool(main.score_label.visible).is_false()
	PlaytestHelper.take_screenshot(main.get_viewport(), "title_screen")


func test_pressing_start_game_transitions_to_playing() -> void:
	PlaytestHelper.reset_input_state()
	var runner := scene_runner(MAIN_SCENE)
	await runner.simulate_frames(4)
	var main: Main = runner.scene() as Main

	# Press the action via the Input singleton. Main._physics_process polls
	# Input.is_action_pressed and uses _start_game_held for rising-edge detection.
	# In headless, simulate_frames advances ~0.4 physics ticks per call, so we need
	# a generous frame count to guarantee at least one _physics_process fires while
	# the action is pressed.
	Input.action_press("start_game")
	await runner.simulate_frames(12)
	Input.action_release("start_game")
	await runner.simulate_frames(8)

	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)
	assert_bool(main.title_screen.visible).is_false()
	assert_bool(main.score_label.visible).is_true()
	# After start_new_game → restart_game, lives is 2 (source quirk — see WaveManager.gd).
	assert_int(main.player.lives).is_equal(2)
	assert_int(main.player.score).is_equal(0)
	assert_int(GameState.attack_wave).is_equal(1)
	PlaytestHelper.take_screenshot(main.get_viewport(), "playing_wave_1")


func test_first_wave_spawns_humanoids_and_first_lander_batch() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	# Drive a few more frames so the first WarpLanders call definitely fires.
	await runner.simulate_frames(8)

	# Defender wave 1 roster (docs/waves.md §8.1): active_humanoids=10, landers_to_warp=15.
	# RestartGame spawns 10 humanoids; first WarpLanders call spawns one batch of 5,
	# leaving 10 still to warp.
	assert_int(PlaytestHelper.count_actors(Actor.TYPE_HUMANOID)).is_equal(10)
	assert_int(PlaytestHelper.count_actors(Actor.TYPE_LANDER)).is_equal(5)
	assert_int(GameState.landers_to_warp).is_equal(10)


func test_camera_anchors_player_at_screen_x_144_on_game_start() -> void:
	# Visual contract: with the player at planet x = PLANET_WIDTH/2 = 1840 and
	# render_x = 144, the camera should center such that the player is at world
	# position 1840, screen position ~144 from the left.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)

	# Camera center world x = player.x - render_x + VIEW_WIDTH/2
	# Player at 1840, render_x = 144, VIEW_WIDTH/2 = 480 → cam_x = 2176
	# Viewport left edge in world = cam_x - 480 = 1696
	# Player on screen = player.x - viewport_left = 1840 - 1696 = 144 ✓
	var cam := main.camera
	var expected_cam_x: float = main.player.position.x - main.player.render_x + float(World.VIEW_WIDTH) * 0.5
	assert_float(cam.global_position.x).is_equal_approx(expected_cam_x, 1.0)
	# Camera Y is locked at the playfield centre (below the scanner), not the viewport
	# centre — so world Y=0 (top of playfield) maps to screen Y=SCANNER_HEIGHT (=80)
	# and the playfield never overlaps the minimap. See tests/integration/test_camera.gd.
	var expected_cam_y: float = float(World.VIEW_HEIGHT) * 0.5 - float(World.SCANNER_HEIGHT) * 0.5
	assert_float(cam.global_position.y).is_equal_approx(expected_cam_y, 1.0)
