class_name Player
extends Actor

# Port of player.monkey2.
# Input bindings (mapped to Godot actions in project.godot):
#   pitch_up   = A     pitch_down = Z
#   thrust     = .     reverse    = LeftAlt
#   fire       = /     start_game = Space

const DEFAULT_RENDERX: float = 144.0

# Hyperspace: panic teleport ported from Williams Defender (1980). One press
# warps the ship to a random position with a short invuln window. Held separately
# from the F1 debug `invincible` flag so neither clobbers the other —
# see `on_collide` below.
const HYPERSPACE_INVULN_TICKS: int = 60

# Smart Bomb: Defender's other panic mechanic. Start with 3, one extra awarded
# on every 10,000-point band crossing (same threshold as the extra life). One
# press destroys all in-view non-humanoid enemies and awards points per kill.
const SMART_BOMB_START_COUNT: int = 3

var direction: float = 1.0
var reverse_held: bool = false
var fire_held: bool = false
var hyperspace_held: bool = false
var hyperspace_invuln_ticks: int = 0
var smart_bomb_held: bool = false
var smart_bombs: int = SMART_BOMB_START_COUNT
var lives: int = 3
var score: int = 0

# Debug: when true, collisions still kill the enemy and award points but the player
# does not explode. Toggled from Main via F1. Not in the source — pure test-drive aid.
var invincible: bool = false

# Attract-mode hook. When non-null, _read_intent() delegates to this controller
# instead of polling Godot Input. See docs/plans/attract-demo-plan.md.
var bot_controller: BotController = null

# Test instrumentation — counts lazers spawned via fire input.
var lazers_fired: int = 0


func is_bot() -> bool:
	return bot_controller != null


func _init() -> void:
	actor_type = TYPE_PLAYER
	flags |= FLAG_CLAMP_Y
	# Default sprite footprint matches the ship anim frame (30x12 per assets.monkey2).
	sprite_size = Vector2(30, 12)
	sprite_offset = Vector2(-15, -6)
	sprite_loaded = true
	debug_color = Color.YELLOW
	anim = Sprites.PLAYER_ANIM


func restart() -> void:
	position = Vector2(World.PLANET_WIDTH / 2.0, World.VIEW_HEIGHT / 2.0)
	velocity = Vector2.ZERO
	render_x = DEFAULT_RENDERX
	direction = 1.0
	flags &= ~FLAG_X_FLIP_IMAGE
	reverse_held = true   # treat as already held so the first press registers
	fire_held = true
	hyperspace_held = true
	hyperspace_invuln_ticks = 0
	smart_bomb_held = true
	# NOTE: smart_bombs is NOT reset here. restart() runs every wave-transition and
	# every player-respawn; Defender 1980 persists Smart Bombs across both (same as
	# lives, which is reset only by Main._start_playing on a brand-new game).
	state = STATE_ALIVE


func hyperspace() -> void:
	# Williams Defender 1980 hyperspace: warp to a random spot with a brief invuln.
	# Y range stays above the bottom band where mountains live, but otherwise
	# accepts the random-reentry risk that defines the mechanic.
	position = Vector2(randf() * World.PLANET_WIDTH,
		randf_range(80.0, World.VIEW_HEIGHT - 100.0))
	velocity = Vector2.ZERO
	hyperspace_invuln_ticks = HYPERSPACE_INVULN_TICKS
	Audio.play("powerup", -3.0)


# --- Scoring (player.monkey2:39-43) -------------------------------------
func add_points(points: int) -> void:
	var bands_before: int = score / 10_000
	score += points
	if score / 10_000 != bands_before:
		# Williams Defender 1980 awards both an extra life and an extra Smart Bomb
		# on every 10,000-point band crossing.
		lives += 1
		smart_bombs += 1


func fire_smart_bomb() -> void:
	# Williams Defender 1980: one press destroys every visible non-humanoid enemy
	# and awards their points; humanoids and off-screen actors survive. No-op when
	# count is zero. See docs/waves.md §8.6 step 4.
	if smart_bombs <= 0:
		return
	smart_bombs -= 1
	Audio.play("explosion", 0.0)
	const KILLABLE: Array[int] = [
		Actor.TYPE_LANDER, Actor.TYPE_MUTANT, Actor.TYPE_BAITER,
		Actor.TYPE_BOMBER, Actor.TYPE_BOMB, Actor.TYPE_POD,
		Actor.TYPE_SWARMER, Actor.TYPE_BULLET,
	]
	var tree: SceneTree = get_tree()
	if tree == null:
		return
	for actor_type in KILLABLE:
		var group_name: StringName = ActorRegistry._group_name_for(actor_type)
		for node in tree.get_nodes_in_group(group_name):
			var a: Actor = node as Actor
			# `state > 0` is the canonical "alive" check (see Actor.destroy() — STATE_DEAD=0,
			# STATE_FRAGGING=-1, anything positive is alive). Lander has subclass states
			# 1-4 (IDLE/HOMING/ATTACKING/PICKINGUP); a strict `== STATE_ALIVE` filter would
			# spare every Lander mid-abduction, which is exactly the wrong behaviour.
			if a == null or a.state <= 0 or not a.in_view:
				continue
			add_points(ActorRegistry.actor_points.get(actor_type, 0))
			a.on_killed()


