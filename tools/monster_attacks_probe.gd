extends Node

# Development probe: spawn every overworld threat species beside the player in
# open ground and record which ones actually land an attack.

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D
var _director: Node
var _player: Player
var _batch: Array[String] = []
var _live: Array[Monster] = []
var _hit_by: Dictionary = {}
var _batch_index := 0
var _batch_deadline := 0.0
var _spawn_at := 0.0
var _anchor := Vector3.ZERO
var _diag_at := 0.0
var _cover_valid := false
var _cover_acquired := false
var _cover_occluder: Node3D = null
var _noise: TerrainNoise

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	EventBus.entity_damaged.connect(_on_damaged)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_ATTACK %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _player != null and is_instance_valid(_player):
		_player.health.max_health = 100000000.0
		_player.health.current_health = 100000000.0
		if _anchor != Vector3.ZERO:
			_player.global_position = _anchor
			_player.velocity = Vector3.ZERO
		# Test every species' swing independently; stacked attacks in a pile would
		# otherwise be swallowed by the player's post-hit invulnerability window.
		_player._invuln = 0.0
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_setup()
	elif _stage == 1 and _t >= _spawn_at:
		_stage = 2
		_spawn_batch()
	elif _stage == 2 and _t >= _batch_deadline:
		_stage = 1
		_finish_batch()
	elif _stage == 2 and _t >= _diag_at:
		_diag_at = _t + 1.0
		for m in _live:
			if is_instance_valid(m):
				print("PROBE_ATTACK diag %s state=%d dist=%.2f cd=%.2f windup=%.2f aware=%.2f" % [
					m.monster_id, int(m.state), m.global_position.distance_to(_player.global_position),
					m._attack_cd, m._windup, m._player_awareness])
				if _cover_valid and not _cover_acquired and (m.state != Monster.State.IDLE or m._player_awareness > 0.5):
					_cover_acquired = true
					print("PROBE_ATTACK cover acquired state=%d aware=%.2f" % [int(m.state), m._player_awareness])
					_free_cover()

func _setup() -> void:
	_noise = TerrainNoise.new(GameManager.world_seed)
	_player = GameManager.player
	if _player == null:
		_check(false, "player present")
		_finish()
		return
	if GameManager.current_state != GameManager.GameState.PLAYING:
		GameManager.current_state = GameManager.GameState.PLAYING
	for npc in get_tree().get_nodes_in_group("npc"):
		(npc as Node).set_process(false)
		(npc as Node).set_physics_process(false)
	_director = get_tree().get_first_node_in_group("threat_director")
	if _director == null:
		_check(false, "threat director present")
		_finish()
		return
	# Ambient pressure would spawn its own hostiles around the test player and
	# pollute the hit log; freeze it and clear the field for the duration.
	_director.set_process(false)
	for existing in get_tree().get_nodes_in_group("enemy"):
		if existing is Monster:
			(existing as Monster).queue_free()
	var species: Dictionary = _director.get("_species")
	for key in species.keys():
		_batch.append(str(key))
	_batch.sort()
	var only := OS.get_cmdline_user_args()
	if not only.is_empty():
		_batch = [str(only[0])]
	print("PROBE_ATTACK species=%d" % _batch.size())
	_batch.append("stone_crawler#cover")
	var ground_spot := TerrainNoise.VILLAGE_CENTER + Vector2(0.0, -132.0)
	_anchor = Vector3(ground_spot.x, _ground(ground_spot.x, ground_spot.y) + 0.2, ground_spot.y)
	_player.global_position = _anchor
	_player.velocity = Vector3.ZERO
	var nearest_npc := 9999.0
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc is Node3D:
			nearest_npc = minf(nearest_npc, (npc as Node3D).global_position.distance_to(_anchor))
	print("PROBE_ATTACK nearest_npc=%.1fm" % nearest_npc)
	# Attacks apply knockback, which would otherwise walk the stationary test
	# player away from the slower species and invalidate the comparison. The
	# player stays physics-enabled so its invulnerability window still decays.
	# Terrain collision for the new spot streams in over the following frames.
	# Spawning before it exists drops the test monsters through the world, so
	# give the chunks time to build first.
	_spawn_at = _t + 3.0

