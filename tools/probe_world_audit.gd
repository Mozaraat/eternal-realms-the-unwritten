extends Node

const WorldTeardown := preload("res://tools/world_teardown.gd")

# Whole-map audit: teleports the player through every named zone and region
# centre, lets chunks stream, then checks NPCs, monsters, loose props and
# interactables for burial, floating, underwater placement and world bounds.

const STOP_POINTS: Array = [
	["01_village", Vector2(-25.0, -30.0)],
	["02_sunlit_meadows", Vector2(12.0, -25.0)],
	["03_whispering_woods", Vector2(-62.0, -12.0)],
	["04_mirror_pond", Vector2(47.0, -9.0)],
	["05_lonely_lake", Vector2(2.0, -93.0)],
	["06_ironback", Vector2(-55.0, -98.0)],
	["07_ironback_ridge", Vector2(132.0, -104.0)],
	["08_amberleaf", Vector2(18.0, -112.0)],
	["09_whispering_deep", Vector2(-112.0, 12.0)],
	["10_mirefen", Vector2(-150.0, 112.0)],
	["11_greenveil", Vector2(-450.0, 120.0)],
	["12_frostveil_spire", Vector2(-250.0, -200.0)],
	["13_cinderwake", Vector2(220.0, 150.0)],
	["14_sunscorch", Vector2(148.0, 104.0)],
	["15_emberfall", Vector2(206.0, -8.0)],
	["16_thornwild", Vector2(420.0, -60.0)],
	["17_north_edge", Vector2(-25.0, -180.0)],
	["18_east_edge", Vector2(300.0, -20.0)],
	["19_south_edge", Vector2(-80.0, 190.0)],
	["20_west_edge", Vector2(-330.0, 40.0)],
	["21_dreadwood", Vector2(650.0, -55.0)],
	["22_ironback_range", Vector2(360.0, -250.0)],
	["23_verdant_reach", Vector2(0.0, -1250.0)],
	["24_sentinel_highlands", Vector2(-1200.0, -2500.0)],
	["25_duskwall_marches", Vector2(-3600.0, -100.0)],
	["26_sunspine_uplands", Vector2(3300.0, 2650.0)],
	["27_frostfjord", Vector2(2600.0, -4400.0)],
	["28_goldvale_downs", Vector2(-2400.0, 1200.0)],
	["29_aurelian_reach", Vector2(-2750.0, 1300.0)],
	["30_highvale", Vector2(-2230.0, 1240.0)],
	["31_saltwind_coast", Vector2(2600.0, 1800.0)],
	["32_hoarfrost_pines", Vector2(-2200.0, -3000.0)],
	["33_whitecrown_glacier", Vector2(900.0, -4700.0)],
]

const SCAN_RADIUS := 170.0

var _t := 0.0
var _stop_index := 0
var _next_at := 0.0
var _settling := false
var _started := false
var _main: Node3D
var _player: Player
var _noise: TerrainNoise
var _issues: Array[String] = []
var _seen: Dictionary = {}
var _checks := 0
var _captures := false
var _capture_dir := ""

func _ready() -> void:
	_captures = OS.has_environment("ER_AUDIT_CAPTURES")
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	_player = _main.get_node("Player") as Player
	_noise = TerrainNoise.new(GameManager.world_seed)
	if _captures:
		_capture_dir = ProjectSettings.globalize_path("res://captures/validation/audit")
		DirAccess.make_dir_recursive_absolute(_capture_dir)

func _process(delta: float) -> void:
	_t += delta
	if _player.health:
		_player.health.current_health = _player.health.max_health
	if _t < 8.0:
		return
	if not _started:
		_started = true
		_player.set_physics_process(false)
		_freeze_combat()
		var day: Node = get_tree().get_first_node_in_group("day_night")
		if day:
			day.set("time_of_day", 0.42)
			if day.has_method("_update_visuals"):
				day.call("_update_visuals")
			day.set_process(false)
		var hud: CanvasLayer = _main.get_node_or_null("PlayerHUD") as CanvasLayer
		if hud:
			hud.visible = false
		_next_at = _t
	if _t < _next_at:
		return
	if _settling:
		_settle(_stop_index)
		_settling = false
		_stop_index += 1
		if _stop_index >= STOP_POINTS.size():
			_finish()
			return
		_teleport(_stop_index)
		_settling = true
		_next_at = _t + _settle_seconds(_stop_index)
		return
	_teleport(_stop_index)
	_settling = true
	_next_at = _t + _settle_seconds(_stop_index)

func _settle_seconds(index: int) -> float:
	return 10.0 if index >= 20 else 1.7

