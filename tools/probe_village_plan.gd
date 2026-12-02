extends Node

# Development probe: top-down plan of Elyndor for wall and gate placement checks.

var _t := 0.0
var _shot := false

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 1280)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	var cam := Camera3D.new()
	cam.name = "PlanCamera"
	cam.fov = 60.0
	cam.near = 1.0
	cam.far = 300.0
	var c: Vector2 = TerrainNoise.VILLAGE_CENTER
	cam.position = Vector3(c.x, 112.0, c.y + 0.1)
	add_child(cam)
	cam.look_at(Vector3(c.x, 0.0, c.y))
	cam.current = true

func _process(delta: float) -> void:
	_t += delta
	if _shot or _t < 6.0:
		return
	_shot = true
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png("res://captures/11_village_plan.png")
	print("CAPTURE res://captures/11_village_plan.png err=%d" % err)
	get_tree().quit()
