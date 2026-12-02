# ResourceField - stores chunk gatherable spots as plain data and only
# instantiates a scripted ResourceNode when the player is close enough to see
# or use it. Depleted timers survive despawn/respawn, so a node harvested at the
# edge of the radius still respawns on schedule.
#
# Chunks register deterministic spot tables while they are dressed; the field
# lives at the scene root and is created lazily by the first chunk.
class_name ResourceField
extends Node3D

const MATERIALIZE_RADIUS: float = 58.0
const DEMATERIALIZE_RADIUS: float = 74.0
const TICK_SECONDS: float = 0.25
const MAX_ACTIVE: int = 28
const STATE_LIMIT: int = 512

static var instance: ResourceField = null

var _spots: Dictionary = {}        # chunk key -> Array[Dictionary]
var _active: Dictionary = {}       # spot id -> ResourceNode
var _spot_chunk: Dictionary = {}   # spot id -> chunk key
var _respawn: Dictionary = {}      # spot id -> respawn time in msec
var _growth: Dictionary = {}       # spot id -> growth-complete time in msec
var _clock: float = 0.0

func _ready() -> void:
	instance = self
	add_to_group("resource_field")

func _exit_tree() -> void:
	if instance == self:
		instance = null

static func ensure(tree: SceneTree, owner: Node = null) -> ResourceField:
	if instance != null and is_instance_valid(instance):
		return instance
	var host: Node = owner if owner != null else (tree.current_scene if tree.current_scene != null else tree.root)
	if host == null:
		return null
	var field := ResourceField.new()
	field.name = "ResourceField"
	host.add_child(field)
	return instance

func register_chunk(key: Vector2i, spots: Array[Dictionary]) -> void:
	if _spots.has(key):
		return
	var stored: Array[Dictionary] = []
	for spot in spots:
		var id := _spot_id(spot["pos"])
		stored.append({"id": id, "pos": spot["pos"], "kind": spot["kind"]})
		_spot_chunk[id] = key
	_spots[key] = stored

func unregister_chunk(key: Vector2i) -> void:
	if not _spots.has(key):
		return
	var stored: Array = _spots[key]
	for spot in stored:
		var id: Vector2i = spot["id"]
		if _active.has(id):
			_dematerialize(id)
		_spot_chunk.erase(id)
		_growth.erase(id)
	_spots.erase(key)

func _process(delta: float) -> void:
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = TICK_SECONDS
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	var player: Node3D = GameManager.player
	if player == null or not is_instance_valid(player):
		return
	var pp: Vector3 = player.global_position

	for id in _active.keys():
		var node: ResourceNode = _active[id]
		if not is_instance_valid(node):
			_active.erase(id)
			_spot_chunk.erase(id)
			continue
		if _flat_distance_sq(pp, node.global_position) > DEMATERIALIZE_RADIUS * DEMATERIALIZE_RADIUS:
			_dematerialize(id)
	if _active.size() >= MAX_ACTIVE:
		return

	var pending: Array[Dictionary] = []
	for key in _spots:
		var stored: Array = _spots[key]
		for spot in stored:
			var id: Vector2i = spot["id"]
			if _active.has(id):
				continue
			var dist_sq: float = _flat_distance_sq(pp, spot["pos"])
			if dist_sq <= MATERIALIZE_RADIUS * MATERIALIZE_RADIUS:
				pending.append({"d": dist_sq, "spot": spot, "chunk": key})
	pending.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["d"]) < float(b["d"]))
	for entry in pending:
		if _active.size() >= MAX_ACTIVE:
			break
		_materialize(entry["spot"], entry["chunk"])
	_prune_respawn()

func _materialize(spot: Dictionary, chunk_key: Vector2i) -> void:
	var id: Vector2i = spot["id"]
	var node := ResourceNode.new()
	node.kind = str(spot["kind"])
	node.position = spot["pos"]
	add_child(node)
	_active[id] = node
	_spot_chunk[id] = chunk_key
	var respawn_at: int = int(_respawn.get(id, 0))
	if respawn_at > 0:
		var remaining: float = (respawn_at - Time.get_ticks_msec()) / 1000.0
		if remaining <= 0.0:
			_respawn.erase(id)
		else:
			node.mark_depleted(remaining)
	var growth_end: int = int(_growth.get(id, 0))
	if growth_end > 0:
		node.resume_growth_until(growth_end)
		if Time.get_ticks_msec() >= growth_end:
			_growth.erase(id)

func _dematerialize(id: Vector2i) -> void:
	var node: ResourceNode = _active.get(id)
	_active.erase(id)
	if node == null or not is_instance_valid(node):
		return
	if node.depleted and node.respawn_at_msec > 0:
		_respawn[id] = node.respawn_at_msec
	else:
		_respawn.erase(id)
	if not node.depleted and not node.mature:
		_growth[id] = node.growth_end_msec()
	else:
		_growth.erase(id)
	node.queue_free()

func _prune_respawn() -> void:
	if _respawn.size() <= STATE_LIMIT:
		return
	var now: int = Time.get_ticks_msec()
	for id in _respawn.keys():
		if int(_respawn[id]) <= now:
			_respawn.erase(id)

func _flat_distance_sq(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return dx * dx + dz * dz

func _spot_id(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x * 4.0), roundi(pos.z * 4.0))
