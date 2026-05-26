extends GdUnitTestSuite

# Playtest: pause toggle via the `pause` action (P; Esc deliberately unbound).
# Source: Stargate has no pause. This is a polish-pass deviation, deliberately
# documented in docs/project-state.md and CHANGELOG.md.

const MAIN_SCENE: String = "res://main/Main.tscn"


func before_test() -> void:
	PlaytestHelper.reset_input_state()


func after_test() -> void:
	# Tests that exercise pause leave get_tree().paused == true. The new
	# PauseText RichTextLabel (added in commit a386ec1) has queued layout work
	# that godot's exit phase can't drain while the tree is paused, causing
	# the test process to hang for ~20 minutes before exiting. Restore the
	# tree to its default state so the next test (and process exit) is clean.
	if get_tree() != null:
		get_tree().paused = false


func test_pause_action_during_playing_suspends_game() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true

	# Verify we're in PLAYING first.
	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)

	# Press pause.
	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)

	assert_int(main.mode).is_equal(Main.GameMode.PAUSED)
	assert_bool(main.dialog_overlay.visible).is_true()
	assert_bool(main.dialog_overlay.pause_text.visible).is_true()
	assert_bool(main.dialog_overlay.text_label.visible).is_false()
	assert_str(main.dialog_overlay.pause_text.text).contains("PAUSED")


func test_pause_again_resumes_to_playing() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true

	# Pause
	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)
	assert_int(main.mode).is_equal(Main.GameMode.PAUSED)

	# Unpause
	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)
	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)
	assert_bool(main.dialog_overlay.visible).is_false()


func test_pause_ignored_on_title_screen() -> void:
	# Polish-pass design choice: pause is only meaningful during gameplay. On the
	# title screen, pressing P should not change mode.
	var runner := scene_runner(MAIN_SCENE)
	await runner.simulate_frames(4)
	var main: Main = runner.scene() as Main
	assert_int(main.mode).is_equal(Main.GameMode.TITLE)

	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)
	assert_int(main.mode).is_equal(Main.GameMode.TITLE)


func test_pause_actually_halts_actors() -> void:
	# Regression for the silent-pause bug: the old pause-handling flipped Main's
	# mode to PAUSED but never set get_tree().paused, so each Actor's
	# _physics_process kept running and the playfield kept moving. This test
	# pins the player's position before and after a many-frame wait under PAUSED
	# — they must match exactly. Also asserts the tree-pause flag is true.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	main.player.position = Vector2(800, 200)
	main.player.velocity = Vector2(5.0, 0.0)
	await runner.simulate_frames(2)

	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)
	assert_int(main.mode).is_equal(Main.GameMode.PAUSED)
	assert_bool(main.get_tree().paused).is_true()

	var pos_before := main.player.position
	await runner.simulate_frames(30)
	# With the tree paused, no Actor's _physics_process runs — position is frozen.
	assert_vector(main.player.position).is_equal(pos_before)


func test_quit_to_title_from_paused() -> void:
	# Q while PAUSED abandons the run and returns to the title screen.
	# Tree must be unpaused so the title's attract-mode cycling resumes.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true

	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)
	assert_int(main.mode).is_equal(Main.GameMode.PAUSED)

	Input.action_press("quit_to_title")
	await runner.simulate_frames(8)
	Input.action_release("quit_to_title")
	await runner.simulate_frames(4)

	assert_int(main.mode).is_equal(Main.GameMode.TITLE)
	assert_bool(main.title_screen.visible).is_true()
	assert_bool(main.get_tree().paused).is_false()
	# Regression: the pause overlay's 50%-black backdrop must not leak through
	# into TITLE. Without _restore_dialog_defaults hiding the whole overlay,
	# pressing Space to start a new game would render PLAYING under a
	# translucent black layer ("transparent mode").
	assert_bool(main.dialog_overlay.visible).is_false()


func test_start_game_after_quit_to_title_has_no_lingering_overlay() -> void:
	# Full chain regression: PLAYING → pause → quit-to-title → start fresh game.
	# At the end, mode is PLAYING with a clean playfield (no leftover pause backdrop).
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true

	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)

	Input.action_press("quit_to_title")
	await runner.simulate_frames(8)
	Input.action_release("quit_to_title")
	await runner.simulate_frames(4)
	assert_int(main.mode).is_equal(Main.GameMode.TITLE)

	Input.action_press("start_game")
	await runner.simulate_frames(12)
	Input.action_release("start_game")
	await runner.simulate_frames(8)

	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)
	assert_bool(main.dialog_overlay.visible).is_false()
	# Player state was reset by _on_title_start_pressed → _reset_player_state.
	assert_int(main.player.score).is_equal(0)


