extends Node

# Development review harness for the wild biomes and dungeon interiors.
# Renders the rainforest, jungle, river systems and a few underground floors
# from fixed cinematic cameras so their dressing can be reviewed directly.

const OUT_DIR := "res://captures/validation"

var _main: Node3D
var _camera: Camera3D
var _noise: TerrainNoise
var _shot := 0
var _phase := 0
var _phase_t := 0.0
var _capture_failures := 0

var _shots := [
	{"name": "10_rainforest_canopy", "time": 0.31, "anchor": Vector2(-450, 120),
		"cam": Vector3(-46, 30, 68), "target": Vector3(4, 8, -12), "wait": 9.0},
	{"name": "11_rainforest_floor", "time": 0.33, "anchor": Vector2(-450, 120),
		"cam": Vector3(10.5, 2.2, 13.5), "target": Vector3(-3.0, 3.2, -10.0), "wait": 4.0},
	{"name": "12_jungle_canopy", "time": 0.40, "anchor": Vector2(420, -60),
		"cam": Vector3(40, 28, 66), "target": Vector3(-6, 7, -14), "wait": 9.0},
	{"name": "13_jungle_floor", "time": 0.42, "anchor": Vector2(420, -60),
		"cam": Vector3(-10.0, 2.2, 14.0), "target": Vector3(3.0, 3.0, -9.0), "wait": 4.0},
	{"name": "14_heartlands_river", "time": 0.48, "anchor": Vector2(42, 30), "cam_anchor": Vector2(42, 6),
		"cam": Vector3(0, 11.0, 0), "target": Vector3(-0.5, 0.6, 30), "wait": 7.0},
	{"name": "15_heartlands_waterfall", "time": 0.52, "anchor": Vector2(42, -16), "cam_anchor": Vector2(50, 0),
		"cam": Vector3(0, 4.0, 0), "target": Vector3(0, 4.5, -7.6), "wait": 4.0},
	{"name": "16_wild_river", "time": 0.50, "anchor": Vector2(-148, -49), "cam_anchor": Vector2(-136, -59),
		"cam": Vector3(0, 3.2, 0), "target": Vector3(-29, 0.9, 34), "wait": 8.0},
	{"name": "17_rainforest_stream", "time": 0.36, "anchor": Vector2(-452, 130), "cam_anchor": Vector2(-441, 142),
		"cam": Vector3(0, 2.8, 0), "target": Vector3(-37, 0.8, -38), "wait": 7.0},
	{"name": "18_jungle_stream", "time": 0.44, "anchor": Vector2(410, -62), "cam_anchor": Vector2(421, -52),
		"cam": Vector3(0, 2.8, 0), "target": Vector3(-39, 0.8, -33), "wait": 7.0},
	{"name": "19_worldroot_baobab", "time": 0.50, "anchor": Vector2(36, 33), "cam_anchor": Vector2(52, 48),
		"cam": Vector3(0, 10.0, 0), "target": Vector3(-7, 12.0, -7), "wait": 6.0},
	{"name": "24_river_bridge", "time": 0.50, "anchor": Vector2(43, 70), "cam_anchor": Vector2(58, 88),
		"cam": Vector3(0, 5.0, 0), "target": Vector3(0, 3.0, 0), "wait": 6.0},
	{"name": "20_dungeon_labyrinth", "floor": 0, "cam_local": Vector3(0.0, 3.0, -101.0), "target_local": Vector3(0.0, 1.2, -91.0), "wait": 3.0},
	{"name": "29_dungeon_vestibule_archive", "floor": 2, "cam_local": Vector3(-78.0, 3.2, 34.0), "target_local": Vector3(-76.0, 1.4, 24.0), "wait": 3.0},
	{"name": "30_dungeon_vestibule_forum", "floor": 1, "cam_local": Vector3(0.0, 3.4, 19.0), "target_local": Vector3(0.0, 1.2, 11.0), "wait": 3.0},
	{"name": "31_dungeon_vestibule_temple", "floor": 2, "cam_local": Vector3(77.0, 3.2, 33.0), "target_local": Vector3(79.0, 1.4, 24.0), "wait": 3.0},
	{"name": "32_dungeon_vestibule_sanctum", "floor": 2, "cam_local": Vector3(2.4, 3.6, 66.0), "target_local": Vector3(0.0, 2.0, 72.0), "wait": 3.0},
	{"name": "33_dungeon_vestibule_exchange", "floor": 0, "cam_local": Vector3(-78.0, 2.8, -33.0), "target_local": Vector3(-76.0, 1.4, -40.0), "wait": 3.0},
	{"name": "34_dungeon_archive_plaque_close", "floor": 0, "cam_local": Vector3(-75.0, 2.8, 23.0), "target_local": Vector3(-79.0, 2.0, 15.3), "wait": 3.0},
	{"name": "35_dungeon_temple_clue_close", "floor": 0, "cam_local": Vector3(76.0, 2.8, 34.0), "target_local": Vector3(76.0, 1.94, 26.45), "wait": 3.0},
	{"name": "36_dungeon_residential_beds", "floor": 0, "cam_local": Vector3(72.0, 3.4, -25.0), "target_local": Vector3(72.0, 0.65, -36.2), "wait": 3.0},
	{"name": "21_dungeon_living_caverns", "floor": 10, "cam_local": Vector3(0.0, 3.0, -101.0), "target_local": Vector3(0.0, 1.2, -91.0), "wait": 3.5},
	{"name": "22_dungeon_crystal_depths", "floor": 20, "cam_local": Vector3(0.0, 3.0, -101.0), "target_local": Vector3(0.0, 1.2, -91.0), "wait": 3.5},
	{"name": "23_dungeon_boss_arena", "floor": 0, "cam_local": Vector3(0.0, 5.2, 58.0), "target_local": Vector3(0.0, 4.2, 82.0), "wait": 3.0},
	{"name": "25_side_dungeon_adit", "time": 0.42, "anchor": Vector2(-104, -78), "cam_anchor": Vector2(-92, -71),
		"cam": Vector3(0, 3.2, 0), "target": Vector3(0, 4.6, 0), "wait": 3.0},
	{"name": "26_side_dungeon_hall", "side": true, "side_name": "Mosslight Grotto", "cam_local": Vector3(0.5, 2.8, 5.5),
		"target_local": Vector3(0.0, 2.4, -8.3), "wait": 3.5},
	{"name": "27_side_dungeon_vault", "side": true, "side_name": "Mosslight Grotto", "cam_local": Vector3(91.5, 2.4, 5.5),
		"target_local": Vector3(96.5, 1.2, 0.0), "wait": 3.5},
	{"name": "27b_ranked_dungeon_warden", "side": true, "side_name": "Mosslight Grotto", "cam_local": Vector3(129.5, 2.6, 6.0),
		"target_local": Vector3(136.5, 1.6, 0.0), "wait": 3.5},
	{"name": "28_ironback_adit", "time": 0.45, "anchor": Vector2(320, -228), "cam_anchor": Vector2(332, -220),
		"cam": Vector3(0, 3.2, 0), "target": Vector3(0, 4.6, 0), "wait": 3.0},
	{"name": "37_city_crowd", "city": true, "time": 0.5, "wait": 6.0},
]

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if "--dungeon-only" in args:
		var dungeon_shots: Array = []
		for shot in _shots:
			if shot.has("floor"):
				dungeon_shots.append(shot)
		_shots = dungeon_shots
	if "--side-only" in args:
		var ranked_shots: Array = []
		for shot in _shots:
			if shot.has("side"):
				ranked_shots.append(shot)
		_shots = ranked_shots
	if "--city-only" in args:
		var city_shots: Array = []
		for shot in _shots:
			if shot.has("city"):
				city_shots.append(shot)
		_shots = city_shots
	if "--closeup-only" in args:
		var closeup_shots: Array = []
		for shot in _shots:
			var shot_name: String = str(shot["name"])
			if shot_name.contains("plaque_close") or shot_name.contains("clue_close") or shot_name.contains("residential_beds"):
				closeup_shots.append(shot)
		_shots = closeup_shots
	# Focus a single framing by name substring, e.g. --shot=rainforest_floor.
	for arg in args:
		if arg.begins_with("--shot="):
			var wanted := arg.trim_prefix("--shot=")
			var named_shots: Array = []
			for shot in _shots:
				if str(shot["name"]).contains(wanted):
					named_shots.append(shot)
			if not named_shots.is_empty():
				_shots = named_shots
	# Review the same framing at any hour: --time=0.72 is golden hour, 0.88 night.
	for arg in args:
		if arg.begins_with("--time="):
			var override_time := float(arg.trim_prefix("--time="))
			var suffix := "_t%03d" % roundi(override_time * 100.0)
			for shot in _shots:
				shot["time"] = override_time
				shot["name"] = str(shot["name"]) + suffix
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	await get_tree().process_frame
	_noise = TerrainNoise.new(GameManager.world_seed)
	var packed: PackedScene = load("res://scenes/main.tscn")
	_main = packed.instantiate() as Node3D
	add_child(_main)
	# Art review shots want the full-resolution image, not the performance
	# governor's adaptive downgrade. Freeze it at tier 0 for the capture.
	var governor := get_node_or_null("/root/WorldGovernor")
	if governor != null:
		governor.set_process(false)
		if governor.has_method("force_tier"):
			governor.call("force_tier", 0)
	for child in _main.get_children():
		if child is CanvasLayer:
			child.visible = false
	_camera = Camera3D.new()
	_camera.name = "ReviewCamera"
	_camera.fov = 72.0
	_camera.near = 0.08
	_camera.far = 1400.0
	add_child(_camera)
	_camera.current = true

