extends GdUnitTestSuite

# Tier 2 — WaveManager warp + update_game flag logic per game.monkey2:177-232.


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
	# WaveManager spawns Landers and Baiters into actors_root, and Lander spawns
	# Mutant as sibling on PICKINGUP completion. Clean up any orphans not owned
	# by actors_root's free chain.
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


# --- WarpLanders (game.monkey2:177-193) ---------------------------------

func test_warp_landers_does_nothing_when_zero_left() -> void:
	GameState.landers_to_warp = 0
	wave_manager.warp_landers(actors_root)
	assert_int(ActorRegistry.count(Actor.TYPE_LANDER)).is_equal(0)


func test_warp_landers_spawns_first_batch_immediately() -> void:
	# Source: when active_landers == 0, the gate `If ActiveLanders And ...` is false,
	# so we drop straight through to the spawn block regardless of the timer.
	GameState.landers_to_warp = 20
	GameState.active_landers = 0
	GameState.lander_warp_timer = 0
	wave_manager.warp_landers(actors_root)
	# Batch of 5 (or fewer if landers_to_warp < 5).
	assert_int(ActorRegistry.count(Actor.TYPE_LANDER)).is_equal(5)
	assert_int(GameState.landers_to_warp).is_equal(15)


func test_warp_landers_caps_batch_at_5() -> void:
	GameState.landers_to_warp = 30
	wave_manager.warp_landers(actors_root)
	assert_int(ActorRegistry.count(Actor.TYPE_LANDER)).is_equal(5)
	assert_int(GameState.landers_to_warp).is_equal(25)


func test_warp_landers_smaller_batch_when_remaining_less_than_five() -> void:
	GameState.landers_to_warp = 3
	wave_manager.warp_landers(actors_root)
	assert_int(ActorRegistry.count(Actor.TYPE_LANDER)).is_equal(3)
	assert_int(GameState.landers_to_warp).is_equal(0)


func test_warp_landers_gates_when_active_landers_and_timer_positive() -> void:
	GameState.landers_to_warp = 20
	GameState.active_landers = 3                     # simulate active
	GameState.lander_warp_timer = 100                # not expired
	wave_manager.warp_landers(actors_root)
	# No new landers spawn, but timer ticks down.
	assert_int(ActorRegistry.count(Actor.TYPE_LANDER)).is_equal(0)
	assert_int(GameState.lander_warp_timer).is_equal(99)


func test_warp_landers_spawns_again_when_timer_expires() -> void:
	GameState.landers_to_warp = 20
	GameState.active_landers = 3
	GameState.lander_warp_timer = 1
	wave_manager.warp_landers(actors_root)
	# timer hits 0 → spawn batch and reset to 600.
	assert_int(ActorRegistry.count(Actor.TYPE_LANDER)).is_equal(5)
	assert_int(GameState.lander_warp_timer).is_equal(600)


# --- WarpBaiter (game.monkey2:195-205) ----------------------------------

func test_warp_baiter_ticks_timer_down() -> void:
	GameState.baiter_timer = 100
	wave_manager.warp_baiter(actors_root)
	assert_int(GameState.baiter_timer).is_equal(99)
	assert_int(ActorRegistry.count(Actor.TYPE_BAITER)).is_equal(0)


func test_warp_baiter_spawns_when_timer_hits_zero() -> void:
	GameState.baiter_timer = 1
	GameState.init_baiter_timer = 2400
	wave_manager.warp_baiter(actors_root)
	assert_int(ActorRegistry.count(Actor.TYPE_BAITER)).is_equal(1)


func test_warp_baiter_halves_init_timer_on_spawn() -> void:
	# Source: InitBaiterTimer = InitBaiterTimer/2 + Rnd(300). Range [1200, 1500].
	GameState.baiter_timer = 1
	GameState.init_baiter_timer = 2400
	wave_manager.warp_baiter(actors_root)
	assert_int(GameState.init_baiter_timer).is_between(1200, 1500)


# --- update_game flag setting (game.monkey2:207-232) --------------------

func test_attack_wave_complete_when_no_enemies_and_no_landers_to_warp() -> void:
	var p := _spawn_player()
	p.state = Actor.STATE_ALIVE
	# No enemies, nothing left to warp
	GameState.landers_to_warp = 0
	wave_manager.update_game(actors_root)
	assert_bool(GameState.attack_wave_complete).is_true()


func test_attack_wave_not_complete_with_enemies_alive() -> void:
	var p := _spawn_player()
	GameState.landers_to_warp = 0
	# Add a Lander to actors_root so the count is non-zero
	var l := Lander.new()
	l.state = Actor.STATE_ALIVE
	actors_root.add_child(l)
	wave_manager.update_game(actors_root)
	assert_bool(GameState.attack_wave_complete).is_false()


func test_attack_wave_not_complete_with_landers_still_to_warp() -> void:
	var p := _spawn_player()
	GameState.landers_to_warp = 10
	wave_manager.update_game(actors_root)
	assert_bool(GameState.attack_wave_complete).is_false()


func test_player_killed_when_state_is_dead() -> void:
	var p := _spawn_player()
	p.state = Actor.STATE_DEAD
	wave_manager.update_game(actors_root)
	assert_bool(GameState.player_killed).is_true()


func test_player_killed_not_set_while_fragging() -> void:
	# Source: `If PlayerUp.state = 0 PlayerKilled = True`. While player is still fragging
	# (state = -1), the flag stays false so the explosion plays out before the dialog.
	var p := _spawn_player()
	p.state = Actor.STATE_FRAGGING
	wave_manager.update_game(actors_root)
	assert_bool(GameState.player_killed).is_false()


func test_update_game_short_circuits_when_player_killed() -> void:
	# Source: `If PlayerKilled Or AttackWaveComplete Return` skips count-sync + collide.
	# Side effect we can check: even if there are enemies, ActiveEnemies stays at its old value.
	var p := _spawn_player()
	GameState.player_killed = true   # pre-set as if a previous tick already flagged it
	GameState.active_enemies = 99    # bogus stale value
	wave_manager.update_game(actors_root)
	assert_int(GameState.active_enemies).is_equal(99)
