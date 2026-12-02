extends SceneTree

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	for path in [
		"res://assets/items/iron_ore.svg",
		"res://assets/art_cards/forest_guardian.svg",
		"res://assets/art_cards/elyndor_cottage.svg"
	]:
		var texture: Texture2D = UIKit.svg_texture(path)
		if texture == null:
			printerr("SVG_TEST_FAIL " + path)
			quit(1)
			return
		print("SVG_TEST_OK %s %dx%d" % [path, texture.get_width(), texture.get_height()])
	quit(0)
