extends Node

# Validation probe for the pilot authored asset: the Blender-authored Arcane
# Spire tower. It loads the real main scene, teleports the player next to the
# occupancy-gated Arcane Spire, verifies the swapped tower (mesh bounds, origin
# and the untouched procedural collision), and writes two captures.
#
# Run through the sandboxed runner only:
#   py tools/run_gameplay_tests.py --scene=res://tools/authored_spire_probe.tscn \
#       --visual --expect="AUTHORED_SPIRE_RESULT checks="

const OUT_DIR := "res://captures/validation"
const ASSET_ID := "arcane_spire_tower"

var _main: Node3D
var _player: Node3D
var _cam: Camera3D
var _spire: Node3D
var _build: Node3D
var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _have_mesh := false
var _triangles := 0

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	for ui_name in ["PlayerHUD", "WorldMap", "DialogueBox", "GameMenu", "StationPanel", "ChatWindow", "StoryLayer", "MMORPGNetworkPanel"]:
		var ui := _main.get_node_or_null(ui_name)
		if ui is CanvasLayer:
			(ui as CanvasLayer).visible = false
		elif ui is CanvasItem:
			(ui as CanvasItem).visible = false
	var day := get_tree().get_first_node_in_group("day_night")
	if day:
		day.set("time_of_day", 0.42)
		day.set_process(false)
	_cam = Camera3D.new()
	_cam.name = "AuthoredSpireCaptureCamera"
	_cam.fov = 65.0
	_cam.near = 0.1
	_cam.far = 1200.0
	add_child(_cam)
	_cam.current = true
	_check(AuthoredAssets.is_available(ASSET_ID),
		"authored glb is imported (%s)" % AuthoredAssets.model_path(ASSET_ID))
	print("AUTHORED_SPIRE asset=%s cached=%s" % [
		AuthoredAssets.model_path(ASSET_ID), str(AuthoredAssets.load_scene(ASSET_ID) != null)])

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print("AUTHORED_SPIRE %s %s" % ["PASS" if condition else "FAIL", label])

func _process(delta: float) -> void:
	if _player == null:
		_player = GameManager.player as Node3D
		if _player == null:
			return
		_player.set_physics_process(false)
		_player.set("_invuln", 999.0)
	_t += delta
	match _stage:
		0:
			if _t >= 0.5:
				_check_procedural_path()
				_move_player_to_spire()
				_stage = 1
				_t = 0.0
		1:
			_spire = _main.get_node_or_null("Settlements/ArcaneSpire")
			if _spire != null:
				_stage = 2
				_t = 0.0
				print("AUTHORED_SPIRE settlement built at %s" % str(_spire.global_position))
			elif _t > 20.0:
				_check(false, "spire settlement built for a nearby occupant")
				_finish()
		2:
			if _t >= 1.5:
				_verify_swap()
				_aim(Vector3(26.0, 17.0, 34.0), Vector3(0.0, 14.0, 0.0))
				_stage = 3
				_t = 0.0
		3:
			if _t >= 0.6:
				_capture("authored_spire_tower_wide.png")
				_aim(Vector3(0.0, 5.0, 13.5), Vector3(0.0, 3.8, 5.0))
				_stage = 4
				_t = 0.0
		4:
			if _t >= 0.6:
				_capture("authored_spire_tower_door.png")
				_finish()

func _move_player_to_spire() -> void:
	var noise := TerrainNoise.new(GameManager.world_seed)
	var target := TerrainNoise.SPIRE_CENTER + Vector2(0.0, 42.0)
	_player.global_position = Vector3(target.x, noise.get_height(target.x, target.y) + 2.0, target.y)
	_player.set("velocity", Vector3.ZERO)

func _check_procedural_path() -> void:
	# The original builder must still work and must not emit the authored node.
	BuildingKit.use_authored_spire = false
	var procedural: Node3D = BuildingKit.make_spire()
	add_child(procedural)
	var body := procedural.get_node_or_null("Body") as StaticBody3D
	var mesh_inst := body.get_node_or_null("Mesh") as MeshInstance3D if body else null
	var surfaces := mesh_inst.mesh.get_surface_count() if mesh_inst and mesh_inst.mesh else 0
	_check(mesh_inst != null and surfaces >= 8, "procedural tower still builds (%d surfaces)" % surfaces)
	_check(procedural.get_node_or_null("AuthoredTower") == null, "procedural mode adds no authored node")
	procedural.queue_free()
	BuildingKit.use_authored_spire = true

