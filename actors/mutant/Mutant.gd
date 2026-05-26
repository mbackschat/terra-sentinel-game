class_name Mutant
extends Actor

# Port of mutant.monkey2. Aggressive player-tracking pursuit enemy.
# Spawned when a Lander carries a humanoid to the top of the screen.

var i_velocity: Vector2 = Vector2.ZERO


func _init() -> void:
	actor_type = TYPE_MUTANT
	flags |= FLAG_CLAMP_Y
	# Sprite metrics per assets.monkey2: GrabAnim(0, 1, 18, 16, ...).
	sprite_size = Vector2(18, 16)
	sprite_offset = Vector2(-9, -8)
	sprite_loaded = true
	debug_color = Color(0, 0.4, 0)
	anim_speed = 0.5
	anim_frame_count = 1
	anim = Sprites.MUTANT_ANIM


# Source: Method New(lander:Lander=Null). Optional parent lander gives spawn position.
func setup(lander = null) -> void:
	if lander != null:
		position = lander.position
	else:
		position = World.random_position()
	# Difficulty-blended velocity (mutant.monkey2:24-27).
	var v1 := Vector2(randf_range(2, 4), randf_range(1, 2))   # easy
	var v2 := Vector2(randf_range(3, 5), randf_range(2, 3))   # hard
	i_velocity = v1.lerp(v2, GameState.difficulty)
	set_fire_timer(50, 10)


# Source mutant.monkey2:32-54.
func on_update() -> void:
	var player: Player = GameState.current_player
	if player == null:
		_apply_motion()
		return

	var dx: float = World.delta_x(position.x, player.position.x)
	var dy: float = player.position.y - position.y

	if dx > 0.0:
		velocity.x = i_velocity.x
	else:
		velocity.x = -i_velocity.x

	if dy > 0.0:
		velocity.y = i_velocity.y
	else:
		velocity.y = -i_velocity.y

	# Anti-cheese: if the player is moving toward the mutant horizontally AND
	# the horizontal distance dominates, invert Y so the mutant dodges instead
	# of letting the player blow straight through. The XOR detects "player and
	# mutant are converging on the X axis" — see analysis doc §7.3 and
	# mutant.monkey2:49-51.
	var facing: bool = (player.direction > 0.0) != (dx > 0.0)
	if facing and abs(dx) > abs(dy):
		velocity.y = -velocity.y

	_apply_motion()
