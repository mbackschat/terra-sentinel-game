extends GdUnitTestSuite

# Playtest: F1 toggles player invincibility mid-game.
# The invincibility field is a debug aid in Player; the toggle and HUD wiring live in Main.

const MAIN_SCENE: String = "res://main/Main.tscn"


func test_player_starts_not_invincible_when_const_is_false() -> void:
	# Default Main.START_INVINCIBLE = false.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	assert_bool(main.player.invincible).is_false()
	assert_bool(main.invincible_label.visible).is_false()


func test_invincibility_via_direct_field_assignment() -> void:
	# F1 keypress can't be injected reliably via Input.action_press (no action for F1);
	# we exercise the field directly which is what the F1 handler calls.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)

	main.player.invincible = true
	main._update_invincible_display()
	await runner.simulate_frames(1)
	assert_bool(main.invincible_label.visible).is_true()

	# Drop the lives to test: with invincible on, a "collision" event would NOT decrement.
	# We simulate by calling on_collide with a fake bullet — source: player.monkey2:99-106.
	var bullet := PlaytestHelper.spawn_into(main.actors_root, Bullet) as Bullet
	bullet.position = Vector2(1500, 200)
	main.player.position = Vector2(1500, 200)
	var lives_before: int = main.player.lives
	main.player.on_collide(bullet)
	assert_int(main.player.lives).is_equal(lives_before)
	# Player still alive — explode() didn't run because invincible.
	assert_int(main.player.state).is_equal(Actor.STATE_ALIVE)


func test_invincibility_can_be_toggled_off_again() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	main._update_invincible_display()
	assert_bool(main.invincible_label.visible).is_true()
	main.player.invincible = false
	main._update_invincible_display()
	assert_bool(main.invincible_label.visible).is_false()