func _process(delta: float) -> void:
	if _shot >= _shots.size() or _phase == 2:
		return
	_phase_t += delta
	var shot: Dictionary = _shots[_shot]
	if _phase == 0:
		if _phase_t < 1.6:
			return
		_apply_shot(shot)
		_phase = 1
		_phase_t = 0.0
	elif _phase_t >= float(shot.get("wait", 4.0)):
		_phase = 2
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var path := "%s/%s.png" % [OUT_DIR, str(shot["name"])]
		var err := image.save_png(path)
		if err != OK:
			_capture_failures += 1
		print("REVIEW %s err=%d" % [path, err])
		_shot += 1
		_phase = 0
		_phase_t = 0.0
		if _shot >= _shots.size():
			if _capture_failures > 0:
				print("VALIDATION_FAIL dungeon image captures=%d" % _capture_failures)
			print("DUNGEON_REVIEW_RESULT shots=%d failures=%d" % [_shot, _capture_failures])
			get_tree().quit()

func _apply_shot(shot: Dictionary) -> void:
	if shot.has("floor"):
		_apply_dungeon_shot(shot)
		return
	if shot.has("side"):
		_apply_side_dungeon_shot(shot)
		return
	if shot.has("city"):
		_apply_city_shot(shot)
		return
	_restore_overworld()
	var cycle := _main.get_node_or_null("DayNightCycle")
	if cycle:
		cycle.set("time_of_day", float(shot["time"]))
	var anchor: Vector2 = shot["anchor"]
	var ground := _noise.get_height(anchor.x, anchor.y)
	var cam_anchor: Vector2 = shot.get("cam_anchor", anchor)
	var cam_ground := _noise.get_height(cam_anchor.x, cam_anchor.y)
	var player := _main.get_node_or_null("Player") as Node3D
	if player:
		player.global_position = Vector3(anchor.x, ground + 1.2, anchor.y)
		player.velocity = Vector3.ZERO
	_camera.global_position = Vector3(cam_anchor.x, cam_ground, cam_anchor.y) + (shot["cam"] as Vector3)
	_camera.look_at(Vector3(anchor.x, ground, anchor.y) + (shot["target"] as Vector3), Vector3.UP)
	_camera.current = true

