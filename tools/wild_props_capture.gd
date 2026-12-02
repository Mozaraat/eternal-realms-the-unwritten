extends Node

# Development capture: proves the wild-prop pass runs in the streamed world and
# shows the full set of usable props at human scale.

var _main: Node3D
var _cam: Camera3D
var _t := 0.0
var _stage := 0
var _demo: Node3D
const AmbientPropsScript := preload("res://systems/ambient_props.gd")
const WildPropScript := preload("res://entities/wild_prop.gd")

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
		_report()
		_build_demo()
	elif _stage == 3 and _t > 10.2:
		_stage = 4
		if _demo == null:
			print("WILD_CAPTURE demo not built")
	elif _stage == 4 and _t > 11.0:
		_stage = 5
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png("res://captures/world_props.png")
		print("WILD_CAPTURE err=%d size=%s" % [err, str(img.get_size())])
		get_tree().quit()

func _report() -> void:
	var props = AmbientPropsScript.instance
	if props == null:
		print("WILD_CAPTURE FAIL no AmbientProps instance")
		return
	var kinds := {}
	for c in props.get_children():
		var key := ""
		if c is RigidBody3D:
			key = "kickable:" + str(c.name).split("_")[0].to_lower()
		elif c.get_script() == WildPropScript:
			key = str(c.kind)
		if key != "":
			kinds[key] = int(kinds.get(key, 0)) + 1
	print("WILD_CAPTURE spots=%d active=%d kinds=%s" % [props.spot_count(), props.active_count(), str(kinds)])

func _build_demo() -> void:
	var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
	if cm == null:
		return
	var noise := TerrainNoise.new(GameManager.world_seed)
	var center := TerrainNoise.VILLAGE_CENTER
	var base := Vector3.ZERO
	var outward := Vector3.BACK
	var found := false
	for radius in [48.0, 54.0, 60.0, 42.0]:
		var r := float(radius)
		for i in range(32):
			var ang := TAU * float(i) / 32.0
			var dir := Vector3(cos(ang), 0, sin(ang))
			var probe := Vector3(center.x, 0, center.y) + dir * r
			var h: float = cm.get_height(probe.x, probe.z)
			if h < 1.5 or h > 8.5:
				continue
			if noise.settlement_mask(probe.x, probe.z) > 0.05:
				continue
			if noise.get_path_amount(probe.x, probe.z) > 0.10:
				continue
			var relief := 0.0
			for k in range(8):
				var a2 := TAU * float(k) / 8.0
				relief = maxf(relief, absf(cm.get_height(probe.x + cos(a2) * 2.5, probe.z + sin(a2) * 2.5) - h))
			if relief > 0.7:
				continue
			# Keep the camera's own standing ground and near view dry and level.
			var dry := true
			for d in [2.0, 4.4, 6.5]:
				if cm.get_height(probe.x + dir.x * float(d), probe.z + dir.z * float(d)) < 0.8:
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
		print("WILD_CAPTURE no open grass patch found for the demo")
		return
	var fwd := -outward
	var right := Vector3(fwd.z, 0, -fwd.x)
	_demo = Node3D.new()
	_demo.name = "WildPropDemo"
	add_child(_demo)
	var layout := [
		["leaf_pile", -2.8], ["dig_spot", -1.4], ["clay_bank", 0.0], ["reed_bed", 1.4], ["stream_edge", 2.8],
	]
	for entry in layout:
		var p := base + right * float(entry[1])
		p.y = cm.get_height(p.x, p.z) + 0.02
		var prop = WildPropScript.new()
		prop.configure(str(entry[0]), 900 + int(entry[1] * 10.0))
		prop.position = p
		_demo.add_child(prop)
	var stone := AmbientPropsScript.make_kickable("stone", 5150)
	stone.position = base + right * -3.4 + fwd * 0.8 + Vector3(0, 0.8, 0)
	stone.freeze = false
	_demo.add_child(stone)
	var branch := AmbientPropsScript.make_kickable("branch", 5151)
	branch.position = base + right * 3.4 + fwd * 0.8 + Vector3(0, 0.7, 0)
	branch.freeze = false
	_demo.add_child(branch)
	_cam.global_position = base + outward * 5.6 + Vector3.UP * 4.6
	_cam.look_at(base + Vector3.UP * 0.05)
	print("WILD_CAPTURE demo anchor=%s outward=%s" % [str(base), str(outward)])
