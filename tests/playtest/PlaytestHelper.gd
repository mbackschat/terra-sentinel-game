class_name PlaytestHelper
extends Object

# Shared utilities for the playtest tier. Static-only — instantiate nothing.
# See docs/playtest-guide.md for the full architecture.


const SCREENSHOT_DIR: String = "user://playtest_screenshots/"

# The InputMap action names we may need to release between tests to prevent state leak.
const _ALL_ACTIONS: Array[StringName] = [
	&"thrust", &"reverse", &"fire", &"pitch_up", &"pitch_down", &"start_game",
]


# Save the current viewport to user://playtest_screenshots/<name>.png.
# Silently no-ops when running headless (renderer is null and produces no image) —
# this keeps the playtest tier passing in CI / headless mode without spamming warnings.
static func take_screenshot(viewport: Viewport, name: String) -> String:
	if viewport == null:
		return ""
	# Skip in headless — the dummy renderer logs noisy "texture_2d_get parameter
	# is null" errors when we try to read its viewport texture. DisplayServer
	# returns "headless" only when the engine was launched with --headless;
	# checking it first short-circuits cleanly before any RenderingServer call.
	if DisplayServer.get_name() == "headless":
		return ""
	var texture := viewport.get_texture()
	if texture == null:
		return ""
	var image: Image = texture.get_image()
	if image == null:
		return ""   # safety net for any non-headless dummy renderer edge case
	var dir := DirAccess.open("user://")
	if dir == null:
		return ""
	if not dir.dir_exists("playtest_screenshots"):
		dir.make_dir("playtest_screenshots")
	var path: String = SCREENSHOT_DIR + name + ".png"
	if image.save_png(path) != OK:
		return ""
	return ProjectSettings.globalize_path(path)


# Reset all known Input action states. Call from before_test() in any playtest to
# prevent cross-test leakage when a prior test fails mid-press.
static func reset_input_state() -> void:
	for a in _ALL_ACTIONS:
		if Input.is_action_pressed(a):
			Input.action_release(a)


static func screenshot_dir() -> String:
	return ProjectSettings.globalize_path(SCREENSHOT_DIR)


# Count actors of a given type by reading the live ActorRegistry. Equivalent to
# what `Main` and `WaveManager` see; better than walking the scene tree because
# fragging actors are decremented from the registry before they're DEAD.
static func count_actors(actor_type: int) -> int:
	return ActorRegistry.count(actor_type)


# Returns the first Actor of the given type in the live group, or null. Useful for
# tests that need to read a specific actor's fields (lander.humanoid, bomber.bombing).
static func find_first_actor(tree: SceneTree, actor_type: int) -> Actor:
	if tree == null: return null
	var group_name: StringName = ActorRegistry._group_name_for(actor_type)
	var nodes: Array = tree.get_nodes_in_group(group_name)
	for n in nodes:
		var a := n as Actor
		if a != null and a.state > 0:
			return a
	return null


static func find_all_actors(tree: SceneTree, actor_type: int) -> Array:
	if tree == null: return []
	var group_name: StringName = ActorRegistry._group_name_for(actor_type)
	return tree.get_nodes_in_group(group_name)


# Spawn an instance of the given actor class into `actors_root`. Returns it.
# `klass` must be a `class_name`'d Actor subclass with a parameterless `new()`.
static func spawn_into(actors_root: Node, klass) -> Actor:
	var a: Actor = klass.new()
	actors_root.add_child(a)
	return a


# Destroy every enemy actor in the scene and zero `landers_to_warp`. Player + Humanoid
# are preserved (Humanoids aren't enemies — wave-complete only requires enemy count == 0).
# After this, WaveManager.update_game will see `active_enemies + landers_to_warp == 0`
# and flip `attack_wave_complete = true` on the next tick.
static func clear_all_enemies(actors_root: Node) -> void:
	GameState.landers_to_warp = 0
	for child in actors_root.get_children():
		var a := child as Actor
		if a == null: continue
		match a.actor_type:
			Actor.TYPE_PLAYER, Actor.TYPE_HUMANOID:
				continue
			_:
				a.destroy()
				actors_root.remove_child(a)
				a.free()


# Drive the runner until `main.mode == target_mode` or the timeout elapses. Returns
# true on success, false on timeout. Async — callers must `await`.
#
# Note: simulate_frames in headless mode advances ~0.4 physics ticks per call, so
# the default timeout is generous (~3000 simulate_frames covers ~1200 physics ticks,
# well past any 200-tick dialog). Pass a larger value for longer scenarios.
static func wait_for_mode(runner, main: Main, target_mode: int, timeout_frames: int = 3000) -> bool:
	var elapsed: int = 0
	while elapsed < timeout_frames:
		if main.mode == target_mode:
			return true
		await runner.simulate_frames(8)
		elapsed += 8
	return main.mode == target_mode


# Drive the runner until a specific condition closure returns true. Useful for
# "wait for dialog to be visible" or "wait until a Mutant spawns" without baking
# in fixed frame counts. Closure form: `func() -> bool: return main.mode == ...`
static func wait_for(runner, predicate: Callable, timeout_frames: int = 3000) -> bool:
	var elapsed: int = 0
	while elapsed < timeout_frames:
		if predicate.call():
			return true
		await runner.simulate_frames(8)
		elapsed += 8
	return predicate.call()


# Drive the runner past the title screen and into PLAYING mode. Returns the Main
# scene root. Async — callers must `await`.
#
# Why so many frames? In headless mode `simulate_frames(N)` advances N render frames
# but only ~0.4·N physics ticks (the engine decouples render from physics, and the
# default physics_ticks_per_second is 60). We need at least one physics tick to fire
# while the start_game action is pressed; 12 frames gives a comfortable buffer.
static func start_game(runner) -> Main:
	reset_input_state()                 # guard against cross-test action leakage
	await runner.simulate_frames(4)
	var main: Main = runner.scene() as Main
	Input.action_press("start_game")
	await runner.simulate_frames(12)   # ensure _physics_process fires while pressed
	Input.action_release("start_game")
	await runner.simulate_frames(8)
	return main


# Sample a single pixel from the viewport. Returns Color.TRANSPARENT on failure.
static func sample_pixel(viewport: Viewport, x: int, y: int) -> Color:
	if viewport == null: return Color.TRANSPARENT
	var image: Image = viewport.get_texture().get_image()
	if image == null: return Color.TRANSPARENT
	if x < 0 or y < 0 or x >= image.get_width() or y >= image.get_height():
		return Color.TRANSPARENT
	return image.get_pixel(x, y)