func _apply_dungeon_shot(shot: Dictionary) -> void:
	var ds := _main.get_node_or_null("DungeonSystem")
	if ds == null:
		return
	var floor_i: int = int(shot["floor"])
	var build_start_usec: int = Time.get_ticks_usec()
	var room: Node3D = ds.call("_ensure_room", floor_i)
	var build_ms: int = (Time.get_ticks_usec() - build_start_usec) / 1000
	ds.call("_apply_dungeon_environment", floor_i)
	ds.call("_show_floor", floor_i)
	var census: Dictionary = _dungeon_census(room)
	print("DUNGEON_SHOT floor=%d build_ms=%d nodes=%d meshes=%d lights=%d labels=%d" % [floor_i + 1, build_ms, census.nodes, census.meshes, census.lights, census.labels])
	var origin: Vector3 = room.global_position
	_camera.global_position = origin + (shot["cam_local"] as Vector3)
	_camera.look_at(origin + (shot["target_local"] as Vector3), Vector3.UP)
	_camera.current = true

func _dungeon_census(root: Node) -> Dictionary:
	var counts := {"nodes": 0, "meshes": 0, "lights": 0, "labels": 0}
	var pending: Array[Node] = [root]
	while not pending.is_empty():
		var node: Node = pending.pop_back()
		counts.nodes += 1
		if node is MeshInstance3D:
			counts.meshes += 1
		elif node is Light3D:
			counts.lights += 1
		elif node is Label3D:
			counts.labels += 1
		for child in node.get_children():
			pending.append(child)
	return counts

