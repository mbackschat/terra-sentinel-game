class_name WaveManager
extends Node

# Port of game.monkey2:94-232. Owns wave-progression state, spawn cadence,
# and the AttackWaveComplete / PlayerKilled flag transitions.
# State lives in `GameState` autoload; this class is the logic that reads/writes it.

const LANDER_BATCH_SIZE: int = 5
const LANDER_WARP_COOLDOWN: int = 600   # ticks between batches when landers are alive

# Williams Defender 1980 per-wave roster. Defender uses a fixed lookup that flattens
# at wave 4; escalation after that comes from the difficulty curve, not roster size.
# See docs/waves.md §8.1. Replaces the original Monkey 2 sample's smooth formulas,
# which overshot Defender at every wave.
const DEFENDER_ROSTER: Array = [
	# (landers_to_warp, active_bombers, active_pods) per wave
	[15, 0, 0],   # wave 1 — tutorial: landers only
	[20, 3, 1],   # wave 2
	[20, 4, 3],   # wave 3
	[20, 5, 4],   # wave 4+ (final shape)
]


# --- Static helpers (testable without an actors_root) -------------------

# Source: NextAttackWave (game.monkey2:150-175). Pure write to GameState given the
# next wave number. Extracted from `next_attack_wave()` so it's callable as a
# pure mutator for unit tests via `compute_for_wave(N)`.
static func compute_for_wave(wave: int) -> void:
	GameState.attack_wave = wave
	GameState.difficulty = sqrt(min((wave - 1) / 20.0, 1.0))
	if wave % 5 == 0:
		GameState.active_humanoids = 10

	var idx: int = mini(maxi(wave - 1, 0), DEFENDER_ROSTER.size() - 1)
	var roster: Array = DEFENDER_ROSTER[idx]
	GameState.landers_to_warp = roster[0]
	GameState.active_bombers = roster[1]
	GameState.active_pods = roster[2]

	GameState.active_landers = 0
	GameState.lander_warp_timer = 0
	GameState.active_mutants = 0
	GameState.active_swarmers = 0
	GameState.init_baiter_timer = int(2400.0 - 1200.0 * GameState.difficulty)
	GameState.baiter_timer = GameState.init_baiter_timer


# --- High-level game lifecycle (game.monkey2:94-148) --------------------

# Source: StartNewGame (game.monkey2:94-107). Called when entering the play
# loop from the title screen (or game-over reset for now).
func start_new_game(actors_root: Node) -> void:
	GameState.attack_wave = 0   # next_attack_wave will bump to 1
	GameState.active_humanoids = 10
	GameState.attack_wave_complete = true
	GameState.player_killed = true
	restart_game(actors_root)


# Source: RestartGame (game.monkey2:109-148). Called when a dialog timer expires
# and either a new wave is needed or the player needs to respawn.
func restart_game(actors_root: Node) -> void:
	var player: Player = GameState.current_player
	if GameState.player_killed and player != null:
		# start_new_game raises player_killed before the first wave, so this fires
		# once at game start and nets 3 total ships (initial + 2 respawns) =
		# Defender's default. The HUD shows 2 (reserves). Don't "fix" it to start
		# higher — that overshoots to 4 ships.
		player.lives -= 1
	if GameState.attack_wave_complete:
		compute_for_wave(GameState.attack_wave + 1)
	GameState.attack_wave_complete = false
	GameState.player_killed = false

	# Space-mode roster override. compute_for_wave has already populated the
	# regular Defender roster. If we're in space mode now:
	#   • Next wave is a %5 restock → exit space mode, keep the normal roster
	#     (compute_for_wave already set active_humanoids = 10).
	#   • Otherwise → suppress humanoids/landers/bombers/pods and spawn a
	#     mutants-only wave whose count scales with difficulty.
	if GameState.in_space_mode:
		if GameState.attack_wave % 5 == 0:
			GameState.in_space_mode = false
		else:
			GameState.active_humanoids = 0
			GameState.landers_to_warp = 0
			GameState.active_bombers = 0
			GameState.active_pods = 0
			GameState.active_mutants = clampi(5 + int(GameState.difficulty * 5), 5, 10)

	# ClearActors equivalent: free non-player children, reset registry, re-register player.
	if player != null:
		for child in actors_root.get_children():
			if child != player:
				actors_root.remove_child(child)
				child.free()
		ActorRegistry.reset()
		player.state = Actor.STATE_ALIVE
		player.frag_time = 0.0
		player.frag_speed = 0.0
		player.restart()
		ActorRegistry.register(player.actor_type)
		GameState.scroll_x = 0.0
		GameState.current_player = player

	# Spawn the per-wave roster (game.monkey2:125-147).
	for i in GameState.active_humanoids:
		var h := Humanoid.new()
		h.position.x = randf() * World.PLANET_WIDTH
		h.position.y = World.mountain_y(h.position.x)
		actors_root.add_child(h)
	for i in GameState.active_landers:
		var l := Lander.new()
		actors_root.add_child(l)
	for i in GameState.active_mutants:
		var mut := Mutant.new()
		mut.setup(null)
		actors_root.add_child(mut)
	for i in GameState.active_bombers:
		var b := Bomber.new()
		actors_root.add_child(b)
	for i in GameState.active_pods:
		var pod := Pod.new()
		actors_root.add_child(pod)
	for i in GameState.active_swarmers:
		var s := Swarmer.new()
		s.setup(null)
		actors_root.add_child(s)


