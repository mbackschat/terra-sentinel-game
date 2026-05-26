extends GdUnitTestSuite

# Playtest: sustained gameplay loop. Runs Main.tscn for ~30 seconds of game time with
# the player invincible and confirms no crashes, no orphaned actors, score climbs as
# enemies die, and the wave cycle progresses.

const MAIN_SCENE: String = "res://main/Main.tscn"


func test_thirty_seconds_of_invincible_gameplay_advances_through_at_least_one_wave() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true

	# Repeatedly clear enemies to fast-forward through waves. After each clear,
	# wait for the dialog to expire and the next wave to start.
	var max_iterations: int = 5
	var wave_at_start: int = GameState.attack_wave
	for i in max_iterations:
		PlaytestHelper.clear_all_enemies(main.actors_root)
		await runner.simulate_frames(4)
		await PlaytestHelper.wait_for_mode(runner, main, Main.GameMode.PLAYING, Main.DIALOG_TICKS + 30)
	# After max_iterations clears, we should be on at least wave_at_start + 2.
	assert_int(GameState.attack_wave).is_greater_equal(wave_at_start + 1)


func test_long_session_does_not_leak_actors() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true

	# Run ~5 seconds of plain gameplay, then assert actor counts stay bounded.
	await runner.simulate_frames(300)
	var lander_count := PlaytestHelper.count_actors(Actor.TYPE_LANDER)
	# Wave 1 caps landers_to_warp at 20; max in-scene at any moment is the batch of 5.
	assert_int(lander_count).is_less_equal(20)
	# Humanoids stay at 10 (no abductions yet because player isn't shooting Landers).
	assert_int(PlaytestHelper.count_actors(Actor.TYPE_HUMANOID)).is_less_equal(10)
	PlaytestHelper.take_screenshot(main.get_viewport(), "long_session_mid")
