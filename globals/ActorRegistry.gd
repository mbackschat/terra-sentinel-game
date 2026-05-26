extends Node

# Replaces Monkey 2 globals from actor.monkey2:32-40:
#   ActorStacks, ActiveActors, Collisions, BlipColors, ActorPoints
#
# We use Godot groups for the actor stacks (cheap, built-in iteration),
# and dictionaries for the per-type metadata.

var counts: Dictionary = {}                # actor_type -> int
var blip_colors: Dictionary = {}           # actor_type -> Color
var actor_points: Dictionary = {}          # actor_type -> int
var collision_matrix: Dictionary = {}      # actor_type -> Array[int]


func register(actor_type: int) -> void:
	counts[actor_type] = counts.get(actor_type, 0) + 1


func decrement(actor_type: int) -> void:
	counts[actor_type] = max(0, counts.get(actor_type, 0) - 1)


func count(actor_type: int) -> int:
	return counts.get(actor_type, 0)


func reset() -> void:
	counts.clear()


func find_random(actor_type: int, with_state: int) -> Actor:
	# Equivalent to FindRandomActor(type, state) in actor.monkey2:391-401.
	var group_name := _group_name_for(actor_type)
	var tree: SceneTree = Engine.get_main_loop() as SceneTree
	if tree == null:
		return null
	var nodes: Array = tree.get_nodes_in_group(group_name)
	if nodes.is_empty():
		return null
	var start: int = randi() % nodes.size()
	for i in nodes.size():
		var a: Actor = nodes[(start + i) % nodes.size()] as Actor
		if a != null and a.state == with_state:
			return a
	return null


static func _group_name_for(actor_type: int) -> StringName:
	# Lazy: derive group names from the type id so the registry doesn't need
	# the strings hard-coded. (Each Actor subclass adds itself to "actor_<type>".)
	return StringName("actor_%d" % actor_type)
