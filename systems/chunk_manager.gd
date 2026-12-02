# Chunk Streaming Manager
# Loads / unloads terrain chunks around the player. Heightfield sampling and
# mesh-array generation run on worker threads (nearest chunks first); mesh
# uploads, collision and prop/grass stages stay on the main thread in a small
# per-frame budget so streaming never causes a visible hitch.
extends Node3D
class_name ChunkManager

const FRAME_BUDGET_USEC: int = 5000
const MAX_TERRAIN_JOBS: int = 4
const MAX_TERRAIN_COMMITS_PER_FRAME: int = 1
# The tide mask is baked once for the whole continent so inland lakes stay at
# their own level wherever the player roams.
const WATER_MAP_EXTENT: float = 6000.0
const WATER_MAP_RES: int = 192
# Tree shadows are sampled at chunk granularity; past this band the canopy still
# renders but stops paying for the directional shadow map.
const TREE_SHADOW_CHUNKS: int = 3
const TREE_SHADOW_INTERVAL: float = 0.25
const AmbientPropsScript := preload("res://systems/ambient_props.gd")
const WorldOccupancy := preload("res://core/world_occupancy.gd")

var noise: TerrainNoise
var loaded_chunks: Dictionary = {}   # Vector2i -> Chunk
var last_player_chunk: Vector2i = Vector2i(9999, 9999)
var terrain_material: ShaderMaterial
var water: MeshInstance3D
var water_material: ShaderMaterial

static var shared_water_material: ShaderMaterial = null

var _building: Array[Chunk] = []
var streaming_enabled: bool = true
var _shadow_clock: float = 0.0

@export var render_distance: int = Constants.RENDER_DISTANCE

var current_water_level: float = Constants.WATER_LEVEL

func _ready() -> void:
	add_to_group("chunk_manager")
	GameManager.chunk_manager = self
	current_water_level = Constants.WATER_LEVEL
	noise = TerrainNoise.new(GameManager.world_seed)
	_make_materials()
	_make_water()
	AmbientPropsScript.ensure(get_tree(), self)
	ResourceField.ensure(get_tree(), self)
	# Build only the occupied chunk synchronously; its neighbours use the normal
	# worker queue so startup does not pay for nine terrain uploads in one frame.
	var spawn_chunk: Vector2i = _world_to_chunk(Vector3(Constants.SPAWN_XZ.x, 0.0, Constants.SPAWN_XZ.y))
	var spawn_ground: Chunk = _start_chunk(spawn_chunk)
	spawn_ground.build_terrain_now()
	last_player_chunk = spawn_chunk
	_update_chunks(spawn_chunk)
	print("[ChunkManager] Ready - streaming enabled")

func _exit_tree() -> void:
	for chunk in loaded_chunks.values():
		if is_instance_valid(chunk):
			chunk.wait_for_terrain()
	loaded_chunks.clear()
	_building.clear()
	if GameManager.chunk_manager == self:
		GameManager.chunk_manager = null
	if shared_water_material == water_material:
		shared_water_material = null
	AmbientPropsScript.release_cache()

func _make_materials() -> void:
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = load("res://shaders/terrain.gdshader")
	terrain_material.set_shader_parameter("water_level", Constants.WATER_LEVEL)
	terrain_material.set_shader_parameter("tide_offset", 0.0)
	terrain_material.set_shader_parameter("water_caustic_strength", 0.32)
	VegetationKit.apply_water_level(Constants.WATER_LEVEL)
	var detail_textures := {
		"terrain_micro_normal": "res://assets/terrain/terrain_micro_normal.png",
		"soil_albedo": "res://assets/terrain/soil_albedo.png",
		"soil_normal": "res://assets/terrain/soil_normal.png"
	}
	for parameter in detail_textures:
		var texture := load(detail_textures[parameter]) as Texture2D
		if texture == null:
			push_error("[ChunkManager] Could not load terrain detail asset: %s." % detail_textures[parameter])
		else:
			terrain_material.set_shader_parameter(parameter, texture)

func _make_water() -> void:
	water_material = ShaderMaterial.new()
	water_material.shader = load("res://shaders/water.gdshader")
	water_material.set_shader_parameter("height_map", noise.build_height_map(WATER_MAP_RES, WATER_MAP_EXTENT))
	water_material.set_shader_parameter("map_extent", WATER_MAP_EXTENT)
	water_material.set_shader_parameter("tide_offset", 0.0)
	water_material.set_shader_parameter("caustic_strength", 0.34)
	shared_water_material = water_material
	water = MeshInstance3D.new()
	water.name = "Water"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1400.0, 1400.0)
	# Dense enough that the bed-depth tide mask interpolates cleanly along coasts.
	plane.subdivide_width = 96
	plane.subdivide_depth = 96
	water.mesh = plane
	water.material_override = water_material
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position = Vector3(0, Constants.WATER_LEVEL, 0)
	add_child(water)