func _freeze_combat() -> void:
	for node in get_tree().get_nodes_in_group("enemy"):
		if node is Node3D:
			(node as Node3D).set_physics_process(false)
			node.set_process(false)

func _teleport(index: int) -> void:
	var stop: Array = STOP_POINTS[index]
	var plan: Vector2 = stop[1]
	var ground: float = _noise.get_height(plan.x, plan.y)
	_player.global_position = Vector3(plan.x, ground + 2.0, plan.y)
	_player.velocity = Vector3.ZERO

func _settle(index: int) -> void:
	var stop: Array = STOP_POINTS[index]
	var label := str(stop[0])
	var plan: Vector2 = stop[1]
	var ground: float = _noise.get_height(plan.x, plan.y)
	if _captures:
		_capture(label)
	_scan(label, plan)
	var cm: Node = get_tree().get_first_node_in_group("chunk_manager")
	var chunk_count: int = -1
	if cm and cm.get("loaded_chunks") != null:
		chunk_count = (cm.get("loaded_chunks") as Dictionary).size()
	print("AUDIT_STOP %s pos=(%.0f, %.0f) ground=%.1f chunks=%d" % [label, plan.x, plan.y, ground, chunk_count])

func _capture(label: String) -> void:
	var img: Image = get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_capture_dir, label])

func _scan(label: String, center: Vector2) -> void:
	_checks += 1
	for node in get_tree().get_nodes_in_group("npc"):
		_check_actor(node, "npc", center, -1.0, 9.0, label)
	for node in get_tree().get_nodes_in_group("enemy"):
		_check_actor(node, "enemy", center, -2.0, 12.0, label)
	for node in get_tree().get_nodes_in_group("loose_prop"):
		_check_actor(node, "loose_prop", center, -1.2, 5.0, label)
	for node in get_tree().get_nodes_in_group("interactable"):
		var script_path := _script_path(node)
		if script_path.ends_with("resource_node.gd"):
			_check_actor(node, "resource_node", center, -2.2, 4.0, label)
		elif script_path.ends_with("prop_interaction.gd"):
			_check_actor(node, "prop_interaction", center, -1.2, 5.0, label)

func _script_path(node: Node) -> String:
	var script: Script = node.get_script() as Script
	return script.resource_path if script else ""

func _check_actor(node: Node, category: String, center: Vector2, sunk_limit: float, float_limit: float, label: String) -> void:
	if not is_instance_valid(node) or not node is Node3D:
		return
	var n3: Node3D = node as Node3D
	if not n3.is_inside_tree():
		return
	if _under_dungeon(n3):
		return
	if node.has_meta("ranked_dungeon_id"):
		return
	var p: Vector3 = n3.global_position
	if Vector2(p.x, p.z).distance_to(center) > SCAN_RADIUS:
		return
	var gy: float = _noise.get_height(p.x, p.z)
	var dy: float = p.y - gy
	var problem := ""
	if WorldGeography.continent_at(p.x, p.z).is_empty() or p.y < -80.0:
		problem = "out_of_world"
	elif dy < sunk_limit:
		problem = "buried"
	elif dy > float_limit:
		problem = "floating"
	elif category == "npc" and gy < Constants.WATER_LEVEL - 0.6 and p.y < Constants.WATER_LEVEL - 0.3:
		problem = "underwater"
	if problem.is_empty():
		return
	var key := "%s:%d" % [problem, node.get_instance_id()]
	if _seen.has(key):
		return
	_seen[key] = true
	var name_text := str(n3.name)
	if node.has_method("get_prompt"):
		name_text += " [%s]" % str(node.call("get_prompt"))
	if node.get("monster_id") != null:
		name_text += " id=%s" % str(node.get("monster_id"))
	name_text += " parent=%s dungeon_meta=%s path=%s" % [str(n3.get_parent().name), str(node.has_meta("dungeon_floor")), str(n3.get_path())]
	var line := "AUDIT_ISSUE %s category=%s name=%s pos=(%.1f, %.1f, %.1f) ground=%.1f dy=%.1f near=%s" % [
		problem, category, name_text, p.x, p.y, p.z, gy, dy, label]
	_issues.append(line)
	print(line)

func _under_dungeon(node: Node) -> bool:
	var n := node.get_parent()
	while n != null:
		var nname := str(n.name).to_lower()
		if nname.contains("dungeon") or nname.contains("vault") or nname.contains("chamber"):
			return true
		n = n.get_parent()
	return false

func _finish() -> void:
	print("AUDIT_RESULT checks=%d issues=%d" % [_checks, _issues.size()])
	set_process(false)
	await WorldTeardown.drain(get_tree(), _main)
	get_tree().quit()
