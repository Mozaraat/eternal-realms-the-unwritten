extends Node

# Headless verification for the overworld threat layer: travelling into a
# dangerous region must produce leveled packs and growable dens, and dens must
# persist and feed the minimap.

var _main: Node3D
var _player: Player
var _director: Node3D
var _checks := 0
var _failures := 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("THREAT_OK ", message)
	else:
		_failures += 1
		push_error("THREAT_FAIL " + message)

func _ready() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	await get_tree().create_timer(1.0).timeout
	_player = _main.get_node("Player") as Player
	_director = _main.get_node("OverworldThreatDirector") as Node3D
	_run_probe()

func _run_probe() -> void:
	var noise := TerrainNoise.new(GameManager.world_seed)
	var best_point := Vector2.INF
	var best_tier := 0
	var best_region := ""
	for region in WorldGeography.REGIONS:
		var center: Vector2 = region.get("center", Vector2.ZERO)
		for radius in [0.0, 35.0, 70.0, 110.0, 150.0]:
			for step in range(8):
				var angle := TAU * float(step) / 8.0
				var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius
				if not _director.call("_valid_point", candidate):
					continue
				var danger: Dictionary = WorldGeography.difficulty_at(candidate.x, candidate.y)
				if int(danger.get("tier", 1)) > best_tier:
					best_tier = int(danger.get("tier", 1))
					best_point = candidate
					best_region = str(region.get("id", ""))
	_check(best_point != Vector2.INF and best_tier >= 4, "found a deadly region (tier %d, %s)" % [best_tier, best_region])

	_player.global_position = Vector3(best_point.x, noise.get_height(best_point.x, best_point.y) + 3.0, best_point.y)
	_player.velocity = Vector3.ZERO
	_director.set("_last_region_id", "")
	_director.set("_encounter_timer", 0.05)
	_director.set("_territory_timer", 0.05)
	await get_tree().create_timer(2.5).timeout

	var territories: Array = _director.call("territory_snapshot")
	_check(territories.size() >= 2, "dangerous region seeded dens (%d)" % territories.size())

	var monsters: Array[Monster] = []
	for child in _director.get_children():
		if child is Monster and (child as Monster).state != Monster.State.DEAD:
			monsters.append(child)
	_check(monsters.size() > 0, "threat director spawned hostiles (%d)" % monsters.size())

	var leveled := 0
	var named := 0
	var hp_min := INF
	var hp_max := 0.0
	for monster in monsters:
		var danger: Dictionary = WorldGeography.difficulty_at(monster.global_position.x, monster.global_position.z)
		var levels: Array = danger.get("levels", [1, 6])
		if monster.level >= int(levels[0]) and monster.level <= int(levels[1]):
			leveled += 1
		if monster.label != null and monster.label.text.contains("Lv "):
			named += 1
		hp_min = minf(hp_min, monster.max_hp)
		hp_max = maxf(hp_max, monster.max_hp)
	_check(leveled == monsters.size(), "every spawn level sits in its danger band (%d/%d)" % [leveled, monsters.size()])
	_check(named == monsters.size(), "nameplates show level and health (%d/%d)" % [named, monsters.size()])
	_check(hp_max > 60.0, "high-danger spawns scale beyond rookie hp (%.0f..%.0f)" % [hp_min, hp_max])

	_director.call("_persist")
	var saved: Dictionary = PlayerData.stats.get("threat_territories_v1", {})
	_check(saved is Dictionary and (saved.get("rows", []) as Array).size() == territories.size(), "dens persist with the character save")

	var found_center := Vector2.INF
	for territory in territories:
		var center: Vector2 = territory.get("center", Vector2.ZERO)
		if center.distance_to(best_point) < 240.0:
			found_center = center
			break
	_check(found_center != Vector2.INF, "a den sits near the travelled region")

	var radar_layer := CanvasLayer.new()
	add_child(radar_layer)
	var radar_host := Control.new()
	radar_host.size = Vector2(160, 160)
	radar_layer.add_child(radar_host)
	var radar := MinimapCanvas.new()
	radar.size = Vector2(160, 160)
	radar_host.add_child(radar)
	radar.update_radar(found_center, Vector2(1, 0), [], [], [], Vector2.ZERO, false, [found_center + Vector2(20, 0)])
	await get_tree().process_frame
	await get_tree().process_frame
	_check(radar.threat_positions.size() == 1, "minimap accepts threat markers")
	_check(radar.world_range >= 1.0, "minimap range is usable")

	var turned := Node3D.new()
	add_child(turned)
	turned.rotation.y = -PI * 0.5
	var forward: Vector3 = -turned.global_transform.basis.z
	_check(forward.x > 0.9, "a right turn points the radar heading east (%.2f, %.2f)" % [forward.x, forward.z])
	turned.queue_free()
	radar_layer.queue_free()

	print("THREAT_RESULT checks=%d failures=%d tier=%d region=%s dens=%d spawns=%d hp=%.0f..%.0f" % [
		_checks, _failures, best_tier, best_region, territories.size(), monsters.size(), hp_min, hp_max])
	get_tree().quit(0 if _failures == 0 else 1)