func set_tide_level(level: float) -> void:
	current_water_level = level
	var offset: float = level - Constants.WATER_LEVEL
	if terrain_material:
		terrain_material.set_shader_parameter("tide_offset", offset)
	if water_material:
		water_material.set_shader_parameter("tide_offset", offset)
	VegetationKit.apply_water_level(level)

func _process(delta: float) -> void:
	var fallback: Vector3 = WorldCoordinates.chunk_center(last_player_chunk) if last_player_chunk != Vector2i(9999, 9999) else Vector3(Constants.SPAWN_XZ.x, 0.0, Constants.SPAWN_XZ.y)
	var anchor: Vector3 = WorldOccupancy.streaming_position(get_tree(), fallback)

	# Keep the (big) water plane centred under the nearest local inhabitant, snapped so the world-space waves never swim.
	water.position = Vector3(snappedf(anchor.x, 16.0), Constants.WATER_LEVEL, snappedf(anchor.z, 16.0))

	_shadow_clock -= delta
	if _shadow_clock <= 0.0:
		_shadow_clock = TREE_SHADOW_INTERVAL
		_update_tree_shadows()

	# The cultivation realm owns its own ground and pauses mortal streaming while
	# the player is there, so no terrain is generated underneath the floating peaks.
	if not streaming_enabled:
		return

	var anchor_chunk: Vector2i = _world_to_chunk(anchor)
	if anchor_chunk != last_player_chunk:
		last_player_chunk = anchor_chunk
		_update_chunks(anchor_chunk)

	_pump_builds()

func _update_tree_shadows() -> void:
	var center: Vector2i = last_player_chunk
	for key in loaded_chunks:
		var chunk: Chunk = loaded_chunks[key]
		if not is_instance_valid(chunk):
			continue
		var near: bool = absi(key.x - center.x) <= TREE_SHADOW_CHUNKS and absi(key.y - center.y) <= TREE_SHADOW_CHUNKS
		chunk.set_tree_shadows(near)

func set_streaming_enabled(value: bool) -> void:
	streaming_enabled = value

# Presentation-only lever for the WorldGovernor: whole chunks drop away on a
# slow device instead of any simulation state being altered.
func set_render_distance(value: int) -> void:
	var clamped := clampi(value, 2, 6)
	assert(clamped >= 2, "the world must always keep at least a two-chunk view")
	if clamped == render_distance:
		return
	render_distance = clamped
	if streaming_enabled:
		# An explicit quality change should take effect immediately, even when
		# the player is standing still; normal streaming keeps its +1 hysteresis.
		_update_chunks(last_player_chunk, true)

func _pump_builds() -> void:
	if _building.is_empty():
		return
	var t0: int = Time.get_ticks_usec()

	# Start worker jobs for the nearest chunks that have not been sampled yet.
	# The queue is already sorted nearest-first, so the player's own ground is
	# always the first terrain to arrive.
	var inflight: int = 0
	for c in _building:
		if is_instance_valid(c) and c.terrain_pending():
			inflight += 1
	if inflight < MAX_TERRAIN_JOBS:
		for c in _building:
			if inflight >= MAX_TERRAIN_JOBS:
				break
			if not is_instance_valid(c):
				continue
			if c.stage == 0 and not c.terrain_pending():
				c.request_terrain()
				inflight += 1

	# Commit finished terrain in queue order. One mesh/collision upload per frame
	# keeps the main thread smooth while several workers are sampling ahead.
	var committed: int = 0
	for c in _building:
		if committed >= MAX_TERRAIN_COMMITS_PER_FRAME:
			break
		if is_instance_valid(c) and c.stage == 0 and c.terrain_ready():
			var commit_started := Time.get_ticks_usec()
			c.commit_terrain()
			if OS.has_environment("ER_PROFILE"):
				print("CHUNK terrain_commit chunk=%s ms=%.2f" % [c.chunk_pos, (Time.get_ticks_usec() - commit_started) / 1000.0])
			committed += 1

	# Props and grass bands for every chunk whose ground already exists.
	var index: int = 0
	while index < _building.size() and Time.get_ticks_usec() - t0 < FRAME_BUDGET_USEC:
		var c: Chunk = _building[index]
		if not is_instance_valid(c):
			_building.remove_at(index)
			continue
		if c.stage == 0:
			index += 1
			continue
		if c.advance(FRAME_BUDGET_USEC - (Time.get_ticks_usec() - t0)):
			_building.remove_at(index)
			continue
		index += 1

