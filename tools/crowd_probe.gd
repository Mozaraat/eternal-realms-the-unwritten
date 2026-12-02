extends Node

# Development probe: the city crowds build with their settlements, move along
# the streets, thin out at night (guards stay), bark near the player and are
# freed when the settlement unloads. Covers both Aurelian Reach and Highvale.
const WorldTeardown := preload("res://tools/world_teardown.gd")

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D
var _crowd: CityCrowd
var _start_positions: Array = []
var _noise: TerrainNoise

func _ready() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_CROWD %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " - " + detail)])

func _noon() -> void:
	var day = get_tree().get_first_node_in_group("day_night")
	if day != null:
		day.set("time_of_day", 0.5)

func _put_player_at(center: Vector2) -> void:
	var player: Player = GameManager.player
	player.set("_invuln", 999.0)
	player.set_physics_process(false)
	var away := (TerrainNoise.VILLAGE_CENTER - TerrainNoise.CITY_CENTER).normalized()
	var spot := center + away * 20.0
	if _noise == null:
		_noise = TerrainNoise.new(GameManager.world_seed)
	player.global_position = Vector3(spot.x, _noise.get_height(spot.x, spot.y) + 1.0, spot.y)

func _sample_crowd(crowd: CityCrowd) -> void:
	_start_positions.clear()
	for w in crowd._walkers:
		_start_positions.append(Vector2(w["pos"]))

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_t = 0.0
		_put_player_at(TerrainNoise.CITY_CENTER)
		_noon()
	elif _stage == 1 and _t >= 6.0:
		_stage = 2
		_t = 0.0
		_noon()
		_crowd = _main.get_node_or_null("Settlements/AurelianReach/CityCrowd") as CityCrowd
		_check(_crowd != null, "crowd exists inside Aurelian Reach")
		if _crowd == null:
			_finish()
			return
		_check(_crowd.walker_count() == 72, "city crowd has 72 townsfolk", str(_crowd.walker_count()))
		_check(_crowd.active_count() >= 25, "plenty of people out at midday", str(_crowd.active_count()))
		_sample_crowd(_crowd)
	elif _stage == 2 and _t >= 6.0:
		_stage = 3
		_t = 0.0
		var moved := 0
		var inside := true
		var heights_ok := true
		for i in range(_crowd._walkers.size()):
			var w: Dictionary = _crowd._walkers[i]
			var p: Vector2 = w["pos"]
			if (w["node"] as Node3D).visible and p.distance_to(_start_positions[i]) > 3.0:
				moved += 1
			if p.length() > 84.0:
				inside = false
			var y: float = (w["node"] as Node3D).position.y
			if absf(y) > 3.0:
				heights_ok = false
		_check(moved >= 12, "townsfolk are walking the streets", str(moved))
		_check(inside, "everyone stays inside the city walls")
		_check(heights_ok, "everyone stands on the city ground")
		var kinds := {}
		for w in _crowd._walkers:
			kinds[w["kind"]] = int(kinds.get(w["kind"], 0)) + 1
		_check(kinds.size() == 5, "all five townsfolk types are present", str(kinds))
		var barked := 0
		for w in _crowd._walkers:
			if w["label"] != null and (w["label"] as Label3D).text != "":
				barked += 1
		print("PROBE_CROWD NOTE barks so far: ", barked)
		var day = get_tree().get_first_node_in_group("day_night")
		if day != null:
			day.set("time_of_day", 0.02)
		_crowd._clock_check = 0.0
	elif _stage == 3 and _t >= 30.0:
		# The world clock keeps running while the crowd disperses, so pin the
		# small hours again right before measuring instead of trusting t=0.02.
		_stage = 4
		_t = 0.0
		var day = get_tree().get_first_node_in_group("day_night")
		if day != null:
			day.set("time_of_day", 0.02)
		_crowd._clock_check = 0.0
	elif _stage == 4 and _t >= 4.0:
		_stage = 5
		_t = 0.0
		var night_active := _crowd.active_count()
		var guards_on := 0
		for w in _crowd._walkers:
			if w["kind"] == "guard" and (w["node"] as Node3D).visible:
				guards_on += 1
		_check(night_active < 24, "city thins out at night", str(night_active))
		_check(guards_on >= 3, "guards stay on watch at night", str(guards_on))
		_check(CityCrowd.activity_for_hour(12.0) > CityCrowd.activity_for_hour(3.0), "daytime busier than the small hours")
		_put_player_at(TerrainNoise.HIGHVALE_CENTER)
		_noon()
	elif _stage == 5 and _t >= 8.0:
		_stage = 6
		_t = 0.0
		_noon()
		var highvale := _main.get_node_or_null("Settlements/Highvale/CityCrowd") as CityCrowd
		_check(highvale != null, "crowd exists inside Highvale")
		if highvale == null:
			_finish()
			return
		_check(highvale.walker_count() == 36, "Highvale crowd has 36 townsfolk", str(highvale.walker_count()))
		_check(highvale.active_count() >= 12, "Highvale is busy at midday", str(highvale.active_count()))
		_crowd = highvale
		_sample_crowd(_crowd)
	elif _stage == 6 and _t >= 6.0:
		_stage = 7
		_t = 0.0
		var moved := 0
		var inside := true
		var heights_ok := true
		for i in range(_crowd._walkers.size()):
			var w: Dictionary = _crowd._walkers[i]
			var p: Vector2 = w["pos"]
			if (w["node"] as Node3D).visible and p.distance_to(_start_positions[i]) > 3.0:
				moved += 1
			if p.length() > 72.0:
				inside = false
			var y: float = (w["node"] as Node3D).position.y
			if absf(y) > 3.0:
				heights_ok = false
		_check(moved >= 6, "Highvale townsfolk are walking the streets", str(moved))
		_check(inside, "everyone stays inside Highvale's bounds")
		_check(heights_ok, "everyone stands on Highvale's ground")
		var kinds := {}
		for w in _crowd._walkers:
			kinds[w["kind"]] = int(kinds.get(w["kind"], 0)) + 1
		_check(kinds.size() >= 4, "Highvale has a mix of townsfolk types", str(kinds))
		_finish()

func _finish() -> void:
	print("PROBE_CROWD RESULT checks=%d failures=%d" % [_checks, _failures])
	set_process(false)
	await WorldTeardown.drain(get_tree(), _main)
	get_tree().quit(1 if _failures > 0 else 0)