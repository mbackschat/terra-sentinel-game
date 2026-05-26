extends GdUnitTestSuite

# Verifies the HighScoreLabel widget: reads HighScores.top_score() each tick and
# renders "HI <value>" in the right-side HUD band. See docs/vendor/defender-arcade.md §1.3.

var label: HighScoreLabel = null
var _saved: Array[int] = []


func before_test() -> void:
	# Snapshot disk state and run from a clean in-memory list.
	_saved = HighScores.scores.duplicate()
	HighScores.scores.clear()
	label = auto_free(HighScoreLabel.new())
	add_child(label)


func after_test() -> void:
	HighScores.scores = _saved.duplicate()
	HighScores.save_scores()


func test_label_shows_zero_when_no_scores() -> void:
	label._refresh()
	assert_str(label.text).is_equal("HI 0")


func test_label_renders_top_score_text() -> void:
	HighScores.scores = [12345, 5000, 1000]
	label._refresh()
	assert_str(label.text).is_equal("HI 12345")


func test_label_updates_when_top_score_changes() -> void:
	label._refresh()
	assert_str(label.text).is_equal("HI 0")
	HighScores.add_score(777)
	label._refresh()
	assert_str(label.text).is_equal("HI 777")
	HighScores.add_score(99999)
	label._refresh()
	assert_str(label.text).is_equal("HI 99999")
