extends Node3D

const DestructiblePropScript := preload("res://entities/destructible_prop.gd")
const WorldOccupancy := preload("res://core/world_occupancy.gd")

signal prop_damaged(id: String, report: Dictionary)
signal prop_destroyed(id: String, record: Dictionary)

const STATE_SECTION: String = "destructibles"
const VISUAL_RADIUS: float = 90.0
const CLEANUP_RADIUS: float = 110.0
const CHECK_SECONDS: float = 0.4
const DYNAMIC_LIFETIME: float = 12.0
const MAX_ENERGY_PER_HIT: float = 30000.0
const CONTACT_STRESS_DISTANCE: float = 0.002
const GAMEPLAY_TOUGHNESS_SCALE: float = 0.12

var _records: Dictionary = {}
var _presentations: Dictionary = {}
var _request_times: Dictionary = {}
var _clock: float = 0.0
var _last_revision: int = -1

func _ready() -> void:
	add_to_group("destructible_world")
	_last_revision = MMORPGWorldState.revision

func _process(delta: float) -> void:
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = CHECK_SECONDS
	_sync_shared_state()
	_update_presentations()

func is_authority() -> bool:
	return not MMORPGNetwork.is_online() or multiplayer.is_server()

func register_prop(node: Node3D, config: Dictionary) -> void:
	if node == null or not is_inside_tree():
		return
	var id: String = str(config.get("id", "")).strip_edges()
	if id.is_empty():
		id = "%s:%d:%d" % [str(node.name), roundi(node.global_position.x * 4.0), roundi(node.global_position.z * 4.0)]
	if _records.has(id) and is_instance_valid(_records[id]["node"]):
		return
	var material: Dictionary = (node as DestructiblePropScript).MATERIALS.get(str(config.get("material", "wood")), {})
	var volume: float = maxf(0.002, float(config.get("volume", 1.0)))
	var max_integrity: float = maxf(float(material.get("minimum_energy", 900.0)), float(material.get("toughness", 650.0)) * volume * GAMEPLAY_TOUGHNESS_SCALE)
	var record: Dictionary = {
		"id": id,
		"node": node,
		"name": str(config.get("name", "Breakable Prop")),
		"material": str(config.get("material", "wood")),
		"mass": maxf(0.1, float(config.get("mass", 1.0))),
		"volume": volume,
		"contact_area": maxf(0.0005, float(config.get("contact_area", 1.0))),
		"strength_pa": maxf(1.0, float(material.get("strength_pa", 42000000.0)) * 0.0015),
		"max_integrity": max_integrity,
		"integrity": max_integrity,
		"broken": false,
		"break_processed": false,
		"broken_at": 0.0,
		"color": config.get("color", Color(0.5, 0.4, 0.3)),
		"size": config.get("size", Vector3.ONE),
		"shape": str(config.get("shape", "box")),
		"drop": str(config.get("drop", "")),
		"quantity": int(config.get("quantity", 0)),
		"last_direction": Vector3.UP,
	}
	_records[id] = record
	if node.has_method("mark_registered"):
		node.call("mark_registered")
	else:
		node.tree_exiting.connect(unregister_prop.bind(id, node))
	_restore_record_state(record)

func unregister_prop(id: String, node: Node3D) -> void:
	if not _records.has(id):
		return
	if _records[id]["node"] != node:
		return
	_records.erase(id)
	_remove_presentation(id)
	_request_times.erase(id)

func get_record(id: String) -> Dictionary:
	return _records.get(id, {})

func get_state(id: String) -> Dictionary:
	if _records.has(id):
		var record: Dictionary = _records[id]
		return {"integrity": record["integrity"], "broken": record["broken"], "material": record["material"], "mass": record["mass"]}
	var stored: Variant = MMORPGWorldState.get_world_value(STATE_SECTION, id, {})
	return stored if stored is Dictionary else {}

func registered_count() -> int:
	return _records.size()

func presentation_count() -> int:
	return _presentations.size()

func nearest_inhabitant_distance(world_position: Vector3) -> float:
	return WorldOccupancy.nearest_inhabitant_distance(get_tree(), world_position)

func has_viewer(world_position: Vector3, radius: float = VISUAL_RADIUS) -> bool:
	return nearest_inhabitant_distance(world_position) <= radius

