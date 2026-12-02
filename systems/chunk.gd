# Single terrain chunk.
# The heightfield sample, vertex/normal/colour arrays and index buffer are built
# on a WorkerThreadPool task; the ArrayMesh upload and collision shape are
# committed on the main thread. Props and grass then follow the staged queue.
class_name Chunk
extends StaticBody3D

const GRASS_BANDS: int = 4
const GRASS_CELL: float = 1.25
const AmbientPropsScript := preload("res://systems/ambient_props.gd")

var chunk_pos: Vector2i
var noise: TerrainNoise
var terrain_material: Material
var res: int = Constants.CHUNK_RES
var step: float = 2.0
var stride: int = 0
var heights: PackedFloat32Array = PackedFloat32Array()   # (res+3)^2, 1 vertex border for seamless normals
var colors: PackedColorArray = PackedColorArray()        # (res+1)^2
var stage: int = 0
var done: bool = false

var _origin: Vector3 = Vector3.ZERO
var _grass_rng: RandomNumberGenerator
var _grass_x: Array[Transform3D] = []
var _grass_t: PackedColorArray = PackedColorArray()
var _flower_x: Array[Transform3D] = []
var _flower_t: PackedColorArray = PackedColorArray()
var _loose_rocks: int = 0
var _terrain_task: int = -1
var _terrain_payload: Array = []
var _tree_mmis: Array[MultiMeshInstance3D] = []
var _tree_shadows: bool = true
var _cell_cache: Dictionary = {}   # coarse cell -> {biome, region}
var _props_rng: RandomNumberGenerator
var _prop_step := 0
var _prop_row := 0
var _prop_rows := 0
var _prop_species_index := 0
var _tree_x: Dictionary = {}
var _tree_t: Dictionary = {}
var _bush_x: Array[Transform3D] = []
var _bush_t := PackedColorArray()
var _rock_x: Array[Transform3D] = []
var _rock_t := PackedColorArray()
var _ground_row := 0
var _ground_rows := 0
var _ground_pebble_x: Array[Transform3D] = []
var _ground_pebble_t := PackedColorArray()
var _ground_reed_x: Array[Transform3D] = []
var _ground_reed_t := PackedColorArray()
var _ground_fern_x: Array[Transform3D] = []
var _ground_fern_t := PackedColorArray()
var _ground_log_x: Array[Transform3D] = []
var _ground_log_t := PackedColorArray()
var _ground_stump_x: Array[Transform3D] = []
var _ground_stump_t := PackedColorArray()
var _elyndor_row := 0
var _elyndor_rows := 0
var _elyndor_flower_x: Array[Transform3D] = []
var _elyndor_flower_t := PackedColorArray()
var _elyndor_mushroom_x: Array[Transform3D] = []
var _elyndor_mushroom_t := PackedColorArray()
var _elyndor_fern_x: Array[Transform3D] = []
var _elyndor_fern_t := PackedColorArray()
var _elyndor_stone_x: Array[Transform3D] = []
var _elyndor_stone_t := PackedColorArray()
# Village-edge shrub band, keyed separately so the settlement falloff can
# scale it without disturbing the world bush pass.
var _elyndor_bush_x: Array[Transform3D] = []
var _elyndor_bush_t := PackedColorArray()

static var _tree_shape: CylinderShape3D = null
static var _regional_prism: ArrayMesh = null
static var _regional_material: StandardMaterial3D = null
static var _regional_meadow_material: StandardMaterial3D = null

func setup(pos: Vector2i, terrain_noise: TerrainNoise, mat: Material) -> void:
	chunk_pos = pos
	noise = terrain_noise
	terrain_material = mat
	name = "Chunk_%d_%d" % [pos.x, pos.y]
	collision_layer = Constants.LAYER_WORLD
	collision_mask = 0
	_origin = WorldCoordinates.chunk_origin(pos)
	position = _origin
	step = float(Constants.CHUNK_SIZE) / float(res)
	stride = res + 3

## Queues the heightfield/mesh-array build on a worker thread.
func request_terrain() -> void:
	if stage > 0 or _terrain_task >= 0:
		return
	_terrain_task = WorkerThreadPool.add_task(_terrain_job, false, "chunk_terrain")

func terrain_pending() -> bool:
	return _terrain_task >= 0

func terrain_ready() -> bool:
	return _terrain_task >= 0 and WorkerThreadPool.is_task_completed(_terrain_task)

## Main-thread commit of a finished worker result. Safe to call once ready.
func commit_terrain() -> void:
	if _terrain_task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_terrain_task)
	_terrain_task = -1
	_commit_terrain_payload()

func _commit_terrain_payload() -> void:
	if _terrain_payload.size() < 4:
		push_error("[Chunk] Terrain worker returned an incomplete payload for %s" % name)
		_terrain_payload = []
		return
	heights = _terrain_payload[0]
	colors = _terrain_payload[1]
	var arrays: Array = _terrain_payload[2]
	var collision_heights: PackedFloat32Array = _terrain_payload[3]
	_terrain_payload = []
	_upload_terrain(arrays, collision_heights)
	stage = maxi(stage, 1)

## Synchronous terrain build used for the spawn ring so the player never starts
## in mid-air before the worker pool has warmed up. This path commits its own
## payload: commit_terrain() is intentionally reserved for worker-pool tasks.
func build_terrain_now() -> void:
	if stage > 0:
		return
	if _terrain_task >= 0:
		WorkerThreadPool.wait_for_task_completion(_terrain_task)
		_terrain_task = -1
	else:
		_terrain_job()
	_commit_terrain_payload()

func wait_for_terrain() -> void:
	if _terrain_task < 0:
		return
	WorkerThreadPool.wait_for_task_completion(_terrain_task)
	_terrain_task = -1
	_terrain_payload = []

func _exit_tree() -> void:
	wait_for_terrain()
	if ResourceField.instance != null and is_instance_valid(ResourceField.instance):
		ResourceField.instance.unregister_chunk(chunk_pos)
	if AmbientPropsScript.instance != null and is_instance_valid(AmbientPropsScript.instance):
		AmbientPropsScript.instance.unregister_chunk(chunk_pos)

## Runs the next build stage. Returns true when the chunk is completely built.
## Terrain (stage 0) is handled by the manager through request/commit above.
func advance(budget_usec: int = 5000) -> bool:
	if stage == 0 or budget_usec <= 0:
		return false
	var started_usec := Time.get_ticks_usec()
	var deadline := started_usec + budget_usec
	if stage == 1:
		if not _advance_props(deadline):
			if OS.has_environment("ER_PROFILE"):
				print("CHUNK props_slice chunk=%s step=%d row=%d ms=%.2f" % [chunk_pos, _prop_step, _prop_row, (Time.get_ticks_usec() - started_usec) / 1000.0])
			return false
	else:
		if budget_usec < 4500:
			return false
		var band: int = stage - 2
		_build_grass_band(band)
		if band == GRASS_BANDS - 1:
			_finish_grass()
	stage += 1
	done = stage >= 2 + GRASS_BANDS
	if OS.has_environment("ER_PROFILE"):
		print("CHUNK stage chunk=%s stage=%d ms=%.2f" % [chunk_pos, stage - 1, (Time.get_ticks_usec() - started_usec) / 1000.0])
	return done

