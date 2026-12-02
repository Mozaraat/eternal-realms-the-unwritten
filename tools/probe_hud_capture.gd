extends Node

# Capture the trimmed top-left HUD and the detail tiles on the Character tab.

var _t := 0.0
var _step := 0
var _main: Node3D
var _player: Player

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	_player = _main.get_node("Player") as Player
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures"))

func _process(delta: float) -> void:
	_t += delta
	if _player.health:
		_player.health.current_health = _player.health.max_health
	if _step == 0 and _t >= 7.0:
		_step = 1
		_save("25_hud_trimmed")
		_player.is_stealthed = true
		_player.guarding = true
		_player._weapon_ready_t = 5.0
		_player._cultivating = true
	elif _step == 1 and _t >= 7.6:
		_step = 2
		_save("26_hud_active_states")
		_player.is_stealthed = false
		_player.guarding = false
		_player._cultivating = false
		var menu: Node = _main.get_node("GameMenu")
		menu.call("open_tab", 6)
	elif _step == 2 and _t >= 8.4:
		_step = 3
		_save("27_character_details")
		get_tree().quit()

func _save(name: String) -> void:
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("res://captures/%s.png" % name)
	print("HUD_CAPTURE %s" % name)
