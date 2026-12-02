extends Node

const WorldTeardown := preload("res://tools/world_teardown.gd")
const DestructiblePropScript := preload("res://entities/destructible_prop.gd")
const DungeonFloorDressing := preload("res://systems/dungeon_floor_dressing.gd")

class TestInteractionTarget extends Node3D:
	var interact_range: float = 3.2

	func can_interact() -> bool:
		return true

	func get_prompt() -> String:
		return "Test interaction"

var failures := 0
var checks := 0
var main: Node3D
var camera: Camera3D

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("VALIDATION_FAIL " + message)

func _collect_label_text(node: Node, out: Array[String]) -> void:
	if node is Label:
		out.append((node as Label).text)
	for child in node.get_children():
		_collect_label_text(child, out)

func _validate_backend_transport_guard() -> void:
	var old_url: String = CentralBackend.base_url
	var old_token: String = CentralBackend.service_token
	var old_production_mode: bool = CentralBackend.production_mode
	var old_production_client_mode: bool = CentralBackend.production_client_mode

	CentralBackend.base_url = "http://127.0.0.1:8080"
	CentralBackend.service_token = ""
	CentralBackend.production_mode = false
	CentralBackend.production_client_mode = true
	var request_result: Dictionary = await CentralBackend.request_json(HTTPClient.METHOD_POST, "/v1/auth/login")
	check(not bool(request_result.get("ok", true)) and str(request_result.get("error", "")).contains("HTTPS"), "production client rejects plaintext backend requests")
	var refresh_result: Dictionary = await CentralBackend.refresh_session("test-refresh-token")
	check(not bool(refresh_result.get("ok", true)) and str(refresh_result.get("error", "")).contains("HTTPS"), "production client rejects plaintext refresh-token requests")

	CentralBackend.production_client_mode = false
	CentralBackend.production_mode = true
	CentralBackend.base_url = "https://127.0.0.1:8080"
	var missing_token_result: Dictionary = await CentralBackend.request_json(HTTPClient.METHOD_GET, "/v1/internal/metrics")
	check(not bool(missing_token_result.get("ok", true)) and str(missing_token_result.get("error", "")).contains("service token"), "production server rejects backend requests without service credentials")

	CentralBackend.base_url = old_url
	CentralBackend.service_token = old_token
	CentralBackend.production_mode = old_production_mode
	CentralBackend.production_client_mode = old_production_client_mode

