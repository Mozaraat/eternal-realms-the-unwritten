extends Node

const MAIN_SCENE := preload("res://scenes/main.tscn")
const SLIME_SCENE := preload("res://scenes/slime.tscn")
const PROJECTILE_SCRIPT := preload("res://entities/projectile.gd")
const DESTRUCTIBLE_SCRIPT := preload("res://entities/destructible_prop.gd")
const CRITTER_SCRIPT := preload("res://entities/critter.gd")
const RESOURCE_SCRIPT := preload("res://entities/resource_node.gd")
const WATER_SCRIPT := preload("res://entities/dungeon_water_zone.gd")
const TRAP_SCRIPT := preload("res://entities/dungeon_trap.gd")
const WorldTeardown := preload("res://tools/world_teardown.gd")

class PhysicsWalker extends CharacterBody3D:
	var drive_direction: Vector3 = Vector3.ZERO
	var drive_speed: float = 3.0

	func _physics_process(delta: float) -> void:
		velocity.x = drive_direction.x * drive_speed
		velocity.z = drive_direction.z * drive_speed
		if not is_on_floor():
			velocity.y -= 9.80665 * delta
		move_and_slide()

var _main: Node3D
var _fixture: Node3D
var _checks := 0
var _failures := 0
var _records: Array[Dictionary] = []
var _started_usec := 0
var _walkers: Array[PhysicsWalker] = []
var _projectiles: Array[Node3D] = []
var _slimes: Array[Slime] = []
var _critters: Array[Critter] = []
var _water_zone: Area3D
var _trap_zone: Area3D
var _player_physics_was_enabled := true
var _player_invuln := 0.0
var _water_factor := 1.0