# ---------------------------------------------------------------------------
# Terrain
# ---------------------------------------------------------------------------
func _terrain_job() -> void:
	var sampled_heights := PackedFloat32Array()
	sampled_heights.resize(stride * stride)
	# Height sampling reads the shared erosion dictionary; hold the terrain lock
	# so a main-thread erosion write can never land mid-sample.
	noise.sampling_lock.lock()
	for gz in range(stride):
		for gx in range(stride):
			var wx: float = _origin.x + float(gx - 1) * step
			var wz: float = _origin.z + float(gz - 1) * step
			sampled_heights[gz * stride + gx] = noise.get_height(wx, wz)
	noise.sampling_lock.unlock()

	var vcount: int = (res + 1) * (res + 1)
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var cols := PackedColorArray()
	var collision_heights := PackedFloat32Array()
	verts.resize(vcount)
	normals.resize(vcount)
	cols.resize(vcount)
	collision_heights.resize(vcount)
	for z in range(res + 1):
		for x in range(res + 1):
			var gi: int = (z + 1) * stride + (x + 1)
			var h: float = sampled_heights[gi]
			var vi: int = z * (res + 1) + x
			verts[vi] = Vector3(float(x) * step, h, float(z) * step)
			collision_heights[vi] = h / step
			# Normals come from the shared height grid, so chunk borders match exactly.
			normals[vi] = Vector3(sampled_heights[gi - 1] - sampled_heights[gi + 1], 2.0 * step, sampled_heights[gi - stride] - sampled_heights[gi + stride]).normalized()
			cols[vi] = noise.get_ground_color(_origin.x + float(x) * step, _origin.z + float(z) * step, h)

	var indices := PackedInt32Array()
	indices.resize(res * res * 6)
	var k: int = 0
	for z in range(res):
		for x in range(res):
			var i: int = z * (res + 1) + x
			indices[k] = i
			indices[k + 1] = i + 1
			indices[k + 2] = i + res + 1
			indices[k + 3] = i + 1
			indices[k + 4] = i + res + 2
			indices[k + 5] = i + res + 1
			k += 6

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices
	_terrain_payload = [sampled_heights, cols, arrays, collision_heights]

func _upload_terrain(arrays: Array, collision_heights: PackedFloat32Array) -> void:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	mi.material_override = terrain_material
	add_child(mi)

	var col := CollisionShape3D.new()
	col.name = "TerrainCollision"
	var ground_shape := HeightMapShape3D.new()
	ground_shape.map_width = res + 1
	ground_shape.map_depth = res + 1
	ground_shape.map_data = collision_heights
	col.shape = ground_shape
	col.position = Vector3(Constants.CHUNK_SIZE * 0.5, 0.0, Constants.CHUNK_SIZE * 0.5)
	col.scale = Vector3.ONE * step
	add_child(col)

## Ground height at a chunk-local position (bilinear on the shared grid).
func height_local(lx: float, lz: float) -> float:
	var fx: float = clampf(lx / step, 0.0, float(res) - 0.001)
	var fz: float = clampf(lz / step, 0.0, float(res) - 0.001)
	var ix: int = int(fx)
	var iz: int = int(fz)
	var tx: float = fx - float(ix)
	var tz: float = fz - float(iz)
	var i: int = (iz + 1) * stride + (ix + 1)
	return lerpf(lerpf(heights[i], heights[i + 1], tx), lerpf(heights[i + stride], heights[i + stride + 1], tx), tz)

func normal_y_local(lx: float, lz: float) -> float:
	var dx: float = (height_local(lx + step, lz) - height_local(lx - step, lz)) / (2.0 * step)
	var dz: float = (height_local(lx, lz + step) - height_local(lx, lz - step)) / (2.0 * step)
	return 1.0 / sqrt(1.0 + dx * dx + dz * dz)

func color_local(lx: float, lz: float) -> Color:
	var ix: int = clampi(int(roundf(lx / step)), 0, res)
	var iz: int = clampi(int(roundf(lz / step)), 0, res)
	return colors[iz * (res + 1) + ix]

# ---------------------------------------------------------------------------
# Trees, bushes, rocks
# ---------------------------------------------------------------------------
func _begin_props() -> void:
	var size: float = float(Constants.CHUNK_SIZE)
	_props_rng = RandomNumberGenerator.new()
	_props_rng.seed = hash(Vector3i(chunk_pos.x, chunk_pos.y, noise.world_seed))
	_tree_x.clear()
	_tree_t.clear()
	for species in BiomeProfiles.TREE_SPECIES:
		var transforms: Array[Transform3D] = []
		_tree_x[species] = transforms
		_tree_t[species] = PackedColorArray()
	_bush_x = []
	_bush_t = PackedColorArray()
	_rock_x = []
	_rock_t = PackedColorArray()
	_ground_row = 0
	_ground_rows = int(ceil(size / 7.5))
	_ground_pebble_x = []
	_ground_pebble_t = PackedColorArray()
	_ground_reed_x = []
	_ground_reed_t = PackedColorArray()
	_ground_fern_x = []
	_ground_fern_t = PackedColorArray()
	_ground_log_x = []
	_ground_log_t = PackedColorArray()
	_ground_stump_x = []
	_ground_stump_t = PackedColorArray()
	_elyndor_row = 0
	_elyndor_rows = int(ceil(size / 6.0))
	_elyndor_flower_x = []
	_elyndor_flower_t = PackedColorArray()
	_elyndor_mushroom_x = []
	_elyndor_mushroom_t = PackedColorArray()
	_elyndor_fern_x = []
	_elyndor_fern_t = PackedColorArray()
	_elyndor_stone_x = []
	_elyndor_stone_t = PackedColorArray()
	_elyndor_bush_x = []
	_elyndor_bush_t = PackedColorArray()
	_loose_rocks = 0
	_prop_row = 0
	_prop_rows = int(ceil(size / 7.0))
	if _tree_shape == null:
		_tree_shape = CylinderShape3D.new()
		_tree_shape.radius = 0.38
		_tree_shape.height = 4.0

func _advance_prop_rows(deadline_usec: int) -> bool:
	var size: float = float(Constants.CHUNK_SIZE)
	var cell: float = 7.0
	var rng := _props_rng
	while _prop_row < _prop_rows:
		var cz := _prop_row
		for cx in range(_prop_rows):
			var lx: float = (float(cx) + rng.randf_range(0.2, 0.8)) * cell
			var lz: float = (float(cz) + rng.randf_range(0.2, 0.8)) * cell
			var roll: float = rng.randf()
			var roll2: float = rng.randf()
			var yaw: float = rng.randf() * TAU
			rng.randf_range(0.82, 1.42)
			var tint_v: float = rng.randf_range(0.82, 1.18)
			if lx >= size or lz >= size:
				continue
			var wx: float = _origin.x + lx
			var wz: float = _origin.z + lz
			var h: float = height_local(lx, lz)
			if h < 1.3 or h > 17.0:
				continue
			if noise.settlement_mask(wx, wz) > 0.02:
				continue
			# Walls need a cleared glacis: no canopy or boulders pressing the
			# curtain, and clear sightlines along the gate approaches.
			if Vector2(wx, wz).distance_to(TerrainNoise.VILLAGE_CENTER) < SettlementWall.RING_RADIUS + 10.0:
				continue
			if noise.get_path_amount(wx, wz) > 0.05:
				continue
			var ny: float = normal_y_local(lx, lz)
			var base := Vector3(lx, h - 0.15, lz)
			var tint := Color(tint_v * rng.randf_range(0.92, 1.08), tint_v, tint_v * rng.randf_range(0.85, 1.05), 1.0)

			# Steep ground gets boulders instead of trees
			if ny < 0.82:
				if roll < 0.35:
					var rs: float = rng.randf_range(0.8, 2.2)
					_add_rock(_rock_x, _rock_t, base, yaw, rs, rng)
				continue

			var f: float = noise.get_forest_density(wx, wz, h)
			var density: float = maxf(f * 0.92, 0.04 if h < 9.0 else 0.0)
			if roll < density:
				var cell_info: Dictionary = _cell_info(lx, lz, h)
				var species: String = BiomeProfiles.tree_species(int(cell_info["biome"]), str(cell_info["region"]), roll2)
				var giant_roll: float = rng.randf()
				var scale_value: float = rng.randf_range(0.82, 1.42)
				# Keep the immediate village sightline clear of world-tree trunks.
				var near_village: bool = Vector2(wx, wz).length() < 95.0
				if giant_roll < 0.045 and not near_village:
					var moisture: float = noise.get_moisture(wx, wz)
					species = "redwood" if moisture > -0.1 else "baobab"
					scale_value = rng.randf_range(1.6, 2.35)
				elif giant_roll < 0.13:
					scale_value = rng.randf_range(1.35, 1.8)
				var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scale_value), base)
				_tree_x[species].append(xf)
				_tree_t[species].append(tint)
				var tc := CollisionShape3D.new()
				var trunk_radius := 0.38
				var trunk_height := 6.0
				if species == "redwood": trunk_radius = 0.95; trunk_height = 18.0
				elif species == "baobab": trunk_radius = 1.25; trunk_height = 5.5
				elif species == "pine": trunk_radius = 0.36; trunk_height = 6.5
				elif species == "willow": trunk_radius = 0.38; trunk_height = 4.2
				elif species == "jungle": trunk_radius = 0.58; trunk_height = 6.0
				elif species == "cherry": trunk_radius = 0.30; trunk_height = 4.0
				elif species == "deadwood": trunk_radius = 0.35; trunk_height = 4.5
				var radial_scale: float = trunk_radius * scale_value / _tree_shape.radius
				tc.shape = _tree_shape
				tc.scale = Vector3(radial_scale, trunk_height * scale_value / _tree_shape.height, radial_scale)
				tc.position = Vector3(lx, h + trunk_height * scale_value * 0.5, lz)
				add_child(tc)
			elif roll < density + 0.12 and f > 0.15:
				var bx := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * rng.randf_range(0.8, 1.5)), base)
				_bush_x.append(bx)
				_bush_t.append(tint)
			elif roll > 0.965 or (h > 9.0 and roll > 0.9):
				_add_rock(_rock_x, _rock_t, base, yaw, rng.randf_range(0.6, 1.8), rng)
		_prop_row += 1
		if Time.get_ticks_usec() >= deadline_usec:
			return false
	return true

