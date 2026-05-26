class_name Humanoid
extends Actor

# Port of humanoid.monkey2. 5-state FSM tracking the McGuffin entity.

const STATE_IDLE: int = 1
const STATE_UNDER_ATTACK: int = 2
const STATE_PICKED_UP: int = 3
const STATE_FALLING: int = 4
const STATE_RESCUED: int = 5

var i_velocity: Vector2 = Vector2.ZERO
var lander = null   # Lander or MockLander — duck-typed for i_velocity field
var player: Player = null


func _init() -> void:
	actor_type = TYPE_HUMANOID
	# Sprite metrics per assets.monkey2: GrabAnim(164,1,6,16,...)
	sprite_size = Vector2(6, 16)
	sprite_offset = Vector2(-3, -8)
	sprite_loaded = true
	debug_color = Color.MAGENTA
	anim = Sprites.HUMANOID_ANIM
	anim_speed = 0.05
	anim_frame_count = 2
	# Random horizontal drift per source line 29: ivelocity.x = Rnd(-.1, .1)
	i_velocity = Vector2(randf_range(-0.1, 0.1), 0.0)
	state = STATE_IDLE


func on_update() -> void:
	match state:
		STATE_IDLE:
			position.y = World.mountain_y(position.x)
			velocity = i_velocity
		STATE_UNDER_ATTACK:
			velocity = Vector2.ZERO
		STATE_PICKED_UP:
			velocity.x = 0.0
			if lander != null:
				velocity.y = -lander.i_velocity.y
		STATE_FALLING:
			if position.y >= World.mountain_y(position.x):
				position.y = World.mountain_y(position.x)
				velocity = i_velocity
				state = STATE_IDLE
			else:
				if velocity.y < 0.0:
					velocity.y = 0.0
				velocity.y += 0.01
		STATE_RESCUED:
			position.x = player.position.x
			# Source: position.y = player.position.y + player.image.Bounds.Bottom + 4 - image.Bounds.Top
			# Bounds.Bottom for player (centered 30x12 sprite) = +6; image.Bounds.Top for humanoid = -8.
			position.y = player.position.y + 6.0 + 4.0 - (-8.0)
			if position.y >= World.mountain_y(position.x):
				position.y = World.mountain_y(position.x)
				velocity = i_velocity
				state = STATE_IDLE
				_spawn_bonus(player)
			else:
				velocity = Vector2.ZERO
	_apply_motion()


func on_collide(actor: Actor) -> void:
	if state == STATE_FALLING:
		var p := actor as Player
		if p != null:
			player = p
			state = STATE_RESCUED
			_spawn_bonus(p)


func _spawn_bonus(p: Player) -> void:
	var b := Bonus.new()
	b.setup(p)
	if get_parent() != null:
		get_parent().add_child(b)