# --- Per-tick warp + game-state update (game.monkey2:177-232) -----------

# Source: WarpLanders (game.monkey2:177-193).
func warp_landers(actors_root: Node) -> void:
	if GameState.landers_to_warp <= 0:
		return
	GameState.lander_warp_timer -= 1
	# Gate: if there are still landers alive AND the cooldown hasn't expired, hold off.
	if GameState.active_landers > 0 and GameState.lander_warp_timer > 0:
		return
	GameState.lander_warp_timer = LANDER_WARP_COOLDOWN
	var n: int = mini(GameState.landers_to_warp, LANDER_BATCH_SIZE)
	GameState.landers_to_warp -= n
	for i in n:
		var l := Lander.new()
		actors_root.add_child(l)


# Source: WarpBaiter (game.monkey2:195-205). Each spawn halves InitBaiterTimer so
# Baiters arrive with increasing frequency the longer a wave drags on.
func warp_baiter(actors_root: Node) -> void:
	GameState.baiter_timer -= 1
	if GameState.baiter_timer > 0:
		return
	GameState.init_baiter_timer = GameState.init_baiter_timer / 2 + randi() % 300
	GameState.baiter_timer = GameState.init_baiter_timer
	var b := Baiter.new()
	actors_root.add_child(b)


# Source: UpdateGame (game.monkey2:207-232). Note: actor.tick() is driven by Godot's
# _physics_process on each Actor node, so we don't explicitly call UpdateActors here.
func update_game(actors_root: Node) -> void:
	warp_baiter(actors_root)
	warp_landers(actors_root)

	# Source: `If PlayerKilled Or AttackWaveComplete Return` — once a flag is set,
	# the dialog phase takes over; suppress collision and the flag-setting branch.
	if GameState.player_killed or GameState.attack_wave_complete:
		return

	# Sync GameState counts from the live actor registry.
	GameState.active_humanoids = ActorRegistry.count(Actor.TYPE_HUMANOID)
	GameState.active_landers = ActorRegistry.count(Actor.TYPE_LANDER)
	GameState.active_mutants = ActorRegistry.count(Actor.TYPE_MUTANT)
	GameState.active_bombers = ActorRegistry.count(Actor.TYPE_BOMBER)
	GameState.active_pods = ActorRegistry.count(Actor.TYPE_POD)
	GameState.active_swarmers = ActorRegistry.count(Actor.TYPE_SWARMER)
	GameState.active_enemies = (GameState.active_landers + GameState.active_mutants
		+ GameState.active_bombers + GameState.active_pods + GameState.active_swarmers)

	# Attract-mode top-up: respawn lost humanoids and refill the lander queue so the
	# demo plays wave 1 forever. Must run *before* the Space-mode and wave-complete
	# checks below — keeping the counts non-zero suppresses both naturally.
	if GameState.demo_active:
		if GameState.active_humanoids < 10:
			var missing: int = 10 - GameState.active_humanoids
			for i in missing:
				var h := Humanoid.new()
				h.position.x = randf() * World.PLANET_WIDTH
				h.position.y = World.mountain_y(h.position.x)
				actors_root.add_child(h)
			GameState.active_humanoids = 10
		if GameState.landers_to_warp == 0 and GameState.active_landers <= 1:
			GameState.landers_to_warp = 15
			GameState.lander_warp_timer = 0

	# Planet-destroyed "Space" mode: enter when every humanoid is gone. Latches —
	# once true, only restart_game clears it (at the next %5 restock wave). The
	# rising-edge audio cue announces the moment; Planet and ScreenFlash poll the
	# same edge to start their visual effects. Suppressed during attract-mode demo
	# so the showcase stays on the iconic "Defender wave 1" planet.
	if not GameState.in_space_mode and GameState.active_humanoids == 0 \
			and not GameState.demo_active:
		GameState.in_space_mode = true
		Audio.play("explosion", 0.0)

	var player: Player = GameState.current_player
	if player != null and player.state == Actor.STATE_DEAD:
		GameState.player_killed = true
	if player != null and player.state >= 0 \
			and GameState.active_enemies + GameState.landers_to_warp == 0:
		GameState.attack_wave_complete = true