func _advance_props(deadline_usec: int) -> bool:
	var size: float = float(Constants.CHUNK_SIZE)
	var tree_species: Array = BiomeProfiles.TREE_SPECIES
	while _prop_step < 15:
		if Time.get_ticks_usec() >= deadline_usec:
			return false
		match _prop_step:
			0:
				_begin_props()
			1:
				if not _advance_prop_rows(deadline_usec):
					return false
				_prop_species_index = 0
			2:
				while _prop_species_index < tree_species.size() and Time.get_ticks_usec() < deadline_usec:
					var species := str(tree_species[_prop_species_index])
					var tree_transforms: Array[Transform3D] = _tree_x[species]
					var tree_mmi := _attach(species, tree_transforms, _tree_t[species], 520.0, true, false)
					if tree_mmi != null:
						_tree_mmis.append(tree_mmi)
					_prop_species_index += 1
				if _prop_species_index < tree_species.size():
					return false
			3:
				_attach("bush", _bush_x, _bush_t, 130.0, false)
			4:
				_attach("rock", _rock_x, _rock_t, 300.0, true)
			5:
				_build_regional_landmarks(_props_rng, size)
			6:
				_build_landscape_features(_props_rng, size)
			7:
				_build_chunk_resources(_props_rng, size)
			8:
				if not _advance_ground_detail(deadline_usec):
					return false
			9:
				_attach("pebble", _ground_pebble_x, _ground_pebble_t, 48.0, false)
				_attach("reed", _ground_reed_x, _ground_reed_t, 78.0, false)
				_attach("fern", _ground_fern_x, _ground_fern_t, 62.0, false)
				_attach("log", _ground_log_x, _ground_log_t, 90.0, true)
				_attach("stump", _ground_stump_x, _ground_stump_t, 78.0, true)
				_ground_pebble_x = []
				_ground_pebble_t = PackedColorArray()
				_ground_reed_x = []
				_ground_reed_t = PackedColorArray()
				_ground_fern_x = []
				_ground_fern_t = PackedColorArray()
				_ground_log_x = []
				_ground_log_t = PackedColorArray()
				_ground_stump_x = []
				_ground_stump_t = PackedColorArray()
			10:
				if not _advance_elyndor_detail(deadline_usec):
					return false
			11:
				_attach("flower", _elyndor_flower_x, _elyndor_flower_t, 42.0, false)
				_attach("mushroom", _elyndor_mushroom_x, _elyndor_mushroom_t, 32.0, false)
				_attach("fern", _elyndor_fern_x, _elyndor_fern_t, 54.0, false)
				_attach("bush", _elyndor_bush_x, _elyndor_bush_t, 112.0, false)
				_attach("pebble", _elyndor_stone_x, _elyndor_stone_t, 38.0, false)
				_elyndor_flower_x = []
				_elyndor_flower_t = PackedColorArray()
				_elyndor_mushroom_x = []
				_elyndor_mushroom_t = PackedColorArray()
				_elyndor_fern_x = []
				_elyndor_fern_t = PackedColorArray()
				_elyndor_bush_x = []
				_elyndor_bush_t = PackedColorArray()
				_elyndor_stone_x = []
				_elyndor_stone_t = PackedColorArray()
			12:
				_build_riverbank_detail(_props_rng, size)
			13:
				_build_roadside_detail(_props_rng, size)
			14:
				_register_wild_props(_props_rng, size)
		_prop_step += 1
	return true


# Ground-level detail: shoreline pebbles and reeds, forest ferns, fallen logs,
# stumps and scattered stones. Placed on a coarse grid so the extra MultiMeshes
# stay cheap while the ground no longer reads as a bare green sheet.
func _advance_ground_detail(deadline_usec: int) -> bool:
	var cell := 7.5
	var rng := _props_rng
	while _ground_row < _ground_rows:
		var cz := _ground_row
		for cx in range(_ground_rows):
			var lx: float = (float(cx) + rng.randf_range(0.15, 0.85)) * cell
			var lz: float = (float(cz) + rng.randf_range(0.15, 0.85)) * cell
			if lx >= Constants.CHUNK_SIZE or lz >= Constants.CHUNK_SIZE:
				continue
			var h: float = height_local(lx, lz)
			if h < 0.30:
				continue
			var ny: float = normal_y_local(lx, lz)
			if ny < 0.78:
				continue
			var wx: float = _origin.x + lx
			var wz: float = _origin.z + lz
			if noise.settlement_mask(wx, wz) > 0.03 or noise.get_path_amount(wx, wz) > 0.06:
				continue
			var gc: Color = color_local(lx, lz)
			var moisture: float = noise.get_moisture(wx, wz)
			var forest: float = noise.get_forest_density(wx, wz, h)
			var base := Vector3(lx, h - 0.02, lz)
			var yaw: float = rng.randf() * TAU

			# Shoreline: rounded stones and reed beds.
			if h < 2.7:
				if rng.randf() < 0.50:
					var s: float = rng.randf_range(0.55, 1.35)
					_ground_pebble_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * s), base))
					var v: float = rng.randf_range(0.82, 1.12)
					_ground_pebble_t.append(Color(v, v * 0.97, v * 0.92, 1.0))
				if h < 2.05 and moisture > -0.08 and rng.randf() < 0.38:
					var rs: float = rng.randf_range(0.85, 1.5)
					_ground_reed_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * rs), base))
					_ground_reed_t.append(Color(clampf(gc.r * 1.5, 0.35, 1.35), clampf(gc.g * 1.8, 0.45, 1.5), clampf(gc.b * 1.4, 0.3, 1.2), 1.0))

			# Forest floor: ferns, deadfall and the occasional stump.
			if forest > 0.28 and h > 2.0:
				if rng.randf() < 0.55:
					var fs: float = rng.randf_range(0.75, 1.45)
					_ground_fern_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * fs), base))
					_ground_fern_t.append(Color(clampf(gc.r * 1.45, 0.35, 1.3), clampf(gc.g * 1.7, 0.45, 1.45), clampf(gc.b * 1.3, 0.3, 1.15), 1.0))
				if rng.randf() < 0.030:
					var ls: float = rng.randf_range(0.75, 1.30)
					_ground_log_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * ls), base))
					var lv: float = rng.randf_range(0.82, 1.05)
					_ground_log_t.append(Color(lv, lv * 0.97, lv * 0.92, 1.0))
				elif rng.randf() < 0.028:
					var ss: float = rng.randf_range(0.75, 1.20)
					_ground_stump_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * ss), base))
					var sv: float = rng.randf_range(0.82, 1.05)
					_ground_stump_t.append(Color(sv, sv * 0.97, sv * 0.92, 1.0))
				if rng.randf() < 0.07:
					var ps: float = rng.randf_range(0.5, 1.1)
					_ground_pebble_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * ps), base))
					var pv: float = rng.randf_range(0.75, 1.0)
					_ground_pebble_t.append(Color(pv, pv * 0.98, pv * 0.94, 1.0))
			elif ny > 0.92 and rng.randf() < 0.055:
				var ms: float = rng.randf_range(0.45, 1.0)
				_ground_pebble_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * ms), base))
				var mv: float = rng.randf_range(0.78, 1.05)
				_ground_pebble_t.append(Color(mv, mv * 0.97, mv * 0.93, 1.0))
		_ground_row += 1
		if Time.get_ticks_usec() >= deadline_usec:
			return false
	return true



