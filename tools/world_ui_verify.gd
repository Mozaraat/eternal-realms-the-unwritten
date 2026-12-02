extends Node

# Debug harness: proves the three living-world UI surfaces actually render in a
# running game — the wilderness logout hint in the pause menu, the LAST RETURN
# block in the Field Journal, and the regional threat-pressure line.
# Runs the real main scene inside the sandboxed validation user dir and writes
# PNGs into captures/validation so tools/run_gameplay_tests.py copies them back.

const OUT_DIR := "res://captures/validation"
const TAG := "WORLD_UI_VERIFY"

var _main: Node
var _t := 0.0
var _stage := 0
var _stage_t := 0.0
var _failures := 0
var _wild_pos := Vector3.ZERO
var _region := ""
var _hint_text := ""
var _out := OUT_DIR

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# An exported build cannot write into res://; keep the probe usable there.
	if OS.has_feature("template"):
		_out = "user://captures"
	DirAccess.make_dir_recursive_absolute(_out)
	print("%s INFO out=%s" % [TAG, ProjectSettings.globalize_path(_out)])
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)

func _process(delta: float) -> void:
	_t += delta
	_stage_t += delta
	match _stage:
		0:
			if _t > 1.0 and _player_ready():
				_setup_world()
		1:
			if _stage_t > 3.0:
				_open_pause()
		2:
			if _stage_t > 0.8:
				_capture_pause()
		3:
			if _stage_t > 0.9:
				_focus_last_return()
		4:
			if _stage_t > 0.4:
				_capture_last_return()
		5:
			if _stage_t > 0.4:
				_capture_pressure()

func _next(stage: int) -> void:
	_stage = stage
	_stage_t = 0.0

func _check(ok: bool, what: String) -> void:
	if ok:
		print("%s PASS %s" % [TAG, what])
	else:
		_failures += 1
		print("%s FAIL %s" % [TAG, what])

func _player_ready() -> bool:
	var p: Node = GameManager.player
	return is_instance_valid(p) and GameManager.current_state == GameManager.GameState.PLAYING

func _setup_world() -> void:
	var player: Node3D = GameManager.player
	# A wild point inside Elyndor, outside the village safe radius and settlement mask.
	for d in [180.0, 240.0, 300.0, 340.0, 400.0]:
		var x: float = TerrainNoise.VILLAGE_CENTER.x + d
		var z: float = TerrainNoise.VILLAGE_CENTER.y
		var pos := Vector3(x, GameManager.ground_height(x, z) + 0.6, z)
		var region := WorldLifeSimulation.region_id_at(x, z)
		if region == "elyndor" and not WorldLifeSimulation.is_safe_logout(pos):
			_wild_pos = pos
			_region = region
			break
	if _wild_pos == Vector3.ZERO:
		_check(false, "found wild elyndor position")
		get_tree().quit(1)
		return
	player.global_position = _wild_pos
	_check(not WorldLifeSimulation.is_safe_logout(_wild_pos), "player stands on unsafe wilderness ground")
	print("%s INFO wild=%s region=%s" % [TAG, str(_wild_pos), _region])

	# Give the world a real return report: 15 minutes away (12 ticks, 1.9 world days).
	WorldLifeSimulation._state["last_tick_unix"] = int(Time.get_unix_time_from_system()) - 900
	WorldLifeSimulation._reconcile_world_time()
	var report: Dictionary = WorldLifeSimulation.get_return_report()
	_check(not report.is_empty(), "return report populated")
	_check(float(report.get("away_seconds", 0)) >= 900.0, "return report records the absence")
	print("%s INFO return_headline=%s" % [TAG, str(report.get("headline", ""))])

	# Threat pressure from a real den publish, then one relaxation tick.
	WorldLifeSimulation.report_regional_threats(_region, {"grey_wolf": 80.0})
	WorldLifeSimulation._simulate_tick(false, false)
	var danger := WorldLifeSimulation.get_region_danger(_region)
	_check(danger >= 15.0, "regional danger rose above the UI threshold (%.1f)" % danger)
	print("%s INFO danger=%.1f" % [TAG, danger])
	_next(1)

