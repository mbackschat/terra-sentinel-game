class_name Swarmer
extends Actor

# Port of swarmer.monkey2. Mechanically the simplest enemy — spawned at a position
# with random velocity, drifts, never changes direction. Eight of these burst out
# of every killed Pod (source: pod.monkey2:25-27).


func _init() -> void:
	actor_type = TYPE_SWARMER
	flags |= FLAG_WRAP_Y
	# Sprite metrics per assets.monkey2: GrabAnim(0, 26, 10, 8, ...).
	sprite_size = Vector2(10, 8)
	sprite_offset = Vector2(-5, -4)
	sprite_loaded = true
	debug_color = Color(1, 0.25, 0)
	anim_speed = 0.0
	anim_frame_count = 1
	anim = Sprites.SWARMER_ANIM


func setup(pod = null) -> void:
	if pod != null:
		position = pod.position
	else:
		position = World.random_position()
	velocity = World.random_velocity()