# Elyndor's first-exploration ring receives a denser, hand-authored-feeling
# ground layer: meadow flowers, woodland fungi, fern beds and scattered stones.
# Deterministic chunk seeds keep the same details after unload/reload.
func _advance_elyndor_detail(deadline_usec: int) -> bool:
	var size := float(Constants.CHUNK_SIZE)
	var center := Vector2(_origin.x + size * 0.5, _origin.z + size * 0.5)
	if center.distance_to(TerrainNoise.VILLAGE_CENTER) > 185.0:
		return true
	var rng := _props_rng
	var flower_x := _elyndor_flower_x
	var flower_t := _elyndor_flower_t
	var mushroom_x := _elyndor_mushroom_x
	var mushroom_t := _elyndor_mushroom_t
	var fern_x := _elyndor_fern_x
	var fern_t := _elyndor_fern_t
	var stone_x := _elyndor_stone_x
	var stone_t := _elyndor_stone_t
	var cell := 6.0
	var flower_colors: Array[Color] = [Color(0.96, 0.82, 0.48), Color(0.82, 0.48, 0.58), Color(0.66, 0.62, 0.88), Color(0.92, 0.90, 0.76)]
	while _elyndor_row < _elyndor_rows:
		var cz := _elyndor_row
		for cx in range(_elyndor_rows):
			var lx := (float(cx) + rng.randf_range(0.12, 0.88)) * cell
			var lz := (float(cz) + rng.randf_range(0.12, 0.88)) * cell
			if lx >= size or lz >= size:
				continue
			var wx := _origin.x + lx
			var wz := _origin.z + lz
			var h := height_local(lx, lz)
			if h < 1.2 or h > 12.0 or normal_y_local(lx, lz) < 0.84:
				continue
			if noise.settlement_mask(wx, wz) > 0.02 or noise.get_path_amount(wx, wz) > 0.10:
				continue
			var forest := noise.get_forest_density(wx, wz, h)
			var biome: int = int(_cell_info(lx, lz, h)["biome"])
			var base := Vector3(lx, h - 0.015, lz)
			var yaw := rng.randf() * TAU
			if forest > 0.22 and rng.randf() < 0.48:
				var fs := rng.randf_range(0.75, 1.35)
				fern_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * fs), base))
				fern_t.append(Color(0.78, rng.randf_range(0.88, 1.12), 0.76, 1.0))
				if rng.randf() < 0.12:
					var ms := rng.randf_range(0.55, 0.95)
					mushroom_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * ms), base))
					mushroom_t.append(Color(0.95, rng.randf_range(0.58, 0.9), 0.58, 1.0))
			elif biome == TerrainNoise.Biome.PLAINS or biome == TerrainNoise.Biome.AUTUMN_WOOD:
				# Flowers seed in beds. One bloom per 6 m cell reads as litter; a trio
				# sharing a patch reads as something the village stock left uncut.
				if rng.randf() < 0.34:
					var blooms: int = 3 if rng.randf() < 0.45 else 2
					for k in range(blooms):
						var fo := Vector3(rng.randf_range(-1.1, 1.1), 0, rng.randf_range(-1.1, 1.1))
						var fs := rng.randf_range(0.55, 0.95)
						flower_x.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * fs), base + fo))
						flower_t.append(flower_colors[rng.randi_range(0, flower_colors.size() - 1)])
				# Pasture scrub. The valley around the village is grazed open ground, and
				# with no forest density to trigger the fern branch it grew nothing at all:
				# low thickets on the field edges are what separates a managed valley from
				# an empty green sheet.
				if forest < 0.22 and rng.randf() < 0.11:
					var gc := color_local(lx, lz)
					var clump: int = 3 if rng.randf() < 0.35 else (2 if rng.randf() < 0.5 else 1)
					for k in range(clump):
						var bo := Vector3(rng.randf_range(-1.7, 1.7), 0, rng.randf_range(-1.7, 1.7))
						var bx: float = lx + bo.x
						var bz: float = lz + bo.z
						var bwx: float = wx + bo.x
						var bwz: float = wz + bo.z
						if noise.settlement_mask(bwx, bwz) > 0.02 or noise.get_path_amount(bwx, bwz) > 0.10:
							continue
						var bh := height_local(bx, bz)
						if bh < 1.2 or bh > 12.0 or normal_y_local(bx, bz) < 0.84:
							continue
						var bs := rng.randf_range(0.8, 1.55)
						_elyndor_bush_x.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * bs), Vector3(bx, bh - 0.12, bz)))
						_elyndor_bush_t.append(Color(clampf(gc.r * 1.5, 0.35, 1.25), rng.randf_range(0.80, 1.06), clampf(gc.b * 1.3, 0.3, 1.1), 1.0))
			if rng.randf() < 0.075:
				var rs := rng.randf_range(0.45, 0.9)
				stone_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * rs), base))
				var shade := rng.randf_range(0.78, 1.08)
				stone_t.append(Color(shade, shade * 0.98, shade * 0.94, 1.0))
		_elyndor_row += 1
		if Time.get_ticks_usec() >= deadline_usec:
			return false
	return true

# The Heartlands river gets visible bank dressing in the same streamed chunks
# as its terrain: reed clusters on the wet edge and rounded stones above water.
func _build_riverbank_detail(rng: RandomNumberGenerator, size: float) -> void:
	var reeds: Array[Transform3D] = []
	var reed_tints := PackedColorArray()
	var stones: Array[Transform3D] = []
	var stone_tints := PackedColorArray()
	var cell := 5.0
	var n := int(ceil(size / cell))
	for cz in range(n):
		for cx in range(n):
			var lx := (float(cx) + rng.randf_range(0.18, 0.82)) * cell
			var lz := (float(cz) + rng.randf_range(0.18, 0.82)) * cell
			if lx >= size or lz >= size:
				continue
			var wx := _origin.x + lx
			var wz := _origin.z + lz
			if wz < -12.0 or wz > 102.0:
				continue
			var river_edge := absf(wx - 42.0)
			if river_edge < 4.8 or river_edge > 10.5:
				continue
			if noise.get_path_amount(wx, wz) > 0.05:
				continue
			var h := height_local(lx, lz)
			if h < 0.15 or h > 3.8 or normal_y_local(lx, lz) < 0.84:
				continue
			var base := Vector3(lx, h - 0.015, lz)
			var yaw := rng.randf() * TAU
			if rng.randf() < 0.58:
				var rs := rng.randf_range(0.75, 1.35)
				reeds.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * rs), base))
				reed_tints.append(Color(0.82, rng.randf_range(0.92, 1.12), 0.72, 1.0))
			else:
				var ss := rng.randf_range(0.45, 1.05)
				stones.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * ss), base))
				var shade := rng.randf_range(0.72, 1.0)
				stone_tints.append(Color(shade, shade * 0.98, shade * 0.94, 1.0))
	_attach("reed", reeds, reed_tints, 72.0, false)
	_attach("pebble", stones, stone_tints, 64.0, false)

