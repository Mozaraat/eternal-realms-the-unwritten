extends Node

const WorldTeardown := preload("res://tools/world_teardown.gd")

var _main: Node3D
var _player: Player
var _builder: SettlementBuilder
var _stage := 0
var _t := 0.0
var _checks := 0
var _failures := 0
var _resident_name := ""
var _resident_before: Dictionary = {}
var _city_actor_position := Vector3.ZERO

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	WorldLifeSimulation.set_process(false)
	LivingWorldSystem.set_process(false)
	for system in get_tree().get_nodes_in_group("resident_life"):
		system.set_process(false)
	var day := get_tree().get_first_node_in_group("day_night")
	if day:
		day.set("time_of_day", 0.42)
		day.set_process(false)
	for path in ["PlayerHUD", "WorldMap", "DialogueBox", "StationPanel"]:
		var ui := _main.get_node_or_null(path)
		if ui is CanvasItem:
			(ui as CanvasItem).visible = false

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print("SETTLEMENT_PRESENCE %s %s" % ["PASS" if condition else "FAIL", label])

func _process(delta: float) -> void:
	if _player == null:
		_player = GameManager.player as Player
		if _player == null:
			return
		_player.set("_invuln", 999.0)
		_player.health.current_health = _player.health.max_health
	if _player.health:
		_player.health.current_health = _player.health.max_health
	_t += delta
	match _stage:
		0:
			if _t >= 14.0:
				_check_spawn()
		1:
			if _t >= 8.0:
				_check_far()
		2:
			if _t >= 12.0:
				_check_city()
		3:
			if _t >= 8.0:
				_check_city_unloaded()
		4:
			if _main.get_node_or_null("Settlements/AurelianReach") != null:
				_check_city_return()
			elif _t >= 10.0:
				_check(false, "city rebuilds when occupied again")
				_check_city_return()
		5:
			if _t >= 12.0:
				_check_village_return()

func _go_to(point: Vector2, next_stage: int) -> void:
	var noise := TerrainNoise.new(GameManager.world_seed)
	_player.set_physics_process(false)
	_player.global_position = Vector3(point.x, noise.get_height(point.x, point.y) + 2.0, point.y)
	_player.velocity = Vector3.ZERO
	_stage = next_stage
	_t = 0.0

func _check_spawn() -> void:
	_builder = _main.get_node("Settlements") as SettlementBuilder
	_check(_builder != null, "settlement builder present")
	_check(_main.get_node_or_null("Settlements/ElyndorVillage") != null, "home village builds at spawn")
	_check(_main.get_node_or_null("Settlements/ArcaneSpire") == null, "distant Spire stays unloaded at spawn")
	_check(_main.get_node_or_null("Settlements/AurelianReach") == null, "distant Aurelian Reach stays unloaded at spawn")
	_check(_main.get_node_or_null("Settlements/Highvale") == null, "distant Highvale stays unloaded at spawn")
	_check(_npc_count("Elara") == 1, "home authored villager exists exactly once")
	_check(_main.get_node_or_null("Settlements/ElyndorVillage/ElyndorWall") != null, "village owns its wall")
	_capture_resident()
	_go_to(TerrainNoise.VILLAGE_CENTER + Vector2(650.0, 0.0), 1)

func _check_far() -> void:
	_check(_main.get_node_or_null("Settlements/ElyndorVillage") == null, "village releases beyond its unload boundary")
	_check(_builder._village == null, "village root reference clears on unload")
	_check(_npc_count("Elara") == 0, "authored village bodies release with their root")
	_check_resident_survives()
	var story: Dictionary = PlayerData.stats.get("chronicle", {})
	story["chapter"] = 3
	PlayerData.stats["chronicle"] = story
	_builder._on_story_chapter_unlocked(3)
	_go_to(TerrainNoise.CITY_CENTER, 2)