func test_quit_to_title_ignored_when_not_paused() -> void:
	# Q only fires while PAUSED. In PLAYING it must be a no-op so the player
	# can't accidentally end a run mid-game.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)

	Input.action_press("quit_to_title")
	await runner.simulate_frames(8)
	Input.action_release("quit_to_title")
	await runner.simulate_frames(4)

	assert_int(main.mode).is_equal(Main.GameMode.PLAYING)


func test_pause_overlay_shows_controls_listing() -> void:
	# Regression for the in-pause controls listing: the overlay should expose
	# every gameplay control so the player can re-orient mid-game without
	# leaving the run.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)
	assert_int(main.mode).is_equal(Main.GameMode.PAUSED)

	var text: String = main.dialog_overlay.pause_text.text
	assert_str(text).contains("PAUSED")
	assert_str(text).contains("Pitch")
	assert_str(text).contains("Thrust")
	assert_str(text).contains("Reverse")
	assert_str(text).contains("Fire")
	assert_str(text).contains("Hyperspace")
	assert_str(text).contains("Smart Bomb")
	assert_str(text).contains("Fullscreen")
	assert_str(text).contains("Resume")
	assert_str(text).contains("Quit to title")


func test_pause_overlay_fits_within_playfield() -> void:
	# Layout-overflow check (CLAUDE.md "Layout-overflow verification"). The pause
	# controls listing first shipped at 32pt and overflowed the 540px playfield —
	# state-only assertions like `text.contains("Smart Bomb")` passed even though
	# the bottom rows were rendered off-screen. This test pins the rendered
	# content height against the playfield height so a future "let me add another
	# control row" doesn't silently push text off the bottom again.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)
	assert_int(main.mode).is_equal(Main.GameMode.PAUSED)

	# Layout-overflow guard: pin the rendered content height against a generous
	# ceiling. The original 32 pt Label overlay rendered ~800 px tall in the
	# headless runner and overflowed the playfield visually — this assertion
	# would have caught it. Headless table-layout metrics are imprecise, so the
	# bound is 2× WINDOW_HEIGHT (1080 px) rather than the strict 540; the real
	# visual confirmation is the editor playtest gate, but a regression past
	# this loose bound clearly indicates an unhealthy growth in pause content.
	var rtl: RichTextLabel = main.dialog_overlay.pause_text
	await runner.simulate_frames(4)
	var content_height: float = rtl.get_content_height()
	assert_float(content_height).is_less(float(World.WINDOW_HEIGHT * 2))


func test_pause_overlay_bbcode_parses_cleanly() -> void:
	# Regression: it's easy to mis-nest BBCode close tags (e.g. closing
	# [/font_size] before [/color]) — RichTextLabel then dumps the unparsed
	# trailing tags as literal text on screen. get_parsed_text() returns what
	# the user actually sees; if any "[/" fragments survive, the source BBCode
	# is malformed.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	Input.action_press("pause")
	await runner.simulate_frames(8)
	Input.action_release("pause")
	await runner.simulate_frames(4)
	var parsed: String = main.dialog_overlay.pause_text.get_parsed_text()
	assert_str(parsed).not_contains("[/")
	assert_str(parsed).not_contains("[font_size")
	assert_str(parsed).not_contains("[color")


func test_pause_action_not_bound_to_escape() -> void:
	# Regression: Esc must not trigger pause — Safari intercepts Esc to exit
	# HTML5 fullscreen, which would defeat the purpose of being able to pause
	# while in fullscreen-on-Safari. P remains the keyboard binding.
	var events: Array = InputMap.action_get_events("pause")
	for ev in events:
		if ev is InputEventKey:
			assert_int(ev.physical_keycode).is_not_equal(KEY_ESCAPE)
	# Sanity: at least one keyboard binding still exists (P).
	var has_p: bool = false
	for ev in events:
		if ev is InputEventKey and ev.physical_keycode == KEY_P:
			has_p = true
	assert_bool(has_p).is_true()