func impact_assessment(energy: float, contact_area: float, stress_distance: float, strength_pa: float) -> Dictionary:
	var safe_energy: float = maxf(0.0, energy)
	var stress: float = safe_energy / maxf(0.0001, contact_area * maxf(0.001, stress_distance))
	var stress_ratio: float = stress / maxf(1.0, strength_pa)
	return {"energy": safe_energy, "stress_pa": stress, "stress_ratio": stress_ratio, "damage_multiplier": clampf(stress_ratio, 0.2, 1.8)}

func apply_impact(id: String, energy: float, impact_position: Vector3, direction: Vector3, source_peer_id: int = 0, source_position: Vector3 = Vector3.INF) -> Dictionary:
	var record: Dictionary = _records.get(id, {})
	if record.is_empty() or bool(record["broken"]) or not is_instance_valid(record["node"]):
		return {"accepted": false, "damaged": false, "broken": bool(record.get("broken", false))}
	if not is_authority():
		rpc("request_prop_damage", id, clampf(energy, 0.0, MAX_ENERGY_PER_HIT), impact_position, direction, source_peer_id, source_position)
		return {"accepted": true, "damaged": false, "broken": false}
	if MMORPGNetwork.is_online() and source_peer_id > 1:
		var source: Node3D = MMORPGNetwork.remote_avatars.get(source_peer_id) as Node3D
		if source == null or not is_instance_valid(source):
			return {"accepted": false, "damaged": false, "broken": false}
		var actual_position: Vector3 = source.global_position
		if source_position.is_finite() and actual_position.distance_to(source_position) > 6.0:
			return {"accepted": false, "damaged": false, "broken": false}
		if actual_position.distance_to((record["node"] as Node3D).global_position) > 6.5:
			return {"accepted": false, "damaged": false, "broken": false}
	var peer_key: String = "%s:%d" % [id, source_peer_id]
	var now: int = Time.get_ticks_msec()
	if int(_request_times.get(peer_key, 0)) > now:
		return {"accepted": false, "damaged": false, "broken": false}
	_request_times[peer_key] = now + 140
	var safe_energy: float = clampf(energy, 0.0, MAX_ENERGY_PER_HIT)
	var assessment: Dictionary = impact_assessment(safe_energy, float(record["contact_area"]), float((record["node"] as Node3D).global_position.distance_to(impact_position)), float(record["strength_pa"]))
	var damage: float = safe_energy * float(assessment["damage_multiplier"])
	if damage <= 0.0:
		return {"accepted": true, "damaged": false, "broken": false}
	var integrity: float = maxf(0.0, float(record["integrity"]) - damage)
	var broken: bool = integrity <= 0.0
	record["integrity"] = integrity
	record["broken"] = broken
	record["last_direction"] = direction.normalized() if direction.length_squared() > 0.001 else Vector3.UP
	if broken:
		record["broken_at"] = Time.get_unix_time_from_system()
		record["break_processed"] = true
	var stored: Dictionary = {"integrity": integrity, "broken": broken, "broken_at": record["broken_at"], "material": record["material"]}
	if not MMORPGWorldState.set_world_value(STATE_SECTION, id, stored):
		return {"accepted": false, "damaged": false, "broken": false}
	_records[id] = record
	if broken:
		_break_record(record, source_peer_id)
	else:
		_spawn_hit_feedback(record, impact_position, assessment)
	prop_damaged.emit(id, {"damage": damage, "integrity": integrity, "broken": broken, "assessment": assessment})
	return {"accepted": true, "damaged": true, "broken": broken, "integrity": integrity, "assessment": assessment}

func melee_hit(attacker: Node3D, energy: float, reach: float, forward: Vector3, radius: float = 0.0) -> bool:
	if attacker == null:
		return false
	var hit_any: bool = false
	for id in _records.keys():
		var record: Dictionary = _records[id]
		var node: Node3D = record["node"] as Node3D
		if bool(record["broken"]) or not is_instance_valid(node):
			continue
		var offset: Vector3 = node.global_position - attacker.global_position
		offset.y = 0.0
		var distance: float = offset.length()
		if distance > reach + radius:
			continue
		if distance > 0.5 and radius <= 0.0 and forward.dot(offset.normalized()) < 0.05:
			continue
		if not _clear_attack_path(attacker, node):
			continue
		var report: Dictionary = apply_impact(id, energy, node.global_position, forward, multiplayer.get_unique_id(), attacker.global_position)
		if bool(report.get("accepted", false)):
			hit_any = true
	return hit_any

