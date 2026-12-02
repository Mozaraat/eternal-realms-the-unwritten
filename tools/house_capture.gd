extends Node

# Development capture: dismisses the intro overlay, opens the first Elyndor
# village house, then saves an exterior doorway shot and an interior shot.

var _main: Node3D
var _cam: Camera3D
var _stage := 0
var _t := 0.0
var _door
var _outward := Vector3.FORWARD

const DoorScript := preload("res://entities/house_door.gd")

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures"))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	_cam = Camera3D.new()
	_cam.fov = 70.0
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
	elif _stage == 2 and _t > 3.6:
		_stage = 3
		_find_door()
		if _door == null:
			print("HOUSE_CAPTURE no door found")
			get_tree().quit(1)
			return
		_outward = _door.global_transform.basis.z.normalized()
		_cam.global_position = _door.global_position + _outward * 5.4 + Vector3(0.9, 1.9, 0)
		_cam.look_at(_door.global_position + Vector3.UP * 1.1)
		_door.interact(null)
	elif _stage == 3 and _t > 4.6:
		_stage = 4
		_save("res://captures/house_entry.png")
		var inward: Vector3 = -_outward
		_cam.global_position = _door.global_position + inward * 1.2 + Vector3.UP * 1.5
		_cam.look_at(_door.global_position + inward * 3.0 + Vector3.UP * 1.0)
	elif _stage == 4 and _t > 5.3:
		_stage = 5
		_save("res://captures/house_interior.png")
		get_tree().quit()

func _find_door() -> void:
	var target := TerrainNoise.VILLAGE_CENTER + Vector2(-14, -9)
	var best := 9999.0
	var village := _main.get_node_or_null("ElyndorVillage")
	for n in (village if village else _main).find_children("*", "", true, false):
		if n.get_script() == DoorScript:
			var d: float = Vector2(n.global_position.x, n.global_position.z).distance_to(target)
			if d < best:
				best = d
				_door = n

func _save(path: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(path)
	print("HOUSE_CAPTURE %s err=%d size=%s" % [path, err, str(img.get_size())])
