extends Node

const MAIN_SCENE := preload("res://scenes/main.tscn")
const WorldTeardown := preload("res://tools/world_teardown.gd")
const CAPTURE_DIRECTORY := "res://captures/validation"

# Distance rings measured from TerrainNoise.VILLAGE_CENTER (-25, -30). The
# vegetation exclusion finishes ~34 m out, so the fringe stations sit just past
# it and the wild station acts as an unchanged control.
const STATIONS: Array[Dictionary] = [
	{"id": "village_edge", "point": Vector2(15.0, -30.0), "look": Vector2(-25.0, -30.0), "eye": 1.65},
	{"id": "village_meadow", "point": Vector2(-25.0, 55.0), "look": Vector2(-25.0, 8.0), "eye": 1.65},
	{"id": "village_garden", "point": Vector2(-52.0, -66.0), "look": Vector2(-25.0, -34.0), "eye": 1.65},
	{"id": "wild_control", "point": Vector2(-25.0, 190.0), "look": Vector2(-25.0, 150.0), "eye": 1.65},
]
const KINDS: Array[String] = ["Grass", "Flower", "Bush", "Fern", "Reed", "Mushroom", "Pebble", "Tree"]

var _main: Node3D
var _capture_camera: Camera3D
var _visual := false
var _failures := 0
var _checks := 0


func _ready() -> void:
	if not OS.get_user_data_dir().contains("Gameplay Validation"):
		push_error("Run through tools/run_gameplay_tests.py to isolate save files.")
		get_tree().quit(1)
		return
	_visual = DisplayServer.get_name() != "headless"
	if _visual:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAPTURE_DIRECTORY))
	await _run()
	get_tree().quit(1 if _failures > 0 else 0)


func _run() -> void:
	# The probe is itself the starting scene, so adding the world must wait until
	# the tree finishes setting up this node's children.
	await get_tree().process_frame
	_main = MAIN_SCENE.instantiate()
	get_tree().root.add_child(_main)
	get_tree().current_scene = _main
	var player := await _wait_player()
	if player == null:
		_fail("boot.player")
		return
	await _wait_frames(60)
	_dismiss_story_cards()
	await _wait_frames(10)
	for station in STATIONS:
		await _measure(station)
	print("DENSITY_RESULT checks=%d failures=%d" % [_checks, _failures])
	await _close_main()


func _measure(station: Dictionary) -> void:
	var player: CharacterBody3D = GameManager.player
	var chunks := GameManager.chunk_manager as ChunkManager
	var point: Vector2 = station["point"]
	if chunks == null or not chunks.is_ground_ready(Vector3(point.x, 0.0, point.y)):
		_fail("ready.%s" % station["id"])
		return
	player.set_physics_process(false)
	player.global_position = Vector3(point.x, 4096.0, point.y)
	player.velocity = Vector3.ZERO
	var settled := false
	for _frame in range(600):
		await get_tree().process_frame
		if chunks.is_ground_ready(Vector3(point.x, 0.0, point.y)):
			settled = true
			break
	_check("ready.%s" % station["id"], settled, "terrain streams in at the station")
	if not settled:
		return
	player.global_position = Vector3(point.x, GameManager.ground_height(point.x, point.y) + 0.25, point.y)
	player.velocity = Vector3.ZERO
	await _wait_frames(240)
	player.set_physics_process(true)

	var census := _census()
	var dist: float = point.distance_to(TerrainNoise.VILLAGE_CENTER)
	print("DENSITY_STATION id=%s pos=%.0f,%.0f village_dist=%.0f" % [station["id"], point.x, point.y, dist])
	for kind in KINDS:
		var data: Dictionary = census.get(kind, {})
		if data.is_empty():
			continue
		print("DENSITY_CENSUS station=%s kind=%s nodes=%d instances=%d tris=%d" % [
			station["id"], kind.to_lower(), int(data["nodes"]), int(data["instances"]), int(data["tris"])])
	_check("census.%s" % station["id"], int(census.get("Grass", {}).get("instances", 0)) > 0, "grass multimeshes exist in the loaded ring")

	var fps := await _sample_fps(150)
	print("DENSITY_FPS station=%s fps=%.1f" % [station["id"], fps])
	_check("fps.%s" % station["id"], fps > 0.0, "frame sample collected")
	await _capture(station)


