extends GdUnitTestSuite

# Unit tests for BotController — the RefCounted CPU pilot for attract mode.
# See docs/plans/attract-demo-plan.md.


func test_decide_returns_intent_with_thrust_always_true_in_step1() -> void:
	var bot := BotController.new()
	var fake_player := auto_free(Player.new()) as Player
	var intent := bot.decide(fake_player)
	assert_bool(intent.thrust).is_true()


func test_fire_request_respects_cooldown_period() -> void:
	# fire_interval_ticks = 3 → fires on tick 0, suppresses ticks 1 + 2, fires tick 3.
	var bot := BotController.new()
	bot.fire_interval_ticks = 3
	var fake_player := auto_free(Player.new()) as Player

	# Tick 0: fires immediately.
	assert_bool(bot.decide(fake_player).fire_request).is_true()
	# Ticks 1, 2: cooldown.
	assert_bool(bot.decide(fake_player).fire_request).is_false()
	assert_bool(bot.decide(fake_player).fire_request).is_false()
	# Tick 3: fires again.
	assert_bool(bot.decide(fake_player).fire_request).is_true()


func test_default_fire_interval_is_30_ticks() -> void:
	var bot := BotController.new()
	assert_int(bot.fire_interval_ticks).is_equal(30)
