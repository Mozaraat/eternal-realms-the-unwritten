# AmbientProps - keeps a walkable stretch of wild country physical and usable
# without paying for it everywhere. Chunks register deterministic spot tables
# (loose stones, fallen branches, leaf litter, diggable soil and stream banks)
# while they are dressed; only the nearest spots become real nodes.
#
# Stone and branch spots materialize as RigidBody3D props the player can shove
# around. The rest become WildProp interactables. Moved props remember the
# position they were left at, so kicking a stone away and walking back later
# finds it where it came to rest instead of resetting.

extends Node3D

const MATERIALIZE_RADIUS: float = 40.0
const DEMATERIALIZE_RADIUS: float = 54.0
const TICK_SECONDS: float = 0.3
const MAX_ACTIVE: int = 22
const MOVE_STATE_LIMIT: int = 256

const KICKABLE_KINDS: Array[String] = ["stone", "branch"]

static var instance: Node3D = null

const WildPropScript := preload("res://entities/wild_prop.gd")
const WorldOccupancy := preload("res://core/world_occupancy.gd")

var _spots: Dictionary = {}        # chunk key -> Array[Dictionary]
var _ids: Dictionary = {}          # spot id -> true, for duplicate checks
var _active: Dictionary = {}       # spot id -> Node3D
var _spot_chunk: Dictionary = {}   # spot id -> chunk key
var _respawn: Dictionary = {}      # spot id -> respawn time in msec
var _moved: Dictionary = {}        # spot id -> Transform3D where it came to rest
var _clock: float = 0.0

static var _branch_mesh_cache: ArrayMesh = null

func _ready() -> void:
	instance = self
	add_to_group("ambient_props")

func _exit_tree() -> void:
	if instance == self:
		instance = null

static func ensure(tree: SceneTree, owner: Node = null) -> Node3D:
	if instance != null and is_instance_valid(instance):
		return instance
	var host: Node = owner if owner != null else (tree.current_scene if tree.current_scene != null else tree.root)
	if host == null:
		return null
	var props = (load("res://systems/ambient_props.gd") as Script).new()
	props.name = "AmbientProps"
	host.add_child(props)
	return instance

static func release_cache() -> void:
	_branch_mesh_cache = null

func register_chunk(key: Vector2i, spots: Array[Dictionary]) -> void:
	if _spots.has(key):
		return
	var stored: Array[Dictionary] = []
	for spot in spots:
		var id := _spot_id(spot["pos"])
		if _ids.has(id):
			continue
		var entry := {"id": id, "pos": spot["pos"], "kind": spot["kind"]}
		stored.append(entry)
		_ids[id] = true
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
		_ids.erase(id)
		_spot_chunk.erase(id)
		_respawn.erase(id)
	_spots.erase(key)

func spot_count() -> int:
	var total := 0
	for key in _spots:
		total += (_spots[key] as Array).size()
	return total

func active_count() -> int:
	return _active.size()

func _process(delta: float) -> void:
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = TICK_SECONDS
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	var inhabitants: Array[Node3D] = WorldOccupancy.inhabitants(get_tree())
	if inhabitants.is_empty():
		return

	for id in _active.keys():
		var node: Node3D = _active[id]
		if not is_instance_valid(node):
			_active.erase(id)
			_spot_chunk.erase(id)
			continue
		if _nearest_inhabitant_distance_sq(inhabitants, node.global_position) > DEMATERIALIZE_RADIUS * DEMATERIALIZE_RADIUS:
			_dematerialize(id)
			continue
		_rescue_fallen(node)
	if _active.size() >= MAX_ACTIVE:
		return

	var pending: Array[Dictionary] = []
	for key in _spots:
		var stored: Array = _spots[key]
		for spot in stored:
			var id: Vector2i = spot["id"]
			if _active.has(id):
				continue
			var dist_sq: float = _nearest_inhabitant_distance_sq(inhabitants, spot["pos"])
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
	var id: Vector2i = spot.get("id", _spot_id(spot["pos"]))
	var kind := str(spot["kind"])
	var pos: Vector3 = spot["pos"]
	var node: Node3D
	if kind in KICKABLE_KINDS:
		var body := make_kickable(kind, int(id.x * 73856093) ^ int(id.y * 19349663))
		body.name = "%s_%d_%d" % [kind.capitalize(), id.x, id.y]
		var rest: Variant = _moved.get(id)
		if rest is Transform3D:
			body.transform = rest
		else:
			body.position = pos + Vector3(0, 0.45, 0)
			body.rotation.y = float((id.x * 37 + id.y * 91) % 628) / 100.0
		node = body
	else:
		var prop = WildPropScript.new()
		prop.name = kind.capitalize()
		prop.configure(kind, int(id.x * 83492791) ^ int(id.y * 2654435761))
		prop.position = pos
		node = prop
	add_child(node)
	_active[id] = node
	_spot_chunk[id] = chunk_key
	if node is RigidBody3D:
		_settle_kickable(node as RigidBody3D)
	var respawn_at: int = int(_respawn.get(id, 0))
	if respawn_at > 0 and node.get_script() == WildPropScript:
		var remaining: float = (respawn_at - Time.get_ticks_msec()) / 1000.0
		if remaining <= 0.0:
			_respawn.erase(id)
		else:
			node.mark_depleted(remaining)

func _dematerialize(id: Vector2i) -> void:
	var node: Node3D = _active.get(id)
	_active.erase(id)
	if node == null or not is_instance_valid(node):
		return
	if node.get_script() == WildPropScript:
		var prop = node
		if prop.depleted and prop.respawn_at_msec > 0:
			_respawn[id] = prop.respawn_at_msec
		else:
			_respawn.erase(id)
	elif node is RigidBody3D:
		if _is_below_ground(node as RigidBody3D):
			_moved.erase(id)
		else:
			_moved[id] = (node as RigidBody3D).transform
		if _moved.size() > MOVE_STATE_LIMIT:
			_moved.clear()
	node.queue_free()