@rpc("any_peer", "call_remote", "reliable")
func request_prop_damage(id: String, energy: float, impact_position: Vector3, direction: Vector3, source_peer_id: int, source_position: Vector3) -> void:
	if not is_authority():
		return
	var sender: int = multiplayer.get_sender_id()
	if source_peer_id <= 0:
		source_peer_id = sender
	apply_impact(id, energy, impact_position, direction, source_peer_id, source_position)

@rpc("authority", "call_remote", "reliable")
func receive_prop_loot(item: String, quantity: int) -> void:
	if item.is_empty() or quantity <= 0:
		return
	PlayerData.add_item(item, quantity)
	EventBus.toast.emit("Materials recovered from the broken prop", "loot")

func _restore_record_state(record: Dictionary) -> void:
	var id: String = record["id"]
	var stored: Variant = MMORPGWorldState.get_world_value(STATE_SECTION, id, {})
	if not stored is Dictionary:
		return
	var state: Dictionary = stored
	var was_broken: bool = bool(record["broken"])
	record["integrity"] = clampf(float(state.get("integrity", record["max_integrity"])), 0.0, float(record["max_integrity"]))
	record["broken"] = bool(state.get("broken", false)) or float(record["integrity"]) <= 0.0
	record["broken_at"] = float(state.get("broken_at", 0.0))
	_records[id] = record
	if bool(record["broken"]) and (not was_broken or not bool(record.get("break_processed", false))):
		record["break_processed"] = true
		_records[id] = record
		_break_record(record, 0, false)
	elif not bool(record["broken"]):
		record["break_processed"] = false
		_records[id] = record

func _sync_shared_state() -> void:
	var revision: int = MMORPGWorldState.revision
	if revision == _last_revision:
		return
	_last_revision = revision
	if is_authority():
		return
	for id in _records.keys():
		_restore_record_state(_records[id])

func _break_record(record: Dictionary, source_peer_id: int, grant_reward: bool = true) -> void:
	var node: Node3D = record["node"] as Node3D
	if node.has_method("apply_broken_state"):
		node.call("apply_broken_state")
	else:
		node.visible = false
	_ensure_presentation(record, true)
	if grant_reward:
		_grant_rewards(record, source_peer_id)
	prop_destroyed.emit(str(record["id"]), record)

func _grant_rewards(record: Dictionary, source_peer_id: int) -> void:
	var item: String = str(record.get("drop", ""))
	var quantity: int = int(record.get("quantity", 0))
	if item.is_empty() or quantity <= 0:
		return
	if MMORPGNetwork.is_online() and multiplayer.is_server():
		if source_peer_id > 1:
			rpc_id(source_peer_id, "receive_prop_loot", item, quantity)
		elif source_peer_id == 1:
			PlayerData.add_item(item, quantity)
	else:
		PlayerData.add_item(item, quantity)

func _clear_attack_path(attacker: Node3D, target: Node3D) -> bool:
	var start: Vector3 = attacker.global_position + Vector3.UP
	var finish: Vector3 = target.global_position
	var query := PhysicsRayQueryParameters3D.create(start, finish, Constants.LAYER_WORLD, [])
	if attacker is CollisionObject3D:
		query.exclude = [(attacker as CollisionObject3D).get_rid()]
	if target is CollisionObject3D:
		query.exclude.append((target as CollisionObject3D).get_rid())
	var hit: Dictionary = attacker.get_world_3d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return true
	var hit_position: Vector3 = hit.get("position", finish)
	return hit_position.distance_to(finish) < 0.65

func _spawn_hit_feedback(record: Dictionary, impact_position: Vector3, assessment: Dictionary) -> void:
	var node: Node3D = record["node"] as Node3D
	if not has_viewer(node.global_position):
		return
	var color: Color = record["color"]
	VFX.burst(node.get_parent(), impact_position, color, 5 if float(assessment["stress_ratio"]) < 1.0 else 8, 2.1, 0.035)