func _ready() -> void:
	if not OS.get_user_data_dir().contains("Gameplay Validation"):
		push_error("Run through tools/run_gameplay_tests.py to isolate save files.")
		get_tree().quit(1)
		return
	var terrain_detail := load("res://assets/terrain/terrain_micro_normal.png") as Texture2D
	check(terrain_detail != null and terrain_detail.get_width() == 512 and terrain_detail.get_height() == 512, "original 512x512 terrain micro-normal asset is available")
	var soil_albedo := load("res://assets/terrain/soil_albedo.png") as Texture2D
	var soil_normal := load("res://assets/terrain/soil_normal.png") as Texture2D
	check(soil_albedo != null and soil_albedo.get_width() == 512 and soil_albedo.get_height() == 512, "original 512x512 soil albedo asset is available")
	check(soil_normal != null and soil_normal.get_width() == 512 and soil_normal.get_height() == 512, "original 512x512 soil normal asset is available")
	check(load("res://shaders/terrain.gdshader") is Shader, "terrain shader with soil and micro-normal detail loads")
	check(UIKit.svg_texture("res://assets/items/iron_ore.svg") != null, "original inventory SVG icon loads")
	check(UIKit.svg_texture("res://assets/art_cards/forest_guardian.svg") != null, "original creature art card loads")
	check(UIKit.svg_texture("res://assets/art_cards/elyndor_cottage.svg") != null, "original building art card loads")
	await _validate_backend_transport_guard()
	GameManager.time_scale = 0.0
	WorldLifeSimulation.set_process(false)
	MMORPGWorldState.world_state["dungeon_clears"] = {}
	var maze := DungeonSystem.new()
	var shortest := 9999
	for seed_value in [42, 71, 9876]:
		GameManager.world_seed = seed_value
		for f in range(100):
			maze._generate_maze(f)
			var distances := maze._maze_distances(maze.MAZE_START)
			check(distances.size() == 169, "all cells connected: seed %d floor %d" % [seed_value, f])
			shortest = mini(shortest, int(distances.get(maze.MAZE_GOAL, 0)))
			var boundary_links := 0
			var rect: Rect2i = maze.CHAMBER_RECTS.back()
			for cell in maze._maze_cells:
				if not rect.has_point(cell):
					continue
				for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
					if not rect.has_point(cell + direction) and maze._maze_has_link(cell, cell + direction):
						boundary_links += 1
			check(boundary_links == 1, "boss chamber has one entrance")
			var hall_cells: Array[Vector2i] = [Vector2i(maze.MAZE_CENTER, 7), Vector2i(maze.MAZE_CENTER, 8), Vector2i(maze.MAZE_CENTER, 9), Vector2i(maze.MAZE_CENTER, 10)]
			var hall_linked := true
			for hall_index in range(1, hall_cells.size()):
				hall_linked = hall_linked and maze._maze_has_link(hall_cells[hall_index - 1], hall_cells[hall_index])
			check(hall_linked, "trial and boss arenas share a hallway: seed %d floor %d" % [seed_value, f])
			var boss_hall_entrance := false
			for cell_y in range(rect.position.y, rect.end.y):
				for cell_x in range(rect.position.x, rect.end.x):
					var cell := Vector2i(cell_x, cell_y)
					if cell.x == maze.MAZE_CENTER and cell.y == rect.position.y and maze._maze_has_link(cell, cell + Vector2i.UP):
						boss_hall_entrance = true
			check(boss_hall_entrance, "boss gate sits at the arena hallway entrance: seed %d floor %d" % [seed_value, f])
			var links := maze._maze_links.duplicate()
			maze._generate_maze(f)
			check(links == maze._maze_links, "maze generation deterministic")
			var layout_before: String = maze.layout_signature(f)
			maze._generate_maze(f)
			check(maze.layout_signature(f) == layout_before, "maze and landmark layout deterministic: seed %d floor %d" % [seed_value, f])
	check(shortest > 12, "boss route is longer than the old direct avenue")
	print("MAZE_TEST floors=300 shortest_route_cells=", shortest)
	maze.free()
	GameManager.world_seed = 42
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	await get_tree().create_timer(0.5).timeout
	main.process_mode = Node.PROCESS_MODE_DISABLED
	await _validate_destructible_world(main)
	await _validate_realism_integration(main)
	await _validate_realism_polish(main)
	_validate_waterfall_landmark(main)
	await _validate_slime_colonies(main)
	await _validate_polish_features(main)
	_validate_attack_input_routing(GameManager.player as Player)
	_validate_interaction_targeting(GameManager.player as Player, main)
	_validate_heartlands_journey()
	_validate_equipment_and_quest_spine()
	await _validate_combat_disciplines()
	await _validate_bank_exchange_access()
	_validate_living_economy()
	_validate_living_world()
	await _validate_soil_and_settlements()
	var player: Player = GameManager.player
	var dungeon: DungeonSystem = main.get_node("DungeonSystem")
	for f in range(10):
		var plan: Dictionary = dungeon.vestibule_inscription_plan(f)
		check(int(plan.get("emblems", 0)) == 6 and int(plan.get("labels", 0)) == 3, "vestibule floor %d keeps the bounded six-emblem three-label budget" % (f + 1))
		var clues: Array = plan.get("clue_indices", [])
		check(clues.size() == 2 and int(clues[0]) != int(clues[1]) and not str(plan.get("record", "")).is_empty(), "vestibule floor %d carries two distinct story clues and its authored record" % (f + 1))
	var later_plan: Dictionary = dungeon.vestibule_inscription_plan(10)
	check(int(later_plan.get("emblems", 0)) == 0 and int(later_plan.get("labels", 0)) == 0, "vestibule dressing stays inside floors one through ten")
	dungeon._cleared_floors.clear()
	check(not dungeon.is_boss_defeated(), "missing boss does not unlock floor")
	var room := dungeon._ensure_room(0)
	var vestibule_nodes: Array[Node] = []
	var vestibule_blockers: Array[Node] = []
	var vestibule_labels: Array[Label3D] = []
	for child in room.get_children():
		var child_name: String = str(child.name)
		if child_name.begins_with("VestibuleEmblem_") or child_name.begins_with("VestibuleStoryProp_") or child_name.begins_with("VestibuleStoryPlaque_") or child_name == "VestibuleRecordPlaque":
			vestibule_nodes.append(child)
			for descendant in child.find_children("*", "", true, false):
				if descendant is StaticBody3D or descendant is Area3D:
					vestibule_blockers.append(descendant)
				if descendant is Label3D:
					vestibule_labels.append(descendant)
	check(vestibule_nodes.size() == 11 and vestibule_blockers.is_empty(), "floor one builds six emblems, two story props and three mounted plaques without new collision")
	check(vestibule_labels.size() == 3, "floor one exposes exactly three readable vestibule inscriptions")
	for label in vestibule_labels:
		check(not label.text.is_empty() and label.font_size >= 12 and label.outline_size >= 4, "vestibule inscription stays legible against dungeon masonry")
	# Stage A geometry checks: emblems and clues are multi-part archaeology and
	# every planar inlay lies flat on the paver surface instead of intersecting it.
	var emblem_parts := 0
	var multi_part_props := 0
	for child in room.get_children():
		var child_name: String = str(child.name)
		if child_name.begins_with("VestibuleEmblem_"):
			check(child.get_child_count() >= 2, "vestibule emblem %s is built from layered geometry" % child_name)
			emblem_parts += child.get_child_count()
		elif child_name.begins_with("VestibuleStoryProp_"):
			if child.get_child_count() >= 3:
				multi_part_props += 1
	check(emblem_parts >= 13, "six vestibule emblems carry at least two physical parts each")
	check(multi_part_props == 2, "both floor-one story clues are multi-part props rather than primitive stand-ins")
	var forum_emblem := room.get_node_or_null("VestibuleEmblem_4") as Node3D
	check(forum_emblem != null and is_zero_approx(forum_emblem.rotation.x) and is_zero_approx(forum_emblem.rotation.z), "forum emblem lies planar on the paving")
	var forum_outer: MeshInstance3D = null
	if forum_emblem:
		forum_outer = forum_emblem.get_node_or_null("EmblemForumOuter") as MeshInstance3D
	check(forum_outer != null and forum_outer.mesh is ArrayMesh, "forum ring uses a flat inlay mesh instead of a buried torus")
	var record_label := room.find_child("VestibuleRecordLabel", true, false) as Label3D
	check(record_label != null and record_label.text.begins_with("ARCHIVE RECORD:"), "civic record reads as an archive inscription")
	var mounted_labels: int = 0
	var entrance_facing_labels: int = 0
	var wrapped_labels: int = 0
	var front_facing_labels: int = 0
	for label in vestibule_labels:
		if label.billboard == BaseMaterial3D.BILLBOARD_DISABLED and label.get_parent() is Node3D and str(label.get_parent().name).begins_with("Vestibule"):
			mounted_labels += 1
			if is_zero_approx((label.get_parent() as Node3D).rotation.y):
				entrance_facing_labels += 1
		if is_zero_approx(label.rotation.y) and label.position.z > 0.085:
			front_facing_labels += 1
		if "\n" in label.text:
			wrapped_labels += 1
	check(mounted_labels == 3, "all vestibule inscriptions are fixed to physical plaques instead of floating billboards")
	check(entrance_facing_labels == 3, "mounted inscriptions face the chamber entrances instead of appearing edge-on")
	check(front_facing_labels == 3, "plaque lettering sits proud of the stone face with its readable front toward the entrance")
	check(wrapped_labels == 3, "mounted clue and record text wraps inside its stone frame")
	var clue_label_names: Array = dungeon.vestibule_inscription_plan(0)["clue_indices"]
	var clue_label := room.find_child("VestibuleStoryLabel_%d" % int(clue_label_names[0]), true, false) as Label3D
	check(clue_label != null and clue_label.font_size >= 16 and clue_label.pixel_size >= 0.007, "story labels stay legible from across a chamber")
	var inlay_mesh: ArrayMesh = DungeonFloorDressing.flat_ring_mesh(1.0, 1.4, 12)
	var inlay_arrays: Array = inlay_mesh.surface_get_arrays(0)
	var inlay_verts: PackedVector3Array = inlay_arrays[Mesh.ARRAY_VERTEX]
	var inlay_indices: PackedInt32Array = inlay_arrays[Mesh.ARRAY_INDEX]
	var downward_tris: int = 0
	for tri in range(0, inlay_indices.size(), 3):
		var va: Vector3 = inlay_verts[inlay_indices[tri]]
		var vb: Vector3 = inlay_verts[inlay_indices[tri + 1]]
		var vc: Vector3 = inlay_verts[inlay_indices[tri + 2]]
		# Clockwise from above gives a -Y right-hand normal, which is the
		# front face Godot renders for an inlay viewed from the floor.
		if (vb - va).cross(vc - va).y < 0.0:
			downward_tris += 1
	check(downward_tris == int(inlay_indices.size() / 3), "flat inlay rings wind clockwise from above, so every quad renders instead of half-quad teeth")
	var medallion_clearance_ok: bool = true
	for child in room.get_children():
		if str(child.name).begins_with("FloorMedallionRing") or str(child.name).begins_with("FloorMedallionInnerRing"):
			if child is MeshInstance3D and (child as MeshInstance3D).position.y < 0.42:
				medallion_clearance_ok = false
	check(medallion_clearance_ok, "planar medallion inlays sit clear of the paving disc instead of z-fighting it")
	# Tonal pass: civic seals are inlay, fire is warm, and nothing floats. These
	# lock the designer-reviewed values so a later tweak cannot reintroduce the
	# neon-teal look the captures exposed.
	var accent_mat := DungeonFloorDressing.vestibule_surface_material("restrained_accent") as StandardMaterial3D
	check(accent_mat != null and accent_mat.emission_energy_multiplier <= 0.12 and accent_mat.albedo_color.g <= 0.34 and accent_mat.roughness >= 0.55, "restrained_accent reads as inlaid patina instead of a light source")
	check(DungeonFloorDressing.vestibule_surface_material_count() <= 8, "vestibule tonal pass stays inside the closed eight-material set")
	var ward_ring := room.find_child("SafeWardRing", true, false) as MeshInstance3D
	var ward_thin := false
	if ward_ring != null and ward_ring.mesh is TorusMesh:
		var ward_torus := ward_ring.mesh as TorusMesh
		ward_thin = ward_torus.outer_radius - ward_torus.inner_radius <= 0.10
	check(ward_thin, "safe-ward edge is a thin inlaid line, not a glowing racetrack tube")
	var grime_count := 0
	for child in room.get_children():
		if str(child.name).begins_with("VestibuleEmblem_") and child.find_child("EmblemGroundGrime", false, false) != null:
			grime_count += 1
	check(grime_count == 6, "every vestibule emblem carries its own contact grime")
	var tent_grime := 0
	for tent in room.find_children("CampTent_*", "", true, false):
		if tent.find_child("CampTentGroundGrime", false, false) != null:
			tent_grime += 1
	check(tent_grime == 2, "expedition tents sit in contact grime instead of floating")
	var crown := room.find_child("EmblemSanctumCrown", true, false) as Node3D
	check(crown != null and crown.get_child_count() >= 4, "sanctum crown is rebuilt from broken prongs instead of a single crystal")
	# Authored-room density: each furnishing has a distinct silhouette and a
	# bounded count, and none may add collision or another always-on light.
	var furnishing_patterns: Array[String] = ["VestibuleMarketStall_*", "VestibuleCampBed_*", "VestibuleArchiveShelf_*", "VestibuleTempleBench_*"]
	var furnishing_budgets: Array[int] = [2, 2, 2, 8]
	var furniture_lights: int = 0
	var furniture_blockers: int = 0
	for pattern_i in range(furnishing_patterns.size()):
		var furnishings: Array[Node] = room.find_children(furnishing_patterns[pattern_i], "", true, false)
		check(furnishings.size() == furnishing_budgets[pattern_i], "authored chamber furniture keeps its bounded %s budget" % furnishing_patterns[pattern_i])
		for furnishing in furnishings:
			for descendant in furnishing.find_children("*", "", true, false):
				if descendant is OmniLight3D or descendant is SpotLight3D:
					furniture_lights += 1
				if descendant is StaticBody3D or descendant is Area3D or descendant is CollisionShape3D:
					furniture_blockers += 1
	check(furniture_lights == 0, "authored chamber furniture adds no always-on lights")
	check(furniture_blockers == 0, "authored chamber furniture leaves existing walking routes unobstructed")
	var open_cell_dressing: int = 0
	var half_grid: float = float(dungeon.MAZE_GRID - 1) * 0.5
	for child in room.get_children():
		var organic_name := str(child.name)
		if not (organic_name.begins_with("StillPool") or organic_name.begins_with("MossPad") or organic_name.begins_with("MossyBoulder") or organic_name.begins_with("SporeGlow") or organic_name.begins_with("PoolRimStone")):
			continue
		var local_pos: Vector3 = (child as Node3D).position
		var occupied := Vector2i(roundi(local_pos.x / dungeon.MAZE_CELL + half_grid), roundi(local_pos.z / dungeon.MAZE_CELL + half_grid))
		if dungeon._cell_is_open(occupied):
			open_cell_dressing += 1
	check(open_cell_dressing == 0, "organic corridor dressing stays out of vestibule chambers and their authored medallions")
	var spawn_rng_a := RandomNumberGenerator.new()
	var spawn_rng_b := RandomNumberGenerator.new()
	spawn_rng_a.seed = 90210
	spawn_rng_b.seed = 90210
	var spawn_a: Node = dungeon._spawn_in_room(room, 0, "dungeon_rat", false, "Determinism Probe A", 1.0, 1.0, Color.WHITE, 1.0, Vector2i(-1, -1), spawn_rng_a)
	var spawn_b: Node = dungeon._spawn_in_room(room, 0, "dungeon_rat", false, "Determinism Probe B", 1.0, 1.0, Color.WHITE, 1.0, Vector2i(-1, -1), spawn_rng_b)
	check(spawn_a.position.is_equal_approx(spawn_b.position), "same-seed dungeon spawn cell and jitter are reproducible")
	check(int(spawn_a.get_meta("dungeon_spawn_serial", 0)) == 1 and int(spawn_b.get_meta("dungeon_spawn_serial", 0)) == 2, "dungeon spawn serials identify each population member")
	spawn_a.free()
	spawn_b.free()
	dungeon._spawn_serials[0] = 0
	var quality_light_count: int = 0
	var low_shadow_count: int = 0
	for light_node in get_tree().get_nodes_in_group("dungeon_quality_light"):
		if light_node is OmniLight3D:
			quality_light_count += 1
			if int(main.get_node("DayNightCycle").get("quality")) == 0 and light_node.shadow_enabled:
				low_shadow_count += 1
	check(quality_light_count > 0 and low_shadow_count == 0, "dungeon quality lights remain active without Low-tier cinematic shadows")
	var forum_local: Vector3 = dungeon._central_hall_center()
	var boss_local: Vector3 = dungeon._boss_arena_center()
	var center_arch_parts: Array[String] = []
	var warden_gate_at_hall: bool = false
	var gate_candidates: Array[String] = []
	for child in room.get_children():
		var node_name := str(child.name)
		# Only true gate masonry counts; archive furniture (ArchiveShelfLip etc.)
		# also begins with "Arch" but is not an archway.
		if child is MeshInstance3D and node_name.begins_with("Arch") and not node_name.begins_with("Archive") and child.position.distance_to(forum_local) < 7.0:
			center_arch_parts.append(node_name)
		if child is MeshInstance3D and "ArchLintel" in node_name:
			gate_candidates.append("%s:%s" % [node_name, child.position])
		if child is Label3D and child.text == "WARDEN GATE":
			warden_gate_at_hall = absf(child.position.x) < 0.1 and absf(child.position.z - (boss_local.z - dungeon.MAZE_CELL * 1.5 - 0.84)) < 0.1
	check(center_arch_parts.is_empty(), "trial arena center is clear of gates and archways; found=%s" % [center_arch_parts])
	check(room.find_child("ArenaHallway", true, false) != null, "trial and boss arenas are joined by a built hallway")
	check(warden_gate_at_hall, "warden gate stands at the hallway entrance instead of inside the arena; lintels=%s" % [gate_candidates])
	await get_tree().process_frame
	var hall_ray := PhysicsRayQueryParameters3D.create(room.global_position + forum_local + Vector3.UP, room.global_position + boss_local + Vector3.UP, Constants.LAYER_WORLD)
	hall_ray.collide_with_areas = false
	var hall_ray_hit: Dictionary = room.get_world_3d().direct_space_state.intersect_ray(hall_ray)
	check(hall_ray_hit.is_empty(), "trial and boss arenas have an unobstructed hallway route")
	var safe_zone: Node = room.find_child("SafeZone", true, false)
	check(safe_zone != null, "every floor builds a marked safe zone")
	var teleport_gate: Node = room.find_child("TeleportGate", true, false)
	check(teleport_gate != null, "safe zone holds a teleport gate")
	if teleport_gate != null:
		check(str(teleport_gate.get_prompt()).contains("sealed"), "teleport gate stays sealed before the guardian falls")
		check(teleport_gate.get("interact_range") != null and float(teleport_gate.get("interact_range")) >= 3.6, "teleport gate prompt reaches the arch")
		check(is_equal_approx(player.interaction_range_for(teleport_gate), float(teleport_gate.get("interact_range"))), "interaction reach honours a script-declared range")
	var reach_probe := Area3D.new()
	reach_probe.set_meta("interact_range", 4.4)
	check(is_equal_approx(player.interaction_range_for(reach_probe), 4.4), "interaction reach honours a metadata-declared range")
	reach_probe.free()
	dungeon.inside = true
	dungeon.add_to_group("dungeon_active")
	dungeon._show_floor(0)
	dungeon._apply_dungeon_environment(0)
	player.global_position = room.global_position + dungeon._maze_cell_position(dungeon.MAZE_START) + Vector3.UP * 0.4
	var safe_center: Vector3 = room.global_position + dungeon._maze_cell_position(dungeon.MAZE_START)
	var sanctuary_notices: Array = []
	var notice_sink := func(text: String, _kind: String) -> void:
		sanctuary_notices.append(text)
	EventBus.toast.connect(notice_sink)
	dungeon._sanctuary_noticed.clear()
	dungeon._tick_safe_zone(0.016)
	check(sanctuary_notices.size() == 1 and str(sanctuary_notices[0]).contains("Sanctuary"), "entering the ward announces the sanctuary once")
	dungeon._tick_safe_zone(0.016)
	check(sanctuary_notices.size() == 1, "sanctuary announcement does not repeat")
	EventBus.toast.disconnect(notice_sink)
	player.health.current_health = player.health.max_health
	player.take_damage(10.0, null, true)
	check(is_equal_approx(player.health.current_health, player.health.max_health), "safe zone ward turns aside incoming damage")
	player.can_attack = true
	player._sanctuary_warn_cd = 0.0
	player._try_attack()
	check(player.can_attack, "sanctuary forbids attacks from inside the ward")
	var energy_before: float = player.spiritual_energy
	player.spiritual_energy = 100.0
	player._spell_cooldown = 0.0
	player._cast_elemental_spell()
	check(is_equal_approx(player.spiritual_energy, 100.0), "sanctuary forbids spellcasting from inside the ward")
	player.spiritual_energy = energy_before
	player.health.current_health = player.health.max_health * 0.5
	dungeon._tick_safe_zone(1.0)
	check(player.health.current_health > player.health.max_health * 0.5, "resting inside the ward mends wounds")
	player.health.current_health = player.health.max_health
	player.global_position = safe_center + Vector3(0, 0.4, 20.0)
	player._invuln = 0.0
	player.take_damage(10.0, null, true)
	check(player.health.current_health < player.health.max_health, "damage still lands outside the ward")
	player.health.current_health = player.health.max_health
	player.health.health_changed.emit(player.health.current_health, player.health.max_health)
	player.global_position = safe_center + Vector3(0, 0.4, 0)
	dungeon._explored_cells.clear()
	dungeon._reveal_player_cell()
	check(dungeon.get_explored_cells().size() == 1, "map reveals only visited cells")
	check(not dungeon.has_discovery(0, "boss_chamber"), "boss chamber initially hidden")
	dungeon._spawn_floor_content(0)
	var zone_intruders := 0
	var intruder_notes: Array[String] = []
	for child in room.get_children():
		if child is Monster and child.global_position.distance_to(safe_center) < DungeonSystem.SAFE_ZONE_RADIUS:
			zone_intruders += 1
			intruder_notes.append("%s dist=%.1f queued=%s pos=%s" % [child.name, child.global_position.distance_to(safe_center), child.is_queued_for_deletion(), str(child.global_position)])
	if zone_intruders > 0:
		print("VALIDATION_NOTE safe-zone intruders: ", intruder_notes)
	check(zone_intruders == 0, "no creature spawns inside the safe zone")
	var broken_interactables := 0
	for node in get_tree().get_nodes_in_group("interactable"):
		if not (node.has_method("can_interact") and node.has_method("get_prompt") and node.has_method("interact")):
			broken_interactables += 1
	check(broken_interactables == 0, "every interactable implements the interaction contract")
	# A living floor: fauna follows each cell's dressing and idles off-floor.
	var critter_count := 0
	var bat_count := 0
	var sample_critter: Node3D = null
	for node in get_tree().get_nodes_in_group("dungeon_critter"):
		if node is Node3D:
			critter_count += 1
			if sample_critter == null:
				sample_critter = node
		if str(node.get("kind")) == "bat":
			bat_count += 1
	check(critter_count >= 10, "floor one has ambient fauna")
	check(bat_count >= 3, "bats circle the tall halls")
	if sample_critter != null:
		dungeon.inside = false
		sample_critter.call("_process", 0.0)
		check(not sample_critter.visible, "ambient fauna idles when the floor is not explored")
		dungeon.inside = true
		sample_critter.call("_process", 0.0)
		check(sample_critter.visible, "ambient fauna wakes on the explored floor")
	var quartermaster: Node = room.find_child("CampQuartermaster", true, false)
	var camp_scout: Node = room.find_child("CampScout", true, false)
	check(quartermaster != null and camp_scout != null, "wayfarer camp has living inhabitants")
	check(quartermaster is NPC and camp_scout is NPC, "campfolk run on the world NPC actor")
	if quartermaster != null:
		check(str(quartermaster.get_prompt()).contains("Quartermaster"), "quartermaster greets travelers")
		check(not quartermaster.schedule.is_empty() and quartermaster.has_meta("camp_barks"), "campfolk keep a lived-in schedule and barks")
		player.health.take_damage(30.0, null)
		quartermaster.call("rest_by_campfire")
		check(player.health.current_health >= player.health.max_health - 0.5, "campfire rest restores the party")
		# A real choice closes the box before the handler runs; this direct call
		# leaves the farewell open, which would hold the UI stack for later tests.
		var camp_dialogue: Node = get_tree().get_first_node_in_group("dialogue_box")
		check(camp_dialogue != null and bool(camp_dialogue.get("is_active")), "campfire rest speaks a farewell")
		if camp_dialogue != null:
			camp_dialogue.call("_close")
	check(str(dungeon._floor_palette(0).get("name", "")) == "The Sunken Vestibule", "floors one through ten adopt the sunken vestibule identity")
	var causeway: Node3D = room.find_child("BrokenCauseway", true, false) as Node3D
	check(causeway != null, "the vestibule builds its broken-causeway signature room")
	check(causeway != null and str(causeway.get_meta("water_rule", "")) == "wading", "the signature room declares the water-crossing rule")
	if causeway != null:
		var deck: Node3D = causeway.find_child("CausewayDeck", true, false) as Node3D
		var slab_count: int = 0
		if deck != null:
			for child in deck.get_children():
				if str(child.name).begins_with("CausewaySlab"):
					slab_count += 1
		check(slab_count >= 6, "the broken causeway keeps a usable stone route")
		var water_surface_count: int = 0
		for child in causeway.get_children():
			if child is MeshInstance3D and str(child.name).begins_with("BlackWater"):
				water_surface_count += 1
		check(water_surface_count >= 4, "black water floods both banks and the broken spans")
		var water_zone: Area3D = null
		var water_zone_count: int = 0
		for node in get_tree().get_nodes_in_group("dungeon_water"):
			if causeway.is_ancestor_of(node):
				water_zone_count += 1
				if water_zone == null:
					water_zone = node as Area3D
		check(water_zone_count >= 4, "wading zones cover both banks and the causeway gaps")
		if water_zone != null:
			player.global_position = causeway.global_position + Vector3(0, 0.4, 0)
			player.health.current_health = player.health.max_health
			player.guarding = false
			player._invuln = 0.0
			water_zone.call("_on_body_entered", player)
			check(is_equal_approx(float(player.get("dungeon_water_factor")), float(water_zone.get("slow_factor"))), "black water slows the delver")
			player._invuln = 0.0
			water_zone.call("_apply_chill")
			check(player.health.current_health < player.health.max_health, "black water chills the delver off the stones")
			water_zone.call("_on_body_exited", player)
			check(is_equal_approx(float(player.get("dungeon_water_factor")), 1.0), "leaving the water restores footing")
			player.health.current_health = player.health.max_health
			player.global_position = safe_center + Vector3(0, 0.4, 0)
	var floor_slots: Array = dungeon._farming_slots[0]
	check(floor_slots.size() >= 70, "floor one fields a full living population")
	var occupied_cells := {}
	for floor_slot: Dictionary in floor_slots:
		occupied_cells[floor_slot.cell] = true
	check(occupied_cells.size() >= 40, "dungeon monsters cover the maze instead of a few pockets")
	var routed_patrols := 0
	for child in room.get_children():
		if child is Monster and child.has_meta("faction_patrol_route"):
			routed_patrols += 1
	check(routed_patrols >= 2, "corridor patrol squads walk routed cells")
	var slot: Dictionary = dungeon._farming_slots[0][0]
	var monster: Monster = slot.node
	monster.health.take_damage(monster.health.current_health + 1.0, player)
	check(slot.node == null and float(slot.ready_at) > Time.get_ticks_msec() / 1000.0, "killed pack member gets respawn cooldown")
	slot.ready_at = 0.0
	player.global_position = room.global_position + dungeon._maze_cell_position(slot.cell)
	dungeon._tick_farming()
	check(slot.node == null, "no monster respawn beside a player")
	player.global_position = room.global_position + dungeon._maze_cell_position(dungeon.MAZE_START)
	dungeon._tick_farming()
	check(is_instance_valid(slot.node), "unoccupied farming spawn replenishes")
	await get_tree().physics_frame
	for cell in dungeon._maze_cells:
		for direction in [Vector2i.RIGHT, Vector2i.DOWN]:
			var next: Vector2i = cell + direction
			if not dungeon._maze_has_link(cell, next):
				continue
			var midpoint := room.global_position + (dungeon._maze_cell_position(cell) + dungeon._maze_cell_position(next)) * 0.5 + Vector3.UP * 1.3
			var axis := Vector3(direction.x, 0, direction.y)
			check(clear_ray(midpoint - axis * 1.0, midpoint + axis * 1.0), "generated open edge has no wall")
	# --- Normal (ranked) dungeons -----------------------------------------
	# The System's world-map dungeons are ranked delves with a clear condition,
	# a warden and progression rewards. The 100-floor Depths stay separate.
	var catalogue: Array[Dictionary] = RankedDungeon.catalogue(int(GameManager.world_seed))
	check(catalogue.size() == RankedDungeon.SITES.size() and catalogue.size() >= 8, "world map hosts the ranked normal dungeons")
	var unique_ids: Dictionary = {}
	var ranks_seen: Dictionary = {}
	var catalogue_ok := true
	for spec in catalogue:
		unique_ids[str(spec.get("id", ""))] = true
		ranks_seen[str(spec.get("rank", ""))] = true
		catalogue_ok = catalogue_ok and (spec.get("chambers", []) as Array).size() == 5
		catalogue_ok = catalogue_ok and not (spec.get("boss", {}) as Dictionary).is_empty()
		catalogue_ok = catalogue_ok and str(spec.get("system_text", "")).contains("CLEAR CONDITION")
		catalogue_ok = catalogue_ok and (spec.get("monsters", []) as Array).size() >= 2
	check(catalogue_ok, "every ranked dungeon declares five chambers, a warden, a roster and a clear condition")
	check(unique_ids.size() == catalogue.size(), "ranked dungeon ids are unique")
	check(ranks_seen.size() >= 4, "ranked dungeons span several System ranks")
	check(str(catalogue[0].get("rank", "")) == "F" and str(catalogue[catalogue.size() - 1].get("rank", "")) == "A", "rank rises from the heartland to the far dungeons")
	var depth_system := main.get_node_or_null("DungeonSystem")
	check(depth_system != null and int(depth_system.get("FLOORS")) == 100, "the 100-floor Depths remain untouched by normal dungeon spawning")

	var ranked_spec: Dictionary = catalogue[0].duplicate(true)
	var cave := SideDungeon.build_ranked_complex(main, Vector3(1400, -600, 1400), ranked_spec, 4242)
	await get_tree().physics_frame
	var cave_origin: Vector3 = cave.root.global_position
	check(cave.get("hall") != null and cave.get("second_hall") != null and cave.get("vault") != null and cave.get("boss_room") != null, "ranked dungeon builds threshold, combat halls, reliquary and arena")
	check(cave.get("boss") != null and bool(cave.boss.get_meta("dungeon_warden", false)), "ranked dungeon posts a warden tagged for the clear condition")
	check(str(cave.get("cache", {}).get("requires_clear", "")) == str(ranked_spec.get("id", "")), "the end cache stays sealed until the warden falls")
	check((cave.get("guardians", []) as Array).size() >= 3, "ranked dungeon fields guards across the combat chambers")
	check(clear_ray(cave_origin + Vector3(9, 1.3, 0), cave_origin + Vector3(21, 1.3, 0)), "ranked threshold passage traversable")
	check(clear_ray(cave_origin + Vector3(43, 1.3, 0), cave_origin + Vector3(53, 1.3, 0)), "ranked first combat passage traversable")
	check(clear_ray(cave_origin + Vector3(75, 1.3, 0), cave_origin + Vector3(85, 1.3, 0)), "ranked reliquary passage traversable")
	check(clear_ray(cave_origin + Vector3(107, 1.3, 0), cave_origin + Vector3(117, 1.3, 0)), "ranked arena passage traversable")
	# Decoration must stay bounded: these complexes are built at boot, so an
	# unbounded theme pass would quietly inflate startup cost.
	check(cave.root.find_children("*", "", true, false).size() < 1600, "a ranked dungeon stays within its dressing budget")

	# Warden death wiring: the live world must credit the clear from the death
	# event alone, unseal its marker, and never pay twice for the same delve.
	var exploration := main.get_node_or_null("EnvironmentalExploration")
	var live_dungeons: Array = exploration.get("_dungeons") if exploration else []
	check(not live_dungeons.is_empty(), "the live world registers ranked dungeon records")
	if not live_dungeons.is_empty():
		var live_dungeon: Dictionary = live_dungeons[0]
		var live_id: String = str(live_dungeon.get("id", ""))
		var live_marker := live_dungeon.get("map_marker") as Node3D
		var warden_stub := Node3D.new()
		warden_stub.set_meta("dungeon_warden", true)
		warden_stub.set_meta("ranked_dungeon_id", live_id)
		EventBus.entity_died.emit(warden_stub)
		await get_tree().process_frame
		check(bool(live_dungeon.get("cleared", false)), "a warden's death completes its ranked dungeon")
		check(live_marker != null and bool(live_marker.get_meta("dungeon_cleared", false)), "a cleared delve is marked conquered on the world atlas")
		check(RankedDungeon.clear_count(live_id) == 1, "the live clear is written into the permanent record")
		EventBus.entity_died.emit(warden_stub)
		await get_tree().process_frame
		check(RankedDungeon.clear_count(live_id) == 1, "a repeated death event never re-pays a conquered delve")
		warden_stub.free()
		(RankedDungeon.clears() as Dictionary).erase(live_id)

	var reward_skills := SkillSystem.new()
	add_child(reward_skills)
	var reward_spec: Dictionary = catalogue[catalogue.size() - 3].duplicate(true)
	reward_spec["id"] = "validation_clear_probe"
	var dungeon_insight_before: int = reward_skills.combat_insight
	var clear_report: Dictionary = RankedDungeon.grant_clear(reward_spec, reward_skills)
	check(bool(clear_report.get("first", false)), "first warden kill counts as the System's clear")
	check(reward_skills.combat_insight >= dungeon_insight_before + int(reward_spec.get("insight", 1)), "a first clear grants combat insight")
	check(reward_skills.sealed_technique_count() >= 1, "higher-rank clears seal a rare pattern for later decoding")
	check(RankedDungeon.is_cleared("validation_clear_probe") and RankedDungeon.clear_count("validation_clear_probe") == 1, "a cleared dungeon is recorded once")
	var repeat_report: Dictionary = RankedDungeon.grant_clear(reward_spec, reward_skills)
	check(not bool(repeat_report.get("first", true)) and RankedDungeon.clear_count("validation_clear_probe") == 1, "a conquered dungeon never pays out twice")
	(RankedDungeon.clears() as Dictionary).erase("validation_clear_probe")
	reward_skills.queue_free()
	camera = Camera3D.new()
	camera.fov = 72
	main.add_child(camera)
	camera.global_position = room.global_position + Vector3(0, 3.2, -92)
	camera.look_at(room.global_position + Vector3(0, 2.4, -70))
	camera.current = true
	dungeon._toggle_dungeon_map()
	await capture("01_unexplored_map")
	dungeon._toggle_dungeon_map()
	# The survey map sits above the death overlay; death must dismiss it.
	dungeon._toggle_dungeon_map()
	EventBus.player_died.emit("combat")
	check((dungeon._dungeon_map_layer == null or not is_instance_valid(dungeon._dungeon_map_layer)) and GameManager.can_open_ui(), "death closes the dungeon survey map")
	await capture("02_maze_entrance")
	if causeway != null:
		var causeway_player_was_visible: bool = player.visible
		var causeway_player_process: ProcessMode = player.process_mode
		var causeway_focus_target: Node = player.focus_target
		var causeway_focus_prompt: String = player._focus_prompt
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.focus_target = null
		player._focus_prompt = ""
		EventBus.interaction_cleared.emit()
		camera.global_position = causeway.global_position + Vector3(0.0, 3.6, 6.7)
		camera.look_at(causeway.global_position + Vector3(0.0, 0.6, -1.5))
		await capture("03a_broken_causeway")
		player.visible = causeway_player_was_visible
		player.process_mode = causeway_player_process
		player.focus_target = causeway_focus_target if is_instance_valid(causeway_focus_target) else null
		player._focus_prompt = causeway_focus_prompt if is_instance_valid(causeway_focus_target) else ""
	# The wayfarer camp and a dead-end landmark are the soul of exploration;
	# frame each so the authored props are verifiable, not just present.
	var start_local: Vector3 = dungeon._maze_cell_position(dungeon.MAZE_START)
	camera.global_position = room.global_position + start_local + Vector3(5.4, 3.9, -5.2)
	camera.look_at(room.global_position + start_local + Vector3(-0.8, 1.2, 4.6))
	await capture("02b_wayfarer_camp")
	camera.global_position = room.global_position + start_local + Vector3(0.6, 1.8, 5.9)
	camera.look_at(room.global_position + start_local + Vector3(-5.7, 1.2, 3.4))
	await capture("02d_camp_quartermaster")
	camera.global_position = room.global_position + start_local + Vector3(0.0, 1.9, -3.4)
	camera.look_at(room.global_position + start_local + Vector3(0.4, 4.9, 1.8))
	await capture("02e_camp_bats")
	var landmark_cell := Vector2i(-1, -1)
	var landmark_kind := ""
	for entry_value in dungeon.get_floor_landmarks(0):
		var entry: Dictionary = entry_value
		if str(entry["kind"]) == "camp" or str(entry["kind"]) == "trial":
			continue
		landmark_cell = entry["cell"]
		landmark_kind = str(entry["kind"])
		break
	check(landmark_cell != Vector2i(-1, -1), "floor one plans an explorable landmark")
	if landmark_cell != Vector2i(-1, -1):
		var linked := landmark_cell
		for link_dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			if dungeon._maze_has_link(landmark_cell, landmark_cell + link_dir):
				linked = landmark_cell + link_dir
				break
		var landmark_local: Vector3 = dungeon._maze_cell_position(landmark_cell)
		var approach: Vector3 = (dungeon._maze_cell_position(linked) - landmark_local).normalized()
		camera.global_position = room.global_position + landmark_local + approach * 4.6 + Vector3(0.0, 2.5, 0.0)
		camera.look_at(room.global_position + landmark_local + Vector3(0.0, 3.1, 0.0))
		await capture("02c_%s_waypoint" % landmark_kind)
	player.global_position = room.global_position + dungeon._boss_arena_center()
	dungeon._reveal_player_cell()
	check(dungeon.has_discovery(0, "boss_chamber"), "entering sanctum discovers boss chamber")
	camera.global_position = room.global_position + Vector3(-14, 4.4, 64)
	camera.look_at(room.global_position + Vector3(0, 3.0, 83))
	await capture("03_raid_sanctum")
	var forum_center: Vector3 = room.global_position + dungeon._central_hall_center()
	camera.global_position = forum_center + Vector3(-8.5, 5.2, 9.5)
	camera.look_at(forum_center + Vector3(0.0, 0.8, 0.0))
	await capture("03e_trial_ring")
	var hallway_center: Vector3 = room.global_position + Vector3(0.0, 0.0, (forum_local.z + boss_local.z) * 0.5)
	camera.global_position = hallway_center + Vector3(-4.8, 3.0, -10.0)
	camera.look_at(hallway_center + Vector3(0.0, 1.5, 5.0))
	await capture("03g_arena_hallway")
	# Corridor theme captures: each maze cell carries a stable dressing theme,
	# so sample one of each variant to prove the corridors do not repeat.
	var corridor_shots := {1: "03b_mossy_corridor", 2: "03c_flooded_corridor", 3: "03d_fungal_corridor"}
	for theme_key in corridor_shots:
		var found := false
		for cell in dungeon._maze_cells:
			if found or dungeon._cell_theme(cell, 0) != theme_key:
				continue
			for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
				if not dungeon._maze_has_link(cell, cell + dir):
					continue
				var axis := Vector3(dir.x, 0, dir.y)
				var cell_pos: Vector3 = room.global_position + dungeon._maze_cell_position(cell)
				camera.global_position = cell_pos - axis * 4.0 + Vector3(0, 2.4, 0)
				camera.look_at(cell_pos + axis * 5.0 + Vector3(0, 1.8, 0))
				found = true
				break
		check(found, "floor one contains a corridor with theme %d" % theme_key)
		if found:
			await capture(corridor_shots[theme_key])
	# Party content: a group opts into the forum trial, clears three waves and is paid.
	player.global_position = room.global_position + dungeon._central_hall_center()
	var trial_ring: Node = room.find_child("FloorTrialRing", true, false)
	check(trial_ring != null, "forum hosts a party trial ring")
	if trial_ring != null:
		var gold_before_trial: int = PlayerData.gold
		trial_ring.interact(player)
		check(dungeon._active_trials.has(0), "party trial starts on opt-in")
		check(str(trial_ring.get_prompt()).contains("wave 1 of 3"), "trial prompt reports the active wave")
		for wave_index in range(1, 4):
			var expected_count: int = mini(wave_index + 1, 8) + (1 if wave_index == 3 else 0)
			var wave_nodes: Array = trial_ring.get("_wave_nodes")
			check(wave_nodes.size() == expected_count, "trial wave %d spawns %d vowbound" % [wave_index, expected_count])
			for wave_node in wave_nodes.duplicate():
				if is_instance_valid(wave_node) and wave_node.get("health") != null:
					wave_node.get("health").take_damage(100000.0, player)
			if wave_index < 3:
				await get_tree().create_timer(4.5).timeout
				player.health.heal(1000.0)
		await get_tree().process_frame
		check(dungeon.has_discovery(0, "trial"), "clearing the trial records the conquest")
		check(not dungeon._active_trials.has(0), "cleared trial releases the ring")
		check(PlayerData.gold >= gold_before_trial + 45, "trial clear pays the party")
		camera.global_position = forum_center + Vector3(-8.5, 5.2, 9.5)
		camera.look_at(forum_center + Vector3(0.0, 0.8, 0.0))
		await capture("03f_trial_conquered")
	var boss: Monster = dungeon._floor_boss
	check(str(boss.get_meta("boss_identity", "")) == "Hearthroot Warden", "floor one boss has a distinct identity")
	check(str(boss.get_meta("boss_reward", "")) == "Hearthroot Survey Seal", "floor one boss reward grants a new route capability")
	boss.health.take_damage(boss.health.current_health + 1.0, player)
	check(dungeon.is_boss_defeated(), "boss death unlocks floor")
	check(bool(PlayerData.stats.get("hearthroot_survey_seal", false)), "floor one victory persists the hidden-route capability")
	check(MMORPGWorldState.get_world_value("dungeon_clears", "0", {}).has("cleared_at"), "floor clear persisted in world state")
	var gold_after_clear := PlayerData.gold
	dungeon._on_floor_boss_died(player, 0)
	check(PlayerData.gold == gold_after_clear, "duplicate death does not repeat rewards")
	if teleport_gate != null:
		check(str(teleport_gate.get_prompt()).contains("leave or descend"), "cleared teleport gate offers leave or descend")
	var stack_clean := UIStack.depth() == 0
	check(stack_clean, "teleport gate test starts with no modal open")
	dungeon.open_teleport_panel()
	await get_tree().process_frame
	check(UIStack.is_open("dungeon_teleport"), "teleport gate opens the leave-or-descend choice")
	var teleport_panel: Node = dungeon._teleport_panel
	check(teleport_panel != null and teleport_panel.find_child("DescendButton", true, false) != null, "teleport panel offers the descent")
	check(teleport_panel != null and teleport_panel.find_child("LeaveButton", true, false) != null, "teleport panel offers the return trip")
	check(teleport_panel != null and teleport_panel.find_child("StayButton", true, false) != null, "teleport panel lets the delver stay")
	if teleport_panel != null:
		teleport_panel._close()
	await get_tree().process_frame
	check(not UIStack.is_open("dungeon_teleport"), "closing the teleport panel releases the UI lock")
	if teleport_gate != null:
		player.global_position = teleport_gate.global_position + Vector3(0, 0.05, 3.0)
		player.rotation.y = 0.0
		player._focus_prompt = "stale prompt"
		var refreshed_prompts: Array = []
		var prompt_sink := func(target: Node) -> void:
			if target == teleport_gate and target.has_method("get_prompt"):
				refreshed_prompts.append(str(target.call("get_prompt")))
		EventBus.interaction_available.connect(prompt_sink)
		player._update_focus(0.0)
		EventBus.interaction_available.disconnect(prompt_sink)
		check(player.focus_target == teleport_gate, "the cleared gate is the focused interaction")
		check(not refreshed_prompts.is_empty() and str(refreshed_prompts[-1]).contains("leave or descend"), "a standing player sees its prompt update")
	var player_was_visible: bool = player.visible
	player.visible = false
	camera.global_position = safe_center + Vector3(0, 6.4, 5.6)
	camera.look_at(safe_center + Vector3(0, 1.0, -4.5))
	await capture("10_teleport_gate")
	player.visible = player_was_visible
	var second_view := DungeonSystem.new()
	await second_view._load_shared_clears()
	check(second_view.is_boss_defeated(), "another dungeon instance reads the shared clear")
	second_view.free()
	var provider = load("res://systems/sect_civilization_presence.gd").new()
	for index in range(3):
		var actor: Node3D = provider._make_disciple("Azure Sword Hall", Color(0.3, 0.5, 0.9), index, index == 0)
		room.add_child(actor)
		actor.position = Vector3(-3.0 + index * 3.0, 0.4, -91)
		var model: CharacterModel = actor.get_node("CharacterModel")
		# The shipped build treats scanned GLB bodies as optional art. The contract
		# this must guarantee is a fully articulated, animated character either way.
		var articulated: bool = model.body_root != null and model.head != null \
			and model.arm_l != null and model.arm_r != null \
			and model.leg_l != null and model.leg_r != null
		check(articulated, "sect NPC has an articulated character model")
		if model._asset_root == null:
			print("VALIDATION_NOTE sect NPC uses the procedural fallback body (optional GLB art absent)")
	provider.free()
	camera.global_position = room.global_position + Vector3(0, 2.4, -85)
	camera.look_at(room.global_position + Vector3(0, 1.5, -91))
	await capture("04_sect_characters")
	var hub_room: Node3D = dungeon._ensure_room(9)
	var hub: Node3D = hub_room.find_child("WayfarersRest", true, false) as Node3D
	check(hub != null, "floor ten builds the Wayfarers' Rest hub")
	var market_count: int = 0
	if hub != null:
		for part in hub.find_children("*", "MeshInstance3D", true, false):
			if str(part.name).begins_with("CivicMarketCounter"):
				market_count += 1
	check(market_count >= 2, "the rest hub has at least two market stalls")
	var register: Node3D = hub.find_child("ClearersRegister", true, false) as Node3D if hub != null else null
	var register_text: Label3D = register.find_child("ClearersRegisterText", true, false) as Label3D if register != null else null
	check(register != null, "the rest hub has a clearers' register")
	check(register_text != null and str(register_text.text).contains("THE LIVING CAVERNS"), "the register points onward to the living caverns")
	check(hub_room.find_child("CampRegistrar", true, false) != null, "Registrar Miren staffs the rest hub")
	check(hub_room.find_child("CampPorter", true, false) != null, "Porter Odo supplies the rest hub")
	check(float(dungeon._spawn_clear_radius(9)) >= 40.0, "floor ten reserves a wide monster-free market buffer")
	var hub_probe: Monster = dungeon._spawn_in_room(hub_room, 9, str(DungeonSystem.TRASH[0].id), false, "Hub Spawn Probe", 1.0, 1.0, Color.WHITE, 1.0, DungeonSystem.MAZE_START)
	if hub != null and hub_probe != null:
		var hub_center: Vector3 = hub.global_position
		check(hub_probe.global_position.distance_to(hub_center) >= float(dungeon._spawn_clear_radius(9)) - 0.5, "floor-ten spawns are pushed outside the market buffer")
		hub_probe.queue_free()
	var floor_was_visible: bool = room.visible
	var hub_was_visible: bool = hub_room.visible
	var hub_player_was_visible: bool = player.visible
	var hub_player_process: ProcessMode = player.process_mode
	var hub_focus_target: Node = player.focus_target
	var hub_focus_prompt: String = player._focus_prompt
	if hub != null:
		hub_room.visible = true
		room.visible = false
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.focus_target = null
		player._focus_prompt = ""
		EventBus.interaction_cleared.emit()
		camera.global_position = hub.global_position + Vector3(7.2, 5.4, 7.2)
		camera.look_at(hub.global_position + Vector3(0.0, 1.6, 2.8))
		await capture("03g_wayfarers_rest")
		hub_room.visible = hub_was_visible
		room.visible = floor_was_visible
		player.visible = hub_player_was_visible
		player.process_mode = hub_player_process
		player.focus_target = hub_focus_target if is_instance_valid(hub_focus_target) else null
		player._focus_prompt = hub_focus_prompt if is_instance_valid(hub_focus_target) else ""
	dungeon._generate_maze(0)
	player.global_position = safe_center + Vector3(0.0, 0.36, 4.0)
	camera.global_position = player.global_position + Vector3(9.0, 6.5, 10.0)
	camera.look_at(player.global_position + Vector3(0.0, 1.2, 0.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	var region := {"name": "Test Settlement", "economy": {"food": 2.0, "timber": 10.0, "ore": 10.0, "herbs": 10.0}, "resources": {"herbs": 50.0, "ore": 5.0}, "territory_pressure": {}, "settlement_supply": 100.0}
	WorldLifeSimulation._state["governance_policy"] = "provisioning"
	WorldLifeSimulation._govern_region("test", region)
	check(region.economy.food == 10.0 and region.resources.herbs == 46.0, "governor provisioned food with finite costs")
	WorldLifeSimulation._state["governance_policy"] = "hands_off"
	var before := region.duplicate(true)
	WorldLifeSimulation._govern_region("test", region)
	check(region == before, "hands-off governance takes no action")
	check(not WorldLifeSimulation.set_governance_policy("arbitrary"), "unknown governance policy rejected")
	WorldLifeSimulation._state["governance_policy"] = "security"
	region.territory_pressure = {"raiders": 70.0}
	WorldLifeSimulation._govern_region("test", region)
	check(region.territory_pressure.raiders == 64.0 and region.economy.ore == 9.0, "governor funds a defensive patrol")
	var menu: GameMenu = get_tree().get_first_node_in_group("game_menu")
	menu.open_tab(GameMenu.Tab.ART_GALLERY)
	await get_tree().process_frame
	var gallery_scroll := menu._content.get_child(0) as ScrollContainer
	var gallery_content := gallery_scroll.get_child(0) as VBoxContainer
	var gallery_grid := gallery_content.get_child(2) as GridContainer
	check(gallery_grid.get_child_count() == 8, "field guide shows all eight art categories")
	var gallery_images_loaded := true
	for card in gallery_grid.get_children():
		var card_stack := (card as PanelContainer).get_child(0) as VBoxContainer
		var card_image := card_stack.get_child(0) as TextureRect
		gallery_images_loaded = gallery_images_loaded and card_image.texture != null
	check(gallery_images_loaded, "field guide category artwork textures load")
	menu.close_menu()
	menu.open_tab(GameMenu.Tab.CHARACTER)
	await get_tree().process_frame
	var character_scroll := menu._content.get_child(0) as ScrollContainer
	var character_content := character_scroll.get_child(0) as VBoxContainer
	var character_identity := character_content.get_child(2) as HBoxContainer
	var character_preview := character_identity.get_child(0) as PanelContainer
	var preview_container := character_preview.get_child(0) as SubViewportContainer
	var preview_stage := preview_container.get_child(0).get_child(1) as Node3D
	check(preview_stage.get_node_or_null("CharacterPreviewModel") is CharacterModel, "character sheet previews the live player model")
	var identity_card := character_identity.get_child(1) as PanelContainer
	var identity_details := identity_card.get_child(0) as VBoxContainer
	check(identity_details.get_child_count() >= 5, "character sheet shows identity, health, energy and combat details")
	menu.close_menu()
	var old_swordsmanship: float = player.skills.get_value("swordsmanship")
	player.skills.known_skills["swordsmanship"] = true
	player.skills.values["swordsmanship"] = maxf(old_swordsmanship, 3.0)
	player.skills.discover_technique("cleave", "validation drill")
	for _drill in range(5):
		player.skills.record_technique_practice("cleave", true)
	player.skills.values["swordsmanship"] = old_swordsmanship
	check(player.skills.has_discovered_technique("cleave") and player.skills.technique_grade("cleave") == "Practised", "live skills system records practised techniques for the codex")
	menu.open_tab(GameMenu.Tab.SKILLS)
	await get_tree().process_frame
	var skill_labels: Array[String] = []
	_collect_label_text(menu._content, skill_labels)
	check("COMBAT INSIGHT" in skill_labels, "skills tab surfaces the combat insight reserve")
	check("TECHNIQUE CODEX" in skill_labels, "skills tab renders the technique codex section")
	check("Cleave" in skill_labels and "Practised" in skill_labels, "technique codex lists the learned pattern with its grade")
	var insight_label := menu.find_child("InsightValue", true, false) as Label
	check(insight_label != null and insight_label.text.ends_with(" insight") and insight_label.size.x > 20.0, "combat insight value is laid out visibly")
	await capture("05b_technique_codex")
	var skills_layout: BoxContainer = menu._content.get_child(0) as BoxContainer
	var codex_scroll: ScrollContainer = skills_layout.get_child(1) as ScrollContainer
	codex_scroll.scroll_vertical = int(codex_scroll.get_v_scroll_bar().max_value)
	await get_tree().process_frame
	await capture("05c_technique_codex_detail")
	menu.close_menu()
	menu.open_tab(GameMenu.Tab.JOURNAL)
	await capture("05_field_journal")
	menu.close_menu()
	GameManager.game_time_seconds = 300000.0
	player._handle_aging(0.0)
	var age := player.current_age
	PlayerData.gold = 200
	var mechanic := SkillSystem.new()
	mechanic.reset()
	mechanic.known_skills["swordsmanship"] = true
	mechanic.known_skills["shield"] = true
	mechanic.values["swordsmanship"] = 3.0
	mechanic.values["shield"] = 0.5
	mechanic.discover_skill("mining")
	check(mechanic.combat_insight == 1, "learning a new discipline grants combat insight")
	var flow_technique: String = mechanic.try_flow_technique("sword", 3)
	check(flow_technique == "" and not mechanic.has_discovered_technique("cleave"), "reaching a chain window alone does not reveal a technique")
	mechanic.discover_from_flow("sword", 3)
	flow_technique = mechanic.try_flow_technique("sword", 3)
	check(flow_technique == "cleave" and mechanic.has_discovered_technique("cleave"), "a landed sword chain reveals and executes Cleave")
	check(mechanic.technique_state("riposte") == "decodable", "known mastery exposes Riposte as a decodable pattern")
	var insight_before: int = mechanic.combat_insight
	check(mechanic.decode_technique("riposte") and mechanic.combat_insight == insight_before - 1, "insight decodes a prepared technique and is spent once")
	check(mechanic.technique_state("eclipse_counter") == "hidden", "rare patterns stay hidden without a record")
	check(mechanic.seal_rare_technique("eclipse_counter", "probe inscription"), "rare technique can be sealed from a world record")
	mechanic.values["swordsmanship"] = 28.0
	mechanic.values["precision"] = 12.0
	mechanic.known_skills["precision"] = true
	check(mechanic.technique_state("eclipse_counter") == "decodable", "a sealed rare pattern becomes decodable once mastery is sufficient")
	mechanic.grant_combat_insight(3, "probe", false)
	check(mechanic.decode_technique("eclipse_counter") and mechanic.combat_insight == insight_before - 1, "decoding a rare pattern costs three insight")
	for _use in range(5):
		mechanic.record_technique_practice("cleave", true)
	check(mechanic.technique_grade("cleave") == "Practised", "five successful executions raise a technique to Practised")
	check(mechanic.technique_power_mult("cleave") > 1.0 and mechanic.technique_cooldown_mult("cleave") < 1.0, "technique grade improves power and recovery")
	var mechanic_save: Dictionary = mechanic.to_dict()
	var mechanic_loaded := SkillSystem.new()
	mechanic_loaded.from_dict(mechanic_save)
	check(mechanic_loaded.combat_insight == mechanic.combat_insight and mechanic_loaded.has_discovered_technique("eclipse_counter") and mechanic_loaded.technique_practice_count("cleave") == 5, "insight and technique mastery survive save round-trip")
	mechanic_loaded.free()
	mechanic.free()
	var skill_values := player.skills.to_dict().duplicate(true)
	player.health.take_damage(player.health.current_health + 1.0, null)
	check(PlayerData.gold == 190, "combat death costs five percent gold")
	check(player.skills.to_dict() == skill_values, "combat death retains skills")
	await capture("06_death_penalties")
	await player.respawn_at_sanctuary()
	check(not player.health.is_dead and not dungeon.inside, "respawn ejects dungeon and revives")
	check(is_equal_approx(player.current_age, age), "respawn retains age")
	check(is_equal_approx(player.health.current_health, player.health.max_health * 0.5), "respawn restores half health")
	player.health.take_damage(player.health.current_health + 1.0, null)
	check(PlayerData.gold == 180, "a second death charges exactly once")
	await player.respawn_at_sanctuary()
	PlayerData.gold = 0
	player.health.take_damage(player.health.current_health + 1.0, null)
	check(PlayerData.gold == 0, "death cannot produce negative gold")
	await player.respawn_at_sanctuary()
	GameManager.game_time_seconds = (80.0 - Constants.STARTING_AGE) / 0.0001
	player._handle_aging(0.0)
	check(player.health.is_dead and PlayerData.stats.death_cause == "old_age", "mortal lifespan expires")
	await player.respawn_at_sanctuary()
	check(player.health.is_dead, "combat respawn cannot bypass old age")
	check(SkillSystem.REALM_LIFESPANS[2] > SkillSystem.REALM_LIFESPANS[0] and is_inf(SkillSystem.REALM_LIFESPANS.back()), "cultivation extends lifespan to immortality")
	# Earlier combat checks leave carcasses that would skew this controlled population test.
	for carcass in get_tree().get_nodes_in_group("wildlife_carcass"):
		carcass.remove_from_group("wildlife_carcass")
		carcass.queue_free()
	LivingEcosystem._seen_carcasses.clear()
	for id in LivingEcosystem.SPECIES.keys():
		var species_cap := float(LivingEcosystem.SPECIES[id].cap)
		LivingEcosystem._pop[id] = {"juv": species_cap * 0.1, "adult": species_cap * 0.4, "rare": 0}
	for i in range(60):
		LivingEcosystem.simulate_tick()
	var eco: Dictionary = LivingEcosystem.get_report().species
	for id in eco.keys():
		var cap := float(LivingEcosystem.species_def(id).cap) * 1.6
		check(eco[id].adults > 0 and eco[id].adults + eco[id].young <= cap, "ecosystem keeps %s alive and bounded" % id)
	print("ECOSYSTEM ", eco, " emerged=", LivingEcosystem.get_report().emerged)
	var director: BossDirector = main.get_node("BossDirector")
	for i in range(40):
		var arrival := director._find_spawn_pos(i % 2 == 0)
		if arrival == Vector3.ZERO:
			continue
		var flat := Vector2(arrival.x, arrival.z)
		check(flat.distance_to(TerrainNoise.VILLAGE_CENTER) >= Constants.ROOKIE_SAFE_RADIUS, "arrival stays outside rookie ground")
		check(flat.distance_to(TerrainNoise.SPIRE_CENTER) >= Constants.ROOKIE_SAFE_RADIUS, "arrival stays outside spire rookie ground")
		check(arrival.y > 1.0, "arrival stands on dry ground")
	var probe: Monster = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
	probe.monster_id = "grey_wolf"
	probe.position = Vector3(TerrainNoise.VILLAGE_CENTER.x + 12.0, 2.0, TerrainNoise.VILLAGE_CENTER.y)
	check(probe._near_rookie_ground(probe.position), "village edge counts as rookie ground")
	check(not probe._near_rookie_ground(Vector3(TerrainNoise.VILLAGE_CENTER.x + 110.0, 2.0, TerrainNoise.VILLAGE_CENTER.y)), "wilds are outside rookie ground")
	probe.free()
	await get_tree().process_frame
	print("GAMEPLAY_VALIDATION checks=%d failures=%d" % [checks, failures])
	await WorldTeardown.drain(get_tree(), main)
	get_tree().quit(0 if failures == 0 else 1)

func _validate_attack_input_routing(player: Player) -> void:
	check(player != null, "main scene registers the player for combat input")
	if player == null:
		return
	var mouse_attack := InputEventMouseButton.new()
	mouse_attack.button_index = MOUSE_BUTTON_LEFT
	mouse_attack.pressed = true
	check(mouse_attack.is_action_pressed("attack"), "left click is mapped to attack")
	var keyboard_attack := InputEventKey.new()
	keyboard_attack.physical_keycode = KEY_K
	keyboard_attack.pressed = true
	check(keyboard_attack.is_action_pressed("attack"), "K remains mapped as an alternate attack")
	var skills_key := InputEventKey.new()
	skills_key.physical_keycode = KEY_TAB
	skills_key.pressed = true
	check(skills_key.is_action_pressed("menu_skills"), "Tab opens the skills menu")
	var character_key := InputEventKey.new()
	character_key.physical_keycode = KEY_H
	character_key.pressed = true
	check(character_key.is_action_pressed("menu_character"), "H opens the character sheet")
	var hud: PlayerHUD = player.get_parent().get_node("PlayerHUD") as PlayerHUD
	var hints_visible: bool = hud.hint_label.visible
	var hint_key := InputEventKey.new()
	hint_key.keycode = KEY_F7
	hint_key.pressed = true
	hud._input(hint_key)
	check(hud.hint_label.visible != hints_visible, "F7 toggles the controls hint")
	var was_can_attack: bool = player.can_attack
	var was_buffered: float = player._attack_buffer
	var was_locked: bool = GameManager.input_locked
	GameManager.input_locked = false
	player._unhandled_input(mouse_attack)
	GameManager.input_locked = was_locked
	check(player.can_attack == was_can_attack and is_equal_approx(player._attack_buffer, was_buffered), "attack mouse event does not dispatch a second swing")

func _validate_realism_integration(world: Node3D) -> void:
	var weather: WeatherSystem = get_tree().get_first_node_in_group("weather") as WeatherSystem
	var season: SeasonClock = get_tree().get_first_node_in_group("seasons") as SeasonClock
	var cycle: DayNightCycle = get_tree().get_first_node_in_group("day_night") as DayNightCycle
	var old_weather := weather.kind if weather != null else "clear"
	var old_fog: float = weather._fog_strength if weather != null else 0.0
	var old_wetness: float = weather._wetness if weather != null else 0.0
	var old_cloud: float = cycle.weather_cloud_cover if cycle != null else 0.08
	var old_fog_depth: float = cycle.env.fog_depth_end if cycle != null else 430.0
	var old_season: Dictionary = season.to_save() if season != null else {}
	if weather != null and season != null:
		season.season_index = 3
		season.season_time = 0.0
		weather._apply_weather_state("storm")
		weather._environment_timer = 0.0
		weather._apply_env(1.0)
		var terrain_material: ShaderMaterial = GameManager.chunk_manager.terrain_material
		check(float(terrain_material.get_shader_parameter("season_winter")) == 1.0 and float(terrain_material.get_shader_parameter("rain_wetness")) > 0.7, "winter storms drive seasonal snow and terrain wetness uniforms")
		VegetationKit.get_mesh("broadleaf")
		VegetationKit.apply_environment(Vector3(8, 0, 0), 1.7, 0.0, 1.0)
		var foliage_material: ShaderMaterial = VegetationKit._mats.values().filter(func(m): return m is ShaderMaterial and m.shader.resource_path == "res://shaders/foliage.gdshader")[0] as ShaderMaterial
		check((foliage_material.get_shader_parameter("wind_direction") as Vector2).is_equal_approx(Vector2.RIGHT) and float(foliage_material.get_shader_parameter("season_winter")) == 1.0, "shared wind direction and winter state reach cached foliage materials")
		check(cycle != null and cycle.weather_cloud_cover > 0.9 and weather.wind_multiplier() > 2.0, "storms couple cloud cover attenuation and physical wind strength")
		season.from_save(old_season)
		weather._apply_weather_state(old_weather)
		weather._fog_strength = old_fog
		weather._wetness = old_wetness
		if cycle != null:
			cycle.weather_cloud_cover = old_cloud
			cycle.env.fog_depth_end = old_fog_depth
	var water_material: ShaderMaterial = ChunkManager.shared_water_material
	check(water_material != null and float(water_material.get_shader_parameter("caustic_strength")) > 0.0 and float(water_material.get_shader_parameter("clarity")) > 0.0, "clear water exposes animated caustics and depth-graded refraction controls")
	VegetationKit.get_mesh("broadleaf")
	var old_water_level: float = VegetationKit._water_level
	VegetationKit.apply_water_level(2.5)
	var shore_material: ShaderMaterial = VegetationKit._mats.values().filter(func(m): return m is ShaderMaterial and m.shader.resource_path == "res://shaders/foliage.gdshader")[0] as ShaderMaterial
	check(is_equal_approx(float(shore_material.get_shader_parameter("water_level")), 2.5), "shoreline moisture follows the live water level in cached vegetation materials")
	VegetationKit.apply_water_level(old_water_level)
	var underwater: UnderwaterExploration = get_tree().get_first_node_in_group("underwater_exploration") as UnderwaterExploration
	if underwater != null:
		check(underwater._underwater_overlay != null and underwater._underwater_material != null and not underwater._underwater_overlay.visible, "underwater camera treatment starts hidden above the surface")
		underwater._update_underwater_overlay(3.0, 1.0, false)
		check(underwater._underwater_overlay.visible and underwater._underwater_strength > 0.9, "submerged camera activates depth-graded underwater absorption")
		underwater._update_underwater_overlay(0.0, 1.0, true)
		check(not underwater._underwater_overlay.visible and underwater._underwater_strength == 0.0, "surfacing clears the underwater camera treatment")
	else:
		check(false, "underwater exploration owns the submerged camera treatment")
	var audio: AudioDirector = get_tree().get_first_node_in_group("audio") as AudioDirector
	check(audio != null and AudioServer.get_bus_index("Music") >= 0 and AudioServer.get_bus_index("SFX") >= 0 and AudioServer.get_bus_index("Ambience") >= 0 and AudioServer.get_bus_index("UI") >= 0, "audio director installs separate music effects ambience and interface buses")
	if audio != null:
		var first: AudioStreamWAV = audio._cached_impact("hit_stone", 1)
		var second: AudioStreamWAV = audio._cached_impact("hit_stone", 1)
		check(first != null and first == second and audio._sample_cache.has("hit_stone:1"), "repeated surface effects reuse cached PCM instead of synthesizing again")
		var old_volume: float = audio.get_bus_volume_db("SFX")
		audio.set_bus_volume_db("SFX", -7.0)
		audio.set_bus_muted("SFX", true)
		check(is_equal_approx(audio.get_bus_volume_db("SFX"), -7.0) and audio.is_bus_muted("SFX"), "audio category volume and mute controls affect the live mixer")
		audio.set_bus_volume_db("SFX", old_volume)
		audio.set_bus_muted("SFX", false)
	var growth: SettlementGrowth = get_tree().get_first_node_in_group("settlement_growth") as SettlementGrowth
	var save_system: SaveSystem = get_tree().get_root().get_node_or_null("SaveSystem") as SaveSystem
	if growth != null:
		var saved: Dictionary = growth.to_save()
		var parsed: Dictionary = JSON.parse_string(JSON.stringify(saved))
		growth.from_save(parsed)
		check(growth.settlements.has("elyndor") and growth.settlements["elyndor"]["center"] is Vector2, "settlement growth survives JSON serialization with reconstructed vector positions")
		check(save_system != null and save_system._get_settlement_growth_state().has("settlements"), "character save includes persistent procedural settlement growth")
	var player: Player = GameManager.player as Player
	if player != null and player.model != null:
		for state in ["jump", "fall", "swim", "climb"]:
			player.model.set_motion(0.7, state)
			check(player.model._motion_state == state, "character model accepts %s locomotion state" % state)
		player.model.set_motion(0.0, "idle")
		var forward: Vector3 = -player.global_transform.basis.z
		forward.y = 0.0
		forward = forward.normalized()
		var wall := StaticBody3D.new()
		wall.process_mode = Node.PROCESS_MODE_ALWAYS
		wall.collision_layer = Constants.LAYER_WORLD
		wall.collision_mask = 0
		var shape := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(3.0, 3.0, 0.4)
		shape.shape = box
		wall.add_child(shape)
		world.add_child(wall)
		wall.global_position = player.global_position + forward * 1.6 + Vector3.UP * 1.0
		var target := TestInteractionTarget.new()
		target.add_to_group("interactable")
		world.add_child(target)
		target.global_position = player.global_position + forward * 2.6 + Vector3.UP * 0.9
		await get_tree().physics_frame
		await get_tree().physics_frame
		player._update_focus()
		check(not player._has_clear_interaction_path(target), "solid world geometry occludes interaction targeting")
		target.queue_free()
		wall.queue_free()
		player._update_focus()

func _validate_interaction_targeting(player: Player, world: Node3D) -> void:
	check(player != null, "main scene registers the player for interaction targeting")
	if player == null:
		return
	var original_lock: bool = GameManager.input_locked
	GameManager.input_locked = false
	var forward: Vector3 = -player.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	var ahead := TestInteractionTarget.new()
	ahead.name = "ValidationForwardTarget"
	ahead.add_to_group("interactable")
	world.add_child(ahead)
	ahead.global_position = player.global_position + forward * 1.0
	var behind := TestInteractionTarget.new()
	behind.name = "ValidationBehindTarget"
	behind.add_to_group("interactable")
	world.add_child(behind)
	behind.global_position = player.global_position - forward * 0.25
	player._update_focus()
	check(player.focus_target == ahead, "interaction focus selects the object in front over a closer object behind")
	behind.queue_free()
	ahead.queue_free()
	player._update_focus()
	GameManager.input_locked = original_lock

func _validate_heartlands_journey() -> void:
	var original: Dictionary = PlayerData.to_dict().duplicate(true)
	var hud: PlayerHUD = main.find_child("PlayerHUD", true, false) as PlayerHUD
	PlayerData.reset_new_game()
	check(PlayerData.can_accept("q_arrival"), "new adventurer can begin village onboarding")
	PlayerData.accept_quest("q_arrival")
	check(hud != null, "quest navigation HUD is present in the playable world")
	if hud != null and hud.minimap != null:
		var guidance: Dictionary = hud._quest_guidance_target()
		check(bool(guidance.get("has_target", false)), "active talk objective resolves to a live NPC")
		check(str(guidance.get("objective", "")).contains("Elara"), "quest guidance names the active talk objective")
		hud._update_quest_guidance()
		check(hud.quest_guidance_label.text.contains("m ") and hud._has_quest_target, "HUD displays live waypoint distance and direction")
		hud.minimap.update_radar(Vector2.ZERO, Vector2.UP, [], [], [], guidance.get("position", Vector2.ZERO), true)
		check(hud.minimap.has_quest_target and hud.minimap.quest_target_position == guidance.get("position", Vector2.ZERO), "minimap receives the resolved quest waypoint")
	PlayerData.notify("talk", "Elara")
	check(PlayerData.is_ready("q_arrival"), "speaking with Elara advances onboarding")
	if hud != null and hud.minimap != null:
		var turn_in_guidance: Dictionary = hud._quest_guidance_target()
		check(str(turn_in_guidance.get("objective", "")).contains("Return to Elara"), "completed objectives guide the player back to the quest giver")
	PlayerData.complete_quest("q_arrival")
	PlayerData.accept_quest("q_heartlands_trail")
	PlayerData.notify("visit", "Whispering Woods")
	PlayerData.add_item("moonpetal", 4)
	PlayerData.notify("kill", "slime", 3)
	check(PlayerData.is_ready("q_heartlands_trail"), "fieldwork quest completes from exploration, gathering, and hunting")
	PlayerData.complete_quest("q_heartlands_trail")
	check(PlayerData.quest_state("q_heartlands_trail") == "done", "fieldwork turn-in records completion")

	PlayerData.accept_quest("q_ore")
	PlayerData.add_item("iron_ore", 4)
	check(PlayerData.is_ready("q_ore"), "gathered ore advances the forge preparation quest")
	PlayerData.complete_quest("q_ore")
	PlayerData.accept_quest("q_blade")
	PlayerData.notify("craft", "iron_ingot", 3)
	PlayerData.notify("craft", "iron_sword")
	check(PlayerData.is_ready("q_blade"), "forging objectives advance from crafted items")
	PlayerData.complete_quest("q_blade")
	PlayerData.accept_quest("q_slimes")
	PlayerData.notify("kill", "slime", 3)
	PlayerData.complete_quest("q_slimes")
	PlayerData.accept_quest("q_herbs")
	PlayerData.notify("craft", "healing_potion", 2)
	check(PlayerData.is_ready("q_herbs"), "alchemy preparation completes after gathering and brewing")
	PlayerData.complete_quest("q_herbs")

	check(PlayerData.can_accept("q_heartlands_descent"), "prepared adventurer can accept the first descent")
	PlayerData.accept_quest("q_heartlands_descent")
	PlayerData.notify("dungeon", "elyndor_floor_1")
	check(PlayerData.is_ready("q_heartlands_descent"), "first-floor guardian advances the return quest")
	var saved_progress: Dictionary = PlayerData.to_dict().duplicate(true)
	PlayerData.from_dict(saved_progress)
	check(PlayerData.is_ready("q_heartlands_descent"), "guardian objective persists across save/load")
	PlayerData.complete_quest("q_heartlands_descent")
	check(PlayerData.quest_state("q_heartlands_descent") == "done" and PlayerData.titles.has("Heartlands Delver"), "return turn-in grants the chapter reward")
	PlayerData.from_dict(original)

func _validate_equipment_and_quest_spine() -> void:
	var original: Dictionary = PlayerData.to_dict().duplicate(true)
	check(ItemDB.EQUIP_SLOTS.size() == 8 and ItemDB.ARMOR_SLOTS.size() == 7, "equipment model exposes weapon plus seven armour slots")
	check(ItemDB.slot_of("iron_chestplate") == "chest" and ItemDB.slot_of("iron_helm") == "head" and ItemDB.slot_of("wolf_leather") == "chest", "armour items resolve to their declared slots")
	var legacy: Dictionary = PlayerData.call("_normalize_equipment", {"weapon": ItemDB.make("rusty_sword"), "armor": ItemDB.make("iron_chestplate")})
	check(str(legacy.get("chest", {}).get("id", "")) == "iron_chestplate", "legacy single armour slot migrates to the item's real slot")
	check(str(legacy.get("weapon", {}).get("id", "")) == "rusty_sword" and legacy.has("head") and legacy["head"].is_empty(), "migration keeps the weapon and leaves unused slots empty")
	var chest_only: float = ItemDB.combined_armor_value({"chest": ItemDB.make("iron_chestplate")})
	var full_kit: Dictionary = {
		"chest": ItemDB.make("iron_chestplate"), "head": ItemDB.make("iron_helm"),
		"shoulders": ItemDB.make("iron_pauldrons"), "hands": ItemDB.make("iron_gauntlets"),
		"legs": ItemDB.make("iron_greaves"), "feet": ItemDB.make("iron_sabatons"),
		"back": ItemDB.make("tattered_cloak"),
	}
	var whole: float = ItemDB.combined_armor_value(full_kit)
	check(whole > chest_only and whole < chest_only * 2.5, "a full armour kit adds mitigation while keeping the chest dominant")
	var saved_legacy: Dictionary = original.duplicate(true)
	saved_legacy["equipment"] = {"armor": ItemDB.make("wolf_leather")}
	PlayerData.from_dict(saved_legacy)
	check(str(PlayerData.equipment.get("chest", {}).get("id", "")) == "wolf_leather", "loading a legacy save restores its armour into the chest slot")

	var spine: Array = ["q_night_roads", "q_ironback_sentinels", "q_mirefen_spores", "q_mirrorwater_crabs",
		"q_frostveil_trail", "q_emberfall_wyrm", "q_sunscorch_ash", "q_thornwild_mantises",
		"q_greenveil_rootbound", "q_void_tide", "q_nine_roads"]
	for id in QuestDB.QUESTS.keys():
		var definition: Dictionary = QuestDB.QUESTS[id]
		for prerequisite in definition.get("prereq", []):
			if not QuestDB.QUESTS.has(str(prerequisite)):
				check(false, "quest %s has a resolvable prerequisite" % id)
		for entry in definition.get("rewards", {}).get("items", []):
			if not ItemDB.has_item(str(entry.get("id", ""))):
				check(false, "quest %s rewards only real items" % id)
		var reward_title := str(definition.get("rewards", {}).get("title", ""))
		if not reward_title.is_empty() and not QuestDB.TITLES.has(reward_title):
			check(false, "quest %s rewards a registered title" % id)
	check(spine.all(func(id): return QuestDB.QUESTS.has(id)), "the Nine Roads spine is present in the quest database")

	PlayerData.reset_new_game()
	PlayerData.quests["q_cores"] = {"state": "done", "progress": []}
	PlayerData.accept_quest("q_night_roads")
	check(PlayerData.quest_state("q_night_roads") == "active", "the roadwarden stage unlocks after the Spire cores")
	PlayerData.notify("kill", "night_wisp", 5)
	PlayerData.add_item("ectoplasm", 3)
	check(PlayerData.is_ready("q_night_roads"), "wisp hunt and ectoplasm turn in the roadwarden stage")
	PlayerData.complete_quest("q_night_roads")
	check(PlayerData.titles.has("Roadwarden"), "roadwarden stage grants its title")

	PlayerData.accept_quest("q_ironback_sentinels")
	PlayerData.notify("visit", "Ironback Range")
	PlayerData.notify("kill", "bronze_sentinel", 2)
	PlayerData.add_item("iron_ingot", 4)
	check(PlayerData.is_ready("q_ironback_sentinels"), "sentinel hunt, range visit and ingots complete the forge stage")
	PlayerData.complete_quest("q_ironback_sentinels")
	check(PlayerData.titles.has("Sentinel-Breaker") and PlayerData.count_item("steel_cuirass") >= 1, "sentinel stage pays its title and steel cuirass")

	for id in ["q_frostveil_trail", "q_emberfall_wyrm", "q_thornwild_mantises", "q_greenveil_rootbound", "q_void_tide"]:
		for prerequisite in QuestDB.QUESTS[id].get("prereq", []):
			PlayerData.quests[str(prerequisite)] = {"state": "done", "progress": []}
		PlayerData.accept_quest(id)
		check(PlayerData.quest_state(id) == "active", "%s can be accepted once its prerequisites are done" % id)
		for objective in QuestDB.QUESTS[id]["objectives"]:
			match str(objective["type"]):
				"visit":
					PlayerData.notify("visit", str(objective["target"]))
				"kill":
					PlayerData.notify("kill", str(objective["target"]), int(objective["count"]))
				"collect":
					PlayerData.add_item(str(objective["target"]), int(objective["count"]))
		check(PlayerData.is_ready(id), "%s completes from its overworld objectives" % id)
		PlayerData.complete_quest(id)
		check(PlayerData.quest_state(id) == "done", "%s records completion and pays out" % id)
	for i in range(PlayerData.slots.size()):
		PlayerData.slots[i] = {}
	PlayerData.accept_quest("q_nine_roads")
	check(PlayerData.quest_state("q_nine_roads") == "active", "the final road opens after every outer region is walked")
	for objective in QuestDB.QUESTS["q_nine_roads"]["objectives"]:
		match str(objective["type"]):
			"visit":
				PlayerData.notify("visit", str(objective["target"]))
			"kill":
				PlayerData.notify("kill", str(objective["target"]), int(objective["count"]))
			"collect":
				PlayerData.add_item(str(objective["target"]), int(objective["count"]))
	check(PlayerData.is_ready("q_nine_roads"), "the final road completes from its shard and stalker objectives")
	PlayerData.complete_quest("q_nine_roads")
	check(PlayerData.titles.has("Warden of the Nine Roads") and PlayerData.count_item("warden_cloak") >= 1, "the final road grants the warden title and cloak")
	PlayerData.from_dict(original)

func _validate_combat_disciplines() -> void:
	var player: Player = GameManager.player
	if player == null:
		check(false, "player exists for the discipline probe")
		return
	var skills: Object = player.get("skills")
	if skills == null:
		check(false, "player skill node exists for the discipline probe")
		return
	var original_equipment: Dictionary = PlayerData.equipment.duplicate(true)
	var original_values: Dictionary = skills.values.duplicate(true)
	var original_known: Dictionary = skills.discovered_techniques.duplicate(true)

	# Melee in light armour belongs to the Duelist, never to the plate discipline.
	PlayerData.equipment = {"weapon": {"id": "iron_sword"}, "chest": {"id": "leather_vest"}}
	check(Duelist.is_active() and not HeavyKnight.is_heavy(), "light melee kit activates Duelist and leaves HeavyKnight dormant")
	check(not Ranger.is_active() and not Arcanist.is_active(), "sword kit leaves the bow and staff disciplines dormant")
	player.set_meta("duelist_tempo", 0)
	player.set_meta("duelist_tempo_until", 0.0)
	for i in range(Duelist.MAX_STACKS):
		Duelist.on_hit_landed(player)
	check(Duelist.stacks(player) == Duelist.MAX_STACKS, "five landed melee hits fill Tempo")
	check(absf(Duelist.damage_mult(player) - 1.15) < 0.0001, "full Tempo adds fifteen percent melee damage")
	Duelist.on_hit_taken(player)
	check(Duelist.stacks(player) == 0, "taking a real hit breaks Tempo")

	# Flowing Reprise stays locked until the technique requirements are met.
	skills.values["strength"] = maxf(float(skills.get_value("strength")), 14.0)
	skills.values["evasion"] = maxf(float(skills.get_value("evasion")), 8.0)
	player.set_meta("duelist_reprise_ready_at", 0.0)
	for i in range(Duelist.MAX_STACKS):
		Duelist.on_hit_landed(player)
	Duelist.on_evade(player)
	check(skills.discovered_techniques.has("flowing_reprise"), "a perfect guard at full Tempo discovers Flowing Reprise")
	check(Duelist.consume_reprise(player), "an armed Flowing Reprise pays out on the next strike")
	check(not Duelist.consume_reprise(player), "Flowing Reprise cannot be spent twice")
	PlayerData.equipment = {"weapon": {"id": "iron_sword"}, "chest": {"id": "iron_chestplate"}}
	check(HeavyKnight.is_heavy() and not Duelist.is_active(), "plate hands the build to HeavyKnight and shuts Duelist off")

	# Ranger: planted shots build Aim, movement resets it, full Aim marks.
	PlayerData.equipment = {"weapon": {"id": "shortbow"}, "chest": {"id": "leather_vest"}}
	check(Ranger.is_active() and not Duelist.is_active(), "a bow activates Ranger and shuts Duelist off")
	player.set_meta("ranger_aim", 0)
	player.set_meta("ranger_aim_until", 0.0)
	player.set_meta("ranger_last_shot_pos", player.global_position)
	for i in range(Ranger.MAX_STACKS):
		Ranger.on_shot(player)
	check(Ranger.stacks(player) == Ranger.MAX_STACKS, "three planted shots fill Steady Aim")
	check(absf(Ranger.damage_mult(player) - 1.12) < 0.0001 and absf(Ranger.crit_bonus(player) - 0.06) < 0.0001, "full Aim adds damage and crit chance")
	player.set_meta("ranger_last_shot_pos", player.global_position + Vector3(6.0, 0.0, 0.0))
	check(Ranger.on_shot(player) == 1, "loosing after a long move restarts Aim at one stack")
	skills.values["archery"] = maxf(float(skills.get_value("archery")), 14.0)
	skills.values["tracking"] = maxf(float(skills.get_value("tracking")), 8.0)
	Ranger.on_shot(player)
	Ranger.on_shot(player)
	check(Ranger.stacks(player) == Ranger.MAX_STACKS and skills.discovered_techniques.has("hunters_mark"), "full Aim discovers Hunter's Mark")
	var dummy := Node.new()
	add_child(dummy)
	Ranger.on_projectile_hit(player, dummy)
	check(Ranger.is_marked(dummy, player) and absf(Ranger.mark_damage_mult(dummy, player) - Ranger.MARK_DAMAGE_MULT) < 0.0001, "a full-Aim arrow marks its target for extra bow damage")
	dummy.queue_free()

	# Arcanist: rotating elements builds Attunement; a staff caster echoes.
	PlayerData.equipment = {"weapon": {"id": "oak_staff"}, "chest": {"id": "leather_vest"}}
	check(Arcanist.is_active() and not Ranger.is_active(), "a staff activates Arcanist and shuts Ranger off")
	player.set_meta("arcanist_attunement", 0)
	player.set_meta("arcanist_attunement_until", 0.0)
	player.set_meta("arcanist_last_element", "")
	player.set_meta("arcanist_echo_ready_at", 0.0)
	skills.values["elemental_magic"] = maxf(float(skills.get_value("elemental_magic")), 16.0)
	skills.values["arcane_attunement"] = maxf(float(skills.get_value("arcane_attunement")), 8.0)
	check(not Arcanist.on_element_cast(player, "fire"), "the first element only opens Attunement")
	check(not Arcanist.on_element_cast(player, "water"), "a second different element adds a stack without echoing yet")
	check(Arcanist.on_element_cast(player, "ice"), "the third different element reaches full Attunement and echoes")
	check(Arcanist.stacks(player) == Arcanist.MAX_STACKS and absf(Arcanist.spell_damage_mult(player) - 1.18) < 0.0001, "full Attunement adds eighteen percent spell damage")
	check(skills.discovered_techniques.has("arcane_echo"), "full Attunement discovers Arcane Echo")
	check(not Arcanist.on_element_cast(player, "ice"), "the same element refreshes the window without echoing on cooldown")
	check(Arcanist.stacks(player) == Arcanist.MAX_STACKS, "repeating an element holds its existing stacks")
	PlayerData.equipment = {"weapon": {"id": "shortbow"}, "chest": {"id": "leather_vest"}}
	check(not Arcanist.is_active() and Arcanist.stacks(player) == 0, "leaving the staff shuts Attunement off")

	# Online guests: the server rebuilds Attunement itself instead of trusting a flag.
	check(absf(float(MMORPGNetwork.call("_server_echo_damage", 100.0)) - 30.0) < 0.001, "a guest's echoed spell repeats the real echo ratio of its damage")
	check(absf(float(MMORPGNetwork.call("_server_echo_damage", 900.0)) - 66.0) < 0.001, "server echo damage is clamped to the spell damage ceiling")
	check(str(MMORPGNetwork.call("_element_for_affinity", "fire_affinity")) == "fire" and str(MMORPGNetwork.call("_element_for_affinity", "nonsense")) == "", "server maps affinity skills to real elements")
	MMORPGNetwork.spell_attunement.erase(777)
	check(not bool(MMORPGNetwork.call("_server_attunement_allows_echo", 777, "fire", 100.0)), "the first guest element only opens server Attunement")
	check(not bool(MMORPGNetwork.call("_server_attunement_allows_echo", 777, "water", 101.0)), "a second different element adds a stack without echoing")
	check(bool(MMORPGNetwork.call("_server_attunement_allows_echo", 777, "ice", 102.0)), "the third different element earns the server's echo")
	check(not bool(MMORPGNetwork.call("_server_attunement_allows_echo", 777, "ice", 102.5)), "a repeated element waits out the shared echo cooldown")
	check(not bool(MMORPGNetwork.call("_server_attunement_allows_echo", 777, "fire", 103.0)), "echoes stay spaced even while rotating elements")
	MMORPGNetwork.spell_attunement[777]["until"] = 0.0
	check(not bool(MMORPGNetwork.call("_server_attunement_allows_echo", 777, "ice", 200.0)) and int(MMORPGNetwork.spell_attunement[777]["stacks"]) == 1, "a lapsed window restarts Attunement at one stack")
	MMORPGNetwork.spell_attunement.erase(777)
	var echo_probe := EchoProbeTarget.new()
	add_child(echo_probe)
	MMORPGNetwork.call("_schedule_elemental_echo", echo_probe, 9.0)
	await get_tree().create_timer(0.5).timeout
	check(absf(echo_probe.total_damage - 9.0) < 0.001, "the server echo lands on its target after the delay")
	echo_probe.queue_free()

	PlayerData.equipment = original_equipment
	skills.values = original_values
	skills.discovered_techniques = original_known
	player.set_meta("duelist_tempo", 0)
	player.set_meta("duelist_reprise_until", 0.0)
	player.set_meta("ranger_aim", 0)
	player.set_meta("ranger_aim_until", 0.0)
	player.set_meta("arcanist_attunement", 0)
	player.set_meta("arcanist_attunement_until", 0.0)

func _validate_living_world() -> void:
	var clock: Dictionary = WorldLifeSimulation.get_world_clock()
	check(is_equal_approx(float(clock.get("day_length_seconds", 0.0)), 480.0), "a world day is eight real minutes")
	var saved_policy: String = str(WorldLifeSimulation.get_governance_report().get("policy", "balanced"))
	var saved_region: Dictionary = WorldLifeSimulation._state["regions"]["elyndor"].duplicate(true)
	var saved_last_tick: int = int(WorldLifeSimulation._state.get("last_tick_unix", 0))

	WorldLifeSimulation._state["regions"]["elyndor"]["territory_pressure"] = {}
	WorldLifeSimulation._state["regions"]["elyndor"]["threat_targets"] = {}
	WorldLifeSimulation._state["regions"]["elyndor"]["danger"] = 0.0
	WorldLifeSimulation.report_regional_threats("elyndor", {"grey_wolf": 80.0})
	WorldLifeSimulation._simulate_tick(false)
	var danger := WorldLifeSimulation.get_region_danger("elyndor")
	check(danger > 20.0, "dens reported by the threat director raise real regional danger")
	check(absf(WorldLifeSimulation._pressure_production_multiplier(60.0) - 0.6) < 0.001, "danger cuts food production to its floor")
	check(absf(WorldLifeSimulation._pressure_production_multiplier(25.0) - 0.8) < 0.001, "danger shaves food production point by point")
	check(absf(WorldLifeSimulation._pressure_price_multiplier(60.0) - 1.27) < 0.001, "danger raises market prices")
	check(absf(WorldLifeSimulation._pressure_price_multiplier(10.0) - 1.0) < 0.001, "quiet regions keep normal prices")
	check(WorldLifeSimulation._state.get("chronicle", []).size() > 0, "world changes are written to the shared chronicle")

	var funded := [0]
	var handler := func(region_id: String, strength: int) -> void:
		if region_id == "elyndor":
			funded[0] += strength
	WorldLifeSimulation.regional_security_funded.connect(handler)
	WorldLifeSimulation._state["security_spend_cooldowns"] = {}
	WorldLifeSimulation._state["governance_policy"] = "security"
	var governed_region := {"name":"Validation Frontier", "economy":{"food":30.0,"ore":10.0,"herbs":10.0,"timber":10.0}, "resources":{"herbs":50.0,"ore":50.0}, "territory_pressure":{"grey_wolf":70.0}, "settlement_supply":100.0}
	WorldLifeSimulation._govern_region("elyndor", governed_region)
	check(absf(float(governed_region.territory_pressure.grey_wolf) - 64.0) < 0.001, "the governor still funds one affordable patrol")
	check(funded[0] == 1, "a funded patrol is dispatched to the threat director")
	WorldLifeSimulation.regional_security_funded.disconnect(handler)

	var dens: Array[Dictionary] = []
	dens.append({"region":"elyndor","species":"grey_wolf","tier":2,"strength":4})
	dens.append({"region":"elyndor","species":"grey_wolf","tier":2,"strength":2})
	dens.append({"region":"emberfall","species":"ember_wyrm","tier":5,"strength":6})
	var director := OverworldThreatDirector.new()
	director._territories = dens
	var threat_targets: Dictionary = director.regional_threat_targets()
	check(absf(float(threat_targets["elyndor"]["grey_wolf"]) - 28.0) < 0.05, "dens aggregate into one pressure target per region")
	check(absf(float(threat_targets["emberfall"]["ember_wyrm"]) - 25.16) < 0.05, "stronger high-tier dens report more pressure")
	director.free()

	var now := int(Time.get_unix_time_from_system())
	WorldLifeSimulation._state["last_tick_unix"] = now - 960
	WorldLifeSimulation._reconcile_world_time()
	var report: Dictionary = WorldLifeSimulation.get_return_report()
	check(int(report.get("simulated_ticks", 0)) == 12, "returning after sixteen minutes replays twelve world cycles")
	check(str(report.get("headline", "")).contains("world days"), "the return report names elapsed world days")
	WorldLifeSimulation._state["last_tick_unix"] = int(Time.get_unix_time_from_system()) - 86400
	WorldLifeSimulation._reconcile_world_time()
	report = WorldLifeSimulation.get_return_report()
	check(bool(report.get("capped", false)), "a full day away exceeds the bounded replay cap")
	check(int(report.get("simulated_ticks", 0)) == 64, "long absences replay only the bounded cap before compressing")
	check(str(report.get("headline", "")).contains("moved on"), "long absences still produce a readable return report")

	check(WorldLifeSimulation.is_safe_logout(Vector3(TerrainNoise.VILLAGE_CENTER.x, 2.0, TerrainNoise.VILLAGE_CENTER.y)), "the village is safe ground to log out")
	var wild_point := TerrainNoise.VILLAGE_CENTER + Vector2(5000.0, 5000.0)
	check(not WorldLifeSimulation.is_safe_logout(Vector3(wild_point.x, 2.0, wild_point.y)), "the deep wilds are not safe ground to log out")

	WorldLifeSimulation._state["regions"]["elyndor"] = saved_region
	WorldLifeSimulation._state["security_spend_cooldowns"] = {}
	WorldLifeSimulation._state["last_tick_unix"] = saved_last_tick
	WorldLifeSimulation.set_governance_policy(saved_policy)

func _validate_living_economy() -> void:
	var report := {
		"economy":{"food":2.0,"medicine":10.0,"tools":10.0,"timber":20.0,"herbs":20.0,"ore":20.0,"leather":10.0},
		"prices":{"food":10.0},
		"territory_pressure":{"road_raiders":52.0},
		"settlement_supply":40.0,
		"event":{"id":"test_storm","title":"Test Storm","detail":"A severe storm is crossing the fields.","remaining":2}
	}
	var trade_report := {"in_transit":[{"shipment_id":"test:elyndor:food","from":"crownfall_highlands","to":"elyndor","commodity":"food","amount":18.0}]}
	var generated: Array = GuildContracts._generate_region_contracts("elyndor_heartlands", 12345, report, trade_report)
	check(generated.size() == 4, "living commission board stays bounded to four contracts")
	var signals: Array[String] = []
	var ids: Array[String] = []
	for contract in generated:
		signals.append(str(contract.get("source_signal", "")))
		ids.append(str(contract.get("id", "")))
	check(signals.has("shortage") and signals.has("trade_shipment") and signals.has("threat") and signals.has("event"), "commission generation reflects shortage, trade, threat and event signals")
	check(ids.size() == 4 and ids[0] != ids[1] and ids[1] != ids[2] and ids[2] != ids[3], "generated commissions have stable unique ids")
	check(generated == GuildContracts._generate_region_contracts("elyndor_heartlands", 12345, report, trade_report), "living commission rotation is deterministic for the same day and world report")
	var heartlands_report: Dictionary = WorldLifeSimulation.get_region_report("elyndor")
	var live_candidates: Array = GuildContracts._living_candidates("elyndor_heartlands", heartlands_report)
	var generated_live_board: Array = GuildContracts._generate_region_contracts("elyndor_heartlands", 12346, heartlands_report)
	var heartlands_board: Array = GuildContracts.get_contracts("elyndor_heartlands")
	check(GuildContracts.SIMULATION_REGIONS.get("elyndor_heartlands", "") == "elyndor", "Heartlands commissions map to the simulation's Elyndor region id")
	check(not live_candidates.is_empty() and not generated_live_board.is_empty() and str(generated_live_board[0].get("source_signal", "")) == str(live_candidates[0].get("source_signal", "")), "Heartlands commission generation uses its live simulation report")
	check(heartlands_board.size() == 4, "daily board persists a bounded Heartlands rotation")
	var restored_contracts: Node = load("res://systems/guild_contracts.gd").new()
	restored_contracts._load()
	check(restored_contracts.board == GuildContracts.board and restored_contracts.board_version == GuildContracts.BOARD_VERSION, "generated commission board survives save data reload")
	restored_contracts.free()
	var saved_board: Dictionary = GuildContracts.board.duplicate(true)
	var saved_accepted: Dictionary = GuildContracts.accepted.duplicate(true)
	var saved_contract_day: int = GuildContracts.current_day
	var saved_contract_version: int = GuildContracts.board_version
	var saved_contract_state: Variant = PlayerData.stats.get(GuildContracts.SAVE_KEY, null)
	var test_contract_id := "validation_resource_contract"
	GuildContracts.board["elyndor_heartlands"] = [{"id":test_contract_id,"status":"active","kind":"gather","target":4,"progress":0,"gold":1,"rep":1,"resource_id":"ore"}]
	GuildContracts.accepted = {test_contract_id:{"region":"elyndor_heartlands","kind":"gather","target":4,"progress":0,"gold":1,"rep":1,"resource_id":"ore"}}
	GuildContracts.record_progress("gather", 2, "elyndor_heartlands", "herbs")
	check(int(GuildContracts.accepted[test_contract_id].progress) == 0, "resource-specific commission rejects unrelated gathered materials")
	GuildContracts.record_progress("gather", 2, "elyndor_heartlands", "ore")
	check(int(GuildContracts.accepted[test_contract_id].progress) == 2, "resource-specific commission advances on the requested material")
	GuildContracts.board = {"elyndor_heartlands":[]}
	GuildContracts.accepted = {"legacy_validation_contract":{"region":"elyndor_heartlands","kind":"gather","target":4,"progress":2,"gold":50,"rep":3}}
	GuildContracts.current_day = -1
	GuildContracts.board_version = 0
	GuildContracts._roll_daily_board()
	var migrated_board: Array = GuildContracts.board.get("elyndor_heartlands", [])
	var migrated_contract_visible := false
	for migrated_contract in migrated_board:
		if str(migrated_contract.get("id", "")) == "legacy_validation_contract" and str(migrated_contract.get("status", "")) == "active":
			migrated_contract_visible = int(migrated_contract.get("progress", 0)) == 2
	check(GuildContracts.accepted.has("legacy_validation_contract") and migrated_contract_visible, "accepted commissions migrate and remain visible after daily board rollover")
	GuildContracts.board = saved_board
	GuildContracts.accepted = saved_accepted
	GuildContracts.current_day = saved_contract_day
	GuildContracts.board_version = saved_contract_version
	if saved_contract_state is Dictionary:
		PlayerData.stats[GuildContracts.SAVE_KEY] = saved_contract_state
	else:
		PlayerData.stats.erase(GuildContracts.SAVE_KEY)
	var saved_contracts_for_cap: Dictionary = GuildContracts.accepted.duplicate(true)
	GuildContracts.accepted.clear()
	for index in range(GuildContracts.MAX_ACTIVE_CONTRACTS):
		GuildContracts.accepted["validation_active_%d" % index] = {}
	var cap_board := {"elyndor_heartlands":[{"id":"validation_offer","status":"available"}]}
	var prior_board_for_cap := GuildContracts.board
	GuildContracts.board = cap_board
	check(not GuildContracts.accept_contract("validation_offer"), "active commission acceptance is capped")
	GuildContracts.board = prior_board_for_cap
	GuildContracts.accepted = saved_contracts_for_cap
	var consequence_report: Dictionary = WorldLifeSimulation.apply_commission_consequence("elyndor", {"source_signal":"shortage", "commodity":"food", "title":"Validation Restock"})
	check(bool(consequence_report.get("ok", false)) and str(consequence_report.get("effect", "")).contains("food"), "completed commissions apply persistent visible regional outcomes")
	check(ElyndorRegionLife.record_discovery("validation_landmark", "Validation Landmark", "landmark", "Trace the old road toward the eastern trade route."), "curiosity discoveries are recorded and provide a journal lead")
	var validation_journal: Dictionary = ElyndorRegionLife.get_field_journal()
	check((validation_journal.get("discoveries", {}) as Dictionary).has("validation_landmark"), "discovery journal persists the landmark record")

	var world_state_before: Dictionary = WorldLifeSimulation._state.duplicate(true)
	var had_exchange_state: bool = PlayerData.stats.has("exchange")
	var exchange_state_before: Dictionary = PlayerData.stats.get("exchange", {}).duplicate(true)
	var wallet_before: int = PlayerData.gold
	var ex: Dictionary = ExchangeSystem._ex()
	ex["offers"] = []
	ex["box_gold"] = 0
	var item_id := str(ExchangeSystem.tradable_ids()[0]) if not ExchangeSystem.tradable_ids().is_empty() else ""
	check(not item_id.is_empty(), "exchange has at least one tradable item")
	if not item_id.is_empty():
		var instance := ItemDB.make(item_id, 1, 0)
		var unit_price := ExchangeSystem.fair_price(instance)
		var region_id := ExchangeSystem._growth_region_id()
		var treasury_before := float(WorldLifeSimulation.get_regional_treasury_report(region_id).get("treasury", 0.0))
		ex["offers"].append({"id":999999,"kind":"sell","item":instance,"qty":1,"left":1,"ask":1,"earned":0,"spent":0})
		ExchangeSystem._match_offers(ex)
		var treasury_after := float(WorldLifeSimulation.get_regional_treasury_report(region_id).get("treasury", 0.0))
		check(int(ex["box_gold"]) + int(round(treasury_after - treasury_before)) == unit_price, "exchange sale gold is split into player proceeds and regional growth, not destroyed")
		check(treasury_after > treasury_before, "exchange contribution reaches the regional development treasury")
		var exchange_summary: Dictionary = ExchangeSystem.economy_summary()
		check(int(exchange_summary.get("contributions", 0)) > 0, "exchange panel receives a visible sale-contribution total")
		ex["offers"] = []
		ex["box_gold"] = 0
		var buy_unit := ExchangeSystem.fair_price(instance)
		var buy_ask := buy_unit + 5
		PlayerData.gold = buy_ask
		var buy_result: Dictionary = ExchangeSystem.create_buy_offer(item_id, 1, buy_ask, 0)
		check(bool(buy_result.get("ok", false)), "exchange buy offer can reserve virtual gold")
		if bool(buy_result.get("ok", false)):
			var treasury_before_buy := float(WorldLifeSimulation.get_regional_treasury_report(region_id).get("treasury", 0.0))
			ExchangeSystem._match_offers(ex)
			var treasury_after_buy := float(WorldLifeSimulation.get_regional_treasury_report(region_id).get("treasury", 0.0))
			check(PlayerData.gold + int(ex["box_gold"]) + int(round(treasury_after_buy - treasury_before_buy)) == buy_ask, "buy offer escrow is returned or routed to regional growth without destroying gold")
			check(int((ex["offers"][0] as Dictionary).get("left", 0)) == 0, "funded buy offer fills without leaving a false outstanding balance")
		PlayerData.gold = wallet_before
	WorldLifeSimulation._state = world_state_before
	WorldLifeSimulation._persist()
	if had_exchange_state:
		PlayerData.stats["exchange"] = exchange_state_before
	else:
		PlayerData.stats.erase("exchange")

func _validate_realism_polish(world: Node3D) -> void:
	var player: Player = GameManager.player as Player
	var stage := Node3D.new()
	stage.name = "ValidationRealismStage"
	add_child(stage)
	var ground_center: Vector3 = player.global_position
	ground_center.y = GameManager.ground_height(ground_center.x, ground_center.z)
	var wildlife_position := ground_center + Vector3(18.0, 0.12, 0.0)
	var chunk_manager: ChunkManager = GameManager.chunk_manager as ChunkManager
	if chunk_manager != null and not chunk_manager.is_ground_ready(wildlife_position):
		var wildlife_chunk: Chunk = chunk_manager._start_chunk(chunk_manager._world_to_chunk(wildlife_position))
		wildlife_chunk.build_terrain_now()
	wildlife_position.y = GameManager.ground_height(wildlife_position.x, wildlife_position.z) + 0.12

	var deer := Critter.new()
	deer.kind = "deer"
	stage.add_child(deer)
	deer.global_position = wildlife_position
	deer.set_physics_process(false)
	check(deer._legs.size() == 4 and deer._knees.size() == 4, "deer rigs have four articulated legs and knees")
	check(deer._head != null and deer._tail != null and deer._body_mesh != null, "deer silhouette includes head tail and body anatomy")
	deer._flee_range = 0.01
	deer._ambient_lod.wake()
	deer._state = "graze"
	deer._timer = 20.0
	deer._hunger = 40.0
	deer._thirst = 80.0
	deer._energy = 80.0
	deer._dir = Vector3.ZERO
	deer.velocity = Vector3.ZERO
	deer._physics_process(0.2)
	check(deer._hunger > 40.3, "grazing restores wildlife hunger")
	check(deer._head.rotation.x > 0.5 and deer._head.position.z < deer._head_base_z, "grazing lowers the wildlife head toward forage")
	deer._state = "drink"
	deer._timer = 20.0
	deer._thirst = 20.0
	deer._physics_process(0.2)
	check(deer._thirst > 21.2, "drinking restores wildlife thirst")
	check(deer._head.rotation.x > 0.45 and deer._head.position.z < deer._head_base_z, "drinking lowers the wildlife head toward water")
	deer._state = "rest"
	deer._timer = 20.0
	deer._energy = 10.0
	deer._physics_process(0.2)
	check(deer._energy > 10.3, "rest restores wildlife energy")
	check(deer._body_mesh.position.y < deer._body_base_y - 0.1 and deer._knees[0].rotation.x > 1.0, "rest folds the wildlife body and legs")
	deer._state = "idle"
	deer._timer = 0.0
	deer._energy = 5.0
	deer._thirst = 10.0
	deer._hunger = 10.0
	deer._physics_process(0.016)
	check(deer._state == "rest", "exhausted wildlife prioritises rest over food and water")
	deer._state = "idle"
	deer._timer = 0.0
	deer._energy = 80.0
	deer._thirst = 80.0
	deer._hunger = 20.0
	deer._physics_process(0.016)
	check(deer._state == "graze", "hungry wildlife chooses grazing when stronger needs are met")

	var fish := Critter.new()
	fish.kind = "trout"
	stage.add_child(fish)
	fish.global_position = wildlife_position + Vector3(2.0, 0.0, 0.0)
	fish.set_physics_process(false)
	check(fish._legs.is_empty() and fish._tail != null, "fish use a tail and fins instead of quadruped legs")
	fish._t = 0.35
	fish._animate_model(0.1, 0.4)
	check(absf(fish._tail.rotation.y) > 0.01, "fish tails propel the animated body")
	var bird := Critter.new()
	bird.kind = "shorebird"
	stage.add_child(bird)
	bird.global_position = wildlife_position + Vector3(4.0, 0.0, 0.0)
	bird.set_physics_process(false)
	check(bird._wings.size() == 2 and bird._legs.size() == 2, "shorebirds have two wings and two articulated legs")

	var npc_actor: NPC = null
	for candidate in get_tree().get_nodes_in_group("npc"):
		if candidate is NPC and candidate.model != null:
			npc_actor = candidate as NPC
			break
	check(npc_actor != null, "a world NPC is available for locomotion validation")
	if npc_actor != null:
		var old_velocity: Vector3 = npc_actor.velocity
		var old_target_move: float = npc_actor.model._target_move
		npc_actor.velocity = Vector3(NPC.WALK_SPEED * 0.45, 0.0, 0.0)
		npc_actor._update_locomotion_visual()
		check(npc_actor.model._target_move > 0.4 and npc_actor.model._target_move < 0.5, "NPC locomotion preserves fractional walking speed")
		npc_actor.velocity = old_velocity
		npc_actor.model._target_move = old_target_move

	var social_model := CharacterModel.new()
	social_model.name = "ValidationSocialModel"
	stage.add_child(social_model)
	social_model.build({})
	social_model.set_process(false)
	social_model.set_motion(0.0)
	social_model.set_social_pose(true)
	for frame in range(12):
		social_model._process(0.1)
	check(social_model._social_pose > 0.9 and social_model.arm_l.rotation.x < -0.6, "social idle blends into a raised conversational gesture")

	var caravans: CaravanSystem = get_tree().get_first_node_in_group("caravans") as CaravanSystem
	check(caravans != null, "trade caravan system is installed")
	var caravan_visual: Node3D = null
	var caravan_origin := wildlife_position + Vector3(-8.0, 0.0, -4.0)
	caravan_origin.y = GameManager.ground_height(caravan_origin.x, caravan_origin.z) + 0.1
	if caravans != null:
		caravan_visual = caravans._build_caravan_visual("Validation Trade Caravan", "food", 6.0)
		stage.add_child(caravan_visual)
		var caravan_data: Dictionary = {
			"visual": caravan_visual,
			"position": caravan_origin,
			"route": [caravan_origin, caravan_origin + Vector3(0.0, 0.0, -10.0)],
			"progress": 0.25,
			"attacked": false,
		}
		caravans._update_caravan_visual(caravan_data, 0.0)
		var horse: Node3D = caravan_visual.get_node_or_null("DraftHorse") as Node3D
		check(horse != null and horse.get_meta("legs", []).size() == 4 and horse.get_meta("knees", []).size() == 4, "draft horse rig has four articulated legs and knees")
		var guards: Node3D = caravan_visual.get_node_or_null("Guards") as Node3D
		check(guards != null and guards.get_child_count() == 2, "caravan travels with two visible guards")
		if guards != null:
			var guard: Node3D = guards.get_child(0) as Node3D
			check(guard.get_meta("legs", []).size() == 2 and guard.get_meta("arms", []).size() == 2, "caravan guards have articulated walking and weapon arms")
		var wheel_nodes: Array[Node3D] = []
		for child in caravan_visual.get_children():
			if child is Node3D and child.has_meta("caravan_wheel"):
				wheel_nodes.append(child as Node3D)
		check(wheel_nodes.size() == 2, "cart has two spoked iron-rimmed wheels")
		if not wheel_nodes.is_empty() and horse != null:
			var wheel_basis: Basis = wheel_nodes[0].transform.basis
			caravan_data["position"] = caravan_origin + Vector3(0.0, 0.0, 0.62)
			caravans._update_caravan_visual(caravan_data, 0.1)
			check(is_equal_approx(float(caravan_visual.get_meta("travel_distance", 0.0)), 0.62), "caravan gait accumulates actual travelled distance")
			check(not wheel_nodes[0].transform.basis.is_equal_approx(wheel_basis), "cart wheels rotate from travelled distance rather than frame time")
			var horse_legs: Array = horse.get_meta("legs", [])
			check(not horse_legs.is_empty() and absf((horse_legs[0] as Node3D).rotation.x) > 0.01, "draft horse legs move with the cart journey")
			caravan_data["attacked"] = true
			caravans._update_caravan_visual(caravan_data, 0.1)
			if guards != null:
				var fighting_guard: Node3D = guards.get_child(0) as Node3D
				var guard_arms: Array = fighting_guard.get_meta("arms", [])
				check(guard_arms.size() == 2 and (guard_arms[1] as Node3D).rotation.x < -0.5, "guards raise their weapon arm during an ambush")
			caravan_data["attacked"] = false
			caravans._update_caravan_visual(caravan_data, 0.1)
		var route_sign: Label3D = caravan_visual.get_node_or_null("RouteSign") as Label3D
		if route_sign != null:
			var saved_player_position: Vector3 = player.global_position
			player.global_position = caravan_origin + Vector3(40.0, 0.0, 0.0)
			caravans._update_caravan_visual(caravan_data, 0.0)
			check(not route_sign.visible, "caravan route labels disappear beyond interaction distance")
			player.global_position = saved_player_position
			caravans._update_caravan_visual(caravan_data, 0.0)
			check(route_sign.visible, "caravan route labels return near the player")

	var activity_system: Node = get_tree().get_first_node_in_group("world_activities")
	var campfire = load("res://entities/world_activity.gd").new()
	campfire.name = "ValidationCampfire"
	campfire.activity_kind = "campfire"
	stage.add_child(campfire)
	campfire.global_position = ground_center + Vector3(3.0, 0.1, 2.0)
	if activity_system != null:
		var activity_rng := RandomNumberGenerator.new()
		activity_rng.seed = 412
		activity_system.call("_build_activity_visual", campfire, "campfire", "Ember Camp", Color(1.0, 0.48, 0.16), activity_rng)
	check(campfire.get_child_count() >= 18, "campfire prop includes a stone ring crossed logs flame light smoke and sparks")
	check(str(campfire.get_prompt()).contains("Ember Camp") and str(campfire.get_prompt()).contains("Cook a meal"), "world activity prompts combine location and action")
	campfire._process(0.1)
	var activity_label: Label3D = campfire.get_node_or_null("ActivityLabel") as Label3D
	var campfire_smoke: CPUParticles3D = campfire.get_node_or_null("CampfireSmoke") as CPUParticles3D
	var campfire_light: OmniLight3D = campfire.get_node_or_null("ActivityLight") as OmniLight3D
	check(activity_label != null and activity_label.visible and campfire_smoke != null and campfire_smoke.emitting, "nearby world activities show contextual labels and living fire effects")
	var saved_activity_player_position: Vector3 = player.global_position
	player.global_position = campfire.global_position + Vector3(50.0, 0.0, 0.0)
	campfire._process(0.1)
	check(activity_label != null and not activity_label.visible and campfire_smoke != null and not campfire_smoke.emitting and campfire_light != null and not campfire_light.visible, "distant world activity labels lights and particles sleep")
	player.global_position = saved_activity_player_position
	campfire._process(0.1)

	var audio: AudioDirector = get_tree().get_first_node_in_group("audio") as AudioDirector
	check(audio != null and audio._players.size() == 6, "audio director builds six environment beds")
	if audio != null:
		var ambience_ok := true
		for id in audio._players:
			var ambience_player: AudioStreamPlayer = audio._players[id] as AudioStreamPlayer
			var wav := ambience_player.stream as AudioStreamWAV
			ambience_ok = ambience_ok and wav != null and wav.stereo and wav.mix_rate == 22050 and wav.data.size() == 22050 * 4 * 4 and wav.loop_mode == AudioStreamWAV.LOOP_FORWARD and wav.loop_end == 22050 * 4
		check(ambience_ok, "ambience beds are seamless four-second stereo loops")
		var sfx_position := ground_center + Vector3.UP
		audio.play_sfx("hit_stone", -30.0, sfx_position)
		var spatial_sfx := audio.get_child(audio.get_child_count() - 1) as AudioStreamPlayer3D
		check(spatial_sfx != null and spatial_sfx.max_distance == 22.0 and spatial_sfx.global_position.distance_to(sfx_position) < 0.01, "material impacts use positioned three-dimensional audio")
		check(spatial_sfx != null and spatial_sfx.stream is AudioStreamWAV and (spatial_sfx.stream as AudioStreamWAV).data.size() > 0, "spatial impacts contain generated audio samples")
		if spatial_sfx != null:
			spatial_sfx.stop()
			spatial_sfx.queue_free()

	var hud: PlayerHUD = world.get_node_or_null("PlayerHUD") as PlayerHUD
	check(hud != null, "polished feedback HUD is present")
	if hud != null:
		var old_hurt: float = hud._hurt_pulse
		var old_hit: float = hud._hit_marker
		var old_hud_idle: float = hud._hud_idle
		var old_chrome_alpha: float = hud._hud_chrome_alpha
		var old_combo_flash: float = hud._combo_flash
		var old_overlay_alpha: float = hud._hurt_overlay.modulate.a if hud._hurt_overlay != null else 0.0
		var old_minimap_alpha: float = hud.minimap.modulate.a
		var old_tracker_alpha: float = hud.tracker_box.modulate.a
		var old_log_alpha: float = hud.log_box.modulate.a
		var old_guidance_alpha: float = hud.quest_guidance_label.modulate.a
		var old_player_velocity: Vector3 = player.velocity
		var old_attack_hold: float = player._attack_hold_t
		var old_combo_count: int = player._combat_combo_count
		var old_combo_timer: float = player._combat_combo_timer
		check(hud._crosshair_lines.size() == 4 and hud._hurt_overlay != null, "HUD builds a four-tick crosshair and radial hurt vignette")
		hud._hurt_pulse = 0.0
		hud._hit_marker = 0.0
		hud._on_entity_damaged(player, 18.0, null)
		hud._on_entity_damaged(stage, 8.0, player)
		hud._process(0.016)
		check(hud._hurt_pulse > 0.0 and hud._hurt_overlay.modulate.a > 0.0, "player damage raises a restrained hurt vignette")
		check(hud._hit_marker > 0.0 and hud._crosshair_lines[0].color.a > 0.8, "landing a hit brightens the crosshair confirmation")
		player.velocity = Vector3.ZERO
		player._attack_hold_t = 0.0
		player._combat_combo_count = 0
		player._combat_combo_timer = 0.0
		hud._combo_flash = 0.0
		hud._process(0.016)
		var resting_gap: float = -hud._crosshair_lines[0].position.y
		player._attack_hold_t = 0.8
		hud._process(0.016)
		check(-hud._crosshair_lines[0].position.y > resting_gap + 3.0, "heavy-attack charge visibly spreads the crosshair")
		hud._hud_idle = 11.0
		hud._hud_chrome_alpha = 1.0
		hud._update_hud_chrome(0.2, true)
		check(hud._hud_chrome_alpha < 0.7 and hud.minimap.modulate.a < 0.7, "idle secondary HUD chrome fades without hiding essential status")
		check(hud.status_panel.modulate.a > 0.9, "essential player status remains readable while secondary chrome fades")
		hud._update_hud_chrome(1.0, false)
		check(hud._hud_idle == 0.0 and hud.minimap.modulate.a > 0.9, "secondary HUD chrome returns when player input resumes")
		hud._hurt_pulse = old_hurt
		hud._hit_marker = old_hit
		hud._hud_idle = old_hud_idle
		hud._hud_chrome_alpha = old_chrome_alpha
		hud._combo_flash = old_combo_flash
		player.velocity = old_player_velocity
		player._attack_hold_t = old_attack_hold
		player._combat_combo_count = old_combo_count
		player._combat_combo_timer = old_combo_timer
		if hud._hurt_overlay != null:
			hud._hurt_overlay.modulate.a = old_overlay_alpha
		hud.minimap.modulate.a = old_minimap_alpha
		hud.tracker_box.modulate.a = old_tracker_alpha
		hud.log_box.modulate.a = old_log_alpha
		hud.quest_guidance_label.modulate.a = old_guidance_alpha

	var feedback: CombatFeedback = CombatFeedback
	var camera_pivot: Node3D = player.get_node_or_null("CameraPivot") as Node3D
	check(camera_pivot != null, "player camera pivot is available for shake validation")
	if camera_pivot != null:
		var old_shake: float = feedback._shake
		var old_shake_dir: Vector3 = feedback._shake_dir
		var old_camera_pivot: Node3D = feedback._camera_pivot
		var old_shake_offset: Vector3 = feedback._shake_offset
		var old_pivot_position: Vector3 = camera_pivot.position
		feedback._camera_pivot = camera_pivot
		feedback._shake_offset = Vector3.ZERO
		feedback._shake = 0.2
		feedback._shake_dir = Vector3.RIGHT
		feedback._apply_camera_shake()
		check(feedback._shake_offset.length() > 0.01, "combat feedback applies a temporary camera shake")
		feedback._shake = 0.0
		feedback._apply_camera_shake()
		check(feedback._shake_offset.is_zero_approx() and camera_pivot.position.distance_to(old_pivot_position) < 0.001, "camera shake fully recovers without permanent drift")
		feedback._shake = old_shake
		feedback._shake_dir = old_shake_dir
		feedback._camera_pivot = old_camera_pivot
		feedback._shake_offset = old_shake_offset
		camera_pivot.position = old_pivot_position

	fish.visible = false
	social_model.visible = false
	deer.global_position = caravan_origin + Vector3(4.0, 0.0, 3.0)
	deer.global_position.y = GameManager.ground_height(deer.global_position.x, deer.global_position.z) + 0.12
	bird.global_position = caravan_origin + Vector3(5.5, 0.0, 1.5)
	bird.global_position.y = GameManager.ground_height(bird.global_position.x, bird.global_position.z) + 0.12
	campfire.global_position = caravan_origin + Vector3(-3.0, 0.0, 2.0)
	campfire.global_position.y = GameManager.ground_height(campfire.global_position.x, campfire.global_position.z) + 0.1
	deer._state = "idle"
	deer._timer = 20.0
	deer._animate_model(0.1, 0.0)
	campfire._process(0.1)
	var previous_camera: Camera3D = get_viewport().get_camera_3d()
	var shot_camera := Camera3D.new()
	shot_camera.name = "ValidationRealismCamera"
	shot_camera.fov = 55.0
	shot_camera.far = 500.0
	stage.add_child(shot_camera)
	shot_camera.global_position = caravan_origin + Vector3(9.0, 3.8, 8.5)
	shot_camera.look_at(caravan_origin + Vector3(0.0, 1.0, -0.3))
	shot_camera.current = true
	await capture("12a_caravan_wildlife", true)
	shot_camera.global_position = campfire.global_position + Vector3(2.6, 1.6, 2.8)
	shot_camera.look_at(campfire.global_position + Vector3(0.0, 0.45, 0.0))
	await capture("12b_campfire_detail", true)
	if previous_camera != null:
		previous_camera.current = true
	stage.queue_free()
	await get_tree().process_frame

func _validate_waterfall_landmark(world: Node3D) -> void:
	var environment: Node3D = world.get_node_or_null("EnvironmentalExploration") as Node3D
	check(environment != null, "overworld includes its authored waterfall landmark")
	if environment == null:
		return
	var fall: MeshInstance3D = environment.get_node_or_null("ElyndorHeartlands_WaterfallSheet") as MeshInstance3D
	var veil: MeshInstance3D = environment.get_node_or_null("WaterfallFineVeil") as MeshInstance3D
	var feeder: MeshInstance3D = environment.get_node_or_null("WaterfallFeederStream") as MeshInstance3D
	var plunge: MeshInstance3D = environment.get_node_or_null("WaterfallPlungePool") as MeshInstance3D
	check(fall != null and fall.mesh is ArrayMesh, "waterfall sheet has a generated mesh resource")
	check(veil != null and veil.mesh is ArrayMesh, "waterfall veil has a generated mesh resource")
	check(feeder != null and feeder.mesh != null and plunge != null and plunge.mesh != null, "waterfall feeder and plunge pool have valid meshes")
	if fall != null and fall.mesh is ArrayMesh:
		var material: ShaderMaterial = fall.material_override as ShaderMaterial
		check(material != null and material.shader != null, "waterfall sheet has a valid shader material")
		var vertices: PackedVector3Array = fall.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var lowest_y: float = INF
		var highest_y: float = -INF
		for vertex in vertices:
			lowest_y = minf(lowest_y, vertex.y + fall.position.y)
			highest_y = maxf(highest_y, vertex.y + fall.position.y)
		check(lowest_y <= Constants.WATER_LEVEL + 0.1 and highest_y >= 8.3, "waterfall sheet spans plunge-pool height to the cliff lip")
	if feeder != null and fall != null:
		var feeder_end_z: float = feeder.position.z + feeder.scale.z
		check(absf(feeder_end_z - fall.position.z) < 0.2, "feeder stream reaches waterfall sheet without a visible gap")

func _validate_slime_colonies(world: Node3D) -> void:
	var spawner: EnemySpawner = world.get_node_or_null("EnemySpawner") as EnemySpawner
	check(spawner != null, "overworld includes the slime colony spawner")
	if spawner == null:
		return
	check(spawner._colonies.size() == spawner.COLONY_COUNT, "slime habitats establish all planned colonies")
	check(spawner._alive <= spawner.max_enemies, "initial colony population respects the global enemy cap")
	var initial_total := 0
	for colony in spawner._colonies:
		var population: int = int(colony.get("alive", 0))
		initial_total += population
		check(population == spawner.colony_size, "each slime colony starts at its intended group size")
		for slime_variant in spawner.get_children():
			if not slime_variant is Slime or int(slime_variant.get_meta("slime_colony", -1)) != spawner._colonies.find(colony):
				continue
			var slime := slime_variant as Slime
			var distance := Vector2(slime.global_position.x, slime.global_position.z).distance_to(colony["center"])
			check(distance <= spawner.COLONY_MEMBER_RADIUS, "colony member spawns inside its readable habitat bounds")
			check(not spawner._near_any_settlement(Vector2(slime.global_position.x, slime.global_position.z)), "slime colony remains outside settlement safe zones")
	check(initial_total == spawner._alive, "tracked colony populations match spawned enemies")
	var original_cap: int = spawner.max_enemies
	spawner.max_enemies = initial_total
	check(not spawner._spawn(), "colony spawner refuses population above configured global cap")
	spawner.max_enemies = original_cap
	if spawner.get_child_count() == 0:
		return
	var dead_slime: Slime = null
	for child in spawner.get_children():
		if child is Slime:
			dead_slime = child
			break
	if dead_slime == null:
		check(false, "colony spawned enemies are present for respawn validation")
		return
	var dead_colony: int = int(dead_slime.get_meta("slime_colony", -1))
	spawner.respawn_delay = 0.05
	dead_slime.health.take_damage(dead_slime.health.current_health + 1.0, GameManager.player)
	check(spawner._alive == initial_total - 1 and int(spawner._colonies[dead_colony]["alive"]) == spawner.colony_size - 1, "slime death updates global and colony populations")
	await get_tree().create_timer(0.12).timeout
	check(spawner._alive == initial_total and int(spawner._colonies[dead_colony]["alive"]) == spawner.colony_size, "colony respawns a defeated slime after its delay")
	spawner.respawn_delay = 22.0

func _validate_bank_exchange_access() -> void:
	var original: Dictionary = PlayerData.to_dict().duplicate(true)
	check(get_node_or_null("/root/ExchangeSystem") == ExchangeSystem, "bank and exchange are registered as an autoload")
	check(ExchangeSystem.available(), "bank and exchange are available in the offline playable world")
	check(UIStack.depth() == 0, "bank hotkey test starts with no modal blocking input")
	PlayerData.reset_new_game()
	PlayerData.gold = 1000
	PlayerData.add_item("iron_ore", 4)
	var f1 := InputEventKey.new()
	f1.pressed = true
	f1.keycode = KEY_F1
	f1.physical_keycode = KEY_F1
	ExchangeSystem._input(f1)
	await get_tree().process_frame
	var panel: ExchangePanel = ExchangeSystem._panel as ExchangePanel
	check(panel != null and panel.is_open and panel.visible, "F1 opens the visible bank panel during play")
	if panel != null and panel.is_open:
		check(panel.tab == "bank" and panel._pack_box != null and panel._bank_box != null, "opened bank tab builds backpack and storage controls")
		var inventory_slot: int = -1
		for i in range(PlayerData.slots.size()):
			if str(PlayerData.item_at(i).get("id", "")) == "iron_ore":
				inventory_slot = i
				break
		check(inventory_slot >= 0, "test item is present in the backpack")
		if inventory_slot >= 0:
			var deposited: Dictionary = ExchangeSystem.bank_deposit(inventory_slot, 2)
			check(bool(deposited.get("ok", false)) and int(deposited.get("moved", 0)) == 2, "bank panel action deposits a partial item stack")
			var bank_save: Dictionary = PlayerData.to_dict().duplicate(true)
			PlayerData.reset_new_game()
			PlayerData.from_dict(bank_save)
			var restored_bank: Array = ExchangeSystem.bank_slots()
			var bank_wood: int = 0
			for entry in restored_bank:
				if str((entry as Dictionary).get("id", "")) == "iron_ore":
					bank_wood += int((entry as Dictionary).get("count", 0))
			var pack_wood: int = 0
			for entry in PlayerData.slots:
				if str((entry as Dictionary).get("id", "")) == "iron_ore":
					pack_wood += int((entry as Dictionary).get("count", 0))
			check(bank_wood == 2 and pack_wood == 2, "bank contents and remaining pack items survive PlayerData save/load")
			var bank_index: int = -1
			for i in range(restored_bank.size()):
				if str((restored_bank[i] as Dictionary).get("id", "")) == "iron_ore":
					bank_index = i
					break
			if bank_index >= 0:
				var withdrawn: Dictionary = ExchangeSystem.bank_withdraw(bank_index, 1)
				check(bool(withdrawn.get("ok", false)) and int(withdrawn.get("moved", 0)) == 1, "bank withdrawal returns an item to the backpack")
		panel.open("market")
		check(panel.tab == "market" and panel._list_box != null and panel._offers_box != null, "Exchange tab builds the market, offers and collection interface")
		var tradable: Array[String] = ExchangeSystem.tradable_ids()
		if not tradable.is_empty():
			var gold_before: int = PlayerData.gold
			var buy_offer: Dictionary = ExchangeSystem.create_buy_offer(tradable[0], 1, 10)
			check(bool(buy_offer.get("ok", false)) and PlayerData.gold == gold_before - 10, "market buy order reserves wallet gold as escrow")
			if bool(buy_offer.get("ok", false)):
				var escrow_save: Dictionary = PlayerData.to_dict().duplicate(true)
				var expected_wallet: int = PlayerData.gold
				PlayerData.from_dict(escrow_save)
				var persisted_offers: Array = ExchangeSystem.offers()
				check(PlayerData.gold == expected_wallet and persisted_offers.size() == 1 and int((persisted_offers[0] as Dictionary).get("ask", 0)) == 10, "wallet balance and outstanding buy-order escrow survive save/load")
				var offer_id: int = int((persisted_offers[0] as Dictionary).get("id", -1))
				var cancelled: Dictionary = ExchangeSystem.cancel_offer(offer_id)
				check(bool(cancelled.get("ok", false)) and int(ExchangeSystem._ex().get("box_gold", 0)) == 10, "cancelling a buy order moves reserved gold to the collection box")
				var collected: Dictionary = ExchangeSystem.collect_box()
				check(bool(collected.get("ok", false)) and PlayerData.gold == gold_before, "collecting escrow restores virtual gold to the wallet")
	ExchangeSystem._input(f1)
	await get_tree().process_frame
	if panel != null:
		check(not panel.is_open and not panel.visible, "F1 closes the bank and exchange panel")
	PlayerData.from_dict(original)

func _validate_destructible_world(world: Node3D) -> void:
	var player: Player = GameManager.player
	var original_position: Vector3 = player.global_position
	var origin := Vector3(-1000.0, GameManager.chunk_manager.get_height(-1000.0, -1000.0) + 0.4, -1000.0)
	var make_prop := func(id: String, material: String, shape: String, size: Vector3, extra: Dictionary = {}) -> Node3D:
		var prop := DestructiblePropScript.new()
		var config: Dictionary = {"id": id, "name": id, "material": material, "shape": shape, "size": size, "color": Color(0.6, 0.5, 0.4)}
		config.merge(extra, true)
		prop.configure(config)
		prop.position = origin
		add_child(prop)
		return prop
	var wood: Node3D = make_prop.call("validation:wood_mass", "wood", "crate", Vector3.ONE, {"fill_fraction": 0.06})
	var stone: Node3D = make_prop.call("validation:stone_mass", "stone", "boulder", Vector3.ONE)
	var metal: Node3D = make_prop.call("validation:metal_mass", "metal", "crate", Vector3.ONE)
	var bottle: Node3D = make_prop.call("validation:bottle_mass", "glass", "bottle", Vector3.ONE, {"mass": 0.8})
	check(wood is RigidBody3D and is_equal_approx((wood as RigidBody3D).mass, 39.0), "hollow wood mass follows density, volume and fill fraction")
	check(stone is RigidBody3D and (stone as RigidBody3D).mass > (wood as RigidBody3D).mass * 30.0, "stone is substantially heavier than hollow wood (wood=%s stone=%s)" % [str((wood as RigidBody3D).mass), str((stone as RigidBody3D).mass)])
	check(metal is RigidBody3D and (metal as RigidBody3D).mass > (stone as RigidBody3D).mass, "metal is denser than stone")
	check(bottle is RigidBody3D and is_equal_approx((bottle as RigidBody3D).mass, 0.8), "small glass objects can use an Earth-like mass override")
	for prop in [wood, stone, metal, bottle]:
		prop.queue_free()
	await get_tree().process_frame
	player.global_position = origin + Vector3(400.0, 0.0, 0.0)
	var glass: Node3D = make_prop.call("validation:glass_fracture", "glass", "bottle", Vector3(0.3, 0.3, 0.3), {"drop": "wood_log", "quantity": 2})
	var record: Dictionary = DestructibleWorld.get_record("validation:glass_fracture")
	var destruction_events: Array[int] = [0]
	var event_sink := func(_id: String, _record: Dictionary) -> void:
		destruction_events[0] += 1
	DestructibleWorld.prop_destroyed.connect(event_sink)
	var inventory_before: int = PlayerData.count_item("wood_log")
	check(not DestructibleWorld.has_viewer(glass.global_position), "a prop with no nearby player or NPC has no visual viewer")
	var npc_viewer := Node3D.new()
	add_child(npc_viewer)
	npc_viewer.add_to_group("npc")
	npc_viewer.global_position = origin
	check(DestructibleWorld.has_viewer(glass.global_position), "an autonomous NPC counts as a nearby visual observer")
	var player_in_group: bool = player.is_in_group("player")
	var local_player: Variant = GameManager.player
	player.remove_from_group("player")
	GameManager.player = null
	var director: Node = get_tree().get_first_node_in_group("world_detail_director")
	if director != null:
		director.call("_refresh_anchors")
	check(director != null and int(director.call("nearest_player_distance", glass.global_position)) == 0, "NPCs become local streaming anchors when no player exists")
	var business_tick: float = float(LivingWorldSystem.get("_business_tick"))
	LivingWorldSystem.set("_business_tick", 0.0)
	LivingWorldSystem._process(1.0)
	check(float(LivingWorldSystem.get("_business_tick")) > 0.0, "authoritative NPC life simulation advances without a local player")
	LivingWorldSystem.set("_business_tick", business_tick)
	GameManager.player = local_player
	if player_in_group:
		player.add_to_group("player")
	if director != null:
		director.call("_refresh_anchors")
	npc_viewer.visible = false
	var low_report: Dictionary = DestructibleWorld.apply_impact("validation:glass_fracture", 1.0, glass.global_position, Vector3.FORWARD, 0)
	check(bool(low_report.get("damaged", false)) and not bool(low_report.get("broken", false)), "a small impact causes cumulative stress damage without shattering")
	var break_report: Dictionary = DestructibleWorld.apply_impact("validation:glass_fracture", 1200.0, glass.global_position, Vector3.FORWARD, 1)
	check(bool(break_report.get("broken", false)), "a concentrated energetic impact shatters glass")
	check(not glass.visible and not DestructibleWorld._presentations.has("validation:glass_fracture"), "unobserved destruction persists without creating debris or remnants")
	check(bool(DestructibleWorld.get_state("validation:glass_fracture").get("broken", false)), "broken state is stored while no player is nearby")
	check(PlayerData.count_item("wood_log") == inventory_before + 2, "the authoritative break grants its material reward once")
	DestructibleWorld._restore_record_state(record)
	DestructibleWorld._restore_record_state(record)
	check(destruction_events[0] == 1 and PlayerData.count_item("wood_log") == inventory_before + 2, "unchanged replicated state does not repeat break processing or loot (events=%d before=%d after=%d)" % [destruction_events[0], inventory_before, PlayerData.count_item("wood_log")])
	npc_viewer.visible = true
	DestructibleWorld._update_presentations()
	check(DestructibleWorld._presentations.has("validation:glass_fracture"), "a nearby NPC activates the broken remnant without player interaction")
	npc_viewer.visible = false
	check(not DestructibleWorld.has_viewer(glass.global_position), "a sleeping or hidden NPC does not keep distant destruction presentation active")
	DestructibleWorld._update_presentations()
	check(not DestructibleWorld._presentations.has("validation:glass_fracture"), "remnants are released when the last nearby NPC sleeps")
	npc_viewer.visible = true
	var remote_viewer := Node3D.new()
	add_child(remote_viewer)
	remote_viewer.add_to_group("player")
	remote_viewer.global_position = origin
	DestructibleWorld._update_presentations()
	check(DestructibleWorld._presentations.has("validation:glass_fracture"), "a remote player group member activates the broken remnant")
	var remote_presentation: Dictionary = DestructibleWorld._presentations.get("validation:glass_fracture", {})
	check(not bool(remote_presentation.get("dynamic", true)), "returning after an unobserved break creates only a lightweight static remnant")
	npc_viewer.visible = false
	remote_viewer.global_position = origin + Vector3(400.0, 0.0, 0.0)
	DestructibleWorld._update_presentations()
	check(not DestructibleWorld._presentations.has("validation:glass_fracture"), "leaving the cleanup radius removes the remote remnant")
	player.global_position = origin + Vector3(2.0, 0.0, 0.0)
	DestructibleWorld._update_presentations()
	check(DestructibleWorld._presentations.has("validation:glass_fracture"), "a returning local player recreates the broken remnant")
	glass.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	check(DestructibleWorld.get_record("validation:glass_fracture").is_empty(), "unloading a prop releases its runtime registration")
	check(bool(DestructibleWorld.get_state("validation:glass_fracture").get("broken", false)), "unloaded fracture state remains authoritative in shared storage")
	var restored_glass: Node3D = make_prop.call("validation:glass_fracture", "glass", "bottle", Vector3(0.3, 0.3, 0.3), {"drop": "wood_log", "quantity": 2})
	check(not restored_glass.visible and PlayerData.count_item("wood_log") == inventory_before + 2, "re-registering a destroyed prop restores its broken state without duplicate loot")
	await get_tree().process_frame
	var restored_shape: CollisionShape3D = restored_glass.get_node_or_null("CollisionShape3D") as CollisionShape3D
	check(restored_shape != null and restored_shape.disabled, "broken props have collision disabled after deferred state is applied")
	var clay: Node3D = make_prop.call("validation:clay_fracture", "clay", "pot", Vector3(0.45, 0.55, 0.45), {"mass": 2.4})
	var clay_report: Dictionary = DestructibleWorld.apply_impact("validation:clay_fracture", 1000.0, clay.global_position, Vector3.UP, 0)
	check(bool(clay_report.get("broken", false)), "clay shatters at a lower practical impact energy than masonry")
	var clay_presentation: Dictionary = DestructibleWorld._presentations.get("validation:clay_fracture", {})
	check(bool(clay_presentation.get("dynamic", false)), "a nearby fresh break creates temporary dynamic fracture debris")
	var debris_count: int = 0
	if is_instance_valid(clay_presentation.get("dynamic_root")):
		for child in (clay_presentation["dynamic_root"] as Node3D).get_children():
			if child is RigidBody3D:
				debris_count += 1
	check(debris_count >= 3, "dynamic fracture pieces are real rigid bodies with collision")
	DestructibleWorld.prop_destroyed.disconnect(event_sink)
	for id in ["validation:glass_fracture", "validation:clay_fracture"]:
		DestructibleWorld.unregister_prop(id, DestructibleWorld.get_record(id).get("node"))
		DestructibleWorld._request_times.erase(id)
		MMORPGWorldState.world_state["destructibles"].erase(id)
	for prop in [restored_glass, clay]:
		prop.queue_free()
	remote_viewer.queue_free()
	npc_viewer.queue_free()
	PlayerData.remove_item("wood_log", 2)
	player.global_position = original_position
	await get_tree().process_frame
	var fixture_presentations: bool = DestructibleWorld._presentations.has("validation:glass_fracture") or DestructibleWorld._presentations.has("validation:clay_fracture")
	check(not fixture_presentations, "destruction fixtures clean up their visual presentations")
	var stress: Dictionary = DestructibleWorld.impact_assessment(200.0, 1.0, DestructibleWorld.CONTACT_STRESS_DISTANCE, 100000.0)
	check(float(stress["stress_ratio"]) > 0.9 and float(stress["damage_multiplier"]) > float(DestructibleWorld.impact_assessment(200.0, 1.0, 0.2, 100000.0)["damage_multiplier"]), "focused contact pressure increases material damage")

func _validate_polish_features(world: Node3D) -> void:
	var player: Player = GameManager.player
	var hud: PlayerHUD = world.get_node_or_null("PlayerHUD") as PlayerHUD
	check(hud != null, "player HUD is present")
	if hud != null:
		hud._on_health_changed(110.7, 110.7)
		check(hud.health_label.text == "111 / 111", "fractional max health cannot display above itself")
		hud._on_health_changed(player.health.current_health, player.health.max_health)
	var yard := Rect2(-29.0, -9.0, 12.0, 10.0)
	var ambient := world.get_node_or_null("AmbientLife") as AmbientLife
	check(ambient != null, "overworld includes ambient life")
	var chickens_total := 0
	var chickens_in_yard := 0
	if ambient != null:
		for critter in ambient.get_children():
			if critter is Critter and (critter as Critter).kind == "chicken":
				chickens_total += 1
				if yard.grow(0.5).has_point(Vector2(critter.global_position.x, critter.global_position.z)):
					chickens_in_yard += 1
	check(chickens_total >= 12, "ambient life stocks the village with chickens")
	check(chickens_in_yard >= 2, "the fenced hen yard holds wandering chickens")
	var dungeon: DungeonSystem = world.get_node("DungeonSystem") as DungeonSystem
	var entrance: Area3D = dungeon._entrance
	check(entrance != null and entrance.is_inside_tree(), "dungeon entrance is built in the overworld")
	if entrance != null:
		var flat := Vector2(entrance.global_position.x, entrance.global_position.z)
		check(not yard.grow(0.5).has_point(flat), "dungeon entrance no longer stands inside the stable yard")
		check(flat.distance_to(TerrainNoise.VILLAGE_CENTER) < SettlementWall.RING_RADIUS - 2.0, "dungeon entrance stays inside the village wall ring")
		check(absf(flat.distance_to(TerrainNoise.VILLAGE_CENTER) - SettlementWall.RING_RADIUS) > 2.0, "dungeon entrance is clear of the wall ring itself")
		check(entrance.global_position.y > Constants.WATER_LEVEL + 0.2, "dungeon entrance stands on dry ground")
		var sign_label: Label3D = null
		for child in entrance.get_children():
			if child is Label3D:
				sign_label = child
				break
		check(sign_label != null and sign_label.outline_size >= 12, "dungeon entrance sign is outlined against the sky")
	var previous_camera: Camera3D = get_viewport().get_camera_3d()
	var story: Node = world.get_node_or_null("StoryLayer")
	if story != null:
		story._queue.clear()
		story._showing = false
		if story._card != null:
			story._card.visible = false
	var shot_camera := Camera3D.new()
	shot_camera.fov = 70.0
	world.add_child(shot_camera)
	shot_camera.global_position = Vector3(-23.0, 8.5, 2.5)
	shot_camera.look_at(Vector3(-23.0, 0.6, -4.5))
	shot_camera.current = true
	await capture("07_hen_yard")
	shot_camera.global_position = Vector3(-28.0, 4.5, 2.0)
	shot_camera.look_at(Vector3(-35.0, 1.6, -6.0))
	await capture("08_dungeon_portal")
	shot_camera.queue_free()
	if previous_camera != null:
		previous_camera.current = true
	hud = world.get_node_or_null("PlayerHUD") as PlayerHUD
	check(hud != null, "player HUD is present in the playable world")
	if hud != null and player != null:
		hud._process(0.016)
		check(hud.guard_bar.show_percentage == false and hud.guard_label.text.contains("/"), "guard bar shows a numeric readout instead of a percentage fill")
		check(hud.guard_label.text == "%d / %d" % [roundi(player.guard_stamina), roundi(player.guard_stamina_max())], "guard readout matches current stamina")
		check(hud.spirit_label.text.contains("/"), "spiritual energy carries a numeric readout")
		var cultivation_known: bool = CultivationDiscovery.is_cultivation_unlocked()
		check(hud.spirit_bar.visible == cultivation_known, "spiritual energy stays hidden until cultivation is discovered")
		check(not cultivation_known, "a fresh adventurer has not yet discovered cultivation")
		check(hud.boss_hp_label != null, "boss panel carries a numeric health readout")
		check(hud._hint_text().find("Run") == -1, "HUD controls no longer advertise a sprint")
	if player != null:
		var has_run_speed := false
		for prop in player.get_property_list():
			if str(prop.name) == "run_speed":
				has_run_speed = true
		check(not has_run_speed, "player no longer exposes a separate sprint speed")
		var constants := load("res://core/constants.gd") as Script
		check(constants != null and not constants.get_script_constant_map().has("PLAYER_RUN_SPEED"), "uncapped sprint constant is removed")
		var hp_before: float = player.health.current_health
		check(Player.FALL_SAFE_HEIGHT >= 3.0, "fall damage has a survivable drop threshold")
		player._apply_fall_impact(11.0)
		var fall_damage: float = hp_before - player.health.current_health
		check(fall_damage > 0.5, "landing from a deadly height applies fall damage")
		check(fall_damage < player.health.max_health * 0.5, "agility and constitution soften the fall")
		# The harness freezes world processing, so the flash tween can never step
		# here; verify the hit flash is fully snapshotted and reversible instead.
		check(player.model._flash_saved.size() == player.model._mats.size(), "fall damage flashes every body material")
		player.model._restore_flash()
		player.health.current_health = hp_before
		check(player.model != null and player.model.has_method("play_landing"), "player model exposes a landing animation")
		if player.model != null:
			player.model.play_landing(1.0)
			check(player.model._land_t >= 0.0, "hard landing triggers the crouch animation")
			player.model._land_t = -1.0
			player.model._land_strength = 1.0
	var fishing: FishingSystem = world.get_node("FishingSystem") as FishingSystem
	check(fishing != null, "fishing session is part of the playable world")
	if fishing != null and player != null:
		var spot := _find_shore_point(fishing._noise)
		check(spot != Vector2.ZERO, "a riverbank near the village can be fished")
		if spot != Vector2.ZERO:
			var old_pos: Vector3 = player.global_position
			var had_rod: int = PlayerData.count_item("fishing_rod")
			PlayerData.add_item("fishing_rod", 1)
			player.global_position = Vector3(spot.x, player.global_position.y, spot.y)
			fishing.try_fish(player)
			check(fishing.fishing_active and fishing.fishing_phase == "waiting", "casting enters the fishing minigame")
			if fishing._fish_ui != null and fishing._fish_ui.get_child_count() > 0:
				var fish_panel := fishing._fish_ui.get_child(0) as PanelContainer
				var fish_style: StyleBox = fish_panel.get_theme_stylebox("panel") if fish_panel != null else null
				check(fish_style is StyleBoxFlat and (fish_style as StyleBoxFlat).border_width_left >= 2, "fishing HUD shares the game's framed panel style")
			else:
				check(false, "fishing HUD is raised with the session")
			if fishing.fishing_active:
				fishing.fishing_phase = "bite"
				var click := InputEventMouseButton.new()
				click.button_index = MOUSE_BUTTON_LEFT
				click.pressed = true
				fishing._input(click)
				check(fishing.fishing_phase == "fight", "clicking during a bite sets the hook")
				await get_tree().process_frame
				if fishing._track != null:
					fishing._track.size = Vector2(440, 56)
					var rect: Rect2 = fishing._track.get_global_rect()
					var motion := InputEventMouseMotion.new()
					motion.position = rect.position + Vector2(rect.size.x * 0.85, rect.size.y * 0.5)
					fishing._input(motion)
					check(fishing._rod_x > 0.8, "moving the mouse slides the rod along the reel track")
				fishing.line_tension = 0.1
				fishing.reel_progress = 0.0
				for i in range(4):
					fishing._fish_x = fishing._rod_x
					fishing._update_fight(0.25, true)
				check(fishing.reel_progress > 0.0 and fishing.line_tension > 0.1, "holding the left button reels the fish in and builds tension")
				# The fall-damage flash was restored above; the capture must show true colours.
				var flash_tint := false
				for model_mat in player.model._mats:
					if model_mat is StandardMaterial3D and model_mat.emission_enabled \
						and model_mat.emission.r > 0.8 and model_mat.emission.g < 0.35 and model_mat.emission.b < 0.35 \
						and model_mat.emission_energy_multiplier > 0.4:
						flash_tint = true
				check(not flash_tint, "damage flash restores true colours instead of leaving a tinted body")
				fishing.line_tension = 0.1
				fishing.reel_progress = 0.0
				fishing._fish_x = fishing._rod_x
				fishing._update_fishing_ui()
				await capture("09_fishing_reel")
				fishing._fish_x = fishing._rod_x
				fishing.reel_progress = 0.99
				fishing._update_fight(0.25, true)
				check(not fishing.fishing_active, "landing the fish closes the minigame")
			if fishing.fishing_active:
				fishing._end_fishing(false, "validation cleanup")
			player.global_position = old_pos
			if had_rod <= 0:
				PlayerData.remove_item("fishing_rod", 1)
		# Death must cut the line rather than leaving the reel locked over the death screen.
		fishing.fishing_active = true
		fishing.fishing_phase = "waiting"
		GameManager.push_ui_lock()
		check(not GameManager.can_open_ui(), "an active fishing session holds the UI lock")
		EventBus.player_died.emit("combat")
		check(not fishing.fishing_active and GameManager.can_open_ui(), "death cancels fishing and releases its UI lock")
	var kitchen = get_tree().get_first_node_in_group("interactive_professions")
	check(kitchen != null, "cooking and forging activities are available")
	check(GameServices.has_method("quit_to_title"), "a retired character can return to the title screen")
	if kitchen != null:
		var left := InputEventMouseButton.new()
		left.button_index = MOUSE_BUTTON_LEFT
		left.pressed = true
		var right := InputEventMouseButton.new()
		right.button_index = MOUSE_BUTTON_RIGHT
		right.pressed = true
		kitchen.active = true
		kitchen.phase = "prepare"
		kitchen.prep = 0.0
		kitchen.action_count = 0
		kitchen._input(left)
		kitchen._input(right)
		check(kitchen.action_count == 2 and kitchen.prep > 0.2, "chopping follows alternating mouse strokes")
		kitchen.phase = "forge"
		kitchen.phase_clock = 0.0
		kitchen._forge_strikes = 0
		kitchen._forge_good_strikes = 0
		kitchen._input(left)
		check(kitchen._forge_strikes == 1, "a left click swings the hammer")
		kitchen.phase = "alchemy"
		kitchen._forge_strikes = 0
		kitchen._forge_good_strikes = 0
		kitchen._last_alchemy_key = 0
		kitchen._input(left)
		kitchen._input(right)
		check(kitchen._forge_good_strikes == 2, "alternating left and right clicks stabilizes the brew")
		kitchen.active = false
		kitchen.phase = ""
		kitchen._forge_strikes = 0
		kitchen._forge_good_strikes = 0
		# Death must abandon the shared cooking overlay, not leave it locked open.
		kitchen.active = true
		kitchen.phase = "prepare"
		GameManager.push_ui_lock()
		EventBus.player_died.emit("combat")
		check(not kitchen.active and GameManager.can_open_ui(), "death abandons cooking and releases its UI lock")

func _validate_soil_and_settlements() -> void:
	var pb: Node = PlayerBusinessSystem
	var building: Node = PlayerBuildingSystem
	var player: Player = GameManager.player
	var chunk_manager: ChunkManager = main.get_node("World/ChunkManager") as ChunkManager
	if chunk_manager == null:
		chunk_manager = main.get_node("ChunkManager") as ChunkManager
	check(chunk_manager != null and chunk_manager.terrain_material != null, "streamed terrain owns the shared detail material")
	if chunk_manager != null and chunk_manager.terrain_material != null:
		check(chunk_manager.terrain_material.get_shader_parameter("soil_albedo") != null, "terrain material binds the shared soil albedo")
		check(chunk_manager.terrain_material.get_shader_parameter("soil_normal") != null, "terrain material binds the shared soil normal")
	var soil_material := BuildingKit.soil_material() as StandardMaterial3D
	check(soil_material != null and soil_material.albedo_texture != null and soil_material.normal_enabled and soil_material.normal_texture != null, "built farm plots use textured soil with normal detail")
	var old_settlements: Array = pb.settlements.duplicate(true)
	var old_businesses: Array = pb.businesses.duplicate(true)
	var old_buildings: Variant = PlayerData.stats.get("player_buildings", [])
	var old_plots: Array = FarmingSystem.plots.duplicate(true)
	var old_spawned_count: int = building._spawned.size()
	var old_player_position := player.global_position
	var previous_camera := get_viewport().get_camera_3d()
	var soil_camera := Camera3D.new()
	soil_camera.name = "ValidationSoilCamera"
	main.add_child(soil_camera)
	var old_player_data := PlayerData.to_dict().duplicate(true)
	var old_world_state: Dictionary = WorldLifeSimulation._state.duplicate(true)
	var old_npc_lives: Dictionary = LivingWorldSystem.npc_lives.duplicate(true)
	var old_npc_households: Dictionary = LivingWorldSystem.households.duplicate(true)
	pb.settlements.clear()
	pb.businesses.clear()
	var hall_position := Vector3(Constants.SPAWN_XZ.x + 150.0, 0.0, Constants.SPAWN_XZ.y + 150.0)
	hall_position.y = chunk_manager.get_height(hall_position.x, hall_position.z) + 0.12 if chunk_manager != null else GameManager.ground_height(hall_position.x, hall_position.z) + 0.12
	if chunk_manager != null:
		var hall_chunk: Chunk = chunk_manager._start_chunk(chunk_manager._world_to_chunk(hall_position))
		hall_chunk.build_terrain_now()
		check(chunk_manager.is_ground_ready(hall_position), "soil capture has streamed terrain beneath the charter site")
	var hall_id: String = building._spawn_structure("settlement_hall", hall_position, 0.0, "validation-hall", "")
	var settlement: Dictionary = pb.get_settlement(hall_id)
	check(hall_id != "" and not settlement.is_empty(), "a placed hall creates a stable chartered settlement")
	var resident_life: ResidentLifeSystem = get_tree().get_first_node_in_group("resident_life") as ResidentLifeSystem
	var founding_population: int = resident_life.ensure_settlement(hall_id) if resident_life != null else 0
	check(founding_population >= 10, "founding a charter creates its persistent residents")
	await get_tree().process_frame
	check(str(settlement.get("owner_id", "")) == MMORPGNetwork.local_character_id and str(settlement.get("hall_id", "")) == "validation-hall", "settlement ownership is linked to its character and hall")
	check(pb.civic_role(settlement) == "steward" and pb.can_manage_settlement(settlement), "the founding character holds civic authority")
	check(pb.settlement_id_at(hall_position + Vector3(10, 0, 0)) == hall_id, "settlement territory resolves inside its claimed radius")
	check(pb.build_permission_at(hall_position + Vector3(70, 0, 0)).get("allowed", false), "wilderness construction remains available outside charter territory")
	check(not pb.build_permission_at(hall_position, true).get("allowed", true), "overlapping charter halls are rejected")
	var saved_owner := str(settlement.get("owner_id", ""))
	var saved_owner_name := str(settlement.get("owner_name", ""))
	pb._settlement_by_id(hall_id)["owner_id"] = "another-character"
	pb._settlement_by_id(hall_id)["owner_name"] = "Outsider"
	check(not pb.build_permission_at(hall_position + Vector3(10, 0, 0)).get("allowed", true), "civic territory rejects construction by outsiders")
	pb._settlement_by_id(hall_id)["owner_id"] = saved_owner
	pb._settlement_by_id(hall_id)["owner_name"] = saved_owner_name
	var business_position := hall_position + Vector3(8, 0, 0)
	building._spawn_structure("market_stall", business_position, 0.0, "validation-market", hall_id)
	check(pb.businesses.size() == 1 and str(pb.businesses[0].get("settlement_id", "")) == hall_id and str(pb.businesses[0].get("building_id", "")) == "validation-market", "player businesses retain their settlement and building identity")
	var market: Dictionary = pb.businesses[0]
	check(pb.set_settlement_tax_rate(hall_id, 0.20), "civic officers can set a bounded settlement tax")
	var gold_before_tax := PlayerData.gold
	var treasury_before_tax := int(pb._settlement_by_id(hall_id).get("treasury", 0))
	pb._credit_business_sale(market, 10)
	check(PlayerData.gold == gold_before_tax + 8 and int(pb._settlement_by_id(hall_id).get("treasury", 0)) == treasury_before_tax + 2, "business revenue pays the configured tax into the settlement treasury")
	check(pb.set_civic_role(hall_id, "Test Resident", "resident"), "a steward can enrol a resident")
	var saved_character_id := MMORPGNetwork.local_character_id
	var saved_character_name := MMORPGNetwork.local_character_name
	MMORPGNetwork.local_character_id = "name:test resident"
	MMORPGNetwork.local_character_name = "Test Resident"
	check(pb.civic_role(pb.get_settlement(hall_id)) == "resident", "chartered residents receive their civic role")
	MMORPGNetwork.local_character_id = saved_character_id
	MMORPGNetwork.local_character_name = saved_character_name
	pb._settlement_by_id(hall_id)["treasury"] = 40
	check(pb.start_public_project(hall_id, "watch_post"), "civic works can begin before the treasury covers their full cost")
	check(int(pb.get_settlement(hall_id).get("project_progress", 0)) == 40, "starting a public project invests available treasury gold")
	PlayerData.add_gold(500)
	var gold_before_contribution := PlayerData.gold
	check(pb.contribute_to_project(hall_id, 1000), "personal gold can finish an underfunded civic project")
	check(PlayerData.gold == gold_before_contribution - 180 and bool(pb.get_settlement(hall_id).get("project_complete", false)), "project contributions charge only the remaining cost")
	pb._settlement_by_id(hall_id)["project"] = "none"
	pb._settlement_by_id(hall_id)["project_progress"] = 0
	pb._settlement_by_id(hall_id)["project_complete"] = false
	pb._settlement_by_id(hall_id)["treasury"] = int(pb.PUBLIC_PROJECTS["granary"]["cost"])
	var region_id := str(settlement.get("region_id", ""))
	var regions: Dictionary = WorldLifeSimulation._state.get("regions", {})
	var region_state: Dictionary = regions.get(region_id, {})
	var regional_economy: Dictionary = region_state.get("economy", {})
	regional_economy["food"] = 5.0
	region_state["economy"] = regional_economy
	regions[region_id] = region_state
	WorldLifeSimulation._state["regions"] = regions
	var food_before := float(WorldLifeSimulation.get_region_report(region_id).get("economy", {}).get("food", 0.0))
	check(pb.start_public_project(hall_id, "granary"), "a funded settlement can start a public granary")
	check(bool(pb.get_settlement(hall_id).get("project_complete", false)) and pb.has_public_project_at(hall_position, "granary"), "completed public works persist and apply inside settlement territory")
	var food_after := float(WorldLifeSimulation.get_region_report(region_id).get("economy", {}).get("food", 0.0))
	check(food_after > food_before, "the granary materially replenishes regional food stores")
	check(pb.set_production_priority(hall_id, "food"), "the charter can prioritise food production")
	var bakery_id: String = pb.register_business("bakery", "Validation Bakery", business_position, hall_id, "validation-bakery")
	pb.businesses.clear()
	var bakery_record := {"id": bakery_id, "kind": "bakery", "name": "Validation Bakery", "level": 1, "stock": 0, "sales": 0, "capital": 0, "revenue": 0, "settlement_id": hall_id, "building_id": "validation-bakery"}
	pb.businesses.append(bakery_record)
	PlayerData.add_item("wheat", 2)
	var flour_before := PlayerData.count_item("flour")
	pb._produce_business(bakery_record)
	check(PlayerData.count_item("flour") >= flour_before + 2, "food priority increases real workshop output")
	PlayerData.remove_item("wheat", 2)
	check(FarmingSystem.create_plot_at(hall_position + Vector3(4, 0, 0), hall_id, "validation-farm"), "farm beds can be linked to a chartered settlement")
	var farm_visual: Node3D = FarmingSystem.visuals[-1]
	var farm_soil := farm_visual.find_child("FarmSoil", true, false) as MeshInstance3D
	check(farm_soil != null and farm_soil.material_override is StandardMaterial3D and (farm_soil.material_override as StandardMaterial3D).albedo_texture != null, "living farm beds render the shared soil asset")
	player.global_position = hall_position + Vector3(0, 1.0, 5.0)
	soil_camera.current = true
	soil_camera.global_position = farm_visual.global_position + Vector3(2.4, 2.2, 2.8)
	soil_camera.look_at(farm_visual.global_position + Vector3(0, 0.05, 0))
	await capture("11a_soil_farm")
	player.global_position = hall_position + Vector3(0, 1.0, 0)
	pb.inspect_settlement()
	await get_tree().process_frame
	check(is_instance_valid(pb._charter_panel) and pb._charter_panel.visible, "F8 raises the live settlement charter panel")
	await capture("11b_settlement_charter")
	if is_instance_valid(pb._charter_panel):
		pb._charter_panel.call("close")
	check(GameManager.can_open_ui(), "closing the charter releases the gameplay UI lock")
	await _validate_resident_autonomy(hall_id, hall_position, soil_camera)
	player.global_position = old_player_position
	if is_instance_valid(previous_camera):
		previous_camera.current = true
	soil_camera.queue_free()
	PlayerData.from_dict(old_player_data)
	LivingWorldSystem.npc_lives = old_npc_lives
	LivingWorldSystem.households = old_npc_households
	WorldLifeSimulation._state = old_world_state
	pb.settlements.assign(old_settlements)
	pb.businesses.assign(old_businesses)
	pb._save()
	FarmingSystem.plots.assign(old_plots)
	FarmingSystem._save_state()
	if is_instance_valid(farm_visual):
		FarmingSystem.visuals.erase(farm_visual)
		farm_visual.queue_free()
	await get_tree().process_frame
	for index in range(building._spawned.size() - 1, old_spawned_count - 1, -1):
		if is_instance_valid(building._spawned[index]):
			building._spawned[index].queue_free()
	building._spawned.resize(old_spawned_count)
	PlayerData.stats["player_buildings"] = old_buildings

func _find_shore_point(noise: TerrainNoise) -> Vector2:
	if noise == null:
		return Vector2.ZERO
	var center: Vector2 = TerrainNoise.VILLAGE_CENTER
	for radius in range(6, 90, 3):
		for step in range(24):
			var angle := TAU * float(step) / 24.0
			var p := center + Vector2(cos(angle), sin(angle)) * float(radius)
			for ox in [-2.0, 0.0, 2.0, 4.0]:
				for oz in [-2.0, 0.0, 2.0, 4.0]:
					var bed: float = noise.get_height(p.x + ox, p.y + oz)
					if bed < TideSystem.level_at_bed(bed) + 0.35:
						return p
	return Vector2.ZERO

func clear_ray(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, Constants.LAYER_WORLD)
	return main.get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func _validate_resident_autonomy(hall_id: String, hall_position: Vector3, soil_camera: Camera3D) -> void:
	var resident_system: ResidentLifeSystem = get_tree().get_first_node_in_group("resident_life") as ResidentLifeSystem
	check(resident_system != null, "resident life coordinator is installed")
	if resident_system == null:
		return
	var old_time_of_day: float = 0.25
	var day_night: DayNightCycle = get_tree().get_first_node_in_group("day_night") as DayNightCycle
	if day_night != null:
		old_time_of_day = day_night.time_of_day
		day_night.time_of_day = 0.52
	var house_id: String = "validation-resident-house"
	var workshop_id: String = "validation-resident-workshop"
	var building_system: Node = get_tree().get_first_node_in_group("player_building")
	var spawned_before: int = 0
	if building_system != null:
		spawned_before = building_system.get("_spawned").size()
		building_system.call("_spawn_structure", "small_house", hall_position + Vector3(-5.0, 0.0, 3.0), 0.0, house_id, hall_id)
		building_system.call("_spawn_structure", "workshop", hall_position + Vector3(5.0, 0.0, 3.0), 0.0, workshop_id, hall_id)
	var resident_house: Node3D = null
	if building_system != null:
		for body in building_system.get("_spawned"):
			if str(body.get_meta("building_id", "")) == house_id:
				resident_house = body as Node3D
				break
	PlayerBusinessSystem._update_settlements()
	check(building_system != null and building_system.get("_spawned").size() >= spawned_before + 2, "resident validation home and workshop are built")
	await get_tree().process_frame
	var population: int = resident_system.ensure_settlement(hall_id)
	check(population >= 10, "founding a charter creates persistent residents")
	check(population >= 11, "adding a home grows the settlement population")

	var residents: Array = resident_system.get_settlement_residents(hall_id)
	var identities: Dictionary = {}
	var resident_names: Array[String] = []
	var housed_residents: int = 0
	var workshop_residents: int = 0
	var household_records: Dictionary = {}
	var has_partners: bool = false
	var has_children: bool = false
	var has_valid_families: bool = true
	for life in residents:
		var resident_name: String = str(life.get("name", ""))
		identities[resident_name] = true
		resident_names.append(resident_name)
		check(str(life.get("settlement_id", "")) == hall_id, resident_name + " belongs to the charter")
		check(str(life.get("home_building_id", "")) != "", resident_name + " has a real home")
		check(str(life.get("workplace_building_id", "")) != "", resident_name + " has a real workplace")
		check(life.get("needs") is Dictionary, resident_name + " has persistent needs")
		check(not life.get("traits", []).is_empty(), resident_name + " has persistent traits")
		check(life.get("needs", {}).size() >= 5, resident_name + " tracks hunger energy social safety comfort")
		check(life.get("memories", []).size() <= 6, resident_name + " keeps a bounded memory")
		var home_id: String = str(life.get("home_building_id", ""))
		if home_id == house_id:
			housed_residents += 1
		if str(life.get("workplace_building_id", "")) == workshop_id:
			workshop_residents += 1
		var household_id: String = str(life.get("household", life.get("household_id", "")))
		if not household_id.is_empty():
			household_records[household_id] = true
			var household: Dictionary = LivingWorldSystem.households.get(household_id, {})
			if household.get("members", []).size() > 2:
				has_valid_families = false
			for child_name in household.get("children", []):
				if LivingWorldSystem.npc_lives.get(str(child_name), {}).get("parents", []).size() > 2:
					has_valid_families = false
		if not life.get("partner", "").is_empty():
			has_partners = true
		if str(life.get("role", "")) == "child":
			has_children = true
	check(identities.size() == residents.size(), "resident identities are unique")
	check(housed_residents >= 1, "residents occupy the player built home")
	check(workshop_residents >= 1, "the carpenter uses the player built workshop")
	check(household_records.size() >= 3, "families own persistent household records")
	check(has_partners and has_children, "resident families include partners and children")
	check(has_valid_families, "resident households do not acquire extra parents")
	var charter_population: int = PlayerBusinessSystem.get_settlement_report(hall_id).get("population", 0)
	check(charter_population >= residents.size(), "the charter counts its AI population")

	var validation_player: Node3D = GameManager.player as Node3D
	if validation_player != null:
		validation_player.global_position = hall_position + Vector3(0.0, 1.0, -2.0)
	LivingWorldSystem._ensure_living_residents()
	await get_tree().process_frame
	var loaded_actors: Array[NPC] = []
	var loaded_identities: Dictionary = {}
	for actor_node in get_tree().get_nodes_in_group("npc"):
		if not (actor_node is NPC):
			continue
		var actor := actor_node as NPC
		if not identities.has(actor.npc_name):
			continue
		loaded_identities[actor.npc_name] = true
		actor.call("_set_asleep", false)
		actor.call("_snap_to_schedule")
		check(actor.resident_autonomy, actor.npc_name + " is an autonomous resident actor")
		check(actor.schedule.size() >= 4, actor.npc_name + " follows a detailed daily routine")
		check(not actor.dialogue_lines.is_empty(), actor.npc_name + " has identity dialogue")
		check(not actor.get_meta("resident_barks", []).is_empty(), actor.npc_name + " has resident barks")
		loaded_actors.append(actor)
	check(loaded_identities.size() >= population, "nearby resident records spawn NPC actors")
	var named_barks: Array = resident_system._resident_barks({"role": "merchant", "needs": {"hunger": 20.0, "energy": 80.0, "social": 30.0, "safety": 90.0}}, {"name": "Briarwatch"})
	var has_charter_merchant_bark: bool = false
	var has_charter_endurance_bark: bool = false
	for bark in named_barks:
		has_charter_merchant_bark = has_charter_merchant_bark or str(bark).contains("Trade keeps Briarwatch alive.")
		has_charter_endurance_bark = has_charter_endurance_bark or str(bark) == "Briarwatch will endure."
	check(has_charter_merchant_bark and has_charter_endurance_bark, "resident barks use the charter settlement name")
	for index in range(loaded_actors.size()):
		var angle := TAU * float(index) / float(loaded_actors.size())
		var actor_position := hall_position + Vector3(cos(angle) * 4.0, 0.0, sin(angle) * 4.0)
		actor_position.y = GameManager.ground_height(actor_position.x, actor_position.z)
		loaded_actors[index].global_position = actor_position
		loaded_actors[index].velocity = Vector3.ZERO

	var weather: WeatherSystem = get_tree().get_first_node_in_group("weather") as WeatherSystem
	var old_weather_kind: String = "clear"
	var old_weather_fog: float = 0.0
	var old_weather_wetness: float = 0.0
	var old_terrain_wetness: float = 0.0
	var old_building_wetness: float = 0.0
	var building_material: ShaderMaterial = BuildingKit.get_material("stone") as ShaderMaterial
	if building_material != null:
		old_building_wetness = float(building_material.get_shader_parameter("rain_wetness"))
	var old_fog_depth_end: float = 430.0
	var old_fog_density: float = 0.6
	if weather != null:
		old_weather_kind = weather.kind
		old_weather_fog = weather._fog_strength
		old_weather_wetness = weather._wetness
		weather.kind = "clear"
	var terrain_material: ShaderMaterial = GameManager.chunk_manager.terrain_material if GameManager.chunk_manager != null else null
	if terrain_material != null:
		old_terrain_wetness = float(terrain_material.get_shader_parameter("rain_wetness"))
	if day_night != null:
		old_fog_depth_end = day_night.env.fog_depth_end
		old_fog_density = day_night.env.fog_density
	var actors_by_name: Dictionary = {}
	for actor in loaded_actors:
		actors_by_name[actor.npc_name] = actor
	var first_actor: NPC = null
	var first_name: String = ""
	for resident_name in resident_names:
		if actors_by_name.has(resident_name):
			first_actor = actors_by_name[resident_name]
			first_name = resident_name
			break
	if first_actor != null:
		var first_life: Dictionary = LivingWorldSystem.npc_lives[first_name]
		first_life["needs"]["hunger"] = 92.0
		first_life["needs"]["energy"] = 84.0
		first_life["needs"]["social"] = 86.0
		first_life["needs"]["safety"] = 90.0
		first_life["needs"]["comfort"] = 82.0
		var hunger_intent: Dictionary = resident_system.choose_npc_impulse(first_actor, {})
		check(str(hunger_intent.get("activity", "")) == "eat", "a hungry resident interrupts work to eat")
		first_actor.resident_activity = str(hunger_intent.get("activity", ""))
		resident_system.on_npc_arrival(first_actor, NPC.WillState.WANDER)
		first_life = LivingWorldSystem.npc_lives[first_name]
		check(float(first_life["needs"]["hunger"]) < 70.0, "eating reduces persistent hunger")
		first_life["needs"]["hunger"] = 18.0
		first_life["needs"]["energy"] = 10.0
		var rest_intent: Dictionary = resident_system.choose_npc_impulse(first_actor, {})
		check(str(rest_intent.get("activity", "")) == "rest", "an exhausted resident chooses rest")
		first_actor.resident_activity = str(rest_intent.get("activity", ""))
		resident_system.on_npc_arrival(first_actor, NPC.WillState.WANDER)
		first_life = LivingWorldSystem.npc_lives[first_name]
		check(float(first_life["needs"]["energy"]) > 30.0, "rest restores persistent energy")
		first_life["needs"]["energy"] = 84.0
		first_life["needs"]["social"] = 86.0
		first_actor.resident_activity = "social"
		var social_intent: Dictionary = resident_system.choose_npc_impulse(first_actor, {})
		check(str(social_intent.get("activity", "")) == "social", "a lonely resident chooses a social visit")
		var social_target: Vector3 = social_intent.get("target", Vector3.INF)
		var has_loaded_social_target: bool = false
		for actor in loaded_actors:
			if actor != first_actor and actor.global_position.distance_to(social_target) < 1.0:
				has_loaded_social_target = true
		check(has_loaded_social_target, "social visits target a loaded settlement resident")
		var old_relationships: Dictionary = first_life.get("relationships", {}).duplicate()
		resident_system.on_npc_arrival(first_actor, NPC.WillState.SOCIAL)
		first_life = LivingWorldSystem.npc_lives[first_name]
		var relationships_grew: bool = false
		for other_name in first_life.get("relationships", {}):
			if float(first_life["relationships"][other_name]) > float(old_relationships.get(other_name, 0.0)):
				var other_life: Dictionary = LivingWorldSystem.get_npc_life(str(other_name))
				if float(other_life.get("relationships", {}).get(first_name, 0.0)) > 0.0:
					relationships_grew = true
		check(relationships_grew, "social contact strengthens both residents' relationships")
		check(not first_life.get("memories", []).is_empty(), "social contact creates a resident memory")
		if weather != null:
			weather.kind = "storm"
			for frame in range(300):
				weather._apply_env(1.0 / 60.0)
			weather._update_particles()
			weather._follow_player()
		if day_night != null:
			day_night._update_visuals()
		resident_system._update_all_needs()
		first_life = LivingWorldSystem.npc_lives[first_name]
		if weather != null and day_night != null:
			check(day_night.env.fog_depth_end < old_fog_depth_end - 50.0, "storm weather visibly thickens the world atmosphere (depth %.1f old %.1f)" % [day_night.env.fog_depth_end, old_fog_depth_end])
			check(day_night.env.fog_density > old_fog_density, "storm fog density layers over the authored day and night atmosphere")
		if terrain_material != null:
			check(float(terrain_material.get_shader_parameter("rain_wetness")) > 0.8, "rain darkens and glosses the terrain surface")
		if building_material != null:
			check(float(building_material.get_shader_parameter("rain_wetness")) > 0.8, "rain darkens and glosses building masonry")
		if resident_house != null and validation_player != null:
			var storm_house_position: Vector3 = resident_house.global_position
			validation_player.global_position = storm_house_position + Vector3(0.0, 1.0, 5.0)
			soil_camera.current = true
			soil_camera.global_position = storm_house_position + Vector3(6.0, 3.2, 7.0)
			soil_camera.look_at(storm_house_position + Vector3(0.0, 1.4, 0.0))
			await capture("11d_storm_architecture", true)
		var has_weather_memory: bool = false
		for memory in first_life.get("memories", []):
			if str(memory.get("kind", "")) == "weather":
				has_weather_memory = true
		check(has_weather_memory, "a storm changes resident needs and leaves a memory")
		var memory_probe: Dictionary = first_life.duplicate()
		for memory_index in range(10):
			resident_system._add_memory(memory_probe, "test memory %d" % memory_index, "test", 1)
		check(memory_probe.get("memories", []).size() <= 6, "resident memory remains bounded under many events")
		resident_system._persist()
		check(PlayerData.stats.get("npc_lives", {}).has(first_name), "resident inner life persists through the living world save")

	var has_policy_memory: bool = false
	var has_civic_memory: bool = false
	if not residents.is_empty():
		var policy_life: Dictionary = LivingWorldSystem.npc_lives[str(residents[0].get("name", ""))]
		for memory in policy_life.get("memories", []):
			if str(memory.get("kind", "")) == "policy":
				has_policy_memory = true
			if str(memory.get("kind", "")) == "civic":
				has_civic_memory = true
	check(has_policy_memory, "tax policy leaves a persistent resident reaction")
	check(has_civic_memory, "completed public works leave a positive civic memory")

	if weather != null:
		weather.kind = "clear"
		for frame in range(300):
			weather._apply_env(1.0 / 60.0)
		weather._update_particles()
		if day_night != null:
			day_night._update_visuals()
			check(absf(day_night.env.fog_depth_end - old_fog_depth_end) < 1.0, "clear weather restores the authored atmosphere (depth %.1f old %.1f)" % [day_night.env.fog_depth_end, old_fog_depth_end])
		if terrain_material != null:
			check(float(terrain_material.get_shader_parameter("rain_wetness")) < 0.02, "dry weather restores dry terrain roughness")
		if building_material != null:
			check(float(building_material.get_shader_parameter("rain_wetness")) < 0.02, "dry weather restores dry building masonry")
		weather.kind = old_weather_kind
		weather._fog_strength = old_weather_fog
		weather._wetness = old_weather_wetness
	if terrain_material != null:
		terrain_material.set_shader_parameter("rain_wetness", old_terrain_wetness)
	BuildingKit.set_rain_wetness(old_building_wetness)
	if day_night != null:
		day_night.env.fog_depth_end = old_fog_depth_end
		day_night.env.fog_density = old_fog_density
	var detail_director: Node = get_tree().get_first_node_in_group("world_detail_director")
	check(detail_director != null, "resident bodies use the world detail director")
	if detail_director != null and not loaded_actors.is_empty():
		var lod_actor: NPC = loaded_actors[0]
		var nearby_position: Vector3 = lod_actor.global_position
		lod_actor.visible = true
		lod_actor.set_process(true)
		lod_actor.set_physics_process(true)
		lod_actor.global_position = hall_position + Vector3(0.0, 0.0, 320.0)
		detail_director.call("_update_bodies")
		check(not lod_actor.visible and not lod_actor.is_processing() and not lod_actor.is_physics_processing(), "distant resident bodies sleep instead of simulating")
		check(LivingWorldSystem.npc_lives.has(lod_actor.npc_name), "sleeping resident bodies keep their persistent records")
		lod_actor.global_position = nearby_position
		detail_director.call("_update_bodies")
		check(lod_actor.visible and lod_actor.is_processing() and lod_actor.is_physics_processing(), "nearby resident bodies wake and resume presentation")
		lod_actor.global_position = nearby_position
		lod_actor.velocity = Vector3.ZERO
	soil_camera.position = hall_position + Vector3(13.0, 12.0, 15.0)
	soil_camera.look_at(hall_position + Vector3(0.0, 1.5, 0.0))
	await capture("11c_resident_life")
	for actor in loaded_actors:
		actor.queue_free()
	if day_night != null:
		day_night.time_of_day = old_time_of_day

func capture(label: String, clean_frame: bool = false) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var layer_visibility: Dictionary = {}
	if clean_frame:
		for child in main.get_children():
			if child is CanvasLayer:
				layer_visibility[child] = child.visible
				child.visible = false
	await get_tree().create_timer(0.35).timeout
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("res://captures/validation")
	check(get_viewport().get_texture().get_image().save_png("res://captures/validation/" + label + ".png") == OK, "capture " + label)
	for layer in layer_visibility:
		if is_instance_valid(layer):
			layer.visible = bool(layer_visibility[layer])

class EchoProbeTarget extends Node3D:
	var total_damage: float = 0.0

	func take_damage(amount: float, _source: Node = null, _critical: bool = false) -> void:
		total_damage += amount
