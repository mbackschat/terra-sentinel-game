extends GdUnitTestSuite

# Playtest: Bomber altitude pursuit + bomb-drop burst (Step 9).
# Verifies the integration of Bomber's on_update through Main's collision + scene wiring.

const MAIN_SCENE: String = "res://main/Main.tscn"


func test_bomber_drops_bombs_when_player_within_32_vertical() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true

	# Clear the spawned enemies, then place a bomber near the player.
	PlaytestHelper.clear_all_enemies(main.actors_root)
	main.player.position = Vector2(1500, 200)
	var b := PlaytestHelper.spawn_into(main.actors_root, Bomber) as Bomber
	b.position = Vector2(1500, 200)   # same world position → in_view = true after _apply_motion

	# Drive enough ticks for: in_view to compute → bombing burst to start → at least one bomb.
	# bomb_timer initial = 0, so first iteration of "if bombing" drops a bomb immediately.
	await runner.simulate_frames(8)
	# Bombing should have been triggered (1-4 bombs queued).
	assert_int(b.bombing + PlaytestHelper.count_actors(Actor.TYPE_BOMB)).is_greater_equal(1)
	PlaytestHelper.take_screenshot(main.get_viewport(), "bomber_burst")


func test_bomb_self_destructs_after_300_ticks() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	# Place a bomber near the player and let it drop a bomb.
	main.player.position = Vector2(1500, 200)
	var b := PlaytestHelper.spawn_into(main.actors_root, Bomber) as Bomber
	b.position = Vector2(1500, 200)
	b.bombing = 1
	b.bomb_timer = 1
	await runner.simulate_frames(4)

	# At least one bomb exists; it has destroy_timer ≈ 300.
	assert_int(PlaytestHelper.count_actors(Actor.TYPE_BOMB)).is_greater_equal(1)
	var bomb := PlaytestHelper.find_first_actor(get_tree(), Actor.TYPE_BOMB)
	assert_int(bomb.destroy_timer).is_between(295, 300)