func _update_presentations() -> void:
	for id in _records.keys():
		var record: Dictionary = _records[id]
		var node: Node3D = record["node"] as Node3D
		if not is_instance_valid(node):
			continue
		if bool(record["broken"]):
			_ensure_presentation(record, false)
		elif _presentations.has(id):
			_remove_presentation(id)
	for id in _presentations.keys():
		var presentation: Dictionary = _presentations[id]
		var record: Dictionary = _records.get(id, {})
		if record.is_empty() or not is_instance_valid(record["node"]):
			_remove_presentation(id)
			continue
		var root: Node3D = presentation["root"] as Node3D
		if not is_instance_valid(root) or nearest_inhabitant_distance(root.global_position) > CLEANUP_RADIUS:
			_remove_presentation(id)
			continue
		if bool(presentation["dynamic"]) and Time.get_ticks_msec() - int(presentation["created_msec"]) > int(DYNAMIC_LIFETIME * 1000.0):
			var dynamic_root: Node3D = presentation.get("dynamic_root") as Node3D
			if is_instance_valid(dynamic_root):
				dynamic_root.queue_free()
			presentation["dynamic"] = false

func _ensure_presentation(record: Dictionary, burst: bool) -> void:
	var id: String = record["id"]
	var node: Node3D = record["node"] as Node3D
	if not has_viewer(node.global_position):
		_remove_presentation(id)
		return
	if _presentations.has(id):
		var existing: Dictionary = _presentations[id]
		if is_instance_valid(existing["root"]):
			return
		_remove_presentation(id)
	var governor: Node = get_tree().get_first_node_in_group("world_governor")
	var tier: int = int(governor.get("tier")) if governor != null else 0
	if _presentations.size() >= [10, 8, 6, 4][clampi(tier, 0, 3)]:
		return
	var parent: Node = node.get_parent()
	if parent == null:
		return
	var root := Node3D.new()
	root.name = "BrokenRemnant_%s" % id.validate_filename()
	parent.add_child(root)
	root.global_position = node.global_position
	var dynamic_root := Node3D.new()
	dynamic_root.name = "FractureDebris"
	root.add_child(dynamic_root)
	var recent: bool = float(record["broken_at"]) > 0.0 and Time.get_unix_time_from_system() - float(record["broken_at"]) < 5.0
	_presentations[id] = {"root": root, "dynamic_root": dynamic_root, "dynamic": burst and recent, "created_msec": Time.get_ticks_msec()}
	_spawn_remnant(record, root)
	if burst and recent:
		_spawn_dynamic_fragments(record, dynamic_root, tier)
		_play_break_sound(record)
		VFX.burst(root, root.global_position + Vector3.UP * 0.25, record["color"], 12 if tier == 0 else 7, 3.8, 0.07)

func _remove_presentation(id: String) -> void:
	if not _presentations.has(id):
		return
	var presentation: Dictionary = _presentations[id]
	var root: Node = presentation.get("root")
	if is_instance_valid(root):
		root.queue_free()
	_presentations.erase(id)

func _fragment_material(record: Dictionary) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = record["color"].darkened(0.12)
	material.roughness = 0.3 if record["material"] in ["glass", "crystal", "metal"] else 0.9
	if record["material"] == "glass":
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color.a = 0.78
	if record["material"] == "crystal":
		material.emission_enabled = true
		material.emission = record["color"]
		material.emission_energy_multiplier = 0.22
	return material