func _check_city() -> void:
	_check(_main.get_node_or_null("Settlements/AurelianReach") != null, "Aurelian Reach builds for a nearby occupant")
	_check(_main.get_node_or_null("Settlements/Highvale") == null, "Highvale remains unloaded while Aurelian Reach is occupied")
	_check(_npc_count("Rector Maelis") == 1, "city rector exists exactly once")
	_check(_npc_count("Azure Envoy") == 0, "story arrival waits while Elyndor is unloaded")
	var rector := _find_npc("Rector Maelis")
	if rector:
		_city_actor_position = rector.global_position + Vector3(3.0, 0.0, 2.0)
		_city_actor_position.y = _builder.noise.get_height(_city_actor_position.x, _city_actor_position.z)
		rector.global_position = _city_actor_position
		rector.set_process(false)
		rector.set_physics_process(false)
	_check_resident_survives()
	_go_to(TerrainNoise.CITY_CENTER + Vector2(800.0, 0.0), 3)

func _check_city_unloaded() -> void:
	_check(_main.get_node_or_null("Settlements/AurelianReach") == null, "city releases beyond its unload boundary")
	_check(_npc_count("Rector Maelis") == 0, "city authored bodies release with their root")
	_check_resident_survives()
	_go_to(TerrainNoise.CITY_CENTER, 4)

func _check_city_return() -> void:
	_check(_main.get_node_or_null("Settlements/AurelianReach") != null, "city rebuilds when occupied again")
	_check(_npc_count("Rector Maelis") == 1, "city rector does not duplicate on rebuild")
	var rector := _find_npc("Rector Maelis")
	var saved: Dictionary = _builder._authored_npc_state.get("Rector Maelis", {})
	var actual := rector.global_position if rector != null else Vector3.INF
	_check(rector != null and actual.distance_to(_city_actor_position) < 0.2, "authored NPC runtime position survives unload expected=%s actual=%s saved=%s" % [_city_actor_position, actual, str(saved.get("position", Vector3.INF))])
	_check_resident_survives()
	_go_to(TerrainNoise.VILLAGE_CENTER, 5)

func _check_village_return() -> void:
	_check(_main.get_node_or_null("Settlements/ElyndorVillage") != null, "village rebuilds when occupied again")
	_check(_npc_count("Elara") == 1, "home villager does not duplicate on rebuild")
	_check(_npc_count("Azure Envoy") == 1, "queued chapter arrival spawns once after village rebuild")
	_check(_npc_count("Crimson Envoy") == 1, "second chapter arrival spawns once after village rebuild")
	var wall := _main.get_node_or_null("Settlements/ElyndorVillage/ElyndorWall") as Node3D
	_check(wall != null and wall.global_position.distance_to(Vector3.ZERO) < 0.1, "rebuilt wall keeps its world-space alignment")
	_check_resident_survives()
	print("SETTLEMENT_PRESENCE_RESULT checks=%d failures=%d" % [_checks, _failures])
	set_process(false)
	await WorldTeardown.drain(get_tree(), _main)
	get_tree().quit(0 if _failures == 0 else 1)

func _capture_resident() -> void:
	for name_variant in LivingWorldSystem.npc_lives.keys():
		_resident_name = str(name_variant)
		_resident_before = LivingWorldSystem.get_npc_life(_resident_name)
		if not _resident_before.is_empty():
			return

func _check_resident_survives() -> void:
	if _resident_name.is_empty():
		_check(false, "persistent resident record was available to verify")
		return
	_check(LivingWorldSystem.get_npc_life(_resident_name) == _resident_before, "persistent resident record survives settlement unload")

func _find_npc(npc_name: String) -> NPC:
	for node in get_tree().get_nodes_in_group("npc"):
		if node is NPC and is_instance_valid(node) and node.npc_name == npc_name:
			return node
	return null

func _npc_count(npc_name: String) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("npc"):
		if node is NPC and is_instance_valid(node) and node.npc_name == npc_name:
			count += 1
	return count
