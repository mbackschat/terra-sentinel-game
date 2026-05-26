class_name BotController
extends RefCounted

# CPU pilot for the title-screen attract-mode demo. Produces a BotIntent each tick
# that Player._read_intent() translates into the same shape as Godot Input — so
# the bot and human paths share Player.on_update's motion/fire/hyperspace logic.
# See docs/plans/attract-demo-plan.md.

# Mirrors the shape of what Player would read from Godot Input. The pitch field is
# tristate so callers can express "neutral" cleanly; the *_request bits are one-shot
# rising-edge intents consumed by Player's existing reverse_held / fire_held / etc.
# debounce.
class BotIntent:
	var pitch: float = 0.0           # -1 = pitch up, +1 = pitch down, 0 = neutral
	var thrust: bool = false
	var reverse_request: bool = false
	var fire_request: bool = false
	var hyperspace_request: bool = false
	var smart_bomb_request: bool = false


# Tuning constants. Public so tests can override fire_interval_ticks.
var fire_interval_ticks: int = 30                              # ≈ 2 shots/sec at 60Hz

const LAZER_SPEED_PX_PER_TICK: float = 16.0                    # matches Lazer.gd:27
const FIRE_ALIGN_TOLERANCE_PX: float = 8.0
const MUTANT_THREAT_RADIUS_PX: float = 200.0
const BOMBER_ALTITUDE_BAND_PX: float = 64.0
const REVERSE_HYSTERESIS_PX: float = 40.0
const PITCH_DEADBAND_PX: float = 4.0

var _fire_cooldown: int = 0


func decide(player: Player) -> BotIntent:
	var target: Actor = _select_target(player)
	var intent: BotIntent
	if target == null:
		intent = _idle_thrust()
	else:
		intent = _steer_toward(player, target)
	# Cooldown bookkeeping is centralised here so _idle_thrust and _steer_toward
	# can share the same "fire when ready" semantics.
	if intent.fire_request:
		_fire_cooldown = fire_interval_ticks - 1
	elif _fire_cooldown > 0:
		_fire_cooldown -= 1
	return intent


# Fallback when no target is in view. Keeps the showcase active (lazers fire on
# cooldown even with an empty wave). The trivial AI from Step 1 collapses to this.
func _idle_thrust() -> BotIntent:
	var intent := BotIntent.new()
	intent.thrust = true
	if _fire_cooldown <= 0:
		intent.fire_request = true
	return intent


# Priority queue of threats / opportunities. Higher items pre-empt lower ones.
# Pod is deliberately omitted — shooting it bursts 8 Swarmers, which is a net loss.
func _select_target(player: Player) -> Actor:
	# Guard against player not yet (or no longer) in the scene tree — unit tests
	# instantiate Player.new() without adding it to a SceneTree, so calling
	# get_tree() on it would emit a noisy "data.tree is null" error. is_inside_tree()
	# answers cleanly without touching the engine internals.
	if player == null or not player.is_inside_tree():
		return null
	var tree: SceneTree = player.get_tree()
	if tree == null:
		return null

	var t: Actor
	# 1. Lander mid-pickup — about to convert a humanoid into a Mutant.
	t = _find_closest_with_state(tree, player, Actor.TYPE_LANDER, Lander.STATE_PICKINGUP)
	if t != null: return t
	# 2. Falling humanoid — rescue catches feel like a flex; prioritise over
	# Lander ATTACKING because that lander has at most a brief window before its
	# humanoid hits PICKED_UP (which the bot would handle via priority 1 anyway).
	t = _find_closest_with_state(tree, player, Actor.TYPE_HUMANOID, Humanoid.STATE_FALLING)
	if t != null: return t
	# 3. Lander attacking.
	t = _find_closest_with_state(tree, player, Actor.TYPE_LANDER, Lander.STATE_ATTACKING)
	if t != null: return t
	# 4. Mutant within threat radius — immediate kill priority.
	t = _find_closest_within(tree, player, Actor.TYPE_MUTANT, MUTANT_THREAT_RADIUS_PX)
	if t != null: return t
	# 5. Baiter in view.
	t = _find_closest_in_view(tree, player, Actor.TYPE_BAITER)
	if t != null: return t
	# 6. Bomber within altitude band — easy plinking when aligned.
	t = _find_closest_altitude_band(tree, player, Actor.TYPE_BOMBER, BOMBER_ALTITUDE_BAND_PX)
	if t != null: return t
	# 7-8. Lander HOMING then IDLE — opportunistic kills before they reach humanoids.
	t = _find_closest_with_state(tree, player, Actor.TYPE_LANDER, Lander.STATE_HOMING)
	if t != null: return t
	t = _find_closest_with_state(tree, player, Actor.TYPE_LANDER, Lander.STATE_IDLE)
	if t != null: return t
	# 9. Swarmer cleanup.
	t = _find_closest_in_view(tree, player, Actor.TYPE_SWARMER)
	if t != null: return t
	return null