func _world_to_chunk(pos: Vector3) -> Vector2i:
	return WorldCoordinates.world_to_chunk(pos)

func _update_chunks(center: Vector2i, trim_hard: bool = false) -> void:
	var wanted: Array[Vector2i] = []
	for x in range(center.x - render_distance, center.x + render_distance + 1):
		for z in range(center.y - render_distance, center.y + render_distance + 1):
			var key := Vector2i(x, z)
			if not loaded_chunks.has(key):
				wanted.append(key)
	# Nearest first
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return Vector2(a - center).length_squared() < Vector2(b - center).length_squared())
	for key in wanted:
		_start_chunk(key)

	# Unload far chunks (with a 1-chunk hysteresis so crossing a border doesn't thrash)
	var margin: int = 0 if trim_hard else 1
	var to_remove: Array[Vector2i] = []
	for key in loaded_chunks.keys():
		if absi(key.x - center.x) > render_distance + margin or absi(key.y - center.y) > render_distance + margin:
			to_remove.append(key)
	for key in to_remove:
		_unload_chunk(key)

func _start_chunk(key: Vector2i) -> Chunk:
	if loaded_chunks.has(key):
		var existing: Chunk = loaded_chunks[key]
		if is_instance_valid(existing):
			return existing
		loaded_chunks.erase(key)
	var chunk := Chunk.new()
	chunk.setup(key, noise, terrain_material)
	add_child(chunk)
	loaded_chunks[key] = chunk
	_building.append(chunk)
	EventBus.chunk_loaded.emit(key)
	return chunk

func _unload_chunk(key: Vector2i) -> void:
	if not loaded_chunks.has(key):
		return
	var chunk: Chunk = loaded_chunks[key]
	loaded_chunks.erase(key)
	_building.erase(chunk)
	if is_instance_valid(chunk):
		# A worker may still be sampling this chunk; join it before the node and
		# its script instance are freed.
		chunk.wait_for_terrain()
		# MultiMesh vegetation nodes are children of the chunk. Releasing the whole
		# chunk also releases their visibility-range fade/culling instances cleanly.
		chunk.queue_free()


## Rebuild terrain chunks after persistent erosion/deposition changes.
## Uses the normal staged builder; never mutates a live collision mesh in-place.
func refresh_chunks(keys: Array) -> void:
	var _prof_t0 := Time.get_ticks_usec()
	var _rebuilt := 0
	for value in keys:
		if not (value is Vector2i):
			continue
		var key: Vector2i = value
		if not loaded_chunks.has(key):
			continue
		var old_chunk: Chunk = loaded_chunks[key]
		_building.erase(old_chunk)
		loaded_chunks.erase(key)
		if is_instance_valid(old_chunk):
			old_chunk.wait_for_terrain()
			old_chunk.queue_free()
		_start_chunk(key)
		_rebuilt += 1
	if OS.has_environment("ER_PROFILE"):
		print("CHUNK refresh requested=%d rebuilt=%d ms=%.1f" % [keys.size(), _rebuilt, (Time.get_ticks_usec() - _prof_t0) / 1000.0])

func regenerate_world(seed_value: int) -> void:
	# Called by a future world-reset/seed-change flow. Clear both loaded and
	# queued chunks so old vegetation fade bounds cannot survive a new world.
	for chunk_value in loaded_chunks.values():
		var chunk: Chunk = chunk_value
		if is_instance_valid(chunk):
			chunk.wait_for_terrain()
			chunk.queue_free()
	loaded_chunks.clear()
	_building.clear()
	GameManager.world_seed = seed_value
	noise = TerrainNoise.new(seed_value)
	last_player_chunk = Vector2i(9999, 9999)
	var player: Node3D = GameManager.player
	var center: Vector2i = _world_to_chunk(player.global_position) if player else _world_to_chunk(Vector3(Constants.SPAWN_XZ.x, 0.0, Constants.SPAWN_XZ.y))
	var spawn_chunk: Chunk = _start_chunk(center)
	spawn_chunk.build_terrain_now()
	last_player_chunk = center
	_update_chunks(center)

func get_height(x: float, z: float) -> float:
	return noise.get_height(x, z)


## True when the terrain and its collision under `pos` are built. Ambient actors
## use this so they never integrate gravity over ground that is not streamed.
func is_ground_ready(pos: Vector3) -> bool:
	var chunk: Chunk = loaded_chunks.get(_world_to_chunk(pos))
	return chunk != null and chunk.stage >= 1