func _ready() -> void:
	if not OS.get_user_data_dir().contains("Gameplay Validation"):
		push_error("Run through tools/run_gameplay_tests.py to isolate save files.")
		get_tree().quit(1)
		return
	_started_usec = Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures/validation"))
	_fixture = Node3D.new()
	_fixture.name = "PhysicsProbeFixtures"
	add_child(_fixture)
	await get_tree().process_frame
	_main = MAIN_SCENE.instantiate()
	get_tree().root.add_child(_main)
	get_tree().current_scene = _main
	await get_tree().process_frame
	var booted := await _wait_until(15.0, func() -> bool:
		return is_instance_valid(GameManager.player) and GameManager.chunk_manager != null and MMORPGNetwork.world_root == _main
	)
	_check("boot.world_ready", booted, "Live world, player and chunk manager registered")
	if booted:
		if "--destruction-only" in OS.get_cmdline_user_args():
			await _run_phase("destruction", _audit_destruction)
			await _restore_player()
			await _run_phase("cleanup", _audit_cleanup)
		else:
			await _run_phase("contracts", _audit_contracts)
			await _run_phase("terrain", _audit_terrain)
			await _run_phase("player", _audit_player)
			await _run_phase("settlement", _audit_settlement)
			await _run_phase("actors", _audit_actors)
			await _run_phase("projectiles", _audit_projectiles)
			await _run_phase("destruction", _audit_destruction)
			await _run_phase("water", _audit_water)
			await _run_phase("caves", _audit_caves)
			await _run_phase("dungeon", _audit_dungeon)
			await _restore_player()
			await _run_phase("cleanup", _audit_cleanup)
	get_tree().current_scene = self
	await WorldTeardown.drain(get_tree(), _main)
	_main = null
	_write_report()
	print("PHYSICS_RESULT checks=%d failures=%d duration_s=%.1f" % [_checks, _failures, float(Time.get_ticks_usec() - _started_usec) / 1000000.0])
	_progress("result checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)


func _progress(message: String) -> void:
	var file := FileAccess.open("res://captures/validation/physics_world_progress.txt", FileAccess.WRITE)
	if file != null:
		file.store_string("%.1f %s\n" % [float(Time.get_ticks_usec() - _started_usec) / 1000000.0, message])
		file.close()


func _run_phase(label: String, action: Callable) -> void:
	_progress("phase begin " + label)
	print("PHYSICS_PHASE begin=", label)
	await action.call()
	_progress("phase end " + label)
	print("PHYSICS_PHASE end=", label)


func _check(id: String, condition: bool, message: String, actual: Variant = "") -> void:
	_checks += 1
	var record := {"id": id, "passed": condition, "message": message, "actual": str(actual)}
	_records.append(record)
	print("PHYSICS_CHECK %s %s actual=%s" % ["PASS" if condition else "FAIL", id, str(actual)])
	if not condition:
		_failures += 1
		push_error("VALIDATION_FAIL " + id + " " + message)


func _wait_until(timeout_seconds: float, condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if bool(condition.call()):
			return true
		await get_tree().process_frame
	return bool(condition.call())


func _wait_physics(frames: int) -> void:
	for _i in range(frames):
		await get_tree().physics_frame


func _finite_position(value: Vector3) -> bool:
	return is_finite(value.x) and is_finite(value.y) and is_finite(value.z)


func _ray(from: Vector3, to: Vector3, mask: int = Constants.LAYER_WORLD, exclude: Array[RID] = []) -> Dictionary:
	var query := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	query.collide_with_areas = false
	return _fixture.get_world_3d().direct_space_state.intersect_ray(query)


func _audit_contracts() -> void:
	var player: CharacterBody3D = GameManager.player as CharacterBody3D
	_check("contracts.player_shape", player != null and player.get_node_or_null("CollisionShape3D") != null, "Player owns a capsule collision shape")
	if player != null:
		_check("contracts.player_layers", player.collision_layer == Constants.LAYER_PLAYER and player.collision_mask == Constants.LAYER_WORLD, "Player collides with world geometry only", [player.collision_layer, player.collision_mask])
		_check("contracts.player_snap", player.floor_snap_length > 0.1 and player.floor_max_angle > 0.7, "Player has useful floor snapping and walkable slope limits", [player.floor_snap_length, player.floor_max_angle])
	var project_gravity := float(ProjectSettings.get_setting("physics/3d/default_gravity", 0.0))
	_check("contracts.gravity", absf(project_gravity - 9.80665) < 0.05, "Project gravity is Earth-like", project_gravity)
	var physical: Node
	for node in get_tree().get_nodes_in_group("physical_world"):
		physical = node
		break
	var gravity_sea := float(physical.call("gravity_at", Vector3.ZERO)) if physical != null else 0.0
	var gravity_high := float(physical.call("gravity_at", Vector3(0, 1000, 0))) if physical != null else 0.0
	_check("contracts.physical_model", gravity_sea > 9.7 and gravity_sea < 9.9 and gravity_high < gravity_sea and gravity_high > 9.0, "Shared gravity model stays physical across altitude", [gravity_sea, gravity_high])
	var chunk_manager := GameManager.chunk_manager as ChunkManager
	if chunk_manager != null:
		await _wait_until(30.0, func() -> bool:
			for chunk in chunk_manager.loaded_chunks.values():
				if chunk.stage < 1:
					return false
			return true
		)
	var colliders := 0
	var missing_shapes := 0
	var nonfinite := 0
	var invalid_rigid := 0
	var bad_static_layers := 0
	var missing_shape_paths: Array[String] = []
	var bad_static_paths: Array[String] = []
	for node in _main.find_children("*", "CollisionObject3D", true, false):
		colliders += 1
		if not _finite_position(node.global_position):
			nonfinite += 1
		if node is RigidBody3D:
			if node.mass <= 0.0 or not is_finite(node.mass):
				invalid_rigid += 1
		elif node is StaticBody3D or node is AnimatableBody3D:
			if node.collision_layer != Constants.LAYER_WORLD or node.collision_mask != 0:
				bad_static_layers += 1
				bad_static_paths.append("%s layer=%d mask=%d" % [str(node.get_path()), node.collision_layer, node.collision_mask])
		var has_shape := false
		for shape in node.find_children("*", "CollisionShape3D", true, false):
			if shape is CollisionShape3D and shape.shape != null:
				has_shape = true
				break
		if not has_shape and not (node is Area3D and node.collision_layer == 0 and node.collision_mask == 0):
			missing_shapes += 1
			if missing_shape_paths.size() < 12:
				missing_shape_paths.append(str(node.get_path()))
	_check("contracts.colliders_present", colliders > 20, "World contains substantial live collision geometry", colliders)
	_check("contracts.shapes_valid", missing_shapes == 0, "Every live collision body owns a valid shape", [missing_shapes, missing_shape_paths])
	_check("contracts.transforms_finite", nonfinite == 0, "Collision bodies have finite world transforms", nonfinite)
	_check("contracts.rigid_mass_valid", invalid_rigid == 0, "Rigid bodies have positive finite mass", invalid_rigid)
	_check("contracts.static_layers", bad_static_layers == 0, "Static architecture is world-layer solid and does not query actors", [bad_static_layers, bad_static_paths])


func _teleport(point: Vector2) -> bool:
	var player: CharacterBody3D = GameManager.player as CharacterBody3D
	var chunks := GameManager.chunk_manager as ChunkManager
	if player == null or chunks == null:
		return false
	player.set_physics_process(false)
	player.global_position = Vector3(point.x, 4096.0, point.y)
	player.velocity = Vector3.ZERO
	var ready := await _wait_until(20.0, func() -> bool: return chunks.is_ground_ready(Vector3(point.x, 0.0, point.y)))
	if ready:
		player.global_position = Vector3(point.x, chunks.get_height(point.x, point.y) + 0.15, point.y)
		player.velocity = Vector3.ZERO
		await _wait_physics(4)
	player.set_physics_process(true)
	return ready


func _nonterrain_excludes() -> Array[RID]:
	var excluded: Array[RID] = []
	for node in _main.find_children("*", "CollisionObject3D", true, false):
		if node is Chunk or not node is PhysicsBody3D or node.collision_layer & Constants.LAYER_WORLD == 0:
			continue
		excluded.append(node.get_rid())
	return excluded


func _disable_chunk_props(chunks: ChunkManager) -> Array[CollisionShape3D]:
	var hidden_props: Array[CollisionShape3D] = []
	for chunk: Chunk in chunks.loaded_chunks.values():
		if not is_instance_valid(chunk):
			continue
		for child in chunk.get_children():
			if child is CollisionShape3D and child.shape != null and not child.shape is HeightMapShape3D:
				child.disabled = true
				hidden_props.append(child)
	return hidden_props


func _restore_chunk_props(hidden_props: Array[CollisionShape3D]) -> void:
	for shape in hidden_props:
		if is_instance_valid(shape):
			shape.disabled = false


func _audit_terrain() -> void:
	var chunks := GameManager.chunk_manager as ChunkManager
	var regions := WorldGeography.REGIONS
	var visited := 0
	var ready_regions := 0
	var samples := 0
	var failed_samples := 0
	var worst_error := 0.0
	var terrain_failures: Array[Dictionary] = []
	for region in regions:
		var center: Vector2 = region["center"]
		if not await _teleport(center):
			continue
		visited += 1
		var identity := WorldGeography.region_id_at(center.x, center.y)
		_check("terrain.region.%s" % str(region["id"]), identity == str(region["id"]), "Authored region identity resolves at its center", identity)
		var offsets: Array[Vector2] = [Vector2(0.37, 0.41), Vector2(18.37, 0.41), Vector2(-18.37, 0.41), Vector2(0.37, 18.41), Vector2(0.37, -18.41)]
		_progress("terrain region %s %d/%d" % [str(region["id"]), visited, regions.size()])
		var region_ok := true
		for offset in offsets:
			var point := center + offset
			var sample_ready := await _wait_until(20.0, func() -> bool: return chunks.is_ground_ready(Vector3(point.x, 0.0, point.y)))
			if sample_ready:
				await _wait_physics(2)
			var noise_height: float = chunks.get_height(point.x, point.y)
			var chunk_key := Vector2i(floori(point.x / Constants.CHUNK_SIZE), floori(point.y / Constants.CHUNK_SIZE))
			var chunk: Chunk = chunks.loaded_chunks.get(chunk_key)
			var expected: float = chunk.height_local(point.x - float(chunk_key.x) * Constants.CHUNK_SIZE, point.y - float(chunk_key.y) * Constants.CHUNK_SIZE) if chunk != null else noise_height
			var hidden_props := _disable_chunk_props(chunks)
			await _wait_physics(2)
			var excluded := _nonterrain_excludes()
			var hit := _ray(Vector3(point.x, expected + 30.0, point.y), Vector3(point.x, expected - 30.0, point.y), Constants.LAYER_WORLD, excluded)
			_restore_chunk_props(hidden_props)
			samples += 1
			if not sample_ready or hit.is_empty():
				region_ok = false
				failed_samples += 1
				if terrain_failures.size() < 10:
					terrain_failures.append({"region": str(region["id"]), "point": point, "expected": expected, "noise_height": noise_height, "hit": "none", "chunk": chunk_key, "stage": chunk.stage if chunk != null else -1})
				continue
			var error := absf(float(hit["position"].y) - expected)
			worst_error = maxf(worst_error, error)
			if error > 0.2:
				region_ok = false
				failed_samples += 1
				if terrain_failures.size() < 10:
					terrain_failures.append({"region": str(region["id"]), "point": point, "expected": expected, "noise_height": noise_height, "hit_y": float(hit["position"].y), "collider": str(hit.get("collider", null)), "chunk": chunk_key, "stage": chunk.stage if chunk != null else -1})
		if region_ok:
			ready_regions += 1
	_check("terrain.all_regions_visited", visited == regions.size(), "Terrain streaming reaches every authored region", [visited, regions.size()])
	_check("terrain.region_collision_samples", failed_samples == 0, "Heightfield collision matches ground sampling around every region", [failed_samples, samples, worst_error, terrain_failures])
	var seam_samples := 0
	var seam_failures := 0
	var seam_details: Array[Dictionary] = []
	var excluded := _nonterrain_excludes()
	await _wait_until(20.0, func() -> bool:
		for chunk: Chunk in chunks.loaded_chunks.values():
			if not is_instance_valid(chunk) or chunk.stage < 1:
				return false
		return true
	)
	var hidden_props := _disable_chunk_props(chunks)
	await _wait_physics(2)
	var ready_pairs: Array[Dictionary] = []
	var ready_keys: Dictionary = {}
	for key: Vector2i in chunks.loaded_chunks.keys():
		var source_chunk: Chunk = chunks.loaded_chunks.get(key)
		if source_chunk == null or source_chunk.stage < 1:
			continue
		ready_keys[key] = true
		for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var other: Vector2i = key + direction
			var target_chunk: Chunk = chunks.loaded_chunks.get(other)
			if target_chunk == null or target_chunk.stage < 1:
				continue
			ready_pairs.append({"key": key, "other": other, "direction": direction})
	for pair: Dictionary in ready_pairs:
		var key: Vector2i = pair["key"]
		var other: Vector2i = pair["other"]
		var direction: Vector2i = pair["direction"]
		for fraction in [0.2137, 0.5173, 0.8137]:
			var local := Vector2(direction.x * Constants.CHUNK_SIZE, direction.y * Constants.CHUNK_SIZE)
			local += Vector2(-direction.y, direction.x) * Constants.CHUNK_SIZE * fraction
			var boundary := Vector2(key) * Constants.CHUNK_SIZE + local
			for side_offset in [-0.05, 0.05]:
				var world: Vector2 = boundary + Vector2(direction).normalized() * side_offset
				var side_key := WorldCoordinates.world_xz_to_chunk(world)
				if not ready_keys.has(side_key):
					continue
				var chunk: Chunk = chunks.loaded_chunks.get(side_key)
				var expected: float = chunk.height_local(world.x - float(side_key.x) * Constants.CHUNK_SIZE, world.y - float(side_key.y) * Constants.CHUNK_SIZE) if chunk != null and chunk.stage >= 1 else chunks.get_height(world.x, world.y)
				var hit := _ray(Vector3(world.x, expected + 10.0, world.y), Vector3(world.x, expected - 10.0, world.y), Constants.LAYER_WORLD, excluded)
				seam_samples += 1
				if hit.is_empty() or absf(float(hit["position"].y) - expected) > 0.25:
					seam_failures += 1
					if seam_details.size() < 10:
						var shape_node: CollisionShape3D = null
						if chunk != null:
							shape_node = chunk.get_node_or_null("TerrainCollision") as CollisionShape3D
						seam_details.append({"chunk": key, "neighbor": other, "side": side_key, "world": world, "expected": expected, "hit_y": float(hit["position"].y) if not hit.is_empty() else null, "collider": str(hit.get("collider", null)) if not hit.is_empty() else "none", "stage": chunk.stage if chunk != null else -1, "shape": str(shape_node.shape) if shape_node != null and shape_node.shape != null else "none"})
	_restore_chunk_props(hidden_props)
	_check("terrain.chunk_seams", seam_samples > 0 and seam_failures == 0, "Both sides of adjacent loaded chunk seams have continuous collision", [seam_failures, seam_samples, seam_details])
	print("PHYSICS_METRIC terrain_regions=%d terrain_samples=%d seam_samples=%d" % [ready_regions, samples, seam_samples])


func _audit_player() -> void:
	var player: Player = GameManager.player as Player
	if player == null:
		_check("player.available", false, "Live player is available")
		return
	_player_physics_was_enabled = player.is_physics_processing()
	_player_invuln = player._invuln
	_water_factor = player.dungeon_water_factor
	player._invuln = 3600.0
	GameManager.input_locked = false
	var center := TerrainNoise.VILLAGE_CENTER + Vector2(145.0, 0.0)
	if not await _teleport(center):
		_check("player.training_ground", false, "Training ground streams in")
		return
	await _wait_physics(35)
	_check("player.grounded", player.is_on_floor(), "Player settles on terrain collision", player.global_position)
	var start := player.global_position
	player.rotation.y = 0.0
	Input.action_press("move_forward")
	await _wait_physics(55)
	Input.action_release("move_forward")
	await _wait_physics(12)
	var moved := start.distance_to(player.global_position)
	_check("player.forward_input", moved > 2.0 and moved < 15.0, "Real forward input produces bounded movement", moved)
	_check("player.walk_finite", _finite_position(player.global_position), "Walking keeps a finite player transform", player.global_position)
	var floor_y := player.global_position.y
	Input.action_press("jump")
	await _wait_physics(1)
	Input.action_release("jump")
	var apex := floor_y
	for _i in range(55):
		await get_tree().physics_frame
		apex = maxf(apex, player.global_position.y)
	_check("player.jump_arc", apex - floor_y > 0.7, "Jump rises through a real ballistic arc", apex - floor_y)
	for _i in range(150):
		await get_tree().physics_frame
		if player.is_on_floor():
			break
	_check("player.landing", player.is_on_floor(), "Player lands back on terrain after jumping", player.global_position)
	var wall_start := player.global_position
	var wall_center := wall_start + Vector3(0, 0, -5.0)
	var wall := _make_box(wall_center + Vector3(0, 3.0, 0), Vector3.ZERO, wall_center, Vector3(12, 6, 0.6))
	await _wait_physics(3)
	var wall_ray := _ray(wall_start + Vector3.UP, wall_center + Vector3.UP)
	_check("player.wall_fixture_present", not wall_ray.is_empty(), "Wall fixture is registered as world collision", [wall_ray.get("position", Vector3.ZERO), wall_ray.get("collider", null)])
	player.global_position = wall_start + Vector3(0, 0.1, 0)
	player.velocity = Vector3.ZERO
	await _wait_physics(5)
	Input.action_press("move_forward")
	await _wait_physics(90)
	Input.action_release("move_forward")
	var signed := (player.global_position - wall.global_position).dot(Vector3.FORWARD)
	_check("player.wall_blocks", signed < -0.35 and signed > -1.8, "Player capsule cannot pass through a solid wall", [signed, player.global_position, wall.global_position, player.get_slide_collision_count()])
	var wall_walker := _make_walker(wall_start + Vector3(0, 0.1, 0))
	wall_walker.drive_direction = Vector3.FORWARD
	await _wait_physics(100)
	var walker_signed := (wall_walker.global_position - wall.global_position).dot(Vector3.FORWARD)
	_check("player.walker_wall_blocks", walker_signed < -0.35 and walker_signed > -1.8, "Controlled CharacterBody also stops at the same wall", walker_signed)
	wall_walker.queue_free()
	wall.queue_free()
	await _wait_physics(2)
	var walker := _make_walker(player.global_position + Vector3(0, 0.1, 0))
	var walker_floor := walker.global_position.y
	walker.global_position.y += 3.0
	walker.drive_direction = Vector3.ZERO
	await _wait_physics(60)
	_check("physics.character_gravity", walker.global_position.y < walker_floor + 0.5, "CharacterBody gravity lands a dropped body on world collision", walker.global_position.y)
	walker.queue_free()
	await _wait_physics(2)
	await _wait_physics(20)
	var health_before := player.health.current_health
	player._invuln = 0.0
	player._airborne = false
	player._fall_from_y = 0.0
	player.global_position.y += 16.0
	player.velocity = Vector3.ZERO
	await _wait_physics(160)
	_check("player.fall_damage", player.health.current_health < health_before and player.is_on_floor(), "A real high fall applies damage and lands the player", [health_before, player.health.current_health, player.is_on_floor()])
	player.health.current_health = health_before
	player._invuln = 3600.0


func _make_box(pos: Vector3, shape_pos: Vector3, body_pos: Vector3, size: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = body_pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	shape.position = shape_pos
	body.add_child(shape)
	_fixture.add_child(body)
	return body


func _make_walker(pos: Vector3) -> PhysicsWalker:
	var walker := PhysicsWalker.new()
	walker.collision_layer = Constants.LAYER_CREATURE
	walker.collision_mask = Constants.LAYER_WORLD
	walker.floor_snap_length = 0.4
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.7
	shape.shape = capsule
	shape.position = Vector3(0, 0.85, 0)
	walker.add_child(shape)
	_fixture.add_child(walker)
	walker.global_position = pos
	_walkers.append(walker)
	return walker


func _audit_settlement() -> void:
	if not await _teleport(TerrainNoise.VILLAGE_CENTER):
		_check("settlement.ground", false, "Village ground streams in")
		return
	var village := await _wait_until(12.0, func() -> bool: return _main.get_node_or_null("Settlements/ElyndorVillage") != null)
	_check("settlement.built", village, "Village occupancy builds live architecture")
	var village_node := _main.get_node_or_null("Settlements/ElyndorVillage") as Node3D
	if village_node == null:
		return
	var props := get_tree().get_nodes_in_group("loose_prop")
	for _i in range(600):
		var drifting := false
		for node in props:
			if is_instance_valid(node) and node is RigidBody3D and not node.freeze:
				var body: RigidBody3D = node
				if body.global_position.distance_to(village_node.global_position) <= 150.0 and (body.linear_velocity.length() > 0.5 or body.angular_velocity.length() > 1.5):
					drifting = true
					break
		if not drifting:
			break
		await _wait_physics(1)
	await _wait_physics(5)
	var awake_drift := 0
	var fallen := 0
	var tested := 0
	var moved := 0.0
	for node in props:
		if not is_instance_valid(node) or not node is RigidBody3D:
			continue
		var body: RigidBody3D = node
		if body.global_position.distance_to(village_node.global_position) > 150.0:
			continue
		tested += 1
		if body.global_position.y < -30.0 or not _finite_position(body.global_position):
			fallen += 1
		if not body.freeze and (body.linear_velocity.length() > 0.5 or body.angular_velocity.length() > 1.5):
			awake_drift += 1
	_check("settlement.props_present", tested > 0, "Village has live rigid-body props", tested)
	_check("settlement.props_supported", fallen == 0, "Settlement props do not fall through the world", fallen)
	_check("settlement.props_settle", awake_drift == 0, "Settlement props settle without unexplained drift", awake_drift)
	if tested > 0:
		for node in props:
			if not is_instance_valid(node) or not node is RigidBody3D:
				continue
			var body: RigidBody3D = node
			if body.global_position.distance_to(village_node.global_position) > 150.0:
				continue
			var was_frozen := body.freeze
			var freeze_mode := body.freeze_mode
			var start := body.global_position
			body.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
			body.freeze = false
			body.sleeping = false
			body.apply_central_impulse(Vector3(2.5, 0.4, 0.0) * body.mass)
			await _wait_physics(35)
			if not is_instance_valid(body):
				continue
			moved = start.distance_to(body.global_position)
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
			body.freeze_mode = freeze_mode
			body.freeze = was_frozen
			break
		_check("settlement.prop_impulse", moved > 0.03, "Rigid props respond to physical impulses", moved)
	var builder: Variant = get_tree().get_first_node_in_group("player_building")
	if builder != null:
		var chunks := GameManager.chunk_manager as ChunkManager
		var point := village_node.global_position + Vector3(18, chunks.get_height(village_node.global_position.x + 18, village_node.global_position.z + 18), 18)
		var spawned_before: int = builder._spawned.size()
		builder._spawn_structure("wood_wall", point, 0.0)
		builder._spawn_structure("small_house", point + Vector3(8, 0, 0), 0.0)
		await _wait_physics(3)
		var placed: Array[Node] = builder._spawned.slice(spawned_before)
		var built_bodies_valid := placed.size() == 2
		for body in placed:
			if body is CollisionObject3D and (body.collision_layer != Constants.LAYER_WORLD or body.collision_mask != 0):
				built_bodies_valid = false
		_check("building.static_contract", built_bodies_valid, "Player-built walls and houses use the static world-body contract", placed.map(func(body: Node) -> bool: return body is CollisionObject3D and (body as CollisionObject3D).collision_layer == Constants.LAYER_WORLD and (body as CollisionObject3D).collision_mask == 0))
		_check("building.wall_solid", not _ray(point + Vector3(-2.0, 1.0, 0), point + Vector3(2.0, 1.0, 0)).is_empty(), "A placed wood wall blocks a horizontal physics ray")
		var house := point + Vector3(8, 0, 0)
		_check("building.house_wall_solid", not _ray(house + Vector3(3.0, 1.0, 0), house + Vector3(1.6, 1.0, 0)).is_empty(), "A placed house side wall blocks a horizontal physics ray")
		_check("building.door_open", _ray(house + Vector3(0, 1.0, -3.0), house + Vector3(0, 1.0, -0.5)).is_empty(), "A placed house doorway remains physically enterable")
		_check("building.floor_solid", not _ray(house + Vector3(0, 2.0, 0), house + Vector3(0, -2.0, 0)).is_empty(), "A placed house has a solid floor")
		for body in placed:
			body.queue_free()
		await _wait_physics(2)
	else:
		_check("building.system_available", false, "Player building system is available")
	var gate := _main.find_child("Gate_South_Gate", true, false) as VillageGate
	_check("settlement.gate_present", gate != null and gate._leaf_a != null and gate._leaf_b != null, "Village gate owns two physical door leaves")
	if gate != null and gate._leaf_a != null:
		gate._manual_hold = 300.0
		if gate.is_open:
			gate.interact(null)
		await _wait_until(3.0, func() -> bool: return not gate._busy)
		var outward := gate.global_transform.basis.z.normalized()
		var walker := _make_walker(gate.global_position - outward * 2.0 + Vector3(0, 0.3, 0))
		walker.drive_direction = outward
		await _wait_physics(100)
		var closed_offset := (walker.global_position - gate.global_position).dot(outward)
		_check("settlement.gate_closed_blocks", closed_offset < -0.1 and closed_offset > -2.2, "Closed gate leaves block a moving character body", closed_offset)
		gate.interact(null)
		await _wait_until(3.0, func() -> bool: return not gate._busy)
		walker.global_position = gate.global_position - outward * 2.0 + Vector3(0, 0.3, 0)
		walker.velocity = Vector3.ZERO
		await _wait_physics(110)
		var open_offset := (walker.global_position - gate.global_position).dot(outward)
		_check("settlement.gate_open_passes", open_offset > 0.25, "Open gate leaves allow a moving character body through", open_offset)
		walker.queue_free()
		await _wait_physics(2)


func _audit_actors() -> void:
	var npcs := get_tree().get_nodes_in_group("npc")
	var checked_npcs := 0
	var unsupported_npcs := 0
	var nonfinite_npcs := 0
	var chunks := GameManager.chunk_manager as ChunkManager
	for node in npcs:
		if not is_instance_valid(node) or not node is CharacterBody3D:
			continue
		var npc: CharacterBody3D = node
		checked_npcs += 1
		if not _finite_position(npc.global_position):
			nonfinite_npcs += 1
		elif chunks != null and chunks.is_ground_ready(npc.global_position) and absf(npc.global_position.y - chunks.get_height(npc.global_position.x, npc.global_position.z)) > 2.5:
			unsupported_npcs += 1
	_check("actors.npcs_present", checked_npcs > 0, "Live settlement NPC bodies are available for physics checks", checked_npcs)
	_check("actors.npc_transforms", nonfinite_npcs == 0, "NPC bodies keep finite transforms", nonfinite_npcs)
	_check("actors.npc_ground", unsupported_npcs == 0, "NPC bodies remain supported by loaded terrain", unsupported_npcs)
	var center := TerrainNoise.VILLAGE_CENTER + Vector2(145.0, 0.0)
	if not await _teleport(center):
		_check("actors.training_ground", false, "Creature training ground streams in")
		return
	var slime := SLIME_SCENE.instantiate() as Slime
	_main.add_child(slime)
	slime.global_position = GameManager.player.global_position + Vector3(0, 1.0, -3.0)
	slime.home = slime.global_position
	_slimes.append(slime)
	await _wait_physics(70)
	var expected_ground: float = chunks.get_height(slime.global_position.x, slime.global_position.z)
	_check("actors.creature_gravity", slime.global_position.y < expected_ground + 1.5 and slime.global_position.y > expected_ground - 1.5, "A live slime lands on terrain instead of sinking or floating", [slime.global_position.y, expected_ground])
	_check("actors.creature_finite", _finite_position(slime.global_position) and is_finite(slime.velocity.y), "Creature motion remains finite", slime.velocity)
	var critter := CRITTER_SCRIPT.new() as Critter
	critter.kind = "chicken"
	_fixture.add_child(critter)
	critter.global_position = GameManager.player.global_position + Vector3(0, 1.0, -6.0)
	critter.home = critter.global_position
	_critters.append(critter)
	await _wait_physics(70)
	var critter_ground: float = chunks.get_height(critter.global_position.x, critter.global_position.z)
	_check("actors.critter_gravity", critter.global_position.y > critter_ground - 0.5 and critter.global_position.y < critter_ground + 1.2, "Ambient wildlife lands on terrain with its generated collision shape", [critter.global_position.y, critter_ground])
	_check("actors.critter_layers", critter.collision_layer == Constants.LAYER_CREATURE and critter.collision_mask == Constants.LAYER_WORLD, "Ambient wildlife uses creature-layer and world-only collision")
	var tree := RESOURCE_SCRIPT.new() as ResourceNode
	tree.kind = "tree_cherry"
	_fixture.add_child(tree)
	tree.global_position = GameManager.player.global_position + Vector3(5, 0.1, 0)
	tree._drop_tree()
	var fallen: RigidBody3D
	for child in tree.get_parent().get_children():
		if child is RigidBody3D and child != tree and child.continuous_cd:
			fallen = child
			break
	_check("actors.harvest_rigid_created", fallen != null and fallen.mass >= 240.0, "Harvesting a tree creates a massive continuous-collision rigid trunk", fallen.mass if fallen != null else 0.0)
	if fallen != null:
		await _wait_physics(600)
		var fallen_ground: float = chunks.get_height(fallen.global_position.x, fallen.global_position.z)
		_check("actors.harvest_rigid_settles", fallen.freeze and _finite_position(fallen.global_position) and fallen.global_position.y > fallen_ground - 5.0, "Felled tree physics topples, stays above terrain, and freezes after settling", [fallen.freeze, fallen.global_position, fallen_ground])
		fallen.queue_free()
	tree.queue_free()
	await _wait_physics(3)


func _audit_projectiles() -> void:
	var origin := Vector3(10000, 100, 10000)
	var target := origin + Vector3(0, 0, -8)
	var wall := _make_box(Vector3.ZERO, Vector3.ZERO, target, Vector3(6, 6, 0.5))
	var slime := SLIME_SCENE.instantiate() as Slime
	_fixture.add_child(slime)
	slime.global_position = target + Vector3(0, 0.6, 0.8)
	slime.set_physics_process(false)
	_slimes.append(slime)
	var projectile := PROJECTILE_SCRIPT.new()
	projectile.projectile_kind = "elemental"
	projectile.travel_direction = Vector3.FORWARD
	projectile.damage = 5.0
	projectile.speed = 24.0
	projectile.max_distance = 20.0
	_fixture.add_child(projectile)
	projectile.global_position = origin + Vector3(0, 0.6, 0)
	_projectiles.append(projectile)
	var consumed := false
	var impact_deadline := Time.get_ticks_msec() + 3000
	while Time.get_ticks_msec() < impact_deadline:
		if not is_instance_valid(projectile):
			consumed = true
			break
		await get_tree().process_frame
	_check("projectiles.world_impact", consumed, "A real projectile ray detects solid world geometry and is consumed", consumed)
	var arrow := PROJECTILE_SCRIPT.new()
	arrow.projectile_kind = "bow"
	arrow.set_physics_process(false)
	_fixture.add_child(arrow)
	var velocity_before := float(arrow.get("_ballistic_velocity").y)
	arrow.call("_physics_process", 0.1)
	var velocity_after := float(arrow.get("_ballistic_velocity").y)
	_check("projectiles.ballistic_gravity", velocity_after < velocity_before, "Bow projectiles accelerate downward under gravity", [velocity_before, velocity_after])
	_projectiles.append(arrow)
	wall.queue_free()
	slime.queue_free()
	await _wait_physics(2)


func _audit_destruction() -> void:
	var player: CharacterBody3D = GameManager.player as CharacterBody3D
	var player_position: Vector3 = player.global_position
	player.set_physics_process(false)
	player.global_position = Vector3(-12000.0, 100.0, -12000.0)
	var origin := Vector3(-11000.0, 0.0, -11000.0)
	_make_box(Vector3.ZERO, Vector3.ZERO, origin + Vector3(0.0, -0.25, 0.0), Vector3(20.0, 0.5, 20.0))
	var make_prop := func(id: String, material: String, shape: String, size: Vector3, point: Vector3, mass_override: float = 0.0, fill_fraction: float = 1.0) -> Node3D:
		var prop := DESTRUCTIBLE_SCRIPT.new()
		prop.configure({"id": id, "material": material, "shape": shape, "size": size, "mass": mass_override, "fill_fraction": fill_fraction, "color": Color(0.6, 0.5, 0.4)})
		_fixture.add_child(prop)
		prop.global_position = point
		return prop
	var crate: Node3D = make_prop.call("physics:crate_push", "wood", "crate", Vector3(0.6, 0.6, 0.6), origin + Vector3(2.0, 0.32, 0.0), 0.0, 0.02)
	var pusher := RigidBody3D.new()
	pusher.mass = 2.0
	pusher.collision_layer = Constants.LAYER_CREATURE
	pusher.collision_mask = Constants.LAYER_WORLD
	pusher.gravity_scale = 0.0
	var pusher_shape := CollisionShape3D.new()
	var pusher_sphere := SphereShape3D.new()
	pusher_sphere.radius = 0.2
	pusher_shape.shape = pusher_sphere
	pusher.add_child(pusher_shape)
	_fixture.add_child(pusher)
	pusher.global_position = origin + Vector3(0.0, 0.3, 0.0)
	pusher.linear_velocity = Vector3.RIGHT * 3.0
	var crate_start: Vector3 = crate.global_position
	await _wait_physics(90)
	var crate_moved: float = crate_start.distance_to(crate.global_position)
	_check("destruction.light_push", crate_moved > 0.05 and not bool(DestructibleWorld.get_state("physics:crate_push").get("broken", false)), "A light moving rigid body pushes a wooden prop through real contact without shattering it", {"moved": crate_moved, "pusher": pusher.global_position, "crate": crate.global_position, "state": DestructibleWorld.get_state("physics:crate_push")})
	pusher.queue_free()
	var glass: Node3D = make_prop.call("physics:glass_bullet", "glass", "bottle", Vector3(0.3, 0.3, 0.3), origin + Vector3(0.0, 0.3, 0.0), 0.8)
	var bullet := RigidBody3D.new()
	bullet.mass = 0.1
	bullet.collision_layer = Constants.LAYER_CREATURE
	bullet.collision_mask = Constants.LAYER_WORLD
	bullet.continuous_cd = true
	bullet.gravity_scale = 0.0
	var bullet_shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 0.04
	bullet_shape.shape = sphere
	bullet.add_child(bullet_shape)
	_fixture.add_child(bullet)
	bullet.global_position = glass.global_position + Vector3.UP * 3.0
	bullet.linear_velocity = Vector3.DOWN * 100.0
	await _wait_physics(30)
	_check("destruction.high_energy_contact", bool(DestructibleWorld.get_state("physics:glass_bullet").get("broken", false)), "A small high-speed rigid-body impact supplies enough kinetic energy to shatter glass", {"bullet": bullet.global_position, "glass": glass.global_position, "contact": glass.get("_last_contact"), "state": DestructibleWorld.get_state("physics:glass_bullet")})
	_check("destruction.unobserved_physics", not DestructibleWorld._presentations.has("physics:glass_bullet"), "Physical fracture with no nearby player creates no render presentation")
	var glass_shape: CollisionShape3D = glass.get_node_or_null("CollisionShape3D") as CollisionShape3D
	_check("destruction.broken_collision", glass_shape != null and glass_shape.disabled, "A physically shattered prop no longer blocks movement")
	bullet.queue_free()
	for prop in [crate, glass]:
		var id: String = str(prop.get("stable_id"))
		prop.queue_free()
		DestructibleWorld._request_times.erase(id)
		MMORPGWorldState.world_state["destructibles"].erase(id)
	await _wait_physics(3)
	player.global_position = player_position
	player.set_physics_process(true)


func _audit_water() -> void:
	var player: Player = GameManager.player as Player
	var center := TerrainNoise.VILLAGE_CENTER + Vector2(145.0, 0.0)
	if not await _teleport(center) or player == null:
		_check("water.ground", false, "Water test ground streams in")
		return
	_water_zone = WATER_SCRIPT.new()
	_water_zone.position = player.global_position
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(5, 4, 5)
	shape.shape = box
	_water_zone.add_child(shape)
	_fixture.add_child(_water_zone)
	await _wait_physics(8)
	_check("water.area_enter", bool(_water_zone.get("_inside")), "Dungeon water Area3D detects the player body")
	_check("water.area_contract", _water_zone.collision_layer == 0 and _water_zone.collision_mask == Constants.LAYER_PLAYER and is_equal_approx(_water_zone.slow_factor, 0.58), "Water Area queries players and carries its authored slow factor", [_water_zone.collision_layer, _water_zone.collision_mask, _water_zone.slow_factor])
	player.global_position += Vector3(12, 0, 0)
	await _wait_physics(8)
	_check("water.area_exit", not bool(_water_zone.get("_inside")), "Water Area3D detects player exit")
	_check("water.slow_restored", is_equal_approx(player.dungeon_water_factor, 1.0), "Water exit restores normal movement", player.dungeon_water_factor)
	_water_zone.queue_free()
	await _wait_physics(2)
	_trap_zone = TRAP_SCRIPT.new()
	_trap_zone.collision_layer = 0
	_trap_zone.collision_mask = Constants.LAYER_PLAYER
	_trap_zone.damage = 0.0
	_trap_zone.position = player.global_position + Vector3(0, 0.38, 0)
	var trap_shape := CollisionShape3D.new()
	var trap_box := BoxShape3D.new()
	trap_box.size = Vector3(3.8, 1.4, 3.8)
	trap_shape.shape = trap_box
	_trap_zone.add_child(trap_shape)
	_fixture.add_child(_trap_zone)
	await _wait_physics(8)
	_check("traps.area_enter", not bool(_trap_zone.get("_ready_to_trigger")), "Dungeon trap Area3D detects and triggers on the player")
	player.global_position += Vector3(12, 0, 0)
	await get_tree().create_timer(5.2).timeout
	_trap_zone.interact(player)
	_check("traps.disarm", not bool(_trap_zone.get("monitoring")), "Trap interaction disarms and disables its physical trigger")
	_trap_zone.queue_free()
	await _wait_physics(2)
	var saved_position := player.global_position
	var water_point := Vector2(47.0, -9.0)
	var surface: float = TideSystem.level_at(water_point.x, water_point.y) if is_instance_valid(TideSystem) else Constants.WATER_LEVEL
	player.set_physics_process(false)
	player.set_meta("inside_cave", false)
	player.global_position = Vector3(water_point.x, surface - 3.0, water_point.y)
	player.velocity = Vector3.ZERO
	player._handle_movement(0.1)
	_check("swimming.enter", player.is_swimming and player.velocity.y > 0.0, "Real overworld water depth enables swimming and buoyant ascent", [player.is_swimming, player.velocity.y])
	Input.action_press("jump")
	for _i in range(8):
		player._handle_movement(0.1)
	Input.action_release("jump")
	_check("swimming.vertical_input", player.velocity.y > 0.5, "Swimming ascent input produces upward motion", player.velocity.y)
	player.set_meta("inside_cave", true)
	player._handle_movement(0.1)
	_check("swimming.cave_exclusion", not player.is_swimming, "Overworld water pressure and buoyancy are excluded inside caves")
	player.set_meta("inside_cave", false)
	player.global_position = Vector3(water_point.x, surface + 2.0, water_point.y)
	player.velocity = Vector3.ZERO
	player._handle_movement(0.1)
	_check("swimming.exit", not player.is_swimming, "Leaving the water surface restores normal locomotion")
	player.global_position = saved_position
	player.velocity = Vector3.ZERO
	player.set_physics_process(true)
	await _wait_physics(4)


func _audit_caves() -> void:
	var environment: Variant = _main.get_node_or_null("EnvironmentalExploration")
	var player: Player = GameManager.player as Player
	if environment != null and player != null and not environment._tree_routes.is_empty():
		var route: Dictionary = environment._tree_routes[0]
		for candidate in environment._tree_routes:
			if float(candidate.height) > float(route.height):
				route = candidate
		player.set_physics_process(false)
		player.set_meta("inside_cave", false)
		player.global_position = route.base + Vector3(0, 0.3, 2.8)
		player.velocity = Vector3.ZERO
		var climbing := bool(environment.try_interact(player))
		_check("climbing.start", climbing and bool(player.get_meta("tree_climbing", false)), "Real tree interaction starts scripted climbing")
		var climb_steps := 0
		while bool(player.get_meta("tree_climbing", false)) and climb_steps < 500:
			environment.update_climbing(player, Vector2(0, -1), 0.1)
			climb_steps += 1
		var canopy_hit := _ray(player.global_position, player.global_position + Vector3.DOWN * 1.5)
		_check("climbing.canopy_reached", not bool(player.get_meta("tree_climbing", false)) and not canopy_hit.is_empty(), "Climbing reaches a canopy backed by real platform collision", [climb_steps, player.global_position, canopy_hit.get("position", Vector3.ZERO)])
		player.set_physics_process(true)
		await _wait_physics(30)
		_check("climbing.canopy_supported", player.is_on_floor(), "Player remains supported after reaching the physical canopy deck", [player.is_on_floor(), player.global_position])
		player.set_physics_process(false)
		player.global_position = route.base + Vector3(0, 0.3, 2.8)
		player.velocity = Vector3.ZERO
		environment.try_interact(player)
		for _i in range(10):
			environment.update_climbing(player, Vector2(0, -1), 0.1)
		environment.end_climbing(player, false)
		_check("climbing.safe_exit", not bool(player.get_meta("tree_climbing", false)) and player.global_position.distance_to(route.base + Vector3(0, 0.25, 2.8)) < 0.1, "Climb-down returns the player safely beside the trunk")
		player.set_physics_process(true)
		await _wait_physics(4)
	else:
		_check("climbing.routes_available", false, "Authored tree-climb routes are available")
	var cave_records: Array[Dictionary] = []
	if environment != null:
		cave_records.assign(environment._caves)
	var completed := 0
	for record: Dictionary in cave_records:
		var cave_name := str(record["name"])
		var cave_position: Vector3 = record["entrance"]
		if not await _teleport(Vector2(cave_position.x, cave_position.z)):
			continue
		var root := (record["room"] as Node3D).get_parent() as Node3D
		await _wait_physics(3)
		completed += 1
		var floor_failures := 0
		var lane_failures := 0
		var floors := root.find_children("CaveFloor", "StaticBody3D", true, false)
		var floor_excludes: Array[RID] = []
		for body in root.find_children("*", "", true, false):
			if body is PhysicsBody3D and body.name != "CaveFloor":
				floor_excludes.append(body.get_rid())
		for floor in floors:
			var center: Vector3 = (floor as Node3D).global_position
			var floor_hit := _ray(center + Vector3.UP * 4, center - Vector3.UP * 4, Constants.LAYER_WORLD, floor_excludes)
			if floor_hit.is_empty() or absf(float(floor_hit["position"].y) - (center.y + 0.6)) > 0.25:
				floor_failures += 1
		var tunnels := root.find_children("CaveTunnel", "", true, false)
		for tunnel in tunnels:
			var center = (tunnel as Node3D).global_position
			var along = (tunnel as Node3D).global_basis.x
			var from: Vector3 = center - along * 9.0 + Vector3.UP * 1.2
			var to: Vector3 = center + along * 9.0 + Vector3.UP * 1.2
			if not _ray(from, to).is_empty():
				lane_failures += 1
		_check("caves.%s.floor" % cave_name, not floors.is_empty() and floor_failures == 0, "Cave chamber floors provide solid support", [floor_failures, floors.size()])
		_check("caves.%s.lanes" % cave_name, not tunnels.is_empty() and lane_failures == 0, "Authored cave tunnels are physically clear", [lane_failures, tunnels.size()])
	_check("caves.all_present", not cave_records.is_empty() and completed == cave_records.size(), "All authored side-dungeon complexes are live", [completed, cave_records.size()])


func _audit_dungeon() -> void:
	var dungeon := _main.get_node_or_null("DungeonSystem") as DungeonSystem
	if dungeon == null:
		_check("dungeon.available", false, "Dungeon system is available")
		return
	dungeon._test_access = true
	var progress_ready := await _wait_until(20.0, func() -> bool: return bool(dungeon._progress_ready))
	_check("dungeon.progress_ready", progress_ready, "Dungeon progression initializes before travel")
	await dungeon.enter_dungeon()
	var entered := dungeon.inside and dungeon.current_floor == 0
	_check("dungeon.enter", entered, "Real dungeon entry activates floor one", [entered, dungeon.inside, dungeon.current_floor])
	if not entered:
		return
	var player: Player = GameManager.player as Player
	player.set_physics_process(false)
	var entry_room := dungeon._ensure_room(0)
	var entry_start := entry_room.global_position + dungeon._maze_cell_position(dungeon.MAZE_START) + Vector3(0, 0.4, 0)
	var water_zone := entry_room.find_child("BlackWaterPool", true, false) as Area3D
	if water_zone != null:
		player.global_position = water_zone.global_position + Vector3(0, 0.2, 0)
		player.velocity = Vector3.ZERO
		await _wait_physics(8)
		_check("dungeon.water_slow_applied", bool(water_zone.get("_inside")) and is_equal_approx(player.dungeon_water_factor, 0.58), "Live dungeon water applies its movement slow factor", [bool(water_zone.get("_inside")), player.dungeon_water_factor])
		player.global_position = entry_start
		player.velocity = Vector3.ZERO
		await _wait_physics(8)
		_check("dungeon.water_slow_restored", is_equal_approx(player.dungeon_water_factor, 1.0), "Leaving dungeon water restores normal movement", player.dungeon_water_factor)
	else:
		_check("dungeon.water_zone_present", false, "Sunken Vestibule owns a live black-water Area")
	var floor_failures := 0
	var wall_failures := 0
	var rooms_checked := 0
	var floor_details: Array[Dictionary] = []
	var wall_details: Array[Dictionary] = []
	for floor_index in [0, 4, 9]:
		_progress("dungeon activate floor %d" % (floor_index + 1))
		var room := dungeon._ensure_room(floor_index)
		dungeon._show_floor(floor_index)
		rooms_checked += 1
		await _wait_physics(3)
		var floor_excludes: Array[RID] = []
		var wall_excludes: Array[RID] = []
		for body in room.find_children("*", "", true, false):
			if not body is PhysicsBody3D:
				continue
			if body.name != "LabyrinthFloorCollision":
				floor_excludes.append(body.get_rid())
			if not body.has_meta("maze_wall"):
				wall_excludes.append(body.get_rid())
		var floor_misses := 0
		var wall_misses := 0
		var wall_examples: Array[Dictionary] = []
		for cell: Vector2i in dungeon._maze_cells:
			var center := room.global_position + dungeon._maze_cell_position(cell)
			var hit := _ray(center + Vector3.UP * 3, center - Vector3.UP * 3, Constants.LAYER_WORLD, floor_excludes)
			if hit.is_empty() or absf(float(hit["position"].y) - (center.y + 0.3)) > 0.25:
				floor_misses += 1
		for cell: Vector2i in dungeon._maze_cells:
			for direction: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
				var neighbor: Vector2i = cell + direction
				if neighbor.x >= dungeon.MAZE_GRID or neighbor.y >= dungeon.MAZE_GRID:
					continue
				var a := room.global_position + dungeon._maze_cell_position(cell) + Vector3(0, 6.0, 0)
				var b := room.global_position + dungeon._maze_cell_position(neighbor) + Vector3(0, 6.0, 0)
				var blocked := not _ray(a, b, Constants.LAYER_WORLD, wall_excludes).is_empty()
				if blocked == dungeon._maze_has_link(cell, neighbor):
					wall_misses += 1
					if wall_examples.size() < 8:
						wall_examples.append({"cell": cell, "neighbor": neighbor, "expected_open": dungeon._maze_has_link(cell, neighbor), "blocked": blocked, "collider": str(_ray(a, b, Constants.LAYER_WORLD, wall_excludes).get("collider", null))})
		floor_failures += floor_misses
		wall_failures += wall_misses
		floor_details.append({"floor": floor_index, "failures": floor_misses, "active": room.process_mode != Node.PROCESS_MODE_DISABLED})
		wall_details.append({"floor": floor_index, "failures": wall_misses, "examples": wall_examples})
	_check("dungeon.sampled_floors", rooms_checked == 3, "Representative floors from every dungeon band build", rooms_checked)
	_check("dungeon.floor_collision", floor_failures == 0, "Every sampled maze cell has active floor collision", [floor_failures, floor_details])
	_check("dungeon.wall_topology", wall_failures == 0, "Open maze links are clear and sealed links are solid", [wall_failures, wall_details])
	# Floor 9 exposes the old hard-coded 30-unit rescue assumption: the real
	# spacing is 36, so rescuing against the wrong elevation strands the player
	# almost 54 m above the active floor.
	var deep_room := dungeon._ensure_room(9)
	dungeon._show_floor(9)
	await _wait_physics(3)
	player.set_physics_process(true)
	player.global_position = deep_room.global_position + dungeon._maze_cell_position(dungeon.MAZE_START) + Vector3(0, 0.4, 0)
	player.velocity = Vector3.ZERO
	await _wait_physics(4)
	player.global_position.y = deep_room.global_position.y - 13.0
	player.velocity = Vector3.ZERO
	await _wait_physics(4)
	_check("dungeon.deep_floor_fall_recovery", absf(player.global_position.y - (deep_room.global_position.y + 0.34)) < 1.0, "Deep-floor fall recovery uses the real 36-unit floor spacing", [player.global_position, deep_room.global_position])
	dungeon._ensure_room(0)
	dungeon._show_floor(0)
	await _wait_physics(3)
	var room := dungeon._ensure_room(0)
	var start := room.global_position + dungeon._maze_cell_position(dungeon.MAZE_START) + Vector3(0, 0.4, 0)
	player.global_position = start
	player.velocity = Vector3.ZERO
	player.set_physics_process(true)
	await _wait_physics(50)
	var floor_y := room.global_position.y + 0.3
	_check("dungeon.player_supported", player.is_on_floor() and absf(player.global_position.y - floor_y) < 0.6, "Player stands on the real dungeon floor", [player.is_on_floor(), player.global_position.y, floor_y])
	player.global_position.y = room.global_position.y - 13.0
	player.velocity = Vector3.ZERO
	await _wait_physics(4)
	_check("dungeon.fall_recovery", player.global_position.y > room.global_position.y - 2.0, "Dungeon fall recovery does not teleport to the overworld", player.global_position)
	await dungeon.exit_dungeon()
	_check("dungeon.exit", not dungeon.inside, "Dungeon exit restores overworld state", dungeon.inside)


func _restore_player() -> void:
	var player: Player = GameManager.player as Player
	if player == null or not is_instance_valid(player):
		return
	Input.action_release("move_forward")
	Input.action_release("jump")
	GameManager.input_locked = false
	player._invuln = _player_invuln
	player.dungeon_water_factor = _water_factor
	player.set_physics_process(_player_physics_was_enabled)


func _audit_cleanup() -> void:
	for projectile in _projectiles:
		if is_instance_valid(projectile) and projectile.is_inside_tree() and not projectile.is_queued_for_deletion():
			projectile.queue_free()
	for slime in _slimes:
		if is_instance_valid(slime) and slime.is_inside_tree() and not slime.is_queued_for_deletion():
			slime.queue_free()
	for critter in _critters:
		if is_instance_valid(critter) and critter.is_inside_tree() and not critter.is_queued_for_deletion():
			critter.queue_free()
	for walker in _walkers:
		if is_instance_valid(walker) and walker.is_inside_tree() and not walker.is_queued_for_deletion():
			walker.queue_free()
	await _wait_physics(3)
	var active_projectiles := 0
	for projectile in _projectiles:
		if is_instance_valid(projectile) and projectile.is_inside_tree():
			active_projectiles += 1
	var active_creatures := 0
	for slime in _slimes:
		if is_instance_valid(slime) and slime.is_inside_tree():
			active_creatures += 1
	for critter in _critters:
		if is_instance_valid(critter) and critter.is_inside_tree():
			active_creatures += 1
	_check("cleanup.fixtures_released", active_projectiles == 0 and active_creatures == 0, "Probe-owned projectiles and creatures are released", [active_projectiles, active_creatures])
	_check("cleanup.no_orphans", int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) == 0, "Physics fixtures leave no orphan nodes", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _write_report() -> void:
	var directory := "res://captures/validation"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory))
	var file := FileAccess.open(directory.path_join("physics_world_report.json"), FileAccess.WRITE)
	if file == null:
		push_error("PHYSICS_REPORT_FAIL " + str(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify({
		"status": "passed" if _failures == 0 else "failed",
		"checks": _checks,
		"failures": _failures,
		"duration_s": float(Time.get_ticks_usec() - _started_usec) / 1000000.0,
		"records": _records,
	}, "\t", true, true))
	file.close()
