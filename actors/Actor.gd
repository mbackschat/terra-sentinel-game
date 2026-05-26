class_name Actor
extends Node2D

# Port of actor.monkey2:42-267. Base class for every interactive entity.
# tick() is Monkey 2's `Method Update` template-method; subclasses override
# on_update() (virtual) for movement and AI.

# --- State values -------------------------------------------------------
const STATE_FRAGGING: int = -1
const STATE_DEAD: int = 0
const STATE_ALIVE: int = 1

# --- Behavior flags -----------------------------------------------------
const FLAG_WRAP_Y: int = 1
const FLAG_CLAMP_Y: int = 2
const FLAG_AUTODESTROY: int = 4
const FLAG_X_FLIP_IMAGE: int = 8

# --- Actor type tags (parity with actor.monkey2:7-19) -------------------
const TYPE_PLAYER: int = 1
const TYPE_HUMANOID: int = 2
const TYPE_LAZER: int = 3
const TYPE_LANDER: int = 4
const TYPE_MUTANT: int = 5
const TYPE_BOMBER: int = 6
const TYPE_BAITER: int = 7
const TYPE_POD: int = 8
const TYPE_SWARMER: int = 9
const TYPE_BULLET: int = 16
const TYPE_BOMB: int = 17
const TYPE_BONUS: int = 20

# --- Shared frag-noise table (actor.monkey2:4, 405-408) -----------------
const FRAG_NOISE_SIZE: int = 4096
static var frag_noise: PackedFloat32Array = _init_frag_noise()


static func _init_frag_noise() -> PackedFloat32Array:
	var arr := PackedFloat32Array()
	arr.resize(FRAG_NOISE_SIZE)
	for i in FRAG_NOISE_SIZE:
		arr[i] = randf_range(1.0, 1.5)
	return arr


# --- Instance state -----------------------------------------------------
var actor_type: int = 0
var state: int = STATE_ALIVE
var flags: int = 0

# Note: Node2D already provides `position`. We use it directly.
var velocity: Vector2 = Vector2.ZERO
var in_view: bool = false
var render_x: float = 0.0
var coll_rect: Rect2 = Rect2()

# Sprite footprint. The actual texture lives on a child Sprite2D/AnimatedSprite2D;
# these fields mirror the dimensions for collision/clamp/visibility math.
# sprite_offset is the top-left offset from `position` (negative for centered handle).
var sprite_size: Vector2 = Vector2.ZERO
var sprite_offset: Vector2 = Vector2.ZERO
var sprite_loaded: bool = false      # true once a subclass has set up its image

# Animation frame phase (subclasses with anim_speed > 0 advance this).
var anim_time: float = 0.0
var anim_speed: float = 0.0
var anim_frame_count: int = 0        # 0 = no animation

# Animation frames (Array[AtlasTexture]). Empty for actors without atlas wiring;
# Actor._draw falls back to a debug rectangle in that case. Set by each subclass
# in _init() — e.g. `anim = Sprites.LANDER_ANIM`.
var anim: Array[AtlasTexture] = []

# Frag / implode-explode visual state.
var frag_time: float = 0.0
var frag_speed: float = 0.0
var frag_scale: float = 0.0
# The AtlasTexture frame the frag scatter draws from. Captured at explode/implode
# time so the explosion uses whatever frame was visible at death.
var frag_atlas: AtlasTexture = null

# Debug-render color used only as a fallback when `anim` is empty.
var debug_color: Color = Color.WHITE

# Auto-fire timer (Actor.tick spawns a bullet when this hits 0).
var fire_timer: int = 0
var fire_min: int = 0
var fire_max: int = 0

# Self-destruct countdown (Monkey 2's Destroy(timeout) overload).
var destroy_timer: int = 0


func _ready() -> void:
	if actor_type != 0:
		add_to_group(ActorRegistry._group_name_for(actor_type))
		add_to_group(&"actors")
		ActorRegistry.register(actor_type)


func _physics_process(_delta: float) -> void:
	tick()
	queue_redraw()


# --- Template method (actor.monkey2:118-155) ----------------------------
func tick() -> void:
	if state == STATE_FRAGGING:
		frag_time += frag_speed
		if frag_time > 0:
			in_view = true
			render_x = World.render_x(position.x)
			if frag_time >= 1.0:
				state = STATE_DEAD
			return
		# frag_time <= 0: implode complete, actor is alive again
		state = STATE_ALIVE

	on_update()

	if state <= 0: return

	if destroy_timer > 0:
		destroy_timer -= 1
		if destroy_timer <= 0:
			destroy()
			return

	if in_view and fire_timer > 0:
		fire_timer -= 1
		if fire_timer <= 0:
			spawn_bullet()
			fire_timer = randi_range(fire_min, fire_max)


# --- Virtual hooks (actor.monkey2:159-225) ------------------------------

func on_update() -> void:
	_apply_motion()


func on_collide(other: Actor) -> void:
	other.on_killed()
	explode()


func on_killed() -> void:
	explode()


