extends Node

# Development capture: proves saplings in the live streamed world grow on the
# world growth tick, and frames staged maturity so the stages read at a glance.

var _main: Node3D
var _cam: Camera3D
var _t := 0.0
var _stage := 0
var _before: Dictionary = {}
var _demo: Node3D

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures"))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	_cam = Camera3D.new()
	_cam.fov = 62.0
	_cam.near = 0.05
	_cam.far = 400.0
	add_child(_cam)
	_cam.current = true

func _tap_space() -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_SPACE
		ev.physical_keycode = KEY_SPACE
		ev.pressed = pressed
		Input.parse_input_event(ev)

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t > 2.6:
		_stage = 1
		_tap_space()
	elif _stage == 1 and _t > 3.1:
		_stage = 2
		_tap_space()
	elif _stage == 2 and _t > 8.5:
		_stage = 3
		_snapshot_maturity()
		_build_demo()
	elif _stage == 3 and _t > 10.5:
		_stage = 4
		_save("world_growth_before.png")
	elif _stage == 4 and _t > 39.5:
		_stage = 5
		_report_growth()
		_save("world_growth_after.png")
		get_tree().quit()

func _save(file_name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png("res://captures/" + file_name)
	print("GROWTH_CAPTURE saved %s err=%d size=%s" % [file_name, err, str(img.get_size())])

func _snapshot_maturity() -> void:
	for n in get_tree().get_nodes_in_group("sapling"):
		if n is GrowingTree:
			_before[n.get_instance_id()] = (n as GrowingTree).maturity
	print("GROWTH_CAPTURE saplings at start=%d" % _before.size())

func _report_growth() -> void:
	var ticked := 0
	var max_delta := 0.0
	var total_delta := 0.0
	var born := 0
	var current := 0
	for n in get_tree().get_nodes_in_group("sapling"):
		if not n is GrowingTree:
			continue
		current += 1
		var id := n.get_instance_id()
		if not _before.has(id):
			born += 1
			continue
		var delta: float = (n as GrowingTree).maturity - float(_before[id])
		if delta > 0.0001:
			ticked += 1
			total_delta += delta
			max_delta = maxf(max_delta, delta)
	var average := total_delta / float(ticked) if ticked > 0 else 0.0
	print("GROWTH_CAPTURE after %.1fs saplings=%d ticked=%d new=%d avg_delta=%.3f max_delta=%.3f season=%s" % [_t, current, ticked, born, average, max_delta, ClimateSystem.get_season_name()])

func _build_demo() -> void:
	var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
	var noise := TerrainNoise.new(GameManager.world_seed)
	var base := Vector3.ZERO
	var outward := Vector3.BACK
	var found := false
	var center := TerrainNoise.VILLAGE_CENTER
	for step in [48.0, 54.0, 60.0, 42.0]:
		var radius := float(step)
		for i in range(32):
			var ang := TAU * float(i) / 32.0
			var dir := Vector3(cos(ang), 0, sin(ang))
			var probe := Vector3(center.x, 0, center.y) + dir * radius
			var h: float = _height(cm, noise, probe.x, probe.z)
			if h < 1.5 or h > 8.5:
				continue
			if noise.settlement_mask(probe.x, probe.z) > 0.05:
				continue
			if noise.get_path_amount(probe.x, probe.z) > 0.10:
				continue
			if noise.get_forest_density(probe.x, probe.z, h) > 0.25:
				continue
			var relief := 0.0
			for k in range(8):
				var a2 := TAU * float(k) / 8.0
				relief = maxf(relief, absf(_height(cm, noise, probe.x + cos(a2) * 2.5, probe.z + sin(a2) * 2.5) - h))
			if relief > 0.7:
				continue
			var dry := true
			for d in [2.0, 4.4, 6.5]:
				if _height(cm, noise, probe.x + dir.x * float(d), probe.z + dir.z * float(d)) < 0.8:
					dry = false
					break
			if not dry:
				continue
			base = Vector3(probe.x, h, probe.z)
			outward = dir
			found = true
			break
		if found:
			break
	if not found:
		print("GROWTH_CAPTURE no open grass patch found for the demo")
		return
	var fwd := -outward
	var right := Vector3(fwd.z, 0, -fwd.x)
	_demo = Node3D.new()
	_demo.name = "GrowthDemo"
	add_child(_demo)
	var stages := [0.10, 0.35, 0.65, 0.95]
	var offset := -2.25
	for maturity in stages:
		var p := base + right * offset
		p.y = _height(cm, noise, p.x, p.z) + 0.02
		var tree := GrowingTree.new()
		tree.species = "broadleaf"
		tree.maturity = float(maturity)
		tree.position = p
		_demo.add_child(tree)
		offset += 1.5
	_cam.global_position = base + outward * 5.2 + Vector3.UP * 2.6
	_cam.look_at(base + Vector3.UP * 1.0)
	print("GROWTH_CAPTURE demo anchor=%s outward=%s" % [str(base), str(outward)])

func _height(cm: ChunkManager, noise: TerrainNoise, x: float, z: float) -> float:
	if cm != null:
		return cm.get_height(x, z)
	return noise.get_height(x, z)
