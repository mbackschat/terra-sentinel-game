class_name Bomber
extends Actor

# Port of bomber.monkey2. Horizontal patroller that matches the player's altitude
# and drops bursts of 1-4 stationary bombs when vertically close.

var bombing: int = 0       # remaining bombs in the current burst
var bomb_timer: int = 0    # ticks until the next bomb in the burst drops


func _init() -> void:
	actor_type = TYPE_BOMBER
	flags |= FLAG_WRAP_Y
	# Sprite metrics per assets.monkey2: GrabAnim(308, 0, 12, 16, ...).
	sprite_size = Vector2(12, 16)
	sprite_offset = Vector2(-6, -8)
	sprite_loaded = true
	debug_color = Color(1, 0, 0.5)
	anim_speed = 0.1
	anim_frame_count = 4
	anim = Sprites.BOMBER_ANIM

	# Source: position random in upper half (bomber.monkey2:19). RNG decisions here
	# match the constructor; tests override via `position = ...` after instantiation.
	position = Vector2(
		randf() * World.PLANET_WIDTH,
		randf() * (World.PLANET_HEIGHT * 0.5) + World.PLANET_HEIGHT * 0.25)
	velocity = Vector2(randf_range(1, 2), 0)
	if randf() >= 0.5:
		velocity.x = -velocity.x


func on_update() -> void:
	var player: Player = GameState.current_player
	var dy: float = 0.0
	if player != null:
		dy = player.position.y - position.y
		# Altitude pursuit per bomber.monkey2:29-37.
		if dy > 0.0:
			velocity.y = min(velocity.y + 0.01, 1.0)
		else:
			velocity.y = max(velocity.y - 0.01, -1.0)

	_apply_motion()

	# Bomb-drop sequencing per bomber.monkey2:41-52. Mirrors source structure:
	# in-burst countdown takes priority; otherwise check trigger condition.
	if bombing > 0:
		bomb_timer -= 1
		if bomb_timer <= 0:
			var bomb := Bomb.new()
			bomb.setup(self)
			if get_parent() != null:
				get_parent().add_child(bomb)
			bomb_timer = randi_range(10, 30)
			bombing -= 1
	elif in_view and abs(dy) < 32.0:
		bombing = randi_range(1, 4)