func _census() -> Dictionary:
	var out := {}
	if not is_instance_valid(_main):
		return out
	var stack: Array[Node] = [_main]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is MultiMeshInstance3D:
			var mmi := node as MultiMeshInstance3D
			var key := String(mmi.name)
			var mm := mmi.multimesh
			if mm == null:
				continue
			var data: Dictionary = out.get(key, {"nodes": 0, "instances": 0, "tris": 0})
			data["nodes"] = int(data["nodes"]) + 1
			data["instances"] = int(data["instances"]) + mm.instance_count
			var mesh := mm.mesh
			if mesh != null:
				for s in range(mesh.get_surface_count()):
					data["tris"] = int(data["tris"]) + int(mesh.surface_get_array_len(s) / 3) * mm.instance_count
			out[key] = data
		stack.append_array(node.get_children())
	return out


func _sample_fps(frames: int) -> float:
	var total := 0.0
	for _i in range(frames):
		await get_tree().process_frame
		total += float(Performance.get_monitor(Performance.TIME_FPS))
	return total / float(frames)


func _capture(station: Dictionary) -> void:
	if not _visual:
		return
	var point: Vector2 = station["point"]
	var look: Vector2 = station["look"]
	# The eye height is measured off the terrain surface, not off world Y=0: the
	# village pad sits at 3.4 m, so an absolute eye height buries the camera under
	# the single-sided ground mesh and the shot comes out as water seen from below.
	var ground_y: float = GameManager.ground_height(point.x, point.y)
	var look_y: float = GameManager.ground_height(look.x, look.y)
	var target := Vector3(point.x, ground_y + float(station["eye"]), point.y)
	var dirs := {
		"look": Vector3(look.x - point.x, 0.0, look.y - point.y).normalized(),
		"back": Vector3(point.x - look.x, 0.0, point.y - look.y).normalized(),
		"left": Vector3(look.y - point.y, 0.0, point.x - look.x).normalized(),
	}
	if _capture_camera == null:
		_capture_camera = Camera3D.new()
		_capture_camera.far = 600.0
		add_child(_capture_camera)
	var previous := get_viewport().get_camera_3d()
	_capture_camera.fov = 62.0
	for dir_name in dirs:
		var d: Vector3 = dirs[dir_name]
		var aim := Vector3(target.x + d.x * 12.0, look_y + float(station["eye"]) * 0.55, target.z + d.z * 12.0)
		_capture_camera.global_position = target
		_capture_camera.look_at(aim, Vector3.UP)
		_capture_camera.current = true
		await _wait_frames(6)
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		var path := CAPTURE_DIRECTORY.path_join("density_%s_%s.png" % [station["id"], String(dir_name)])
		var err := image.save_png(path)
		_check("capture.%s.%s" % [station["id"], String(dir_name)], err == OK, "frame written", path)
	_capture_camera.current = false
	if is_instance_valid(previous):
		previous.current = true


func _dismiss_story_cards() -> void:
	var story: Node = _main.get_node_or_null("StoryLayer") if is_instance_valid(_main) else null
	if story == null:
		return
	for _attempt in range(12):
		var showing := bool(story.get("_showing"))
		var queue: Array = story.get("_queue")
		if not showing and (queue == null or queue.is_empty()):
			return
		if showing:
			var press := InputEventKey.new()
			press.keycode = KEY_SPACE
			press.pressed = true
			Input.parse_input_event(press)
			var release := InputEventKey.new()
			release.keycode = KEY_SPACE
			release.pressed = false
			Input.parse_input_event(release)
		await _wait_frames(6)


func _wait_player() -> CharacterBody3D:
	for _frame in range(300):
		await get_tree().process_frame
		if is_instance_valid(GameManager.player) and GameManager.chunk_manager != null:
			return GameManager.player as CharacterBody3D
	return null


func _wait_frames(count: int) -> void:
	for _i in range(count):
		await get_tree().process_frame


func _check(name: String, passed: bool, message: String, detail := "") -> void:
	_checks += 1
	if not passed:
		_failures += 1
		print("DENSITY_FAIL %s %s %s" % [name, message, detail])


func _fail(name: String) -> void:
	_checks += 1
	_failures += 1
	print("DENSITY_FAIL %s" % name)


func _close_main() -> void:
	get_tree().current_scene = self
	await WorldTeardown.drain(get_tree(), _main)
	_main = null
