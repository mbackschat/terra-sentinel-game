class_name Bullet
extends Actor

# Port of bullet.monkey2. Enemy projectile fired by Actor.tick when fire_timer hits 0.
# Aims at the current player at the moment of fire, with target-leading via
# player.velocity.x (so the bullet leads a moving target).

const SPEED: float = 4.0

var timeout: int = 300


func _init() -> void:
	actor_type = TYPE_BULLET
	flags |= FLAG_AUTODESTROY
	# Sprite metrics per assets.monkey2: GrabAnim(578, 0, 6, 6, ...)
	sprite_size = Vector2(6, 6)
	sprite_offset = Vector2(-3, -3)
	sprite_loaded = true
	debug_color = Color.RED
	anim_speed = 0.0
	anim_frame_count = 1
	anim = Sprites.BULLET_ANIM


func setup(shooter: Actor) -> void:
	position = shooter.position
	var player: Player = GameState.current_player
	if player != null:
		var direction := (player.position - position).normalized()
		velocity = direction * SPEED
		velocity.x += player.velocity.x   # target-leading per source line 24
	timeout = 300


func on_update() -> void:
	timeout -= 1
	if timeout <= 0:
		destroy()
		return
	_apply_motion()
