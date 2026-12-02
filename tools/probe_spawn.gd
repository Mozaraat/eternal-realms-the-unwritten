extends Node

# Development probe: screenshot the actual player-eye view right after spawn.

var _t := 0.0
var _shot := false

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)

func _process(delta: float) -> void:
	_t += delta
	if _shot or _t < 5.0:
		return
	_shot = true
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png("res://captures/00_spawn_view.png")
	print("CAPTURE res://captures/00_spawn_view.png err=%d" % err)
	get_tree().quit()