func _spawn_batch() -> void:
	_live.clear()
	var label: String = _batch[_batch_index]
	var want_cover := label.ends_with("#cover")
	var species_id := label.trim_suffix("#cover")
	print("PROBE_ATTACK player=%s ground=%.2f" % [str(_player.global_position), _ground(_player.global_position.x, _player.global_position.z)])
	_cover_valid = false
	_cover_acquired = false
	var monster: Monster = null
	# A tree trunk can sit on the first spawn point and blind the monster; walk
	# the ring until the line to the player is clear.
	for attempt in range(16):
		var angle: float = TAU * float(attempt) / 16.0
		var point: Vector2 = Vector2(_player.global_position.x, _player.global_position.z) + Vector2(cos(angle), sin(angle)) * 2.5
		monster = _director.call("_spawn_species", species_id, point, 3, "elyndor", -1)
		if monster == null:
			continue
		monster.max_hp = 100000.0
		monster.health.max_health = 100000.0
		monster.health.current_health = 100000.0
		monster.home = monster.global_position
		monster._last_known_player_position = _player.global_position
		monster._roam_target = monster.global_position
		monster._player_awareness = 0.0
		monster.state = Monster.State.IDLE
		if bool(monster.call("_has_clear_attack_path", _player)):
			break
		monster.queue_free()
		monster = null
	if monster == null:
		print("PROBE_ATTACK FAIL no clear spawn point for %s" % label)
		_failures += 1
		_checks += 1
		_batch_index += 1
		if _batch_index >= _batch.size():
			_finish()
		else:
			_spawn_at = _t + 0.1
		return
	if want_cover:
		_build_cover(monster)
		_cover_valid = true
	_live.append(monster)
	monster.tree_exiting.connect(func() -> void:
		print("PROBE_ATTACK tree_exiting %s hp=%.0f dead=%s" % [species_id, monster.health.current_health, str(monster.health.is_dead)]))
	monster.health.died.connect(func(_source: Node) -> void:
		print("PROBE_ATTACK died %s" % species_id))
	print("PROBE_ATTACK spawn %s at %s state=%d" % [species_id, str(monster.global_position), int(monster.state)])
	_batch_deadline = _t + (8.0 if want_cover else 5.0)
	_diag_at = _t + 1.0

func _finish_batch() -> void:
	var label: String = _batch[_batch_index]
	var species_id := label.trim_suffix("#cover")
	var missing: Array[String] = []
	var live_count := 0
	for monster in _live:
		if not is_instance_valid(monster):
			continue
		live_count += 1
		if not bool(_hit_by.get(species_id, false)):
			var path_ok: bool = bool(monster.call("_has_clear_attack_path", _player))
			var sight_ok: bool = bool(monster.call("_can_spot_player", _player))
			missing.append("%s(lv%d %.1fm state=%d path=%s sight=%s)" % [species_id, monster.level, monster.global_position.distance_to(_player.global_position), int(monster.state), str(path_ok), str(sight_ok)])
	print("PROBE_ATTACK finish %s valid=%d hit=%s keys=%s" % [label, live_count, str(_hit_by.has(species_id)), str(_hit_by.keys())])
	var cover_aware := 0.0
	for monster in _live:
		if is_instance_valid(monster):
			cover_aware = monster._player_awareness
	for monster in _live:
		if is_instance_valid(monster):
			monster.queue_free()
	_free_cover()
	if label.ends_with("#cover"):
		if _cover_valid:
			_check(_cover_acquired, "%s notices a player through natural cover" % label, "aware=%.2f" % cover_aware)
	elif live_count == 0:
		_check(false, "%s stays alive for the window" % label, "monster vanished")
	elif not missing.is_empty():
		_check(false, "%s lands attacks" % label, ", ".join(missing))
	else:
		_check(true, "%s lands attacks" % label)
	_batch_index += 1
	if _batch_index < _batch.size():
		_spawn_at = _t + 0.5
	else:
		_finish()

func _build_cover(monster: Monster) -> void:
	_free_cover()
	var occluder := Chunk.new()
	occluder.collision_layer = Constants.LAYER_WORLD
	occluder.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = 0.9
	cylinder.height = 4.0
	shape.shape = cylinder
	occluder.add_child(shape)
	_main.add_child(occluder)
	var mid: Vector3 = (_player.global_position + monster.global_position) * 0.5
	occluder.global_position = Vector3(mid.x, _ground(mid.x, mid.z) + 2.0, mid.z)
	_cover_occluder = occluder
	print("PROBE_ATTACK cover occluder placed at %s" % str(occluder.global_position))

func _free_cover() -> void:
	if _cover_occluder != null and is_instance_valid(_cover_occluder):
		_cover_occluder.queue_free()
	_cover_occluder = null

func _on_damaged(target: Node, _amount: float, source: Node) -> void:
	if target != _player or source == null or not is_instance_valid(source):
		return
	if source is Monster:
		_hit_by[str((source as Monster).monster_id)] = true

func _ground(x: float, z: float) -> float:
	return TerrainNoise.new(GameManager.world_seed).get_height(x, z)

func _finish() -> void:
	print("PROBE_ATTACK RESULT checks=%d failures=%d hit=%d keys=%s" % [_checks, _failures, _hit_by.size(), str(_hit_by.keys())])
	get_tree().quit(0 if _failures == 0 else 1)
