# WorldDetailDirector - keeps only player-adjacent bodies and landmarks at full detail.
#
# Terrain chunks already stream around the player. Characters and settlement
# landmarks did not: every NPC, monster and regional monument stayed visible and
# simulated no matter how far away it was. That left thousands of draw calls for
# people the player could not see. This director puts distant bodies to sleep and
# hides distant landmarks, while the living-world records (schedules, farms,
# herds, businesses) keep advancing in their own systems.
class_name WorldDetailDirector
extends Node

const WorldOccupancy := preload("res://core/world_occupancy.gd")

const GROUP := "world_detail_director"
const CHECK_SECONDS: float = 0.35
const REVEAL_MARGIN: float = 12.0
const ROOT_DEFAULT_RANGE: float = 280.0

# Distance beyond which a body is no longer visible or simulated.
const BODY_RANGES := {
	"npc": 180.0,
	"enemy": 150.0,
	"critter": 110.0,
	"slime": 110.0,
}

var _anchors: Array[Node3D] = []
var _sleeping: Dictionary = {}
var _hidden_roots: Dictionary = {}
var _clock: float = 0.0
var _root_clock: float = 0.0
var range_scale: float = 1.0

## Presentation-only multiplier on the detail ranges, driven by WorldGovernor.
## Floors keep nearby people and wildlife on screen even on the lowest tier.
func set_range_scale(value: float) -> void:
	range_scale = clampf(value, 0.5, 1.2)

func _ready() -> void:
	add_to_group(GROUP)
	_refresh_anchors()
	set_process(true)

func _process(delta: float) -> void:
	_clock += delta
	if _clock < CHECK_SECONDS:
		return
	_clock = 0.0
	_refresh_anchors()
	_update_bodies()
	_update_roots()

func _refresh_anchors() -> void:
	_anchors = WorldOccupancy.detail_anchors(get_tree())

## Distance to the closest local observer. Players remain the primary anchors;
## autonomous NPCs keep their own district alive only when no player is present.
func nearest_player_distance(world_position: Vector3) -> float:
	if _anchors.is_empty():
		_refresh_anchors()
	if _anchors.is_empty():
		return INF
	var best := INF
	for anchor in _anchors:
		best = minf(best, anchor.global_position.distance_to(world_position))
	return best

func nearest_player_distance_xz(x: float, z: float) -> float:
	if _anchors.is_empty():
		_refresh_anchors()
	if _anchors.is_empty():
		return INF
	var point := Vector2(x, z)
	var best := INF
	for anchor in _anchors:
		best = minf(best, point.distance_to(Vector2(anchor.global_position.x, anchor.global_position.z)))
	return best

func is_any_player_within(world_position: Vector3, radius: float) -> bool:
	return nearest_player_distance(world_position) <= radius

func _update_bodies() -> void:
	for group_name in BODY_RANGES.keys():
		var range_m: float = maxf(60.0, float(BODY_RANGES[group_name]) * range_scale)
		for node in get_tree().get_nodes_in_group(str(group_name)):
			if not node is Node3D or not is_instance_valid(node):
				continue
			if _body_is_exempt(node):
				_wake(node)
				continue
			var distance := nearest_player_distance((node as Node3D).global_position)
			if distance > range_m:
				_sleep(node)
			else:
				_wake(node)
	_prune_sleeping()

func _body_is_exempt(node: Node) -> bool:
	if node.get_meta("detail_exempt", false):
		return true
	if node.get_meta("dungeon_floor", -1) != -1:
		return true
	if node.is_in_group("boss") or node.is_in_group("colossal_beast"):
		return true
	if node.get("_talking_to") != null:
		return true
	# Do not freeze an animal in the middle of a hunt or a blow. Those are rare
	# and short-lived, and waking into a half-finished attack would be worse.
	if node is Monster:
		var state: int = int((node as Monster).state)
		if state in [Monster.State.CHASE, Monster.State.RETREAT, Monster.State.WINDUP]:
			return true
	return false

func _sleep(node: Node3D) -> void:
	var id := node.get_instance_id()
	if _sleeping.has(id):
		return
	_sleeping[id] = {
		"visible": node.visible,
		"process": node.is_processing(),
		"physics": node.is_physics_processing(),
	}
	node.visible = false
	node.set_process(false)
	node.set_physics_process(false)

func _wake(node: Node3D) -> void:
	var id := node.get_instance_id()
	if not _sleeping.has(id):
		return
	var state: Dictionary = _sleeping[id]
	_sleeping.erase(id)
	if not is_instance_valid(node):
		return
	node.visible = bool(state["visible"])
	if bool(state["process"]):
		node.set_process(true)
	if bool(state["physics"]):
		node.set_physics_process(true)
	# Nobody was watching this body while it slept. Put it back where its daily
	# routine says it belongs instead of leaving it standing in an old spot.
	if node is NPC and node.has_method("_snap_to_schedule") and node.get("_talking_to") == null:
		node.call("_snap_to_schedule")

func _prune_sleeping() -> void:
	if _sleeping.is_empty():
		return
	for id in _sleeping.keys():
		if not is_instance_valid(instance_from_id(int(id))):
			_sleeping.erase(id)

func _update_roots() -> void:
	# Settlement detail outlives terrain streaming if left uncapped: a town can
	# stay drawn hundreds of metres past the last streamed chunk and then reads
	# as buildings floating on the sea plane. Never reveal detail beyond ground
	# that actually exists.
	var terrain_reach := INF
	var chunks := get_tree().get_first_node_in_group("chunk_manager") as ChunkManager
	if chunks != null:
		terrain_reach = maxf(128.0, (float(chunks.render_distance) + 0.5) * Constants.CHUNK_SIZE - 16.0)
	for node in get_tree().get_nodes_in_group("detail_root"):
		if not node is Node3D or not is_instance_valid(node):
			continue
		var root := node as Node3D
		var id := root.get_instance_id()
		var range_m: float = maxf(120.0, float(root.get_meta("detail_visible_range", ROOT_DEFAULT_RANGE)) * range_scale)
		range_m = minf(range_m, terrain_reach)
		var distance := nearest_player_distance(root.global_position)
		if distance > range_m + REVEAL_MARGIN:
			if not _hidden_roots.has(id):
				_hidden_roots[id] = true
				root.visible = false
		elif _hidden_roots.has(id):
			_hidden_roots.erase(id)
			root.visible = true
	_prune_roots()

func _prune_roots() -> void:
	if _hidden_roots.is_empty():
		return
	for id in _hidden_roots.keys():
		if not is_instance_valid(instance_from_id(int(id))):
			_hidden_roots.erase(id)

func get_stats() -> Dictionary:
	var sleeping := 0
	for id in _sleeping.keys():
		if is_instance_valid(instance_from_id(int(id))):
			sleeping += 1
	return {
		"players": WorldOccupancy.players(get_tree()).size(),
		"npcs": WorldOccupancy.active_npcs(get_tree()).size(),
		"anchors": _anchors.size(),
		"sleeping_bodies": sleeping,
		"hidden_roots": _hidden_roots.size(),
		"range_scale": range_scale,
	}