# Small verge stones make the shader-painted trade paths read as maintained
# routes through grass rather than bare procedural strips.
func _build_roadside_detail(rng: RandomNumberGenerator, size: float) -> void:
	var transforms: Array[Transform3D] = []
	var tints := PackedColorArray()
	var candidates: Array[Vector3] = []
	var cell := 6.5
	var n := int(ceil(size / cell))
	for cz in range(n):
		for cx in range(n):
			var lx := (float(cx) + rng.randf()) * cell
			var lz := (float(cz) + rng.randf()) * cell
			if lx >= size or lz >= size:
				continue
			var wx := _origin.x + lx
			var wz := _origin.z + lz
			var path_amount := noise.get_path_amount(wx, wz)
			if path_amount < 0.12 or path_amount > 0.68:
				continue
			var h := height_local(lx, lz)
			if h < 1.0 or normal_y_local(lx, lz) < 0.86:
				continue
			if candidates.size() < 8 and rng.randf() < 0.22:
				candidates.append(Vector3(lx, h - 0.03, lz))
			if rng.randf() > 0.24:
				continue
			var scale_value := rng.randf_range(0.38, 0.72)
			transforms.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_value), Vector3(lx, h - 0.01, lz)))
			var shade := rng.randf_range(0.76, 1.02)
			tints.append(Color(shade, shade * 0.98, shade * 0.93, 1.0))
	_attach("pebble", transforms, tints, 44.0, false)
	# Occasional rune-carved waystones mark the maintained trade routes.
	if not candidates.is_empty() and rng.randf() < 0.38:
		var waystones: Array[Transform3D] = []
		var way_tints := PackedColorArray()
		var p: Vector3 = candidates[rng.randi() % candidates.size()]
		waystones.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.85, 1.15)), p))
		way_tints.append(Color(1, 1, 1, 1))
		_attach("waystone", waystones, way_tints, 95.0, true)


func _build_road_surface(size: float) -> void:
	# Physical dirt/cobble ribbon follows the same authored path field painted by terrain.
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var indices := PackedInt32Array()
	var cell := 2.0
	var steps := int(ceil(size / cell))
	for z in range(steps):
		for x in range(steps):
			var lx := float(x) * cell + cell * 0.5
			var lz := float(z) * cell + cell * 0.5
			var wx := _origin.x + lx
			var wz := _origin.z + lz
			if noise.get_path_amount(wx, wz) < 0.32:
				continue
			var start := verts.size()
			var points := [Vector2(float(x) * cell, float(z) * cell), Vector2(minf(size, float(x + 1) * cell), float(z) * cell), Vector2(float(x) * cell, minf(size, float(z + 1) * cell)), Vector2(minf(size, float(x + 1) * cell), minf(size, float(z + 1) * cell))]
			for point in points:
				var h := height_local(point.x, point.y) + 0.045
				verts.append(Vector3(point.x, h, point.y))
				norms.append(Vector3.UP)
				cols.append(Color(0.34, 0.27, 0.18, 1.0))
			indices.append_array(PackedInt32Array([start, start + 2, start + 1, start + 1, start + 2, start + 3]))
	if verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = indices
	var road_mesh := ArrayMesh.new()
	road_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var road := MeshInstance3D.new()
	road.name = "RoadSurface"
	road.mesh = road_mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.32, 0.25, 0.17)
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	road.material_override = mat
	road.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(road)

func _build_chunk_resources(rng: RandomNumberGenerator, size: float) -> void:
	# Spots are stored as data and only instantiated near the player by
	# ResourceField, so distant biomes stay gatherable without a script and a
	# collision body per node in every streamed chunk.
	var center := Vector2(_origin.x + size * 0.5, _origin.z + size * 0.5)
	if center.distance_to(TerrainNoise.VILLAGE_CENTER) < 82.0:
		return # The authored starting region has its own carefully placed resource fields.
	var spots: Array[Dictionary] = []
	var target := rng.randi_range(2, 4)
	for attempt in range(24):
		if spots.size() >= target:
			break
		var lx := rng.randf_range(4.0, size - 4.0)
		var lz := rng.randf_range(4.0, size - 4.0)
		var wx := _origin.x + lx
		var wz := _origin.z + lz
		var h := height_local(lx, lz)
		if h < 0.8 or normal_y_local(lx, lz) < 0.72 or noise.settlement_mask(wx, wz) > 0.02 or noise.get_path_amount(wx, wz) > 0.08:
			continue
		var biome: int = int(_cell_info(lx, lz, h)["biome"])
		var region_tier: int = int(WorldGeography.difficulty_at(wx, wz).get("tier", 1))
		var kind: String = BiomeProfiles.resource_kind(biome, rng, region_tier)
		if kind == "":
			continue
		spots.append({"pos": Vector3(wx, h, wz), "kind": kind})
	if spots.is_empty():
		return
	var field: ResourceField = ResourceField.instance
	if field == null and is_inside_tree():
		field = ResourceField.ensure(get_tree())
	if field != null:
		field.register_chunk(chunk_pos, spots)

# Wild props the player can physically use, independent of gathering nodes:
# loose stones and fallen branches to shove, leaf litter to scuff through,
# soft soil to dig, and reed, clay and drinking spots at the waterline.
# Stored as data like resources so only the nearest become real nodes.
func _register_wild_props(rng: RandomNumberGenerator, size: float) -> void:
	var spots: Array[Dictionary] = []
	var placed := 0
	var tries := 0
	var stones := rng.randi_range(2, 4)
	while placed < stones and tries < 20:
		tries += 1
		var p := _wild_candidate(rng, size, 0.78)
		if p == Vector3.INF or p.y < 0.30:
			continue
		spots.append({"pos": p, "kind": "stone"})
		placed += 1
	placed = 0
	tries = 0
	var branches := rng.randi_range(1, 2)
	while placed < branches and tries < 18:
		tries += 1
		var p := _wild_candidate(rng, size, 0.78)
		if p == Vector3.INF:
			continue
		if noise.get_forest_density(p.x, p.z, p.y) < 0.10:
			continue
		spots.append({"pos": p, "kind": "branch"})
		placed += 1
	for i in range(2):
		var p := _wild_candidate(rng, size, 0.80)
		if p == Vector3.INF:
			continue
		if noise.get_forest_density(p.x, p.z, p.y) < 0.22:
			continue
		if rng.randf() < 0.55:
			spots.append({"pos": p, "kind": "leaf_pile"})
	if rng.randf() < 0.45:
		var p := _wild_candidate(rng, size, 0.88)
		if p != Vector3.INF and noise.get_path_amount(p.x, p.z) < 0.10:
			spots.append({"pos": p, "kind": "dig_spot"})
	var shore := 0
	tries = 0
	while shore < 2 and tries < 12:
		tries += 1
		var lx := rng.randf_range(2.5, size - 2.5)
		var lz := rng.randf_range(2.5, size - 2.5)
		var h := height_local(lx, lz)
		if h < 0.10 or h > 1.20:
			continue
		if normal_y_local(lx, lz) < 0.55:
			continue
		var wx := _origin.x + lx
		var wz := _origin.z + lz
		if noise.settlement_mask(wx, wz) > 0.45:
			continue
		if not _near_water(lx, lz, size):
			continue
		var kind := "stream_edge"
		var roll := rng.randf()
		if roll >= 0.68:
			kind = "reed_bed"
		elif roll >= 0.34:
			kind = "clay_bank"
		spots.append({"pos": Vector3(wx, h, wz), "kind": kind})
		shore += 1
	if spots.is_empty():
		return
	var props = AmbientPropsScript.instance
	if props == null and is_inside_tree():
		props = AmbientPropsScript.ensure(get_tree())
	if props != null:
		props.register_chunk(chunk_pos, spots)

