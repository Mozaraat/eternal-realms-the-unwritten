extends Node

# Headless verification for character levels: XP curve, level-up stat gains,
# reward tapering, the level cap, save round-trip, HUD readout, and monster
# dens appearing as atlas markers.

var _main: Node3D
var _player: Player
var _checks := 0
var _failures := 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if condition:
		print("LEVEL_OK ", message)
	else:
		_failures += 1
		push_error("LEVEL_FAIL " + message)

func _ready() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	await get_tree().create_timer(1.2).timeout
	_player = _main.get_node("Player") as Player
	var saved_level: int = PlayerData.level
	var saved_xp: float = PlayerData.xp

	_check_curve()
	_check_level_up()
	_check_taper_and_cap()
	_check_persistence()
	await _check_hud()
	await _check_dens()

	PlayerData.level = saved_level
	PlayerData.xp = saved_xp
	PlayerData.level_changed.emit(PlayerData.level, PlayerData.xp, PlayerData.xp_to_next())
	print("LEVEL_RESULT checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)

func _check_curve() -> void:
	_check(is_equal_approx(PlayerData.xp_to_next(1), 100.0), "level 1 needs 100 xp (%.0f)" % PlayerData.xp_to_next(1))
	var monotonic := true
	var previous := 0.0
	for lvl in range(1, PlayerData.MAX_LEVEL):
		var needed := PlayerData.xp_to_next(lvl)
		if needed <= previous:
			monotonic = false
		previous = needed
	_check(monotonic, "xp curve rises every level")
	_check(PlayerData.xp_to_next(PlayerData.MAX_LEVEL) == 0.0, "cap level reports no next requirement")

func _check_level_up() -> void:
	PlayerData.level = 1
	PlayerData.xp = 0.0
	var skills := _player.skills
	var hp_before: float = skills.max_health()
	var damage_before: float = skills.damage_mult()
	PlayerData.add_xp(PlayerData.xp_to_next(1) - 1.0)
	_check(PlayerData.level == 1, "sub-threshold xp does not level")
	PlayerData.add_xp(1.0)
	_check(PlayerData.level == 2 and PlayerData.xp < 1.0, "threshold xp reaches level 2 (level %d, xp %.1f)" % [PlayerData.level, PlayerData.xp])
	_check(is_equal_approx(skills.max_health() - hp_before, PlayerData.LEVEL_HEALTH_PER_LEVEL), "level 2 grants +8 max vitality (%.0f → %.0f)" % [hp_before, skills.max_health()])
	_check(skills.damage_mult() > damage_before, "level 2 raises weapon power")
	_check(_player.health.max_health >= hp_before + PlayerData.LEVEL_HEALTH_PER_LEVEL - 0.01, "player health refreshes to the new maximum (%.0f)" % _player.health.max_health)
	_check(is_equal_approx(_player.health.current_health, _player.health.max_health), "level-up heals the player")
	PlayerData.add_xp(PlayerData.xp_to_next(2) + PlayerData.xp_to_next(3))
	_check(PlayerData.level == 4, "one award can carry multiple levels (level %d)" % PlayerData.level)

func _check_taper_and_cap() -> void:
	PlayerData.level = 10
	_check(is_equal_approx(PlayerData.xp_reward_multiplier(10), 1.0), "even-con kill grants full xp")
	_check(is_equal_approx(PlayerData.xp_reward_multiplier(5), 0.35), "five levels lower tapers to 35%%")
	_check(is_equal_approx(PlayerData.xp_reward_multiplier(1), 0.15), "grey con tapers to 15%%")
	_check(PlayerData.xp_reward_multiplier(20) > 1.5, "red con pays a premium (%.2f×)" % PlayerData.xp_reward_multiplier(20))
	PlayerData.level = PlayerData.MAX_LEVEL
	PlayerData.xp = 0.0
	PlayerData.add_xp(999999.0)
	_check(PlayerData.level == PlayerData.MAX_LEVEL and PlayerData.xp == 0.0, "xp is discarded at the level cap")

func _check_persistence() -> void:
	PlayerData.level = 7
	PlayerData.xp = 12.5
	var data: Dictionary = PlayerData.to_dict()
	_check(int(data.get("level", 0)) == 7 and is_equal_approx(float(data.get("xp", 0.0)), 12.5), "save contains level and xp")
	PlayerData.level = 3
	PlayerData.xp = 0.0
	PlayerData.from_dict(data)
	_check(PlayerData.level == 7 and is_equal_approx(PlayerData.xp, 12.5), "level and xp round-trip through a save")

func _check_hud() -> void:
	PlayerData.level = 12
	PlayerData.xp = 50.0
	PlayerData.level_changed.emit(PlayerData.level, PlayerData.xp, PlayerData.xp_to_next())
	await get_tree().process_frame
	var hud: Node = _main.get_node("PlayerHUD")
	var label: Label = hud.get("level_label")
	var xp_label: Label = hud.get("xp_label")
	var bar: ProgressBar = hud.get("xp_bar")
	_check(label != null and label.text == "LV 12", "hud level badge reads LV 12 (%s)" % (label.text if label else "missing"))
	_check(xp_label != null and xp_label.text.contains("XP"), "hud shows xp numbers (%s)" % (xp_label.text if xp_label else "missing"))
	_check(bar != null and bar.value > 0.0 and bar.value < 1.0, "hud xp bar is partially filled (%.2f)" % (bar.value if bar else -1.0))

func _check_dens() -> void:
	var director: Node3D = _main.get_node("OverworldThreatDirector") as Node3D
	var noise := TerrainNoise.new(GameManager.world_seed)
	var best_point := Vector2.INF
	var best_tier := 0
	for region in WorldGeography.REGIONS:
		var center: Vector2 = region.get("center", Vector2.ZERO)
		for radius in [0.0, 35.0, 70.0, 110.0, 150.0]:
			for step in range(8):
				var angle := TAU * float(step) / 8.0
				var candidate: Vector2 = center + Vector2(cos(angle), sin(angle)) * radius
				if not director.call("_valid_point", candidate):
					continue
				var danger: Dictionary = WorldGeography.difficulty_at(candidate.x, candidate.y)
				if int(danger.get("tier", 1)) > best_tier:
					best_tier = int(danger.get("tier", 1))
					best_point = candidate
	_check(best_point != Vector2.INF and best_tier >= 4, "found deadly ground for den seeding (tier %d)" % best_tier)
	_player.global_position = Vector3(best_point.x, noise.get_height(best_point.x, best_point.y) + 3.0, best_point.y)
	_player.velocity = Vector3.ZERO
	director.set("_last_region_id", "")
	director.set("_encounter_timer", 0.05)
	director.set("_territory_timer", 0.05)
	await get_tree().create_timer(2.6).timeout
	await get_tree().process_frame

	var world_map: Node = _main.get_node("WorldMap")
	var markers: Array = world_map.call("_collect_markers")
	var dens: Array = []
	for m in markers:
		if str(m.get("kind", "")) == "threat_den":
			dens.append(m)
	_check(dens.size() > 0, "atlas lists monster dens (%d)" % dens.size())
	var hud: Node = _main.get_node("PlayerHUD")
	hud.call("_on_zone_entered", "Sentinel Highlands", true)
	var zone_sub: Label = hud.get("zone_sub_label")
	_check(zone_sub != null and zone_sub.text.contains("Lv ") and zone_sub.text.contains("ABOVE YOUR LEVEL"),
		"zone banner warns when danger is above your level (%s)" % (zone_sub.text if zone_sub else "missing"))
	var detailed := 0
	for den in dens:
		if str(den.get("title", "")).contains("Lv ") and str(den.get("title", "")).contains("strength"):
			detailed += 1
	_check(detailed == dens.size() and dens.size() > 0, "den readouts show level band and strength (%d/%d)" % [detailed, dens.size()])
	if dens.size() > 0:
		var nearest := INF
		for den in dens:
			nearest = minf(nearest, Vector2(den.get("pos", Vector2.ZERO)).distance_to(best_point))
		_check(nearest < 240.0, "a den is charted near the travelled region (%.0f m)" % nearest)
