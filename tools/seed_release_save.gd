extends Node

# Debug seed: produces a genuine save + world-state pair at a wilderness spot,
# with a return report and high regional pressure. The pair is copied into an
# isolated user dir so the shipped release executable can load it and be
# verified without touching the real save directory.

var _main: Node
var _t := 0.0
var _done := false

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)

func _process(delta: float) -> void:
	_t += delta
	if _done or _t < 2.0:
		return
	var player: Node3D = GameManager.player
	if not is_instance_valid(player) or GameManager.current_state != GameManager.GameState.PLAYING:
		return
	_done = true
	var x := -25.0 + 180.0
	var pos := Vector3(x, GameManager.ground_height(x, -30.0) + 0.6, -30.0)
	print("SEED_SAVE unsafe=%s" % str(not WorldLifeSimulation.is_safe_logout(pos)))
	player.global_position = pos
	WorldLifeSimulation._state["last_tick_unix"] = int(Time.get_unix_time_from_system()) - 900
	WorldLifeSimulation._reconcile_world_time()
	WorldLifeSimulation.report_regional_threats("elyndor", {"grey_wolf": 100.0})
	WorldLifeSimulation._simulate_tick(false, true)
	await get_tree().process_frame
	SaveSystem.save_game()
	print("SEED_SAVE position=%s danger=%.1f user=%s" % [str(pos), WorldLifeSimulation.get_region_danger("elyndor"), ProjectSettings.globalize_path("user://")])
	print("SEED_SAVE_OK")
	get_tree().quit()