func _wild_candidate(rng: RandomNumberGenerator, size: float, min_normal: float) -> Vector3:
	var lx := rng.randf_range(3.0, size - 3.0)
	var lz := rng.randf_range(3.0, size - 3.0)
	var h := height_local(lx, lz)
	if h < 0.25 or h > 15.0:
		return Vector3.INF
	if normal_y_local(lx, lz) < min_normal:
		return Vector3.INF
	var wx := _origin.x + lx
	var wz := _origin.z + lz
	if noise.settlement_mask(wx, wz) > 0.55:
		return Vector3.INF
	if noise.get_path_amount(wx, wz) > 0.42:
		return Vector3.INF
	return Vector3(wx, h, wz)

func _near_water(lx: float, lz: float, size: float) -> bool:
	var offsets: Array[Vector2] = [Vector2(3.5, 0), Vector2(-3.5, 0), Vector2(0, 3.5), Vector2(0, -3.5), Vector2(5.5, 2), Vector2(-5.5, -2)]
	for off in offsets:
		var hx: float = lx + off.x
		var hz: float = lz + off.y
		if hx < 0.0 or hz < 0.0 or hx > size or hz > size:
			continue
		if height_local(hx, hz) < -0.05:
			return true
	return false



# Landmark pass: hero trees, layered escarpments, cave mouths, waterfalls and
# low-cost distant mountain silhouettes. Deterministic per chunk for streaming.
func _build_landscape_features(rng: RandomNumberGenerator, size: float) -> void:
	var feature_root := Node3D.new()
	feature_root.name = "LandscapeFeatures"
	add_child(feature_root)
	# A small number of fully articulated hero trees break up repeated forest rows.
	if rng.randf() < 0.42:
		var lx := rng.randf_range(10.0, size - 10.0)
		var lz := rng.randf_range(10.0, size - 10.0)
		var h := height_local(lx, lz)
		var hero_wx := _origin.x + lx
		var hero_wz := _origin.z + lz
		if normal_y_local(lx, lz) > 0.88 and h > 1.5 and h < 13.0 and Vector2(hero_wx, hero_wz).distance_to(TerrainNoise.VILLAGE_CENTER) > 85.0 and noise.settlement_mask(hero_wx, hero_wz) < 0.02 and noise.get_path_amount(hero_wx, hero_wz) < 0.05 and noise.get_forest_density(hero_wx, hero_wz, h) > 0.18:
			var hero := HeroTreeRig.new()
			var moisture := noise.get_moisture(hero_wx, hero_wz)
			var species := "redwood" if moisture > -0.05 else "baobab"
			if h > 10.0: species = "pine"
			hero.configure(species, rng.randf_range(1.0, 1.7))
			hero.position = Vector3(lx, h, lz)
			feature_root.add_child(hero)
	# Steep slopes receive stacked cliff shelves that follow the actual height field.
	var steep_candidates: Array[Vector2] = []
	for i in range(18):
		var px := rng.randf_range(5.0, size - 5.0)
		var pz := rng.randf_range(5.0, size - 5.0)
		if normal_y_local(px, pz) < 0.72 and noise.get_path_amount(_origin.x + px, _origin.z + pz) < 0.05 and noise.settlement_mask(_origin.x + px, _origin.z + pz) < 0.02:
			steep_candidates.append(Vector2(px, pz))
	for p in steep_candidates.slice(0, mini(steep_candidates.size(), 4)):
		_add_cliff_shelf(feature_root, p.x, p.y, rng)
	# Cave mouths are rare, readable landmarks on the side of a hill.
	if rng.randf() < 0.16:
		var cx := rng.randf_range(8.0, size - 8.0)
		var cz := rng.randf_range(8.0, size - 8.0)
		if normal_y_local(cx, cz) < 0.88 and noise.get_path_amount(_origin.x + cx, _origin.z + cz) < 0.05 and noise.settlement_mask(_origin.x + cx, _origin.z + cz) < 0.02:
			_add_cave_mouth(feature_root, cx, cz, rng)
	# Major waterfalls are authored against known river sources and basins by
	# EnvironmentalExploration. Do not place random waterfall cards from a local
	# five-metre height sample: that creates disconnected sheets on arbitrary slopes.
	# Distant mountain silhouettes are supplied by the streamed terrain heightfield.
	# Avoid detached low-poly prism peaks that looked like floating props.

func _add_cliff_shelf(root: Node3D, x: float, z: float, rng: RandomNumberGenerator) -> void:
	for tier in range(3):
		var sx := rng.randf_range(1.55, 2.7)
		var sy := rng.randf_range(1.25, 2.0)
		var sz := rng.randf_range(1.5, 2.65)
		var rock_position := Vector3(x + rng.randf_range(-1.2, 1.2), 0.0, z + float(tier) * 0.8)
		# Seat each tier on the terrain at its own offset so shelves hug the slope
		# instead of floating on a flat plane above it.
		rock_position.y = height_local(rock_position.x, rock_position.z) - sy * 0.55 + float(tier) * 0.45
		if noise.get_path_amount(_origin.x + rock_position.x, _origin.z + rock_position.z) > 0.04:
			continue
		var rock := MeshInstance3D.new()
		rock.mesh = VegetationKit.get_mesh("rock")
		rock.scale = Vector3(sx, sy, sz)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.46, 0.43, 0.38).lerp(Color(0.30, 0.28, 0.25), rng.randf() * 0.7)
		mat.roughness = 0.98
		rock.material_override = mat
		rock.position = rock_position
		rock.rotation = Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.16, 0.16))
		root.add_child(rock)
		var rock_body := StaticBody3D.new()
		rock_body.name = "CliffRockCollision"
		rock_body.position = rock_position
		rock_body.rotation = rock.rotation
		rock_body.collision_layer = Constants.LAYER_WORLD
		rock_body.collision_mask = 0
		var rock_collision := CollisionShape3D.new()
		var rock_shape := BoxShape3D.new()
		rock_shape.size = Vector3(sx * 1.35, sy * 0.9, sz * 1.35)
		rock_collision.shape = rock_shape
		rock_collision.position.y = sy * 0.38
		rock_body.add_child(rock_collision)
		root.add_child(rock_body)

func _add_cave_mouth(root: Node3D, x: float, z: float, rng: RandomNumberGenerator) -> void:
	var cave := Node3D.new()
	cave.name = "CaveEntrance"
	cave.position = Vector3(x, height_local(x, z) + 0.05, z)
	cave.rotation.y = rng.randf() * TAU
	root.add_child(cave)
	var dark := MeshInstance3D.new()
	var opening := SphereMesh.new()
	opening.radius = 2.0
	opening.height = 3.8
	dark.mesh = opening
	var black := StandardMaterial3D.new()
	black.albedo_color = Color(0.012, 0.016, 0.022)
	black.roughness = 1.0
	dark.material_override = black
	dark.position.y = 1.7
	dark.scale = Vector3(1.0, 0.82, 0.24)
	cave.add_child(dark)
	for side in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		var pm := CylinderMesh.new()
		pm.top_radius = 0.28
		pm.bottom_radius = 0.72
		pm.height = 3.2
		pillar.mesh = pm
		pillar.position = Vector3(side * 1.8, 1.45, 0.0)
		pillar.material_override = _landmark_rock_material(rng)
		cave.add_child(pillar)
	var lintel := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(4.0, 0.8, 1.0)
	lintel.mesh = lm
	lintel.position = Vector3(0, 3.25, 0)
	lintel.material_override = _landmark_rock_material(rng)
	cave.add_child(lintel)