# --- Default movement (actor.monkey2:159-216) ---------------------------
func _apply_motion() -> void:
	in_view = false

	position += velocity
	position.x = World.wrap_x(position.x)

	if anim_frame_count > 0:
		anim_time = fposmod(anim_time + anim_speed, float(anim_frame_count))

	if not sprite_loaded:
		return

	if flags & FLAG_CLAMP_Y:
		# Monkey 2: clamp(y, -bounds.top, ViewHeight - bounds.bottom)
		# With sprite_offset = (-w/2, -h/2) and sprite_size = (w, h):
		#   bounds.top = sprite_offset.y, bounds.bottom = sprite_offset.y + sprite_size.y
		position.y = clamp(
			position.y,
			-sprite_offset.y,
			World.VIEW_HEIGHT - (sprite_offset.y + sprite_size.y))
	elif flags & FLAG_WRAP_Y:
		if position.y < 0:
			position.y += World.VIEW_HEIGHT
		elif position.y >= World.VIEW_HEIGHT:
			position.y -= World.VIEW_HEIGHT

	if actor_type == TYPE_PLAYER:
		in_view = true
		GameState.scroll_x = World.wrap_x(position.x - render_x - World.VIEW_X)
	else:
		render_x = World.render_x(position.x)
		# Visibility check: bounds.right = sprite_offset.x + sprite_size.x, bounds.left = sprite_offset.x
		var right_edge := render_x + sprite_offset.x + sprite_size.x
		var left_edge := render_x + sprite_offset.x
		in_view = right_edge > 0 and left_edge < World.VIEW_WIDTH

	if (flags & FLAG_AUTODESTROY) and not in_view:
		destroy()
		return

	# Update collision AABB in planet coordinates.
	var x0 := position.x + sprite_offset.x
	var y0 := position.y + sprite_offset.y
	if x0 + sprite_size.x > World.PLANET_WIDTH:
		x0 -= World.PLANET_WIDTH
	coll_rect = Rect2(x0, y0, sprite_size.x, sprite_size.y)


# --- Explode / Implode (actor.monkey2:74-105) ---------------------------
func explode() -> void:
	# Source actor.monkey2:88-105 had `'PlaySound("asset::Explosion6.wav")` commented
	# at line 90. We've enabled audio in the polish pass — see globals/Audio.gd.
	Audio.play("explosion")
	if state > 0:
		ActorRegistry.decrement(actor_type)
	if not sprite_loaded:
		destroy()
		return
	frag_atlas = _current_frame()
	frag_time = 0.0
	frag_speed = 0.01
	frag_scale = 50.0
	state = STATE_FRAGGING


func implode() -> void:
	if not sprite_loaded:
		return
	frag_atlas = _current_frame()
	frag_time = 1.0
	frag_speed = -0.01
	frag_scale = 50.0
	state = STATE_FRAGGING


func _current_frame() -> AtlasTexture:
	if anim.is_empty():
		return null
	return anim[int(anim_time) % anim.size()]


func destroy() -> void:
	if state > 0:
		ActorRegistry.decrement(actor_type)
	state = STATE_DEAD


func schedule_destroy(timeout: int) -> void:
	destroy_timer = timeout


func set_fire_timer(easy: int, hard: int) -> void:
	# Monkey 2: fireMax = (hard-easy) * Difficulty + easy
	fire_min = 0
	fire_max = int((hard - easy) * GameState.difficulty + easy)
	fire_timer = randi_range(fire_min, max(fire_max, fire_min + 1))


func spawn_bullet() -> void:
	# Spawned as a sibling of self. Source: actor.monkey2:150 — `New Bullet(Self)`.
	var b := Bullet.new()
	b.setup(self)
	if get_parent() != null:
		get_parent().add_child(b)


# Renderer — three branches:
#   1. STATE_FRAGGING + frag_atlas → 3×3 block scatter from the source atlas frame
#   2. anim populated → atlas frame (with optional horizontal mirror for FLAG_X_FLIP_IMAGE)
#   3. fallback → debug-colored rectangle (anim empty, e.g. for actors not yet wired)
func _draw() -> void:
	if state == STATE_DEAD or not sprite_loaded:
		return
	if state == STATE_FRAGGING:
		_draw_frag()
		return
	if anim.is_empty():
		_draw_debug_rect()
		return
	_draw_sprite()


# Source actor.monkey2:227-242 — 3×3 chunks of the sprite fly outward by a
# noise-weighted offset that scales with frag_time * frag_scale.
func _draw_frag() -> void:
	if frag_atlas == null:
		# Fallback for actors that never had a real sprite frame (none today).
		var alpha: float = 1.0 - clamp(frag_time, 0.0, 1.0)
		var col := debug_color
		col.a = alpha
		draw_rect(Rect2(sprite_offset, sprite_size).grow(2), col, false, 1.0)
		return
	var region: Rect2 = frag_atlas.region
	var w: float = region.size.x
	var h: float = region.size.y
	var noise_idx: int = 0
	var iy: float = 1.0
	while iy < h - 1.0:
		var ix: float = 1.0
		while ix < w - 1.0:
			var t: float = frag_noise[noise_idx % FRAG_NOISE_SIZE] * frag_scale * frag_time + 1.0
			var dx: float = ix - w * 0.5
			var dy: float = iy - h * 0.5
			var src_rect: Rect2 = Rect2(region.position.x + ix - 1.0,
										region.position.y + iy - 1.0, 3.0, 3.0)
			var dst_rect: Rect2 = Rect2(dx * t - 1.0, dy * t - 1.0, 3.0, 3.0)
			draw_texture_rect_region(frag_atlas.atlas, dst_rect, src_rect)
			noise_idx += 1
			ix += 3.0
		iy += 3.0


func _draw_sprite() -> void:
	var frame: AtlasTexture = anim[int(anim_time) % anim.size()]
	var dest_rect := Rect2(sprite_offset, sprite_size)
	if flags & FLAG_X_FLIP_IMAGE:
		# Mirror horizontally by negating the destination width — Godot's
		# draw_texture_rect_region honors negative width / height as a flip.
		dest_rect = Rect2(sprite_offset.x + sprite_size.x, sprite_offset.y,
						  -sprite_size.x, sprite_size.y)
	draw_texture_rect_region(frame.atlas, dest_rect, frame.region)


func _draw_debug_rect() -> void:
	draw_rect(Rect2(sprite_offset, sprite_size), debug_color, true)


func _physics_process_post_redraw() -> void:
	queue_redraw()
