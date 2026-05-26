class_name Bonus
extends Actor

# Port of bonus.monkey2. Score pop-up — spawned at player position,
# drifts with random velocity, self-destructs after 200 ticks.
# Awarding the 500 points is a *side effect* of construction.

var timeout: int = 200


func _init() -> void:
	actor_type = TYPE_BONUS
	flags |= FLAG_AUTODESTROY
	sprite_size = Vector2(22, 10)
	sprite_offset = Vector2(-11, -5)
	sprite_loaded = true
	debug_color = Color.CYAN
	anim = Sprites.BONUS_ANIM


func setup(p: Player) -> void:
	position = p.position
	velocity = Vector2(p.velocity.x + randf_range(-0.5, 0.5), randf_range(-0.2, 0.2))
	timeout = 200
	p.add_points(500)


func on_update() -> void:
	timeout -= 1
	if timeout <= 0:
		destroy()
		return
	_apply_motion()
