class_name Lander
extends Actor

# Port of lander.monkey2. 4-state FSM that hunts humanoids and converts them
# to Mutants if it can drag one to the top of the screen.

const STATE_IDLE: int = 1
const STATE_HOMING: int = 2
const STATE_ATTACKING: int = 3
const STATE_PICKINGUP: int = 4

var i_velocity: Vector2 = Vector2.ZERO
var hover_h: float = 0.0
var humanoid: Humanoid = null


func _init() -> void:
	actor_type = TYPE_LANDER
	sprite_size = Vector2(18, 16)
	sprite_offset = Vector2(-9, -8)
	sprite_loaded = true
	debug_color = Color.GREEN
	anim_speed = 0.5
	anim_frame_count = 4
	anim = Sprites.LANDER_ANIM
	# Difficulty-blended velocity per source lines 32-35
	var v1 := Vector2(randf_range(0.5, 1), randf_range(0.5, 1))
	var v2 := Vector2(randf_range(2, 3), randf_range(2, 3))
	i_velocity = v1.lerp(v2, GameState.difficulty)
	if randf() >= 0.5:
		i_velocity.x = -i_velocity.x
	velocity = i_velocity
	hover_h = randf_range(48, 96)
	state = STATE_IDLE
	# Random spawn (overridden by test setup as needed)
	position.x = randf() * World.PLANET_WIDTH
	position.y = randf() * (World.PLANET_HEIGHT / 3.0) + World.PLANET_HEIGHT / 9.0
	set_fire_timer(150, 50)


# Constants from sprite bounds (centered handle).
const _BOUNDS_TOP: float = -8.0
const _BOUNDS_BOTTOM: float = 8.0


func on_update() -> void:
	# Update velocity by state (source lines 50-74)
	match state:
		STATE_IDLE, STATE_HOMING:
			velocity.x = i_velocity.x
			var dy: float = World.mountain_y(position.x) - hover_h - position.y
			if dy > 16.0:
				velocity.y = i_velocity.y
			elif dy < -16.0:
				velocity.y = -i_velocity.y
			else:
				velocity.y = 0.0
		STATE_ATTACKING:
			velocity.x = 0.0
			velocity.y = i_velocity.y
		STATE_PICKINGUP:
			velocity.x = 0.0
			if position.y + _BOUNDS_TOP <= 0.0:
				position.y = -_BOUNDS_TOP
				velocity.y = 0.0
			else:
				velocity.y = -i_velocity.y

	_apply_motion()

	# Update state transitions (source lines 78-145)
	match state:
		STATE_IDLE:
			humanoid = ActorRegistry.find_random(TYPE_HUMANOID, Humanoid.STATE_IDLE) as Humanoid
			if humanoid != null:
				state = STATE_HOMING
		STATE_HOMING:
			if humanoid.state == Humanoid.STATE_IDLE:
				if abs(World.delta_x(position.x, humanoid.position.x)) < abs(i_velocity.x):
					humanoid.lander = self
					humanoid.state = Humanoid.STATE_UNDER_ATTACK
					state = STATE_ATTACKING
			else:
				humanoid = null
				state = STATE_IDLE
		STATE_ATTACKING:
			if humanoid.state == Humanoid.STATE_UNDER_ATTACK:
				if position.y + _BOUNDS_BOTTOM >= humanoid.position.y - 8.0 - 4.0:
					humanoid.state = Humanoid.STATE_PICKED_UP
					state = STATE_PICKINGUP
					# Source lander.monkey2:113 had `'PlaySound("asset::Powerup8.wav",.75)` commented.
					# Polish pass enables it; -3 dB matches source's .75 amplitude (20*log10(.75) ≈ -2.5).
					Audio.play("powerup", -3.0)
			else:
				humanoid.lander = null
				humanoid = null
				state = STATE_IDLE
		STATE_PICKINGUP:
			if humanoid.state == Humanoid.STATE_PICKED_UP:
				if humanoid.position.y - 8.0 <= 0.0:
					humanoid.explode()
					humanoid = null
					var mut := Mutant.new()
					mut.setup(self)
					if get_parent() != null:
						get_parent().add_child(mut)
					state = STATE_IDLE
					explode()
					return
			else:
				humanoid.lander = null
				humanoid = null
				state = STATE_IDLE


func on_killed() -> void:
	match state:
		STATE_ATTACKING:
			if humanoid != null and humanoid.state == Humanoid.STATE_UNDER_ATTACK:
				humanoid.state = Humanoid.STATE_IDLE
				humanoid.lander = null
		STATE_PICKINGUP:
			if humanoid != null and humanoid.state == Humanoid.STATE_PICKED_UP:
				humanoid.state = Humanoid.STATE_FALLING
				humanoid.lander = null
	explode()
