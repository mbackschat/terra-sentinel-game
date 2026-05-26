extends GdUnitTestSuite

# Playtest: Bullet aim + target-leading (Step 8/9).
# Source: bullet.monkey2:11-27. velocity = (player.pos - bullet.pos).Normalize() * 4
# + Vector2(player.velocity.x, 0) for target-leading.

const MAIN_SCENE: String = "res://main/Main.tscn"


func test_bullet_aims_at_player_position_at_fire_time() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	main.player.position = Vector2(1500, 300)
	main.player.velocity = Vector2.ZERO

	# Spawn a shooter (any Actor will do — we just need a Bullet.setup target).
	var shooter := PlaytestHelper.spawn_into(main.actors_root, Mutant) as Mutant
	shooter.position = Vector2(1500, 100)

	# Spawn the bullet directly so the test is deterministic.
	var bullet := Bullet.new()
	bullet.setup(shooter)
	main.actors_root.add_child(bullet)
	await runner.simulate_frames(1)

	# Bullet should aim down (+y) at speed 4. With dx=0, dy=200 normalized to (0, 1) * 4 = (0, 4).
	assert_float(bullet.velocity.x).is_equal_approx(0.0, 0.1)
	assert_float(bullet.velocity.y).is_equal_approx(4.0, 0.1)


func test_bullet_velocity_includes_player_velocity_x_for_lead() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	main.player.position = Vector2(1500, 300)
	main.player.velocity = Vector2(3.0, 0)
	var shooter := PlaytestHelper.spawn_into(main.actors_root, Mutant) as Mutant
	shooter.position = Vector2(1500, 100)

	var bullet := Bullet.new()
	bullet.setup(shooter)
	main.actors_root.add_child(bullet)

	# Source: velocity.x += player.velocity.x → base (0, 4) becomes (3, 4).
	assert_float(bullet.velocity.x).is_equal_approx(3.0, 0.1)


func test_bullet_self_destructs_after_300_ticks() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	main.player.invincible = true
	PlaytestHelper.clear_all_enemies(main.actors_root)

	main.player.position = Vector2(1500, 300)
	var shooter := PlaytestHelper.spawn_into(main.actors_root, Mutant) as Mutant
	shooter.position = Vector2(1500, 100)

	var bullet := Bullet.new()
	bullet.setup(shooter)
	main.actors_root.add_child(bullet)
	# Set timeout near zero so the bullet expires within a few frames.
	bullet.timeout = 2
	await runner.simulate_frames(5)
	assert_int(bullet.state).is_equal(Actor.STATE_DEAD)
