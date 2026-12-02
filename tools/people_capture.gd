extends Node

# Development capture: frames the village plaza after the character rescale so
# bodies, name labels and props can be compared at human scale.

var _main: Node3D
var _cam: Camera3D
var _t := 0.0
var _stage := 0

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
	elif _stage == 2 and _t > 3.7:
		_stage = 3
		var plaza := Vector3(TerrainNoise.VILLAGE_CENTER.x, TerrainNoise.VILLAGE_HEIGHT, TerrainNoise.VILLAGE_CENTER.y)
		var best: Node3D = null
		var best_d := 9999.0
		for n in get_tree().get_nodes_in_group("npc"):
			if n is Node3D and not bool(n.get("_is_child")):
				var d: float = (n as Node3D).global_position.distance_to(plaza)
				if d < best_d and d > 1.5:
					best_d = d
					best = n
		if best:
			var toward := (plaza - best.global_position)
			toward.y = 0.0
			toward = toward.normalized() if toward.length() > 0.01 else Vector3.RIGHT
			_cam.global_position = best.global_position + toward * 3.4 + Vector3.UP * 1.5
			_cam.look_at(best.global_position + Vector3.UP * 1.0)
			print("PEOPLE_CAPTURE npc=%s at %s" % [best.name, str(best.global_position)])
	elif _stage == 3 and _t > 4.8:
		_stage = 4
		var img := get_viewport().get_texture().get_image()
		var err := img.save_png("res://captures/people_scale.png")
		print("PEOPLE_CAPTURE err=%d size=%s" % [err, str(img.get_size())])
		get_tree().quit()
