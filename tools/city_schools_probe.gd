extends Node

const WorldTeardown := preload("res://tools/world_teardown.gd")

# Development probe: Aurelian Reach, its grand school and university, hidden
# discovery state and the undiscovered-skill filter on the Skills tab.

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D
var _camera: Camera3D

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute("res://captures/validation")
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_CITY %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_t = 0.0
		_prepare_capture()
	elif _stage == 1 and _t >= 8.0:
		_stage = 2
		_t = 0.0
		_run_checks()
		_frame_city()
	elif _stage == 2 and _t >= 1.2:
		_stage = 3
		_t = 0.0
		_capture("aurelian_city.png")
		_move_player_to_highvale()
		_frame_schools()
	elif _stage == 3 and _t >= 3.0:
		_stage = 4
		_t = 0.0
		_check_highvale_geometry()
		_capture("highvale_school.png")
		_frame_gate()
	elif _stage == 4 and _t >= 1.2:
		_stage = 5
		_capture("highvale_gate.png")
		_finish()

func _prepare_capture() -> void:
	var menu: GameMenu = get_tree().get_first_node_in_group("game_menu") as GameMenu
	if menu != null:
		menu.close_menu()
	for path in ["PlayerHUD", "WorldMap", "DialogueBox", "StationPanel"]:
		var ui := _main.get_node_or_null(path)
		if ui is CanvasLayer:
			(ui as CanvasLayer).visible = false
		elif ui is CanvasItem:
			(ui as CanvasItem).visible = false
	var story := _main.get_node_or_null("StoryLayer")
	if story != null:
		story.set("_showing", false)
		var queue = story.get("_queue")
		if queue is Array:
			queue.clear()
		var card := story.get("_card") as CanvasItem
		if card != null:
			card.visible = false
	_check(_main.get_node_or_null("Settlements/AurelianReach") == null, "distant city stays unloaded at spawn")
	_check(_main.get_node_or_null("Settlements/Highvale") == null, "distant Highvale stays unloaded at spawn")
	var player: Player = GameManager.player
	if player != null:
		player.set("_invuln", 999.0)
		player.set_physics_process(false)
		player.velocity = Vector3.ZERO
		var city_center := TerrainNoise.CITY_CENTER
		var away := (TerrainNoise.VILLAGE_CENTER - city_center).normalized()
		var viewpoint := city_center + away * 112.0
		var noise := TerrainNoise.new(GameManager.world_seed)
		player.global_position = Vector3(viewpoint.x, noise.get_height(viewpoint.x, viewpoint.y) + 1.0, viewpoint.y)
		player.rotation.y = atan2(-(city_center.x - viewpoint.x), -(city_center.y - viewpoint.y))
		player.visible = false