func _verify_swap() -> void:
	_build = _spire.get_node_or_null("SpireBuildings")
	_check(_build != null, "SpireBuildings root present")
	if _build == null:
		return
	var body := _build.get_node_or_null("Body") as StaticBody3D
	_check(body != null, "procedural collision body present")
	var authored := _build.get_node_or_null("AuthoredTower")
	_check(authored != null, "AuthoredTower node instantiated from glb")
	if authored == null or body == null:
		return

	_check(authored.global_position.distance_to(_build.global_position) < 0.01,
		"authored tower anchored at courtyard origin (%.3f m offset)" % authored.global_position.distance_to(_build.global_position))

	var aabb := AABB()
	var first := true
	var mesh_nodes := authored.find_children("*", "MeshInstance3D", true, false)
	for node in mesh_nodes:
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		var to_build := _build.global_transform.affine_inverse() * mi.global_transform
		var moved := _transform_aabb(to_build, mi.get_aabb())
		if first:
			aabb = moved
			first = false
		else:
			aabb = aabb.merge(moved)
		_triangles += mi.mesh.get_faces().size() / 3
		_have_mesh = true
	print("AUTHORED_SPIRE mesh_nodes=%d tris=%d aabb_min=%s aabb_size=%s" % [
		mesh_nodes.size(), _triangles, str(aabb.position), str(aabb.size)])
	_check(_have_mesh, "authored glb contains mesh geometry")
	_check(aabb.size.y > 30.5 and aabb.size.y < 32.5,
		"tower height matches procedural silhouette (%.2f m, procedural apex 31.4 m)" % aabb.size.y)
	_check(maxf(aabb.size.x, aabb.size.z) > 10.5 and maxf(aabb.size.x, aabb.size.z) < 12.0,
		"tower footprint matches procedural balcony (%.2f m, procedural 11.4 m)" % maxf(aabb.size.x, aabb.size.z))
	_check(_triangles >= 1500, "authored mesh triangle budget (%d tris)" % _triangles)

	var collision_shapes := 0
	var main_cylinder := false
	for child in body.get_children():
		if child is CollisionShape3D:
			collision_shapes += 1
			var shape := (child as CollisionShape3D).shape
			if shape is CylinderShape3D and is_equal_approx(shape.radius, 5.0) and is_equal_approx(shape.height, 22.0):
				main_cylinder = true
	_check(collision_shapes >= 30, "procedural collision ring intact (%d shapes)" % collision_shapes)
	_check(main_cylinder, "main tower collision cylinder r=5.0 h=22.0 unchanged")

	# The authored mesh must not replace or hide the procedural collision layer.
	_check(body.collision_layer == Constants.LAYER_WORLD, "collision layer stays LAYER_WORLD")

func _transform_aabb(xf: Transform3D, box: AABB) -> AABB:
	var result := AABB(xf * box.position, Vector3.ZERO)
	for i in range(8):
		var corner := box.position + Vector3(
			box.size.x * float(i & 1),
			box.size.y * float((i >> 1) & 1),
			box.size.z * float((i >> 2) & 1))
		result = result.expand(xf * corner)
	return result


func _aim(offset: Vector3, look_offset: Vector3) -> void:
	var base := _build.global_position if _build != null else _spire.global_position
	_cam.global_position = base + offset
	_cam.look_at(base + look_offset, Vector3.UP)


func _capture(file_name: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var path := "%s/%s" % [OUT_DIR, file_name]
	var err := image.save_png(path)
	print("AUTHORED_SPIRE_CAPTURE path=%s err=%d size=%s" % [path, err, str(image.get_size())])
	_check(err == OK and image.get_width() > 0, "capture written: %s" % file_name)

func _finish() -> void:
	print("AUTHORED_SPIRE_RESULT checks=%d failures=%d tris=%d" % [_checks, _failures, _triangles])
	get_tree().quit(1 if _failures > 0 else 0)