func _find_closest_with_state(tree: SceneTree, player: Player, actor_type: int, target_state: int) -> Actor:
	var best: Actor = null
	var best_dist: float = INF
	for node in tree.get_nodes_in_group(ActorRegistry._group_name_for(actor_type)):
		var a: Actor = node as Actor
		if a == null or a.state != target_state:
			continue
		var d: float = abs(World.delta_x(player.position.x, a.position.x))
		if d < best_dist:
			best_dist = d
			best = a
	return best


func _find_closest_within(tree: SceneTree, player: Player, actor_type: int, max_dist: float) -> Actor:
	var best: Actor = null
	var best_dist: float = max_dist
	for node in tree.get_nodes_in_group(ActorRegistry._group_name_for(actor_type)):
		var a: Actor = node as Actor
		if a == null or a.state <= 0:
			continue
		var d: float = abs(World.delta_x(player.position.x, a.position.x))
		if d < best_dist:
			best_dist = d
			best = a
	return best


func _find_closest_in_view(tree: SceneTree, player: Player, actor_type: int) -> Actor:
	var best: Actor = null
	var best_dist: float = INF
	for node in tree.get_nodes_in_group(ActorRegistry._group_name_for(actor_type)):
		var a: Actor = node as Actor
		if a == null or a.state <= 0 or not a.in_view:
			continue
		var d: float = abs(World.delta_x(player.position.x, a.position.x))
		if d < best_dist:
			best_dist = d
			best = a
	return best


func _find_closest_altitude_band(tree: SceneTree, player: Player, actor_type: int, band: float) -> Actor:
	var best: Actor = null
	var best_dist: float = INF
	for node in tree.get_nodes_in_group(ActorRegistry._group_name_for(actor_type)):
		var a: Actor = node as Actor
		if a == null or a.state <= 0:
			continue
		if abs(a.position.y - player.position.y) > band:
			continue
		var d: float = abs(World.delta_x(player.position.x, a.position.x))
		if d < best_dist:
			best_dist = d
			best = a
	return best


# Steer toward target altitude / facing; fire when lead-predicted Y aligns.
func _steer_toward(player: Player, target: Actor) -> BotIntent:
	var intent := BotIntent.new()
	var dx: float = World.delta_x(player.position.x, target.position.x)
	var dy: float = target.position.y - player.position.y

	# Reverse only when target is well behind us — avoids jitter at small dx.
	var desired_direction: float = 1.0 if dx > 0.0 else -1.0
	if desired_direction != player.direction and abs(dx) > REVERSE_HYSTERESIS_PX:
		intent.reverse_request = true

	# Pitch with hysteresis so we don't wobble around the deadband.
	if dy > PITCH_DEADBAND_PX:
		intent.pitch = 1.0
	elif dy < -PITCH_DEADBAND_PX:
		intent.pitch = -1.0

	intent.thrust = true

	# Lead firing — predict the target's y at impact and align to that, not its
	# current y. The lazer flies horizontally at LAZER_SPEED_PX_PER_TICK; the
	# horizontal travel time is the lead window.
	var target_in_front: bool = (dx > 0.0) == (player.direction > 0.0)
	if target_in_front and _fire_cooldown <= 0:
		var time_to_impact: float = abs(dx) / LAZER_SPEED_PX_PER_TICK
		var predicted_y: float = target.position.y + target.velocity.y * time_to_impact
		if abs(predicted_y - player.position.y) < FIRE_ALIGN_TOLERANCE_PX:
			intent.fire_request = true

	return intent
