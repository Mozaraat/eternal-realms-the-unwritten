extends Node

# Development probe: frame a relocated side-dungeon gate to confirm it sits on
# the ground with its steps, piers and rubble visible.

var _t := 0.0
var _shot := false

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var cam := Camera3D.new()
	cam.name = "AditProbeCamera"
	cam.fov = 62.0
	cam.position = Vector3(-176.0, 53.0, -116.0)
	add_child(cam)
	cam.look_at(Vector3(-182.0, 45.0, -130.0))
	cam.current = true

func _process(delta: float) -> void:
	_t += delta
	if _shot or _t < 6.0:
		return
	_shot = true
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png("res://captures/10_frostveil_gate.png")
	print("CAPTURE res://captures/10_frostveil_gate.png err=%d" % err)
	get_tree().quit()
