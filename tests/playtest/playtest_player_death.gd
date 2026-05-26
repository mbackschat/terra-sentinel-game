extends GdUnitTestSuite

# Playtest: player death flow. Two cases:
#   1. Player dies with lives > 0 → INSTANT restart (per source stargate.monkey2:277-279,
#      there's NO dialog for this case). Lives decrement, score persists, enemies reset.
#   2. Player dies with lives == 0 → GAME OVER dialog → after 200 ticks, back to TITLE.

const MAIN_SCENE: String = "res://main/Main.tscn"


# Force-kill the player by setting state=DEAD. Mirrors what would happen post-frag.
func _kill_player(main: Main) -> void:
	main.player.state = Actor.STATE_DEAD


func test_death_with_lives_restarts_immediately_no_dialog() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)

	var lives_before: int = main.player.lives
	main.player.score = 1000
	_kill_player(main)
	await runner.simulate_frames(4)

	# Per source: instant restart_game — no DIALOG mode entered.
	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)
	assert_bool(main.dialog_overlay.visible).is_false()
	# Lives decremented by 1.
	assert_int(main.player.lives).is_equal(lives_before - 1)
	# Score persisted.
	assert_int(main.player.score).is_equal(1000)
	# Player respawned at world center, alive.
	assert_int(main.player.state).is_equal(Actor.STATE_ALIVE)
	assert_float(main.player.position.x).is_equal_approx(float(World.PLANET_WIDTH) / 2.0, 1.0)


func test_death_with_zero_lives_shows_game_over_dialog() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)

	# After start_game, lives is 2 (source quirk). Drop to 0 to trigger game over on next death.
	main.player.lives = 0
	main.player.score = 5000
	_kill_player(main)
	await runner.simulate_frames(4)

	assert_int(main.mode).is_equal(Main.GameMode.DIALOG)
	assert_int(main.dialog_kind).is_equal(Main.DialogKind.GAME_OVER)
	assert_bool(main.dialog_overlay.visible).is_true()
	assert_str(main.dialog_overlay.text_label.text).contains("GAME OVER")
	PlaytestHelper.take_screenshot(main.get_viewport(), "game_over_dialog")


func test_game_over_dialog_returns_to_title_after_dialog_expires() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)

	main.player.lives = 0
	_kill_player(main)
	await runner.simulate_frames(4)
	# Dialog should be entered.
	assert_int(main.mode).is_equal(Main.GameMode.DIALOG)

	# Wait for the dialog to expire and mode to flip to TITLE.
	var success := await PlaytestHelper.wait_for(
		runner, func(): return main.mode == Main.GameMode.TITLE)
	assert_bool(success).is_true()
	assert_bool(main.title_screen.visible).is_true()
	PlaytestHelper.take_screenshot(main.get_viewport(), "game_over_returned_to_title")


func test_pressing_space_after_game_over_starts_fresh_game() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)

	main.player.lives = 0
	main.player.score = 9999
	_kill_player(main)
	await PlaytestHelper.wait_for(runner, func(): return main.mode == Main.GameMode.TITLE)

	# Press space again to start the next game.
	Input.action_press("start_game")
	await runner.simulate_frames(12)
	Input.action_release("start_game")
	await runner.simulate_frames(8)

	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)
	# Source: PlayerKilled=True at StartNewGame, RestartGame decrements lives 3→2.
	assert_int(main.player.lives).is_equal(2)
	# Score reset.
	assert_int(main.player.score).is_equal(0)
	# Wave reset to 1.
	assert_int(GameState.attack_wave).is_equal(1)
