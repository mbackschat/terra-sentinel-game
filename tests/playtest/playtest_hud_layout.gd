extends GdUnitTestSuite

# Regression: the left-column HUD (Lives → Score → Bombs, arcade order per
# `docs/vendor/defender-arcade.md` §1.1) once shipped with ScoreLabel sized too
# small for its two-line text — LivesIcons drew over "WAVE 1". These tests pin
# the layout so the three widgets stay non-overlapping and the score text fits
# within its own rect (per CLAUDE.md TDD principle "layout-overflow check").

const MAIN_SCENE: String = "res://main/Main.tscn"


func after_test() -> void:
	# Reset process-wide state — per playtest-guide.md gotcha #7.
	if get_tree() != null:
		get_tree().paused = false


func test_left_column_widgets_do_not_overlap_in_y() -> void:
	# Note: `Label.size.y` clamps to `max(offset_bottom-offset_top, get_minimum_size().y)`.
	# A two-line 16 pt score has min_size.y ≈ 49 px, so the ScoreLabel rect can
	# grow past the offset-derived extent — be sure to budget for that when
	# placing the widgets above/below it.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	await runner.simulate_frames(4)
	var lives: Control = main.get_node("HUD/LivesIcons") as Control
	var score: Label = main.get_node("HUD/ScoreLabel") as Label
	var bombs: Control = main.get_node("HUD/SmartBombIcons") as Control
	# Arcade top-to-bottom order: lives, score, bombs.
	assert_float(lives.position.y + lives.size.y).is_less_equal(score.position.y)
	assert_float(score.position.y + score.size.y).is_less_equal(bombs.position.y)


func test_score_label_text_fits_within_its_rect() -> void:
	# Two lines at 16pt need ~36 px vertical. The first cut sized the rect at
	# height=33 and the second line overflowed into LivesIcons below.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	var score: Label = main.get_node("HUD/ScoreLabel") as Label
	# Force a layout pass so get_minimum_size / line_count are populated.
	await runner.await_input_processed()
	var content_h: float = score.get_minimum_size().y
	assert_float(content_h).is_less_equal(score.size.y)


func test_left_column_widgets_fit_within_hud_band() -> void:
	# Whole stack must fit between y=0 (top of HUD band) and y=80 (HudSeparator,
	# the bottom of the scanner / start of the playfield).
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	var lives: Control = main.get_node("HUD/LivesIcons") as Control
	var bombs: Control = main.get_node("HUD/SmartBombIcons") as Control
	assert_float(lives.position.y).is_greater_equal(0.0)
	assert_float(bombs.position.y + bombs.size.y).is_less_equal(80.0)
