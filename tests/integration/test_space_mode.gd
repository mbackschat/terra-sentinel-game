extends GdUnitTestSuite

# Tier 2 — Planet-destroyed "Space" mode: when all humanoids are lost, the
# planet explodes and the next wave becomes mutants-only on a starfield-only
# background. Surviving until the next %5 restock wave restores the planet.
# See docs/waves.md §8.6 step 5 and docs/plans/defender-fidelity-plan.md.


var wave_manager: WaveManager
var actors_root: Node2D


func before_test() -> void:
	GameState.reset()
	ActorRegistry.reset()
	var m := PackedFloat32Array()
	m.resize(World.PLANET_WIDTH)
	for i in m.size():
		m[i] = 400.0
	World.mountains = m
	actors_root = Node2D.new()
	add_child(actors_root)
	auto_free(actors_root)
	wave_manager = WaveManager.new()
	add_child(wave_manager)
	auto_free(wave_manager)


func after_test() -> void:
	# WaveManager spawn loops add Landers/Mutants/Pods/etc. into actors_root, and
	# some of those (Lander → Mutant on PICKINGUP) can spawn siblings of the
	# WaveManager. Clean both layers.
	for child in get_children():
		if child is Mutant or child is Bonus:
			remove_child(child)
			child.free()


func _spawn_player() -> Player:
	var p := Player.new()
	add_child(p)
	auto_free(p)
	p.position = Vector2(1500, 200)
	p.state = Actor.STATE_ALIVE
	GameState.current_player = p
	ActorRegistry.register(p.actor_type)
	return p


# --- Entry detection ----------------------------------------------------

func test_space_mode_enters_when_all_humanoids_lost() -> void:
	_spawn_player()
	GameState.active_humanoids = 0
	GameState.in_space_mode = false
	# No humanoids in the registry — count is 0.
	wave_manager.update_game(actors_root)
	assert_bool(GameState.in_space_mode).is_true()


func test_space_mode_does_not_enter_with_humanoids_alive() -> void:
	_spawn_player()
	GameState.active_humanoids = 1
	GameState.in_space_mode = false
	# Register a live humanoid (a real Humanoid would register on _ready).
	ActorRegistry.register(Actor.TYPE_HUMANOID)
	wave_manager.update_game(actors_root)
	assert_bool(GameState.in_space_mode).is_false()


func test_space_mode_does_not_re_enter_after_already_set() -> void:
	# Idempotent: once in space mode, update_game shouldn't toggle it off just
	# because the condition is still true.
	_spawn_player()
	GameState.in_space_mode = true
	GameState.active_humanoids = 0
	wave_manager.update_game(actors_root)
	assert_bool(GameState.in_space_mode).is_true()


# --- Roster override in restart_game -----------------------------------

func test_space_mode_skips_humanoid_lander_bomber_pod_spawn() -> void:
	# Setup: in space mode, advancing from wave 6 (next wave 7, not a %5 restock).
	GameState.attack_wave = 6
	GameState.attack_wave_complete = true
	GameState.player_killed = false
	GameState.in_space_mode = true
	_spawn_player()
	wave_manager.restart_game(actors_root)
	assert_int(ActorRegistry.count(Actor.TYPE_HUMANOID)).is_equal(0)
	assert_int(ActorRegistry.count(Actor.TYPE_LANDER)).is_equal(0)
	assert_int(ActorRegistry.count(Actor.TYPE_BOMBER)).is_equal(0)
	assert_int(ActorRegistry.count(Actor.TYPE_POD)).is_equal(0)
	assert_int(GameState.landers_to_warp).is_equal(0)


func test_space_mode_spawns_mutants_only() -> void:
	GameState.attack_wave = 6
	GameState.attack_wave_complete = true
	GameState.player_killed = false
	GameState.in_space_mode = true
	_spawn_player()
	wave_manager.restart_game(actors_root)
	assert_int(ActorRegistry.count(Actor.TYPE_MUTANT)).is_greater(0)
	assert_int(ActorRegistry.count(Actor.TYPE_MUTANT)).is_less_equal(10)


# --- Exit on next %5 restock wave --------------------------------------

func test_space_mode_exits_on_restock_wave() -> void:
	# Setup: in space mode, advancing from wave 9 (next wave 10 → %5 restock).
	GameState.attack_wave = 9
	GameState.attack_wave_complete = true
	GameState.player_killed = false
	GameState.in_space_mode = true
	_spawn_player()
	wave_manager.restart_game(actors_root)
	assert_bool(GameState.in_space_mode).is_false()
	assert_int(ActorRegistry.count(Actor.TYPE_HUMANOID)).is_equal(10)


func test_space_mode_persists_across_non_restock_waves() -> void:
	# Wave 7 → 8 (not a %5). Space mode should remain on.
	GameState.attack_wave = 7
	GameState.attack_wave_complete = true
	GameState.player_killed = false
	GameState.in_space_mode = true
	_spawn_player()
	wave_manager.restart_game(actors_root)
	assert_bool(GameState.in_space_mode).is_true()
	assert_int(ActorRegistry.count(Actor.TYPE_HUMANOID)).is_equal(0)


# --- Default state (regression) ----------------------------------------

func test_in_space_mode_defaults_to_false() -> void:
	GameState.reset()
	assert_bool(GameState.in_space_mode).is_false()


# --- Planet visual transition (mountain frag scatter) -------------------

func test_planet_starts_mountain_explosion_on_space_entry() -> void:
	# Planet polls GameState.in_space_mode in _process and starts an animation
	# on the rising edge. The mountain_explode_time sentinel is -1 normally and
	# advances from 0 once entry fires.
	var planet := Planet.new()
	add_child(planet)
	auto_free(planet)
	# _ready already ran (mountains generated). Sentinel state:
	assert_float(planet.mountain_explode_time).is_equal(-1.0)
	GameState.in_space_mode = true
	# One process tick to detect the rising edge + accumulate delta.
	planet._process(0.016)
	assert_float(planet.mountain_explode_time).is_greater_equal(0.0)
	assert_float(planet.mountain_explode_time).is_less(Planet.MOUNTAIN_EXPLODE_SECONDS)


func test_planet_resets_explosion_when_space_mode_clears() -> void:
	# Restock wave restores the planet — Planet should drop its animation state
	# back to the sentinel so the next entry can fire cleanly.
	var planet := Planet.new()
	add_child(planet)
	auto_free(planet)
	GameState.in_space_mode = true
	planet._process(0.016)
	assert_float(planet.mountain_explode_time).is_greater_equal(0.0)
	GameState.in_space_mode = false
	planet._process(0.016)
	assert_float(planet.mountain_explode_time).is_equal(-1.0)


func test_planet_explosion_stops_at_duration_limit() -> void:
	# Animation must not run forever — once past MOUNTAIN_EXPLODE_SECONDS, the
	# accumulator stays put and the draw branch becomes "no mountains".
	var planet := Planet.new()
	add_child(planet)
	auto_free(planet)
	GameState.in_space_mode = true
	planet._process(0.016)            # start animation
	# Advance well past the duration in one big step.
	planet._process(Planet.MOUNTAIN_EXPLODE_SECONDS + 1.0)
	var t := planet.mountain_explode_time
	# Hammer additional ticks — the value must not keep growing.
	planet._process(1.0)
	planet._process(1.0)
	assert_float(planet.mountain_explode_time).is_equal(t)