func _make_fragment(record: Dictionary, material: StandardMaterial3D, index: int) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var size: Vector3 = record["size"]
	match str(record["shape"]):
		"log":
			var mesh := CylinderMesh.new()
			mesh.top_radius = maxf(0.08, size.x * 0.22)
			mesh.bottom_radius = maxf(0.07, size.x * 0.2)
			mesh.height = maxf(0.18, size.z * 0.32)
			mesh.radial_segments = 6
			mesh_instance.mesh = mesh
			mesh_instance.rotation.z = PI * 0.5
		"crystal":
			var mesh := PrismMesh.new()
			mesh.size = Vector3(maxf(0.08, size.x * 0.25), maxf(0.1, size.y * 0.4), maxf(0.08, size.z * 0.25))
			mesh_instance.mesh = mesh
		"glass", "masonry", "box", "crate":
			var mesh := BoxMesh.new()
			mesh.size = Vector3(maxf(0.06, size.x * 0.25), maxf(0.05, size.y * 0.2), maxf(0.06, size.z * 0.28))
			mesh_instance.mesh = mesh
		_:
			var mesh := SphereMesh.new()
			mesh.radius = maxf(0.07, size.x * 0.2)
			mesh.height = mesh.radius * 1.5
			mesh.radial_segments = 5
			mesh.rings = 3
			mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	mesh_instance.rotation = Vector3(float(index % 3) * 0.31, float(index) * 1.71, float(index % 2) * 0.22)
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mesh_instance

func _spawn_remnant(record: Dictionary, root: Node3D) -> void:
	var material: StandardMaterial3D = _fragment_material(record)
	var count: int = 6 if record["material"] in ["wood", "glass", "masonry"] else 4
	var size: Vector3 = record["size"]
	for index in range(count):
		var fragment: MeshInstance3D = _make_fragment(record, material, index)
		root.add_child(fragment)
		var angle: float = float(index) / float(count) * TAU
		var radius: float = minf(size.x, size.z) * (0.18 + float(index % 2) * 0.12)
		fragment.position = Vector3(cos(angle) * radius, -size.y * 0.5 + 0.09, sin(angle) * radius)
		fragment.scale = Vector3.ONE * (0.72 + float(index % 3) * 0.16)
	if record["shape"] == "log":
		var stump := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = size.x * 0.5
		cylinder.bottom_radius = size.x * 0.54
		cylinder.height = 0.28
		cylinder.radial_segments = 9
		stump.mesh = cylinder
		stump.material_override = material
		root.add_child(stump)
		stump.position.y = -size.y * 0.5 + 0.14

func _spawn_dynamic_fragments(record: Dictionary, root: Node3D, tier: int) -> void:
	var counts: Dictionary = {"wood": 6, "stone": 8, "crystal": 7, "glass": 9, "masonry": 8, "clay": 7, "metal": 4}
	var count: int = int(counts.get(record["material"], 6))
	count = maxi(3, count - tier)
	var material: StandardMaterial3D = _fragment_material(record)
	var size: Vector3 = record["size"]
	var direction: Vector3 = record["last_direction"]
	if direction.length_squared() < 0.01:
		direction = Vector3.UP
	for index in range(count):
		var fragment: MeshInstance3D = _make_fragment(record, material, index)
		var body := RigidBody3D.new()
		body.collision_layer = Constants.LAYER_WORLD
		body.collision_mask = Constants.LAYER_WORLD | Constants.LAYER_PLAYER
		body.continuous_cd = true
		body.mass = maxf(0.05, float(record["mass"]) / float(count) * 0.45)
		body.linear_damp = 0.22
		body.angular_damp = 0.35
		var shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = maxf(0.05, minf(minf(size.x, size.y), size.z) * 0.16)
		shape.shape = sphere
		body.add_child(fragment)
		body.add_child(shape)
		root.add_child(body)
		var angle: float = float(index) / float(count) * TAU
		body.position = Vector3(cos(angle) * size.x * 0.22, -size.y * 0.3 + float(index % 3) * 0.12, sin(angle) * size.z * 0.22)
		var impulse: Vector3 = direction * (1.2 + float(index % 3) * 0.35) + Vector3(cos(angle), 0.8, sin(angle)) * (0.7 + float(index % 2) * 0.4)
		body.apply_central_impulse(impulse)
		body.angular_velocity = Vector3(float(index % 5) - 2.0, float(index % 3) - 1.0, float(index % 7) - 3.0) * 1.4

func _play_break_sound(record: Dictionary) -> void:
	var audio: Node = get_tree().get_first_node_in_group("audio")
	if audio != null and audio.has_method("play_surface_sfx"):
		var surface: String = str(record["material"])
		if surface == "masonry":
			surface = "stone"
		audio.call("play_surface_sfx", surface, -7.0, (record["node"] as Node3D).global_position)

func _exit_tree() -> void:
	for id in _presentations.keys():
		_remove_presentation(id)
	_records.clear()