func _add_distant_peak(root: Node3D, x: float, z: float, rng: RandomNumberGenerator) -> void:
	var peak := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(rng.randf_range(16.0, 26.0), rng.randf_range(20.0, 38.0), rng.randf_range(13.0, 22.0))
	peak.mesh = prism
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.29, 0.35, 0.40, 0.78)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	peak.material_override = mat
	peak.position = Vector3(x, height_local(x, z) + prism.size.y * 0.38, z)
	peak.rotation.y = rng.randf() * TAU
	peak.visibility_range_begin = 45.0
	peak.visibility_range_end = 260.0
	peak.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	root.add_child(peak)

func _landmark_rock_material(rng: RandomNumberGenerator) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.27, 0.28, 0.27).lerp(Color(0.46, 0.41, 0.34), rng.randf() * 0.7)
	mat.roughness = 0.98
	return mat

static func _get_regional_prism() -> ArrayMesh:
	if _regional_prism != null:
		return _regional_prism
	var vertices := PackedVector3Array([
		Vector3(-0.35, 0.0, -0.35), Vector3(0.35, 0.0, -0.35), Vector3(0.0, 1.0, -0.35),
		Vector3(-0.35, 0.0, 0.35), Vector3(0.35, 0.0, 0.35), Vector3(0.0, 1.0, 0.35),
	])
	var indices := PackedInt32Array([0, 2, 1, 3, 4, 5, 0, 1, 3, 1, 4, 3, 0, 3, 5, 0, 5, 2, 1, 2, 5, 1, 5, 4])
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for index in indices:
		tool.add_vertex(vertices[index])
	tool.generate_normals()
	_regional_prism = ArrayMesh.new()
	tool.commit(_regional_prism)
	return _regional_prism

func _build_regional_landmarks(rng: RandomNumberGenerator, size: float) -> void:
	# Small biome-specific silhouettes break up the repeated tree/rock palette.
	var local_center: Vector2 = Vector2(_origin.x + size * 0.5, _origin.z + size * 0.5)
	var kind: String = "meadow"
	if local_center.y < -72.0 and local_center.x < -25.0:
		kind = "mountain"
	elif local_center.x > 28.0 and local_center.y > -35.0:
		kind = "coast"
	elif local_center.x < -42.0 and local_center.y > -65.0:
		kind = "forest"
	elif local_center.x > 25.0 and local_center.y < -35.0:
		kind = "spire"
	var transforms: Array[Transform3D] = []
	var colors := PackedColorArray()
	var count: int = 0
	match kind:
		"mountain": count = 0 # The actual mountain range is generated by the shared heightfield.
		"coast": count = 4
		"forest": count = 5
		"spire": count = 6
		_: count = 2
	for i in range(count):
		var lx: float = rng.randf_range(5.0, size - 5.0)
		var lz: float = rng.randf_range(5.0, size - 5.0)
		var h: float = height_local(lx, lz)
		if h < 1.5 or h > 17.0 or noise.settlement_mask(_origin.x + lx, _origin.z + lz) > 0.02 or noise.get_path_amount(_origin.x + lx, _origin.z + lz) > 0.05:
			continue
		var yaw: float = rng.randf() * TAU
		var scl: Vector3 = Vector3.ONE
		var tint: Color = Color(0.5, 0.5, 0.5)
		match kind:
			"mountain":
				scl = Vector3(rng.randf_range(2.0, 4.2), rng.randf_range(9.0, 18.0), rng.randf_range(2.0, 4.2))
				tint = Color(0.42, 0.48, 0.53)
			"coast":
				scl = Vector3(1.6, 0.25, 0.65)
				tint = Color(0.66, 0.59, 0.43)
			"forest":
				scl = Vector3(0.55, rng.randf_range(2.0, 3.8), 0.55)
				tint = Color(0.26, 0.31, 0.24)
			"spire":
				scl = Vector3(0.38, rng.randf_range(1.0, 1.9), 0.38)
				tint = Color(0.42, 0.62, 0.9)
			_: 
				scl = Vector3(0.55, 0.65, 0.55)
				tint = Color(0.55, 0.65, 0.35)
		var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(scl), Vector3(lx, h + scl.y * 0.55, lz))
		transforms.append(xf)
		colors.append(tint)
	if transforms.is_empty():
		return
	if kind == "coast" or kind == "spire":
		var mmi := VegetationKit.make_multimesh("log" if kind == "coast" else "crystal", transforms, colors, 0.0, false)
		mmi.name = "Regional_%s_Landmarks" % kind.capitalize()
		add_child(mmi)
		return
	var mesh: Mesh = _get_regional_prism()
	if _regional_material == null:
		_regional_material = StandardMaterial3D.new()
		_regional_material.albedo_color = Color(0.26, 0.31, 0.24)
		_regional_material.roughness = 0.78
		_regional_meadow_material = StandardMaterial3D.new()
		_regional_meadow_material.albedo_color = Color(0.55, 0.65, 0.35)
		_regional_meadow_material.roughness = 0.78
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.name = "Regional_%s_Landmarks" % kind.capitalize()
	mi.multimesh = mm
	mi.material_override = _regional_meadow_material if kind == "meadow" else _regional_material
	add_child(mi)

func _add_rock(xs: Array[Transform3D], ts: PackedColorArray, base: Vector3, yaw: float, rs: float, rng: RandomNumberGenerator) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, rng.randf_range(-0.15, 0.15))
	b = b.scaled(Vector3(rs, rs * rng.randf_range(0.7, 1.1), rs * rng.randf_range(0.8, 1.2)))
	var xf := Transform3D(b, base + Vector3(0, -0.12 * rs, 0))
	var v: float = rng.randf_range(0.85, 1.15)
	var tint := Color(v, v, v * 0.98, 1.0)
	# A few large boulders per chunk are real rigid masses instead of scenery,
	# so they tumble downhill or get shoved when something hits them. Keep them
	# out of settlements and off roads, where they would roll into players.
	var wx: float = _origin.x + base.x
	var wz: float = _origin.z + base.z
	var away_from_start: bool = Vector2(wx, wz).distance_to(TerrainNoise.VILLAGE_CENTER) > 160.0
	var open_ground: bool = noise.settlement_mask(wx, wz) <= 0.01 and noise.get_path_amount(wx, wz) <= 0.01
	if _loose_rocks < 4 and rs >= 0.9 and away_from_start and open_ground:
		_loose_rocks += 1
		_spawn_loose_rock(xf, rs, tint)
		return
	# Static boulders sit deeper so their downhill edge never hovers over a slope.
	xs.append(Transform3D(b, base + Vector3(0, -0.32 * rs, 0)))
	ts.append(tint)
	var sc := CollisionShape3D.new()
	var sp := SphereShape3D.new()
	sp.radius = maxf(0.28, 0.72 * rs)
	sc.shape = sp
	sc.position = base + Vector3(0, 0.34 * rs, 0)
	add_child(sc)

func _spawn_loose_rock(xf: Transform3D, rs: float, tint: Color) -> void:
	var radius: float = maxf(0.3, 0.62 * rs)
	var rb := RigidBody3D.new()
	rb.collision_layer = Constants.LAYER_WORLD
	rb.collision_mask = Constants.LAYER_WORLD | Constants.LAYER_PLAYER | Constants.LAYER_NPC | Constants.LAYER_CREATURE
	rb.linear_damp = 0.2
	rb.angular_damp = 0.35
	rb.continuous_cd = true
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	pm.bounce = 0.02
	rb.physics_material_override = pm
	var cs := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = radius
	cs.shape = sphere
	rb.add_child(cs)
	rb.mass = maxf(70.0, 90.0 * rs * rs * rs)
	var mesh: MultiMeshInstance3D = VegetationKit.make_multimesh("rock",
		[Transform3D(xf.basis, Vector3(0, -0.12 * rs - radius, 0))], PackedColorArray([tint]), 0.0, true)
	rb.add_child(mesh)
	add_child(rb)
	rb.position = xf.origin + Vector3(0, radius + 0.12 * rs + 0.16, 0)