func _run_checks() -> void:
	var player: Player = GameManager.player
	if player == null:
		_check(false, "player present")
		_finish()
		return
	var city_center := TerrainNoise.CITY_CENTER
	var distance := city_center.distance_to(TerrainNoise.VILLAGE_CENTER)
	_check(distance > 2900.0 and distance < 3300.0, "city lies a multi-day expedition from Elyndor", "%.0f m" % distance)
	var noise := TerrainNoise.new(GameManager.world_seed)
	var centre_height := noise.get_height(city_center.x, city_center.y)
	_check(absf(centre_height - TerrainNoise.CITY_HEIGHT) < 0.6, "city plateau matches its authored height", "%.2f" % centre_height)
	var flat := true
	for offset in [Vector2(50, 0), Vector2(-50, 0), Vector2(0, 50), Vector2(0, -50), Vector2(40, 40), Vector2(-40, -40)]:
		if absf(noise.get_height(city_center.x + offset.x, city_center.y + offset.y) - TerrainNoise.CITY_HEIGHT) > 1.0:
			flat = false
	_check(flat, "city ground is flat inside the walls")
	var gate := city_center + (TerrainNoise.VILLAGE_CENTER - city_center).normalized() * 80.0
	_check(noise.get_path_amount(gate.x, gate.y) > 0.9, "road reaches the city gate")
	_check(noise.get_path_amount(-1030.0, 520.0) > 0.9, "expedition road is carved across the wilds")
	_check(noise.get_path_amount(city_center.x, city_center.y) > 0.9, "city plaza is paved as a path surface")

	var growth = get_tree().get_first_node_in_group("settlement_growth")
	_check(growth != null and growth.settlements.has("aurelian_reach"), "city is registered with settlement growth")
	if growth != null and growth.settlements.has("aurelian_reach"):
		var city: Dictionary = growth.settlements["aurelian_reach"]
		_check(int(city.get("level", 0)) == 4, "city is a level-4 City", "level=%d" % int(city.get("level", 0)))
		_check(str(growth.get_level_title("aurelian_reach")) == "City", "city title reads City")
		_check(city_center.distance_to(city.get("center", Vector2.ZERO)) < 0.1, "city registry uses the authored centre")
		_check(bool(city.get("hidden", true)) and str(city.get("region", "")) == "Goldvale Downs", "city stays hidden until Goldvale Downs is discovered")

	var city_root: Node3D = _main.get_node_or_null("Settlements/AurelianReach")
	_check(city_root != null, "city geometry builds for a nearby occupant")
	_check(_main.get_node_or_null("Settlements/Highvale") == null, "Highvale remains unloaded while Aurelian Reach is occupied")
	var labels := ""
	var city_npcs: Array[String] = []
	if city_root != null:
		_check(absf(city_root.global_position.y - TerrainNoise.CITY_HEIGHT) < 0.5, "city root stands on its plateau", "y=%.2f" % city_root.global_position.y)
		for node in city_root.find_children("*", "Label3D", true, false):
			labels += str(node.text) + "\n"
		_check(labels.contains("AURELIAN LIBRARY"), "the old school hall is now the city library")
		_check(labels.contains("AURELIAN UNIVERSITY"), "university hall is signed")
		_check(labels.contains("AURELIAN REACH"), "city gate announces Aurelian Reach")
		for node in get_tree().get_nodes_in_group("npc"):
			var npc_name := str(node.get("npc_name"))
			if npc_name in ["Rector Maelis", "Professor Dain", "Captain Sorel"]:
				var np: Vector3 = node.global_position
				if Vector2(np.x, np.z).distance_to(city_center) < 90.0:
					city_npcs.append(npc_name)
		_check(city_npcs.size() >= 3, "university teachers and guard stand within the walls", ", ".join(city_npcs))

	# Highvale: the Grand School's own smaller city on a spur off the highway.
	var hv_center := TerrainNoise.HIGHVALE_CENTER
	var hv_height := noise.get_height(hv_center.x, hv_center.y)
	_check(absf(hv_height - TerrainNoise.HIGHVALE_HEIGHT) < 0.6, "Highvale plateau matches its authored height", "%.2f" % hv_height)
	var hv_flat := true
	for offset in [Vector2(40, 0), Vector2(-40, 0), Vector2(0, 40), Vector2(0, -40), Vector2(30, 30), Vector2(-30, -30)]:
		if absf(noise.get_height(hv_center.x + offset.x, hv_center.y + offset.y) - TerrainNoise.HIGHVALE_HEIGHT) > 1.0:
			hv_flat = false
	_check(hv_flat, "Highvale ground is flat inside its walls")
	var hv_gate := hv_center + Vector2(0.0, -60.0)
	_check(noise.get_path_amount(hv_gate.x, hv_gate.y) > 0.9, "spur road reaches the Highvale gate")
	_check(noise.get_path_amount(-2230.0, 1135.0) > 0.9, "Highvale spur leaves the Goldvale highway")
	_check(noise.get_path_amount(hv_center.x, hv_center.y) > 0.9, "Highvale plaza is paved as a path surface")
	_check(hv_center.distance_to(city_center) > 400.0, "Highvale stands clear of Aurelian Reach", "%.0f m" % hv_center.distance_to(city_center))
	_check(growth != null and growth.settlements.has("highvale"), "Highvale is registered with settlement growth")
	if growth != null and growth.settlements.has("highvale"):
		var hv: Dictionary = growth.settlements["highvale"]
		_check(int(hv.get("level", 0)) == 4, "Highvale is a level-4 City", "level=%d" % int(hv.get("level", 0)))
		_check(bool(hv.get("hidden", true)) and str(hv.get("region", "")) == "Goldvale Downs", "Highvale stays hidden until Goldvale Downs is discovered")
	var school_count := int(SchoolSystem.SCHOOLS["aurelian_grand_school"]["skills"].size())
	var widest := 0
	for school_id in SchoolSystem.SCHOOLS.keys():
		if school_id == "aurelian_grand_school":
			continue
		widest = maxi(widest, int(SchoolSystem.SCHOOLS[school_id]["skills"].size()))
	_check(school_count > widest, "grand school offers the widest curriculum in the realm", "%d vs %d" % [school_count, widest])
	_check(SchoolSystem.school_min_age("aurelian_grand_school") == 5, "grand school opens at age 5")
	_check(SchoolSystem.school_min_age("aurelian_university") == 12, "university opens at age 12")
	_check(SchoolSystem.school_for_teacher("Chancellor Vey") == "aurelian_grand_school", "Chancellor Vey leads the grand school")
	_check(SchoolSystem.school_for_teacher("Rector Maelis") == "aurelian_university", "Rector Maelis leads the university")
	_check(SchoolSystem.SCHOOLS["aurelian_university"]["skills"].has("cultivation"), "university teaches cultivation")

	# Discovery gating. The probe starts in the heartlands with Goldvale unknown.
	PlayerData.zones.erase("Goldvale Downs")
	_check(not SchoolSystem.is_school_discovered("aurelian_grand_school"), "grand school is unknown before the region is reached")
	_check(not SchoolSystem.is_school_discovered("aurelian_university"), "university is unknown before the region is reached")
	var map_node: WorldMap = get_tree().get_first_node_in_group("world_map") as WorldMap
	_check(map_node != null, "world map present")
	if map_node != null:
		var hidden_markers := _marker_names(map_node.call("_collect_markers"))
		_check(not hidden_markers.has("Aurelian Reach"), "city is absent from the undiscovered atlas")
		_check(not hidden_markers.has("Highvale"), "Highvale is absent from the undiscovered atlas")
	var menu: GameMenu = get_tree().get_first_node_in_group("game_menu") as GameMenu
	_check(menu != null, "game menu present")
	if menu != null:
		menu.open_tab(GameMenu.Tab.SKILLS)
		var hidden_blob := _control_blob(menu)
		_check(not hidden_blob.contains("Aurelian University"), "university stays hidden on the Skills tab")
		_check(not hidden_blob.contains("Swordsmanship"), "undiscovered discipline names stay hidden")
		_check(not hidden_blob.contains("Elemental Magic"), "undiscovered magic discipline stays hidden")
		_check(not hidden_blob.contains("Undiscovered"), "no placeholder rows advertise unknown skills")
		_check(hidden_blob.contains("Unarmed"), "the one known discipline is listed")

	PlayerData.zones.append("Goldvale Downs")
	_check(SchoolSystem.is_school_discovered("aurelian_grand_school"), "grand school is revealed on reaching Goldvale Downs")
	_check(SchoolSystem.is_school_discovered("aurelian_university"), "university is revealed on reaching Goldvale Downs")
	_check(SchoolSystem.visible_school_ids().has("aurelian_university"), "revealed university joins the visible school list")
	if map_node != null:
		var revealed_markers := _marker_names(map_node.call("_collect_markers"))
		_check(revealed_markers.has("Aurelian Reach"), "city appears on the atlas once discovered")
		_check(revealed_markers.has("Highvale"), "Highvale appears on the atlas once discovered")
	if menu != null:
		menu.open_tab(GameMenu.Tab.SKILLS)
		var revealed_blob := _control_blob(menu)
		_check(revealed_blob.contains("Aurelian University"), "revealed university is listed on the Skills tab")
		_check(not revealed_blob.contains("Swordsmanship"), "school listings still do not name unknown skills")

	# Learning at the two far institutions. Tuition is a real entry route, so the
	# probe pays the published fees and checks the purse actually lightens.
	player.current_age = 30.0
	player.skills.reset()
	SchoolSystem.reset()
	PlayerData.add_gold(1000)
	var gold_before := PlayerData.gold
	_check(SchoolSystem.enroll("aurelian_grand_school"), "player can pay the grand school's tuition")
	_check(PlayerData.gold == gold_before - 150, "grand school tuition is deducted", "%d -> %d" % [gold_before, PlayerData.gold])
	var learnable: Array[String] = SchoolSystem.learnable_skills("aurelian_grand_school")
	_check(learnable.has("farming"), "grand school opens an unknown discipline", "learnable=%d" % learnable.size())
	var learned := SchoolSystem.learn("aurelian_grand_school", "farming")
	_check(learned and player.skills.is_skill_discovered("farming"), "grand school lesson discovers Farming")
	_check(player.skills.get_value("farming") >= 2.5, "grand school lesson grants practice", "%.2f" % player.skills.get_value("farming"))
	_check(SchoolSystem.enroll("aurelian_university"), "player can pay the university's tuition")
	_check(PlayerData.gold == gold_before - 500, "university tuition is deducted", "%d -> %d" % [gold_before, PlayerData.gold])
	var university_learned := SchoolSystem.learn("aurelian_university", "cultivation")
	_check(university_learned and player.skills.is_skill_discovered("cultivation"), "university lesson discovers Cultivation")
	player.current_age = 10.0
	SchoolSystem.reset()
	_check(not SchoolSystem.enroll("aurelian_university"), "university refuses students below age 12")
	player.current_age = 20.0
	if menu != null:
		menu.close_menu()

