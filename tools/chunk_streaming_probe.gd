extends Node

var _checks := 0
var _failures := 0
var _camera: Camera3D
var _capture_enabled := false

func _ready() -> void:
	_capture_enabled = DisplayServer.get_name() != "headless"
	if _capture_enabled:
		_setup_capture()
	for chunk_pos in [Vector2i(-2, 0), Vector2i(2, -1), Vector2i(3, -2), Vector2i(-1, 0)]:
		await _check_chunk(chunk_pos)
	print("CHUNK_STREAMING_RESULT checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)

func _check_chunk(chunk_pos: Vector2i) -> void:
	var uninterrupted := Chunk.new()
	uninterrupted.setup(chunk_pos, TerrainNoise.new(41723), null)
	add_child(uninterrupted)
	var sliced := Chunk.new()
	sliced.setup(chunk_pos, TerrainNoise.new(41723), null)
	add_child(sliced)
	uninterrupted.build_terrain_now()
	sliced.build_terrain_now()
	_check(uninterrupted.heights == sliced.heights, "terrain samples match at %s" % chunk_pos)
	_check(not uninterrupted.terrain_pending() and not sliced.terrain_pending(), "synchronous terrain leaves no worker task at %s" % chunk_pos)
	var uninterrupted_calls := 0
	while uninterrupted.stage < 2:
		uninterrupted.advance(100000)
		uninterrupted_calls += 1
	var sliced_calls := 0
	var budgets := [80, 160, 320, 640]
	while sliced.stage < 2 and sliced_calls < 10000:
		sliced.advance(budgets[sliced_calls % budgets.size()])
		sliced_calls += 1
	_check(sliced.stage == 2, "sliced props finish at %s" % chunk_pos)
	_check(sliced_calls > uninterrupted_calls, "sliced props resume across calls at %s" % chunk_pos)
	_check_snapshot(_snapshot(uninterrupted), _snapshot(sliced), "prop layout is deterministic at %s" % chunk_pos)
	while not uninterrupted.done:
		uninterrupted.advance(100000)
	while not sliced.done:
		sliced.advance(100000)
	_check(uninterrupted.done and sliced.done, "grass stages finish at %s" % chunk_pos)
	_check_snapshot(_snapshot(uninterrupted), _snapshot(sliced), "full chunk layout is deterministic at %s" % chunk_pos)
	if _capture_enabled:
		uninterrupted.hide()
		await _capture_chunk(sliced, chunk_pos)
	print("CHUNK_STREAMING chunk=%s uninterrupted_calls=%d sliced_calls=%d" % [chunk_pos, uninterrupted_calls, sliced_calls])
	uninterrupted.queue_free()
	sliced.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame

func _setup_capture() -> void:
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_material := ProceduralSkyMaterial.new()
	sky_material.sky_top_color = Color(0.22, 0.38, 0.62)
	sky_material.sky_horizon_color = Color(0.68, 0.76, 0.84)
	sky_material.ground_bottom_color = Color(0.12, 0.14, 0.12)
	sky_material.ground_horizon_color = Color(0.68, 0.76, 0.84)
	sky.sky_material = sky_material
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.ambient_light_energy = 0.65
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world_environment := WorldEnvironment.new()
	world_environment.environment = environment
	add_child(world_environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48.0, -32.0, 0.0)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	add_child(sun)
	_camera = Camera3D.new()
	_camera.fov = 52.0
	_camera.near = 0.1
	_camera.far = 500.0
	_camera.current = true
	add_child(_camera)

func _capture_chunk(chunk: Chunk, chunk_pos: Vector2i) -> void:
	var focus := chunk.global_position + Vector3(32.0, chunk.height_local(32.0, 32.0) + 2.0, 32.0)
	_camera.global_position = focus + Vector3(48.0, 46.0, 48.0)
	_camera.look_at(focus)
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := "res://captures/validation/chunk_streaming_%d_%d.png" % [chunk_pos.x, chunk_pos.y]
	DirAccess.make_dir_recursive_absolute("res://captures/validation")
	var err := image.save_png(path)
	print("CAPTURE %s err=%d" % [path, err])

func _snapshot(root: Node) -> Array:
	var result: Array = []
	_collect_snapshot(root, "chunk", result)
	return result

func _collect_snapshot(node: Node, path: String, result: Array) -> void:
	if node is Node3D:
		result.append([path, node.get_class(), node.position, node.rotation, node.scale])
	else:
		result.append([path, node.get_class()])
	if node is MeshInstance3D:
		var mesh: Mesh = node.mesh
		result.append(["mesh", path, mesh.get_class(), mesh.resource_path, mesh.get_surface_count()])
	if node is MultiMeshInstance3D:
		var multimesh: MultiMesh = node.multimesh
		result.append(["multimesh", path, multimesh.mesh.get_class(), multimesh.mesh.resource_path, multimesh.instance_count, multimesh.use_colors])
		for index in range(multimesh.instance_count):
			result.append(["instance", path, index, multimesh.get_instance_transform(index)])
			if multimesh.use_colors:
				result.append(["color", path, index, multimesh.get_instance_color(index)])
	if node is CollisionShape3D:
		result.append(["collision", path, node.shape.get_class(), node.position, node.rotation, node.scale])
	for index in range(node.get_child_count()):
		var child := node.get_child(index)
		var label: String = child.get_class() if child.name.begins_with("@") else child.name
		_collect_snapshot(child, path + "/" + str(index) + ":" + label, result)

func _check_snapshot(expected: Array, actual: Array, message: String) -> void:
	var matches := expected == actual
	if not matches:
		for index in range(mini(expected.size(), actual.size())):
			if expected[index] != actual[index]:
				push_error("CHUNK_STREAMING mismatch entry=%d expected=%s actual=%s" % [index, str(expected[index]), str(actual[index])])
				break
		if expected.size() != actual.size():
			push_error("CHUNK_STREAMING size mismatch expected=%d actual=%d" % [expected.size(), actual.size()])
	_check(matches, message)

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("CHUNK_STREAMING PASS " + message)
	else:
		_failures += 1
		push_error("CHUNK_STREAMING FAIL " + message)
