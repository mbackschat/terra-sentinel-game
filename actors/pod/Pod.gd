class_name Pod
extends Actor

# Port of pod.monkey2. Slow-drifting target worth 1000 points — but kill it and
# eight Swarmers explode out. The Swarmer burst is what makes it dangerous.


func _init() -> void:
	actor_type = TYPE_POD
	flags |= FLAG_WRAP_Y
	# Sprite metrics per assets.monkey2: GrabAnim(112, 0, 14, 14, ...).
	sprite_size = Vector2(14, 14)
	sprite_offset = Vector2(-7, -7)
	sprite_loaded = true
	debug_color = Color(1, 0.5, 1)
	anim_speed = 0.0
	anim_frame_count = 1
	anim = Sprites.POD_ANIM

	# Defender pods meander visibly in 2D. The upstream pod.monkey2:15-19 used
	# Rnd(-.002,.002) on x only (the y assignment was a duplicate of x) — ~7 px/min,
	# imperceptible. We drift both axes at ±0.5 px/tick (~30 px/s max): a clearly
	# visible slow float that still reads as the "slow floater" tier (player thrust
	# is 10/tick, baiters chase at 2/tick). Tune the range to adjust the pace.
	position = Vector2(
		randf() * World.PLANET_WIDTH,
		randf() * (World.PLANET_HEIGHT * 0.5 + World.PLANET_HEIGHT * 0.25))
	velocity.x = randf_range(-0.5, 0.5)
	velocity.y = randf_range(-0.5, 0.5)


func on_killed() -> void:
	# Source pod.monkey2:23-31. Eight Swarmers spawn at the pod's position, then the
	# base Actor.on_killed runs (which calls Explode).
	for i in 8:
		var s := Swarmer.new()
		s.setup(self)
		if get_parent() != null:
			get_parent().add_child(s)
	super.on_killed()
