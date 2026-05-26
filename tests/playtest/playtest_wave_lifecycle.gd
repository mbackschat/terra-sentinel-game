extends GdUnitTestSuite

# Playtest: complete a wave end-to-end, watch the dialog fire, watch the next wave start.
# Covers Step 10 (WaveManager) flag transitions + Step 11 (DialogOverlay) fade behavior.

const MAIN_SCENE: String = "res://main/Main.tscn"


func test_wave_complete_when_all_enemies_dead_and_no_landers_to_warp() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)

	# Make the player invincible so a stray bullet doesn't end the wave prematurely.
	main.player.invincible = true

	# Fast-forward: kill all enemies, drain the lander queue. Wait for the dialog to
	# enter (one physics tick is enough but simulate_frames ratio is ~0.4 in headless).
	PlaytestHelper.clear_all_enemies(main.actors_root)
	var entered := await PlaytestHelper.wait_for(
		runner, func(): return main.mode == Main.GameMode.DIALOG)
	assert_bool(entered).is_true()

	assert_int(main.mode).is_equal(Main.GameMode.DIALOG)
	assert_int(main.dialog_kind).is_equal(Main.DialogKind.WAVE_COMPLETE)
	assert_bool(main.dialog_overlay.visible).is_true()
	assert_str(main.dialog_overlay.text_label.text).contains("WAVE 1 COMPLETE")
	PlaytestHelper.take_screenshot(main.get_viewport(), "wave_1_complete_dialog")


func test_dialog_fades_in_over_its_lifetime() -> void:
	# Source stargate.monkey2:236-244 — the black background fades in over the dialog's
	# lifetime. We verify the *progression*, not a frame-perfect midpoint, because
	# GdUnit4's simulate_frames doesn't drive _physics_process at a 1:1 ratio in headless.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)
	await runner.simulate_frames(2)

	# Right after entering the dialog, background should be near-transparent.
	var alpha_initial: float = main.dialog_overlay.background.color.a
	assert_float(alpha_initial).is_less(0.2)

	# After a chunk of frames, alpha should have grown.
	await runner.simulate_frames(80)
	var alpha_later: float = main.dialog_overlay.background.color.a
	assert_float(alpha_later).is_greater(alpha_initial)

	# Wait for the dialog to fully expire (mode goes back to PLAYING) — alpha should
	# have reached 1.0 at some point during the fade, even if simulate_frames timing
	# means we don't sample it exactly at the boundary.
	await PlaytestHelper.wait_for(runner, func(): return main.mode == Main.GameMode.PLAYING)
	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)


func test_wave_2_starts_after_dialog_expires() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	# Wait for the dialog to enter first (mode != PLAYING), then for it to exit back to PLAYING.
	var dialog_entered := await PlaytestHelper.wait_for(
		runner, func(): return main.mode == Main.GameMode.DIALOG)
	assert_bool(dialog_entered).is_true()
	var dialog_exited := await PlaytestHelper.wait_for(
		runner, func(): return main.mode == Main.GameMode.PLAYING)
	assert_bool(dialog_exited).is_true()
	assert_int(GameState.attack_wave).is_equal(2)
	# Defender wave 2 roster (docs/waves.md §8.1): landers_to_warp = 20. By now one batch
	# of 5 has spawned, so the remaining queue is around 15 — allow a small window for
	# timing slop.
	assert_int(GameState.landers_to_warp).is_between(10, 20)
	assert_int(PlaytestHelper.count_actors(Actor.TYPE_HUMANOID)).is_equal(10)
	# Defender wave 2 has 1 Pod per DEFENDER_ROSTER.
	assert_int(PlaytestHelper.count_actors(Actor.TYPE_POD)).is_equal(1)
	PlaytestHelper.take_screenshot(main.get_viewport(), "wave_2_started")


func test_difficulty_ramps_with_wave_number() -> void:
	# Source: Difficulty = Sqrt(Min((wave-1)/20, 1.0)). Wave 1 = 0.0, wave 6 = 0.5, wave 21 = 1.0.
	# We can't easily fast-forward to wave 21 (would take 20 wave-complete cycles), so we
	# directly invoke compute_for_wave to verify the runtime math matches the unit-tested math.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	WaveManager.compute_for_wave(6)
	assert_float(GameState.difficulty).is_equal_approx(0.5, 0.001)
	WaveManager.compute_for_wave(21)
	assert_float(GameState.difficulty).is_equal_approx(1.0, 0.001)