func _open_pause() -> void:
	GameServices.call("_toggle")
	if not bool(GameServices.get("_open")):
		# The UI lock can already be held by the freshly registered player.
		GameManager._ui_locks = 0
		GameServices.call("_toggle")
	_check(bool(GameServices.get("_open")), "pause menu opened")
	_next(2)

func _capture_pause() -> void:
	var hint: Label = GameServices.get("_logout_hint")
	_check(hint != null and hint.visible, "wilderness logout hint visible in pause menu")
	if hint != null:
		_hint_text = hint.text
		_check(_hint_text.begins_with("Wilderness."), "hint reads as wilderness warning")
		var rect := hint.get_global_rect()
		var vp := get_viewport().get_visible_rect()
		_check(rect.size.y > 0.0 and vp.intersects(rect), "hint lies inside the visible viewport")
		print("%s INFO hint=%s" % [TAG, _hint_text])
	_shot("world_ui_pause_wilderness")
	# Close the pause menu and open the Field Journal tab.
	GameServices.call("_toggle")
	_check(not bool(GameServices.get("_open")), "pause menu closed")
	var menu: Node = get_tree().get_first_node_in_group("game_menu")
	_check(menu != null, "game menu present")
	if menu != null:
		menu.call("open_tab", GameMenu.Tab.JOURNAL)
		_check(bool(menu.get("is_open")), "field journal tab opened")
	_next(3)

func _find_label(prefix: String) -> Label:
	var menu: Node = get_tree().get_first_node_in_group("game_menu")
	if menu == null:
		return null
	for node in menu.find_children("*", "Label", true, false):
		var label := node as Label
		if label != null and label.text.begins_with(prefix):
			return label
	return null

func _scroll_to(label: Label, lift: float = 0.0) -> void:
	var node: Node = label.get_parent()
	while node != null and not (node is ScrollContainer):
		node = node.get_parent()
	if node is ScrollContainer:
		var scroll := node as ScrollContainer
		scroll.ensure_control_visible(label)
		scroll.scroll_vertical += int(lift)

func _focus_last_return() -> void:
	var header := _find_label("LAST RETURN")
	_check(header != null, "LAST RETURN block present in Field Journal")
	var shown := _label_after(header) if header != null else null
	if shown != null:
		_scroll_to(shown, 96.0)
	_next(4)

func _capture_last_return() -> void:
	var header := _find_label("LAST RETURN")
	if header != null:
		var report: Dictionary = WorldLifeSimulation.get_return_report()
		var headline := str(report.get("headline", ""))
		var shown := _label_after(header)
		_check(shown != null and shown.text.begins_with("The realms moved on"), "LAST RETURN headline rendered")
		if shown != null:
			print("%s INFO last_return=%s" % [TAG, shown.text])
	_shot("world_ui_last_return")
	# Now bring the threat-pressure line into view.
	var pressure := _find_label("Threat pressure")
	_check(pressure != null, "threat pressure line present for current region")
	if pressure != null:
		_scroll_to(pressure, 40.0)
	_next(5)

func _capture_pressure() -> void:
	var pressure := _find_label("Threat pressure")
	if pressure != null:
		print("%s INFO pressure=%s" % [TAG, pressure.text])
		_check(pressure.text.contains("/ 100"), "pressure line shows a 0-100 scale")
	_shot("world_ui_threat_pressure")
	print("%s %s failures=%d" % [TAG, "OK" if _failures == 0 else "FAILED", _failures])
	get_tree().quit(0 if _failures == 0 else 1)

func _label_after(header: Label) -> Label:
	var parent := header.get_parent()
	if parent == null:
		return null
	var index := header.get_index()
	for i in range(index + 1, parent.get_child_count()):
		var child := parent.get_child(i) as Label
		if child != null and not child.text.strip_edges().is_empty():
			return child
	return null

func _shot(name: String) -> void:
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_out, name]
	var err := img.save_png(path)
	print("%s SHOT %s err=%d size=%s" % [TAG, path, err, str(img.get_size())])
	_check(err == OK, "saved %s" % name)