func _check_highvale_geometry() -> void:
	var hv_center := TerrainNoise.HIGHVALE_CENTER
	var highvale_root: Node3D = _main.get_node_or_null("Settlements/Highvale")
	_check(highvale_root != null, "Highvale geometry builds for a nearby occupant")
	var hv_labels := ""
	var hv_npcs: Array[String] = []
	if highvale_root != null:
		_check(absf(highvale_root.global_position.y - TerrainNoise.HIGHVALE_HEIGHT) < 0.5, "Highvale root stands on its plateau", "y=%.2f" % highvale_root.global_position.y)
		for node in highvale_root.find_children("*", "Label3D", true, false):
			hv_labels += str(node.text) + "\n"
		_check(hv_labels.contains("GRAND SCHOOL OF HIGHVALE"), "grand school hall is signed in Highvale")
		_check(hv_labels.contains("HIGHVALE"), "Highvale gate announces the city")
		_check(hv_labels.contains("SEAT OF THE GRAND SCHOOL"), "Highvale gate names the school")
		for node in get_tree().get_nodes_in_group("npc"):
			var npc_name := str(node.get("npc_name"))
			if npc_name in ["Chancellor Vey", "Professor Orla", "Captain Ardin", "Merchant Sable"]:
				var np: Vector3 = node.global_position
				if Vector2(np.x, np.z).distance_to(hv_center) < 70.0:
					hv_npcs.append(npc_name)
		_check(hv_npcs.size() >= 4, "grand school faculty and townsfolk stand within Highvale", ", ".join(hv_npcs))