## A kicked stone can outlive the collision under it when its chunk streams out,
## and the settle timer stops once the ground is first solid. Without this it
## falls forever and its buried resting place would be saved and replayed.
func _is_below_ground(body: RigidBody3D) -> bool:
	var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
	if cm == null:
		return false
	var pos: Vector3 = body.global_position
	return pos.y < cm.get_height(pos.x, pos.z) - 3.0

func _rescue_fallen(node: Node3D) -> void:
	if not node is RigidBody3D:
		return
	var body := node as RigidBody3D
	if not _is_below_ground(body):
		return
	var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
	var pos: Vector3 = body.global_position
	body.global_position = Vector3(pos.x, cm.get_height(pos.x, pos.z) + 0.6, pos.z)
	body.linear_velocity = Vector3.ZERO
	body.angular_velocity = Vector3.ZERO

func _prune_respawn() -> void:
	if _respawn.size() <= MOVE_STATE_LIMIT:
		return
	var now: int = Time.get_ticks_msec()
	for id in _respawn.keys():
		if int(_respawn[id]) <= now:
			_respawn.erase(id)

func _nearest_inhabitant_distance_sq(inhabitants: Array[Node3D], world_position: Vector3) -> float:
	var nearest: float = INF
	for inhabitant in inhabitants:
		if is_instance_valid(inhabitant) and inhabitant.is_inside_tree():
			nearest = minf(nearest, _flat_distance_sq(inhabitant.global_position, world_position))
	return nearest

func _flat_distance_sq(a: Vector3, b: Vector3) -> float:
	var dx: float = a.x - b.x
	var dz: float = a.z - b.z
	return dx * dx + dz * dz

func _spot_id(pos: Vector3) -> Vector2i:
	return Vector2i(roundi(pos.x * 4.0), roundi(pos.z * 4.0))

# ---------------------------------------------------------------------------
# Kickable factory
# ---------------------------------------------------------------------------
static func make_kickable(kind: String, seed_value: int) -> RigidBody3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var body := RigidBody3D.new()
	body.continuous_cd = true
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = Constants.LAYER_WORLD | Constants.LAYER_PLAYER | Constants.LAYER_NPC | Constants.LAYER_CREATURE
	body.linear_damp = 0.7
	body.angular_damp = 1.4
	var mat := PhysicsMaterial.new()
	mat.friction = 0.9
	mat.bounce = 0.03
	body.physics_material_override = mat
	body.add_to_group("loose_prop")
	body.add_to_group("ambient_prop")
	var mi := MeshInstance3D.new()
	var cs := CollisionShape3D.new()
	if kind == "branch":
		body.mass = rng.randf_range(0.9, 1.6)
		mi.mesh = _branch_mesh()
		mi.rotation.y = rng.randf_range(-0.15, 0.15)
		var box := BoxShape3D.new()
		box.size = Vector3(0.92, 0.13, 0.14)
		cs.shape = box
		cs.position = Vector3(0, 0.09, 0)
	else:
		body.mass = rng.randf_range(2.5, 5.5)
		var s := rng.randf_range(1.1, 1.9)
		mi.mesh = VegetationKit.get_mesh("pebble")
		mi.scale = Vector3(s, s * rng.randf_range(0.75, 0.95), s * rng.randf_range(0.85, 1.05))
		var sphere := SphereShape3D.new()
		sphere.radius = 0.17 * s
		cs.shape = sphere
		cs.position = Vector3(0, 0.10 * s, 0)
	body.add_child(mi)
	body.add_child(cs)
	return body

## Streamed spots usually appear before their chunk collision exists. The stock
## LooseProps settle timer is one-shot; ambient props retry until the ground
## under them is solid, so a stone can never stay frozen a few metres away.
func _settle_kickable(body: RigidBody3D) -> void:
	body.freeze = true
	var settle := Timer.new()
	settle.wait_time = 0.5
	settle.autostart = true
	body.add_child(settle)
	settle.timeout.connect(func() -> void:
		if not is_instance_valid(body) or not body.is_inside_tree():
			settle.stop()
			return
		var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
		if cm == null:
			return
		var pos: Vector3 = body.global_position
		var ground_y: float = cm.get_height(pos.x, pos.z)
		if pos.y < ground_y - 3.0:
			body.global_position = Vector3(pos.x, ground_y + 0.6, pos.z)
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
		if not cm.is_ground_ready(pos):
			body.freeze = true
			return
		body.freeze = false
		settle.stop()
	)

static func _branch_mesh() -> ArrayMesh:
	if _branch_mesh_cache != null:
		return _branch_mesh_cache
	var rng := RandomNumberGenerator.new()
	rng.seed = 4157
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Color(0.20, 0.14, 0.09)
	var hi := Color(0.38, 0.28, 0.17)
	var a := Vector3(-0.46, 0.05, 0.0)
	var b := Vector3(0.44, 0.08, 0.03)
	MeshKit.cylinder_between(st, a, b, 0.055, 0.042, 7, lo, hi)
	MeshKit.cylinder_between(st, Vector3(0.05, 0.065, 0.01), Vector3(0.28, 0.085, -0.2), 0.028, 0.014, 6, lo, hi)
	MeshKit.cylinder_between(st, Vector3(-0.22, 0.055, 0.01), Vector3(-0.32, 0.075, 0.19), 0.024, 0.012, 6, lo, hi)
	st.set_material(_bark_material())
	_branch_mesh_cache = st.commit()
	return _branch_mesh_cache

static func _bark_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.96
	return mat