# --- Input + movement (player.monkey2:45-97) ----------------------------
func on_update() -> void:
	var intent: Dictionary = _read_intent()

	# Pitch
	if intent.pitch_up:
		velocity.y += (-4.0 - velocity.y) * 0.2
	elif intent.pitch_down:
		velocity.y += (4.0 - velocity.y) * 0.2
	else:
		velocity.y *= 0.3

	# Reverse (rising-edge debounce)
	if intent.reverse:
		if not reverse_held:
			reverse_held = true
			direction = -direction
			if direction < 0:
				flags |= FLAG_X_FLIP_IMAGE
			else:
				flags &= ~FLAG_X_FLIP_IMAGE
	else:
		reverse_held = false

	# Thrust
	if intent.thrust:
		velocity.x += (direction * 10.0 - velocity.x) * 0.025
	else:
		velocity.x *= 0.99

	# Update render_x toward the velocity-biased anchor (player.monkey2:75-83)
	var rx: float
	if direction > 0:
		rx = DEFAULT_RENDERX + max(velocity.x * 16.0, 0.0)
	else:
		rx = World.VIEW_WIDTH - DEFAULT_RENDERX + min(velocity.x * 16.0, 0.0)
	var dx: float = clamp(rx - render_x, -4.0, 4.0)
	render_x += dx

	# Apply motion via base class (sets ScrollX, in_view, coll_rect).
	_apply_motion()

	# Fire (rising-edge debounce). Per source, this happens AFTER Super.OnUpdate.
	if intent.fire:
		if not fire_held:
			fire_held = true
			_spawn_lazer()
	else:
		fire_held = false

	# Hyperspace (rising-edge debounce). Mirrors the fire/reverse pattern.
	if intent.hyperspace:
		if not hyperspace_held:
			hyperspace_held = true
			hyperspace()
	else:
		hyperspace_held = false

	# Smart Bomb (rising-edge debounce). Same pattern.
	if intent.smart_bomb:
		if not smart_bomb_held:
			smart_bomb_held = true
			fire_smart_bomb()
	else:
		smart_bomb_held = false

	# Tick down the hyperspace invuln window. Independent of `invincible` so the
	# F1 debug toggle is preserved.
	if hyperspace_invuln_ticks > 0:
		hyperspace_invuln_ticks -= 1


# Input indirection — lets a BotController substitute for keyboard/gamepad input
# so on_update's motion/fire/hyperspace logic is shared between humans and bot.
func _read_intent() -> Dictionary:
	if bot_controller != null:
		var intent: BotController.BotIntent = bot_controller.decide(self)
		return {
			"pitch_up": intent.pitch < -0.5,
			"pitch_down": intent.pitch > 0.5,
			"reverse": intent.reverse_request,
			"thrust": intent.thrust,
			"fire": intent.fire_request,
			"hyperspace": intent.hyperspace_request,
			"smart_bomb": intent.smart_bomb_request,
		}
	return {
		"pitch_up": Input.is_action_pressed(&"pitch_up"),
		"pitch_down": Input.is_action_pressed(&"pitch_down"),
		"reverse": Input.is_action_pressed(&"reverse"),
		"thrust": Input.is_action_pressed(&"thrust"),
		"fire": Input.is_action_pressed(&"fire"),
		"hyperspace": Input.is_action_pressed(&"hyperspace"),
		"smart_bomb": Input.is_action_pressed(&"smart_bomb"),
	}


func _spawn_lazer() -> void:
	# Source player.monkey2:92 had `'PlaySound("asset::Laser_Shoot5.wav", .5)` commented.
	# Polish pass enables it; -6 dB matches source's .5 amplitude (20*log10(.5) ≈ -6).
	Audio.play("laser", -6.0)
	lazers_fired += 1
	var lz := Lazer.new()
	lz.setup(self)
	if get_parent() != null:
		get_parent().add_child(lz)


# --- Collision (player.monkey2:99-106) ----------------------------------
func on_collide(actor: Actor) -> void:
	actor.on_killed()
	add_points(ActorRegistry.actor_points.get(actor.actor_type, 0))
	if not invincible and hyperspace_invuln_ticks <= 0:
		explode()
