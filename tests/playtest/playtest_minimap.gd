extends GdUnitTestSuite

# Playtest: Minimap (Scanner) shows mountain outline + blips for each enemy type.
# Step 12. Verifies wiring through Main (blip colors installed, minimap visible
# in HUD, gets actors via groups) end-to-end.

const MAIN_SCENE: String = "res://main/Main.tscn"


func test_minimap_is_visible_after_starting_game() -> void:
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	var minimap: Minimap = main.get_node("HUD/Minimap") as Minimap
	assert_object(minimap).is_not_null()
	assert_bool(minimap.visible).is_true()
	assert_int(int(minimap.size.x)).is_equal(World.SCANNER_WIDTH)
	assert_int(int(minimap.size.y)).is_equal(World.SCANNER_HEIGHT)
	PlaytestHelper.take_screenshot(main.get_viewport(), "minimap_visible")


func test_blip_colors_are_installed_for_each_blipped_type() -> void:
	# Source InitX functions set BlipColors for Player, Humanoid, Lander, Mutant,
	# Bomber, Pod, Swarmer, Baiter. Bullet/Bomb/Bonus/Lazer are intentionally absent.
	var runner := scene_runner(MAIN_SCENE)
	var _main: Main = await PlaytestHelper.start_game(runner)
	for t in [Actor.TYPE_PLAYER, Actor.TYPE_HUMANOID, Actor.TYPE_LANDER,
			Actor.TYPE_MUTANT, Actor.TYPE_BOMBER, Actor.TYPE_POD,
			Actor.TYPE_SWARMER, Actor.TYPE_BAITER]:
		var c: Color = ActorRegistry.blip_colors.get(t, Color.TRANSPARENT)
		assert_float(c.a).is_greater(0.0)
	# Negative: bullet/bomb/bonus/lazer should NOT have a blip color set.
	for t in [Actor.TYPE_BULLET, Actor.TYPE_BOMB, Actor.TYPE_BONUS, Actor.TYPE_LAZER]:
		var c2: Color = ActorRegistry.blip_colors.get(t, Color.TRANSPARENT)
		assert_float(c2.a).is_equal(0.0)


func test_minimap_redraws_each_frame() -> void:
	# We assert the minimap is in _process mode (queue_redraw) by checking that
	# moving the player updates the active blip count or that the node is processing.
	var runner := scene_runner(MAIN_SCENE)
	var main: Main = await PlaytestHelper.start_game(runner)
	var minimap: Minimap = main.get_node("HUD/Minimap") as Minimap
	assert_bool(minimap.is_processing()).is_true()
