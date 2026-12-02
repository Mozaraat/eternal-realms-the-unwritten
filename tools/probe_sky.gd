extends Node

# Development probe: recreate the sunset reference shot and report geometry that
# sits well above the heightfield, to identify airborne props/terrain slabs.
# Run: godot --path . res://tools/probe_sky.tscn

var _t := 0.0
var _main: Node3D
var _camera: Camera3D

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	_camera = Camera3D.new()
	_camera.fov = 72.0
	_camera.near = 0.08
	_camera.far = 1600.0
	add_child(_camera)
	_camera.current = true

func _process(delta: float) -> void:
	_t += delta
	if _t < 2.5:
		return
	if _t < 3.0:
		var cycle := _main.get_node_or_null("DayNightCycle")
		if cycle:
			cycle.set("time_of_day", 0.735)
		var player := _main.get_node_or_null("Player") as Node3D
		if player:
			var noise := TerrainNoise.new(GameManager.world_seed)
			player.global_position = Vector3(8.0, noise.get_height(8.0, 8.0) + 1.1, 8.0)
		_camera.global_position = Vector3(18, 44.0, 32)
		_camera.look_at(Vector3(-30, 9.0, -70), Vector3.UP)
		return
	if _t > 7.0:
		_scan()
		get_viewport().get_texture().get_image().save_png("res://captures/probe_sky.png")
		get_tree().quit()

func _scan() -> void:
	var noise := TerrainNoise.new(GameManager.world_seed)
	print("SKY_SCAN cam=", _camera.global_position)
	_scan_node(get_tree().root, noise)

func _scan_node(node: Node, noise: TerrainNoise) -> void:
	if node is MeshInstance3D and not (node is MultiMeshInstance3D):
		var mi := node as MeshInstance3D
		if mi.is_visible_in_tree() and mi.mesh != null:
			var box := mi.get_aabb()
			var center := mi.global_transform * box.get_center()
			var size := box.size * mi.global_transform.basis.get_scale()
			if size.length() > 3.0 and _camera.is_position_in_frustum(center):
				var ground := noise.get_height(center.x, center.z)
				var dy := center.y - ground
				var dist := center.distance_to(_camera.global_position)
				if dy > 8.0 and dist > 20.0:
					print("SKY_MESH name=%s path=%s pos=%s size=%s dy=%.1f dist=%.0f screen=%s" % [
						mi.name, str(mi.get_path()), str(center), str(size), dy, dist,
						str(_camera.unproject_position(center))])
	elif node is MultiMeshInstance3D:
		var mmi := node as MultiMeshInstance3D
		if mmi.is_visible_in_tree() and mmi.multimesh != null and not _is_detail(mmi.name):
			var highest := -INF
			var where := Vector3.ZERO
			for i in range(mmi.multimesh.instance_count):
				var w: Vector3 = mmi.global_transform * mmi.multimesh.get_instance_transform(i).origin
				var dy := w.y - noise.get_height(w.x, w.z)
				if dy > highest:
					highest = dy
					where = w
			if highest > 12.0 and _camera.is_position_in_frustum(where):
				print("SKY_MMI name=%s parent=%s max_dy=%.1f at=%s screen=%s" % [
					mmi.name, mmi.get_parent().name, highest, str(where),
					str(_camera.unproject_position(where))])
	for c in node.get_children():
		_scan_node(c, noise)

func _is_detail(node_name: String) -> bool:
	var lowered := node_name.to_lower()
	for word in ["grass", "flower", "reed", "fern", "pebble", "clover", "moss"]:
		if lowered.contains(word):
			return true
	return false