func _attach(kind: String, xs: Array[Transform3D], ts: PackedColorArray, vis_end: float, shadows: bool, fade: bool = true) -> MultiMeshInstance3D:
	if xs.is_empty():
		return null
	var mmi := VegetationKit.make_multimesh(kind, xs, ts, vis_end, shadows, fade)
	mmi.name = kind.capitalize()
	add_child(mmi)
	return mmi

## Shadows are the expensive part of distant canopy. The manager keeps them on
## for nearby chunks and turns them off past the shadow band without touching the
## tree geometry, so the horizon stays forested.
func set_tree_shadows(enabled: bool) -> void:
	if _tree_shadows == enabled:
		return
	_tree_shadows = enabled
	var mode: GeometryInstance3D.ShadowCastingSetting = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mmi in _tree_mmis:
		if is_instance_valid(mmi):
			mmi.cast_shadow = mode

## Biome and region name are shared by tree, detail and resource passes on the
## same chunk; sample them once per coarse cell instead of once per candidate.
func _cell_info(lx: float, lz: float, h: float) -> Dictionary:
	var key := Vector2i(floori(lx / 4.0), floori(lz / 4.0))
	var cached: Variant = _cell_cache.get(key)
	if cached is Dictionary:
		return cached
	var wx: float = _origin.x + lx
	var wz: float = _origin.z + lz
	var info := {
		"biome": noise.get_biome(wx, wz, h),
		"region": noise.get_region_name(wx, wz),
		"region_id": noise.get_region_id(wx, wz),
	}
	_cell_cache[key] = info
	return info

# ---------------------------------------------------------------------------
# Grass + flowers (several small bands so no frame pays for the whole chunk)
# ---------------------------------------------------------------------------
func _build_grass_band(band: int) -> void:
	if _grass_rng == null:
		_grass_rng = RandomNumberGenerator.new()
		_grass_rng.seed = hash(Vector3i(chunk_pos.x * 31 + 7, chunk_pos.y * 17 + 3, noise.world_seed))
	var size: float = float(Constants.CHUNK_SIZE)
	var n: int = int(ceil(size / GRASS_CELL))
	var rows_per_band: int = int(ceil(float(n) / float(GRASS_BANDS)))
	var z0: int = band * rows_per_band
	var z1: int = mini(z0 + rows_per_band, n)
	var rng: RandomNumberGenerator = _grass_rng
	var flower_palette: Array[Color] = [
		Color(1.0, 1.0, 1.0), Color(1.0, 0.85, 0.2), Color(0.95, 0.4, 0.55),
		Color(0.55, 0.45, 0.95), Color(1.0, 0.55, 0.2),
	]
	for cz in range(z0, z1):
		for cx in range(n):
			var lx: float = (float(cx) + rng.randf()) * GRASS_CELL
			var lz: float = (float(cz) + rng.randf()) * GRASS_CELL
			var roll: float = rng.randf()
			var yaw: float = rng.randf() * TAU
			var scl: float = rng.randf_range(0.60, 1.14)
			var jit: float = rng.randf_range(0.85, 1.15)
			if lx >= size or lz >= size:
				continue
			var h: float = height_local(lx, lz)
			if h < 1.15 or h > 11.5:
				continue
			var ny: float = normal_y_local(lx, lz)
			if ny < 0.80:
				continue
			var wx: float = _origin.x + lx
			var wz: float = _origin.z + lz
			# The valley around Elyndor is its own fertile basin: sheltered, watered by
			# the mill stream and grazed by the village stock, so its sward grows thicker
			# than the open downland. Feeding this from village distance keeps the wild
			# meadows untouched and stops the whole world reading as one uniform lawn.
			var lush: float = 1.0 - smoothstep(120.0, 215.0, Vector2(wx, wz).distance_to(TerrainNoise.VILLAGE_CENTER))
			# The bonus applies to open valley ground only. Inside the settlement footprint
			# the base rule stays untouched so the paving work keeps its own authority.
			if lush > 0.0 and noise.settlement_mask(wx, wz) > 0.02:
				lush = 0.0
			var gc: Color = color_local(lx, lz)
			if gc.a > 0.3:
				continue  # on a path
			var p: float = 0.96 * smoothstep(1.15, 2.2, h) * smoothstep(0.80, 0.92, ny) * (1.0 - smoothstep(8.5, 11.5, h))
			if roll > p:
				continue
			var base := Vector3(lx, h - 0.02, lz)
			var tint := Color(clampf(gc.r * 2.0 * jit, 0.5, 1.6), clampf(gc.g * 1.9 * jit, 0.5, 1.6), clampf(gc.b * 2.0 * jit, 0.4, 1.4), 1.0)
			# Sun-bleached and shaded tufts side by side; a single hue across a whole
			# meadow was the strongest tell that this is a sheet, not a sward.
			var hue := rng.randf()
			if hue < 0.16:
				tint = tint.lerp(tint * Color(1.10, 1.04, 0.80), 0.5)
			elif hue > 0.85:
				tint = tint.lerp(tint * Color(0.86, 0.98, 0.92), 0.5)
			_grass_x.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * scl), base))
			_grass_t.append(tint)
			# Clumping: real swards grow in tussocks, not on a lattice. A couple of
			# satellite blades around the parent tuft doubles near-field density for
			# only a few array appends per tuft.
			if rng.randf() < 0.55 + 0.32 * lush:
				var satellites: int = 1
				if rng.randf() < 0.35 + 0.30 * lush:
					satellites = 3 if lush > 0.6 and rng.randf() < 0.4 else 2
				for _s in range(satellites):
					var off := Vector3(rng.randf_range(-0.42, 0.42), 0.0, rng.randf_range(-0.42, 0.42))
					var sscl: float = scl * rng.randf_range(0.62, 0.92)
					var stint: Color = tint * rng.randf_range(0.90, 1.08)
					_grass_x.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sscl), base + off))
					_grass_t.append(stint)
			# A second tuft, offset from the cell anchor, breaks the 1.25 m lattice that
			# the eye reads as rows once the sward is tall enough to cast gaps.
			if lush > 0.0 and rng.randf() < 0.18 + 0.52 * lush:
				var off2 := Vector3(rng.randf_range(-0.62, 0.62), 0.0, rng.randf_range(-0.62, 0.62))
				var nx2: float = lx + off2.x
				var nz2: float = lz + off2.z
				var h2: float = height_local(nx2, nz2)
				if h2 >= 1.15 and h2 <= 11.5 and normal_y_local(nx2, nz2) > 0.80 and color_local(nx2, nz2).a <= 0.3:
					var scl2: float = scl * rng.randf_range(0.78, 1.10)
					_grass_x.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scl2), Vector3(nx2, h2 - 0.02, nz2)))
					_grass_t.append(tint * rng.randf_range(0.92, 1.06))
			# Occasional wildflower clump in meadows
			if rng.randf() < 0.055 + 0.05 * lush and h > 1.8 and ny > 0.9:
				var fc: Color = flower_palette[rng.randi() % flower_palette.size()]
				for k in range(3):
					var off := Vector3(rng.randf_range(-0.35, 0.35), 0, rng.randf_range(-0.35, 0.35))
					var fb := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.7, 1.1))
					_flower_x.append(Transform3D(fb, base + off))
					_flower_t.append(fc)

func _finish_grass() -> void:
	_attach("grass", _grass_x, _grass_t, 58.0, false)
	_attach("flower", _flower_x, _flower_t, 48.0, false)
	_grass_x = []
	_grass_t = PackedColorArray()
	_flower_x = []
	_flower_t = PackedColorArray()