func _apply_side_dungeon_shot(shot: Dictionary) -> void:
	# Resolve the live ranked dungeon by name so captures follow the catalogue
	# rather than duplicating sink heights or chamber offsets.
	var exploration := _main.get_node_or_null("EnvironmentalExploration")
	var caves: Array = []
	if exploration:
		caves = exploration.get("_caves") as Array
	var record: Dictionary = {}
	var wanted := str(shot.get("side_name", ""))
	for candidate in caves:
		if str(candidate.get("name", "")) == wanted:
			record = candidate
			break
	if record.is_empty() and not caves.is_empty():
		record = caves[0]
	if record.is_empty():
		return
	var room := record.get("room") as Node3D
	if room == null:
		return
	var origin: Vector3 = room.global_position
	# The caves run on their own dark environment, so the shot matches the game.
	if exploration and exploration.has_method("_apply_cave_environment"):
		exploration.call("_apply_cave_environment", true)
	_camera.global_position = origin + (shot["cam_local"] as Vector3)
	_camera.look_at(origin + (shot["target_local"] as Vector3), Vector3.UP)
	_camera.current = true

func _apply_city_shot(shot: Dictionary) -> void:
	# The city crowd only builds while the player is near the settlement, so the
	# camera sits in the plaza with the player on the boulevard.
	_restore_overworld()
	var cycle := _main.get_node_or_null("DayNightCycle")
	if cycle:
		cycle.set("time_of_day", float(shot.get("time", 0.5)))
	var center: Vector2 = TerrainNoise.CITY_CENTER
	var axis: Vector2 = (TerrainNoise.VILLAGE_CENTER - center).normalized()
	var side := Vector2(-axis.y, axis.x)
	var height: float = TerrainNoise.CITY_HEIGHT
	var player := _main.get_node_or_null("Player") as Node3D
	if player:
		var standing := center + axis * 30.0
		player.global_position = Vector3(standing.x, height + 1.2, standing.y)
		player.velocity = Vector3.ZERO
	var cam_pos := center + axis * 24.0 + side * 8.0
	var look := center + axis * 58.0 - side * 2.0
	_camera.global_position = Vector3(cam_pos.x, height + 3.2, cam_pos.y)
	_camera.look_at(Vector3(look.x, height + 1.4, look.y), Vector3.UP)
	_camera.current = true

func _restore_overworld() -> void:
	var ds := _main.get_node_or_null("DungeonSystem")
	if ds and bool(ds.get("inside")) == false:
		ds.call("_restore_overworld_environment")
	var exploration := _main.get_node_or_null("EnvironmentalExploration")
	if exploration and exploration.has_method("_apply_cave_environment"):
		exploration.call("_apply_cave_environment", false)
