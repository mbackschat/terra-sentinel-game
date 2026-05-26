extends GdUnitTestSuite

# Playtest: title-screen layout integrity + attract-mode cycling.
#
# This file exists to plug a gap that bit during development: the previous
# version of the high-scores feature added a separate Label that overlapped
# the controls table at runtime. Logical assertions ("text contains 'HIGH
# SCORES'") passed while the visible layout was broken. The fix here:
#   1. Cycle the title between INFO and HIGH_SCORES phases (attract-mode style),
#      so each phase has the full screen to itself.
#   2. Assert that the RichTextLabel's rendered content height stays within its
#      control rect — that's the automated check that would have caught the
#      original overlap bug.

const MAIN_SCENE: String = "res://main/Main.tscn"


func before_test() -> void:
	PlaytestHelper.reset_input_state()


# --- Layout integrity ---------------------------------------------------

# Visible-area math: TitleScreen.Content sits inside the full-screen anchor with
# offsets [40, 20, -40, -20], so the actually-visible viewport height is
# World.VIEW_HEIGHT - 20 (top offset) - 20 (bottom offset) = 500 px. Comparing
# `get_content_height()` to `content.size.y` is tautological because the
# RichTextLabel has `fit_content = true` — its size grows to match the content,
# so the assertion is always satisfied even when text clips off the screen.
const VISIBLE_HEIGHT: float = 500.0


func test_info_phase_content_fits_within_viewport() -> void:
	var runner := scene_runner(MAIN_SCENE)
	await runner.simulate_frames(4)
	var main: Main = runner.scene() as Main
	var title: TitleScreen = main.title_screen
	assert_int(title.phase).is_equal(TitleScreen.Phase.INFO)

	# Let the RichTextLabel finish laying out.
	await runner.simulate_frames(4)
	var rendered_h: float = title.content.get_content_height()
	assert_float(rendered_h).is_less_equal(VISIBLE_HEIGHT)


func test_high_scores_phase_content_fits_within_viewport() -> void:
	var runner := scene_runner(MAIN_SCENE)
	await runner.simulate_frames(4)
	var main: Main = runner.scene() as Main
	var title: TitleScreen = main.title_screen

	# Populate with 5 scores at maximum width, then force HIGH_SCORES phase.
	HighScores.scores.clear()
	for s in [999_999, 750_000, 500_000, 250_000, 100_000]:
		HighScores.scores.append(s)
	title.phase = TitleScreen.Phase.HIGH_SCORES
	title._render_current_phase()
	await runner.simulate_frames(4)

	var rendered_h: float = title.content.get_content_height()
	assert_float(rendered_h).is_less_equal(VISIBLE_HEIGHT)


# --- Attract-mode cycling -----------------------------------------------

func test_cycles_to_high_scores_after_phase_duration() -> void:
	var runner := scene_runner(MAIN_SCENE)
	await runner.simulate_frames(4)
	var main: Main = runner.scene() as Main
	var title: TitleScreen = main.title_screen

	# Seed at least one score so the cycle activates.
	HighScores.scores.clear()
	HighScores.scores.append(1234)
	title.refresh_high_scores()
	assert_int(title.phase).is_equal(TitleScreen.Phase.INFO)

	# Manually drive the timer to expire by calling _process with a large delta.
	# simulate_frames doesn't predictably advance _process under SceneRunner,
	# so we exercise the cycle logic directly.
	title._process(TitleScreen.PHASE_DURATION_SEC + 0.1)
	assert_int(title.phase).is_equal(TitleScreen.Phase.HIGH_SCORES)
	assert_str(title.content.text).contains("HIGH SCORES")

	# Another full duration flips back to INFO.
	title._process(TitleScreen.PHASE_DURATION_SEC + 0.1)
	assert_int(title.phase).is_equal(TitleScreen.Phase.INFO)


func test_does_not_cycle_when_high_scores_empty() -> void:
	var runner := scene_runner(MAIN_SCENE)
	await runner.simulate_frames(4)
	var main: Main = runner.scene() as Main
	var title: TitleScreen = main.title_screen

	HighScores.scores.clear()
	title.refresh_high_scores()

	# Even a generous tick shouldn't flip the phase.
	title._process(TitleScreen.PHASE_DURATION_SEC * 10.0)
	assert_int(title.phase).is_equal(TitleScreen.Phase.INFO)


func test_returning_to_title_resets_to_info_phase() -> void:
	# After game-over → TITLE, the user should see the title content first, not
	# a mid-cycle HIGH_SCORES state. refresh_high_scores() resets the timer.
	var runner := scene_runner(MAIN_SCENE)
	await runner.simulate_frames(4)
	var main: Main = runner.scene() as Main
	var title: TitleScreen = main.title_screen

	HighScores.scores.clear()
	HighScores.scores.append(5000)
	title.phase = TitleScreen.Phase.HIGH_SCORES
	title.refresh_high_scores()
	assert_int(title.phase).is_equal(TitleScreen.Phase.INFO)


func after_test() -> void:
	# Don't leave seeded scores in user://highscores.cfg across tests.
	HighScores.scores.clear()
	HighScores.save_scores()
