class_name Baiter
extends Actor

# Port of baiter.monkey2. Pursuit pressure-mechanic enemy. Spawned by a wave-level
# timer (Step 10's WaveManager); recomputes its velocity vector every 60-120 ticks,
# normalizing the direction to the player and biasing toward the player's velocity
# (target lead). The intermittent recompute is what gives Baiters their darting feel.

const SPEED: float = 2.0

var timer: int = 0


func _init() -> void:
	actor_type = TYPE_BAITER
	flags |= FLAG_WRAP_Y
	# Sprite metrics per assets.monkey2: GrabAnim(338, 144, 22, 8, ...).
	sprite_size = Vector2(22, 8)
	sprite_offset = Vector2(-11, -4)
	sprite_loaded = true
	debug_color = Color(0, 1, 1)
	anim_speed = 0.5
	anim_frame_count = 4
	anim = Sprites.BAITER_ANIM

	# Source: position random anywhere in the planet (baiter.monkey2:18).
	position = Vector2(randf() * World.PLANET_WIDTH, randf() * World.PLANET_HEIGHT)
	set_fire_timer(150, 15)
	implode()


func on_update() -> void:
	timer -= 1
	if timer <= 0:
		if in_view:
			var player: Player = GameState.current_player
			if player != null:
				var dx: float = World.delta_x(position.x, player.position.x)
				var dy: float = player.position.y - position.y
				velocity = Vector2(dx, dy).normalized() * SPEED
				velocity.x += player.velocity.x       # target-leading per baiter.monkey2:37
		timer = randi_range(60, 120)
	_apply_motion()