func _marker_names(markers: Array) -> Array[String]:
	var out: Array[String] = []
	for marker in markers:
		if marker is Dictionary:
			out.append(str(marker.get("name", "")))
	return out

func _control_blob(node: Node) -> String:
	var out := ""
	if node is Label or node is Button or node is RichTextLabel:
		out += str(node.get("text")) + "\n"
	if node is Control:
		out += str(node.get("tooltip_text")) + "\n"
	for child in node.get_children():
		out += _control_blob(child)
	return out

func _frame_city() -> void:
	var city_center := TerrainNoise.CITY_CENTER
	var away := (TerrainNoise.VILLAGE_CENTER - city_center).normalized()
	var viewpoint := city_center + away * 128.0
	_camera = Camera3D.new()
	_camera.fov = 68.0
	_camera.near = 0.1
	_camera.far = 2200.0
	add_child(_camera)
	_camera.global_position = Vector3(viewpoint.x, TerrainNoise.CITY_HEIGHT + 18.0, viewpoint.y)
	_camera.look_at(Vector3(city_center.x, TerrainNoise.CITY_HEIGHT + 5.0, city_center.y), Vector3.UP)
	_camera.current = true

func _move_player_to_highvale() -> void:
	var player: Player = GameManager.player
	if player == null:
		return
	var center := TerrainNoise.HIGHVALE_CENTER
	var noise := TerrainNoise.new(GameManager.world_seed)
	player.global_position = Vector3(center.x, noise.get_height(center.x, center.y) + 2.0, center.y)
	player.velocity = Vector3.ZERO

func _frame_schools() -> void:
	if _camera == null:
		return
	var school_center := TerrainNoise.HIGHVALE_CENTER + Vector2(0.0, 34.0)
	var cam := TerrainNoise.HIGHVALE_CENTER + Vector2(0.0, -6.0)
	_camera.fov = 74.0
	_camera.global_position = Vector3(cam.x, TerrainNoise.HIGHVALE_HEIGHT + 9.0, cam.y)
	_camera.look_at(Vector3(school_center.x, TerrainNoise.HIGHVALE_HEIGHT + 5.0, school_center.y), Vector3.UP)

func _frame_gate() -> void:
	if _camera == null:
		return
	var gate := TerrainNoise.HIGHVALE_CENTER + Vector2(0.0, -60.0)
	var cam := TerrainNoise.HIGHVALE_CENTER + Vector2(0.0, -84.0)
	_camera.fov = 70.0
	_camera.global_position = Vector3(cam.x, TerrainNoise.HIGHVALE_HEIGHT + 9.0, cam.y)
	_camera.look_at(Vector3(gate.x, TerrainNoise.HIGHVALE_HEIGHT + 7.0, gate.y), Vector3.UP)

func _capture(capture_name: String) -> void:
	var image := get_viewport().get_texture().get_image()
	if image == null:
		return
	var err := image.save_png("res://captures/validation/" + capture_name)
	print("CAPTURE res://captures/validation/%s err=%d" % [capture_name, err])

func _finish() -> void:
	print("PROBE_CITY RESULT checks=%d failures=%d" % [_checks, _failures])
	set_process(false)
	await WorldTeardown.drain(get_tree(), _main)
	get_tree().quit(0 if _failures == 0 else 1)
