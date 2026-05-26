extends GdUnitTestSuite

# Verifies HighScores autoload — insert, sort, persist to user://highscores.cfg.


func before_test() -> void:
	# Start each test from an empty in-memory list. Disk file is not removed; tests
	# that exercise persistence handle their own state.
	HighScores.scores.clear()


func after_test() -> void:
	# Clean up the disk file so subsequent test runs don't see stale state.
	HighScores.scores.clear()
	HighScores.save_scores()


# --- Insertion + ordering -----------------------------------------------

func test_add_first_score_qualifies() -> void:
	var qualified: bool = HighScores.add_score(1000)
	assert_bool(qualified).is_true()
	assert_int(HighScores.scores.size()).is_equal(1)
	assert_int(HighScores.scores[0]).is_equal(1000)


func test_scores_are_sorted_descending() -> void:
	HighScores.add_score(100)
	HighScores.add_score(500)
	HighScores.add_score(200)
	assert_int(HighScores.scores[0]).is_equal(500)
	assert_int(HighScores.scores[1]).is_equal(200)
	assert_int(HighScores.scores[2]).is_equal(100)


func test_top_5_only() -> void:
	for s in [100, 200, 300, 400, 500, 600]:
		HighScores.add_score(s)
	assert_int(HighScores.scores.size()).is_equal(HighScores.MAX_ENTRIES)
	assert_int(HighScores.scores[0]).is_equal(600)
	assert_int(HighScores.scores[-1]).is_equal(200)


func test_score_below_threshold_does_not_qualify() -> void:
	for s in [500, 400, 300, 200, 100]:
		HighScores.add_score(s)
	# List is full at [500, 400, 300, 200, 100]. A 50 doesn't beat the lowest (100).
	var qualified: bool = HighScores.add_score(50)
	assert_bool(qualified).is_false()
	assert_int(HighScores.scores.size()).is_equal(5)
	# Lowest still 100
	assert_int(HighScores.scores[-1]).is_equal(100)


func test_zero_or_negative_scores_rejected() -> void:
	assert_bool(HighScores.add_score(0)).is_false()
	assert_bool(HighScores.add_score(-5)).is_false()


func test_top_score_helper() -> void:
	HighScores.add_score(123)
	HighScores.add_score(456)
	assert_int(HighScores.top_score()).is_equal(456)


func test_top_score_zero_when_empty() -> void:
	HighScores.clear()
	assert_int(HighScores.top_score()).is_equal(0)


# --- Persistence --------------------------------------------------------

func test_scores_persist_across_save_load_roundtrip() -> void:
	HighScores.add_score(1234)
	HighScores.add_score(5678)
	# add_score already calls save_scores(). Now clear in-memory + reload.
	HighScores.scores.clear()
	HighScores.load_scores()
	assert_int(HighScores.scores.size()).is_equal(2)
	assert_int(HighScores.scores[0]).is_equal(5678)
	assert_int(HighScores.scores[1]).is_equal(1234)
