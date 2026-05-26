class_name Bomb
extends Actor

# Port of bomb.monkey2. Stationary explosive dropped by a Bomber.
# Self-destructs after 300 ticks. No movement, no fire timer.


func _init() -> void:
	actor_type = TYPE_BOMB
	# Sprite metrics per assets.monkey2: GrabAnim(542, 1, 6, 6, ...).
	sprite_size = Vector2(6, 6)
	sprite_offset = Vector2(-3, -3)
	sprite_loaded = true
	debug_color = Color.ORANGE_RED
	anim_speed = 0.05
	anim_frame_count = 2
	anim = Sprites.BOMB_ANIM


func setup(parent_actor: Actor) -> void:
	# Source: position = actor.position (bomb.monkey2:14), Destroy(300) (line 16).
	position = parent_actor.position
	schedule_destroy(300)
