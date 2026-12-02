extends Node

const WorldTeardown := preload("res://tools/world_teardown.gd")

# Temporary probe: verifies proximity detail gating (sleeping bodies, hidden
# landmarks, lazy settlement sites) while leaving living-world data intact.

var _main: Node3D
var _player: Node3D
var _director
var _society
var _noise: TerrainNoise
var _phase := 0
var _t := 0.0
var _pass := 0
var _fail := 0
var _spawn := Vector3.ZERO
var _dest := Vector3.ZERO
var _far_sleeping := 0

func _ready() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	_noise = TerrainNoise.new(GameManager.world_seed)

func _check(ok: bool, label: String) -> void:
	if ok:
		_pass += 1
		print("PROXIMITY PASS %s" % label)
	else:
		_fail += 1
		print("PROXIMITY FAIL %s" % label)

func _director_stats() -> Dictionary:
	return _director.get_stats() if is_instance_valid(_director) else {}

func _snapshot(label: String) -> void:
	var stats := _director_stats()
	var built: Array = []
	if is_instance_valid(_society):
		for k in _society._built_sites.keys():
			built.append(str(k))
	built.sort()
	print("PROXIMITY %s player=(%.0f,%.0f) sleeping=%d hidden_roots=%d draws=%d nodes=%d sites=%s" % [
		label, _player.global_position.x, _player.global_position.z,
		int(stats.get("sleeping_bodies", -1)), int(stats.get("hidden_roots", -1)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		str(built),
	])

func _sleeping_positions() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if not is_instance_valid(_director):
		return out
	for id in _director._sleeping.keys():
		var n = instance_from_id(int(id))
		if n is Node3D and is_instance_valid(n):
			out.append((n as Node3D).global_position)
	return out

func _nearest_awake_npc_count() -> int:
	var count := 0
	for n in get_tree().get_nodes_in_group("npc"):
		if n is Node3D and n.is_processing():
			if _player.global_position.distance_to((n as Node3D).global_position) < 180.0:
				count += 1
	return count

func _teleport(point: Vector2) -> void:
	var h := _noise.get_height(point.x, point.y)
	_dest = Vector3(point.x, h + 1.4, point.y)

func _process(delta: float) -> void:
	_t += delta
	_player = GameManager.player as Node3D if GameManager.player is Node3D else null
	if _player == null:
		return
	_player.set("_invuln", 999.0)
	_player.set_physics_process(false)
	if _phase > 0 and _phase < 3:
		# Keep the probe body on the surface while chunks stream under it.
		_player.global_position = _dest
		_player.velocity = Vector3.ZERO

	if _phase == 0 and _t > 16.0:
		_spawn = _player.global_position
		_director = get_tree().get_first_node_in_group("world_detail_director")
		_society = _main.get_node_or_null("SocietyPresence")
		_snapshot("spawn")
		var stats := _director_stats()
		_check(_director != null, "director present")
		_check(int(stats.get("sleeping_bodies", 0)) >= 5, "distant bodies asleep at spawn")
		_check(int(stats.get("hidden_roots", 0)) >= 1, "distant landmarks hidden at spawn")
		var min_sleep := INF
		for p in _sleeping_positions():
			min_sleep = minf(min_sleep, _player.global_position.distance_to(p))
		_check(min_sleep >= 60.0, "sleeping bodies respect the minimum detail radius (min %.0fm)" % min_sleep)
		_check(is_instance_valid(_society) and _society._built_sites.has("elyndor"), "home society sites built")
		_check(is_instance_valid(_society) and not _society._built_sites.has("aurelian_reach") and not _society._built_sites.has("highvale"), "far-capital society sites not built")
		_check(is_instance_valid(_society) and _society._farms.size() >= 4, "far farm data still tracked")
		var city := _main.get_node_or_null("Settlements/AurelianReach") as Node3D
		var home := _main.get_node_or_null("Settlements/ElyndorVillage") as Node3D
		_check(city == null, "distant Aurelian Reach stays unloaded")
		_check(home != null and home.visible, "Elyndor geometry builds and stays visible at spawn")
		var far := TerrainNoise.VILLAGE_CENTER + Vector2(650.0, 0.0)
		_teleport(far)
		_phase = 1
		_t = 0.0
		return

	if _phase == 1 and _t > 8.0:
		_snapshot("far")
		var stats := _director_stats()
		_far_sleeping = int(stats.get("sleeping_bodies", 0))
		_check(_far_sleeping >= 20, "most bodies asleep far from settlements")
		_check(is_instance_valid(_society) and not _society._built_sites.has("elyndor"), "home society sites unloaded when far")
		_check(is_instance_valid(_society) and _society._farms.has("elyndor") and _society._farms.has("aurelian_reach"), "farm records survive unload")
		_check(is_instance_valid(_society) and _society._herds.has("elyndor"), "herd records survive unload")
		var home := _main.get_node_or_null("Settlements/ElyndorVillage")
		_check(home == null, "home settlement unloads when far")
		_dest = _spawn
		_player.global_position = _spawn
		_player.velocity = Vector3.ZERO
		_phase = 2
		_t = 0.0
		return

	if _phase == 2 and _t > 6.0:
		_snapshot("return")
		var stats := _director_stats()
		_check(int(stats.get("sleeping_bodies", -1)) <= _far_sleeping - 15, "far bodies wake as the player returns")
		_check(_nearest_awake_npc_count() >= 5, "nearby villagers simulate again on return")
		_check(is_instance_valid(_society) and _society._built_sites.has("elyndor"), "home society sites rebuild on return")
		var home := _main.get_node_or_null("Settlements/ElyndorVillage") as Node3D
		_check(home != null and home.visible, "home settlement rebuilds and becomes visible on return")
		print("PROXIMITY RESULT pass=%d fail=%d" % [_pass, _fail])
		set_process(false)
		await WorldTeardown.drain(get_tree(), _main)
		get_tree().quit(0 if _fail == 0 else 1)
