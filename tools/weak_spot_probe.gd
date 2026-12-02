extends Node

# Development probe: verifies weak-spot anchors, crosshair aiming, limb
# severing through the player's kick, lasting injury and the bar readout.

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D
var _player: Player
var _wolf: Monster
var _aim_world := Vector3.ZERO
var _spot := Vector3.ZERO
var _health_before := 0.0
var _speed_before := 0.0
var _rigid_before := 0

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_WEAK %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _t > 45.0:
		print("PROBE_WEAK timeout at stage %d" % _stage)
		_finish()
		return
	if GameManager.current_state != GameManager.GameState.PLAYING:
		GameManager.current_state = GameManager.GameState.PLAYING
	if _player != null and is_instance_valid(_player):
		_player.health.max_health = 100000000.0
		_player.health.current_health = 100000000.0
		_player._invuln = 5.0
		_player.guarding = false
		_player.is_swimming = false
		if _stage >= 1 and is_instance_valid(_wolf):
			_wolf.global_position = _spot
			_wolf.velocity = Vector3.ZERO
			_wolf.state = Monster.State.IDLE
	if _stage == 0 and _t >= 5.0:
		_setup()
	elif _stage == 1 and _t >= 6.5:
		_stage = 2
		var ids: Array = []
		for spot_variant in _wolf.available_weak_spots():
			ids.append(str((spot_variant as Dictionary)["id"]))
		_check(ids.has("head") and ids.has("legs") and ids.has("tail"), "quadruped anatomy built", str(ids))
		var head: Dictionary = _spot_def("head")
		var legs: Dictionary = _spot_def("legs")
		_check((head["anchors"] as Array).size() == 1, "head has one anchor")
		_check((legs["anchors"] as Array).size() == 2, "legs have left and right anchors")
		_set_aim("legs", 0)
	elif _stage == 2 and _t >= 7.5:
		_stage = 3
		_refresh_camera()
		var aim: Dictionary = _player._aimed_weak_spot([_wolf], 4.0)
		_check(not aim.is_empty(), "crosshair finds a weak spot")
		_check(str(aim.get("spot", {}).get("id", "")) == "legs", "aimed at the leg", str(aim.get("spot", {}).get("id", "none")))
		var hud := get_tree().get_first_node_in_group("player_hud")
		_check(hud != null and bool(hud.get("weak_spot_ready")), "crosshair hints at a weak spot")
		_set_aim("head")
	elif _stage == 3 and _t >= 8.5:
		_stage = 4
		_refresh_camera()
		var aim: Dictionary = _player._aimed_weak_spot([_wolf], 4.0)
		_check(str(aim.get("spot", {}).get("id", "")) == "head", "aimed at the head", str(aim.get("spot", {}).get("id", "none")))
		_check(absf(float(aim.get("spot", {}).get("mult", 0.0)) - 1.6) < 0.01, "head multiplies damage", "mult=%.2f" % float(aim.get("spot", {}).get("mult", 0.0)))
		# One boot should finish this weakened joint, proving the player path
		# reaches register_weak_spot_hit rather than only direct calls.
		_wolf._weak_spot_hp["legs"] = 0.5
		_health_before = _wolf.health.current_health
		_speed_before = _wolf.move_speed
		_rigid_before = _count_rigid(_wolf.get_parent())
		_set_aim("legs", 0)
		_refresh_camera()
		_player.guard_stamina = 100.0
		_player._kick_cooldown = 0.0
		_player._try_kick()
		_check(bool(_wolf._severed_spots.has("legs")), "kick severs the aimed leg")
		_check(_wolf.move_speed < _speed_before, "severed leg slows the wolf", "%.2f -> %.2f" % [_speed_before, _wolf.move_speed])
		_check(_wolf._bleed_timer > 0.0, "severed leg starts bleeding", "%.1fs" % _wolf._bleed_timer)
		_check(_count_rigid(_wolf.get_parent()) > _rigid_before, "severed limb falls as debris")
		_aim_world = Vector3.ZERO
		_player.camera.look_at(_player.global_position + Vector3.UP * 40.0, Vector3.UP)
	elif _stage == 4 and _t >= 11.5:
		_stage = 5
		_check(_wolf.health.current_health < _health_before, "bleeding costs health over time", "%.0f -> %.0f" % [_health_before, _wolf.health.current_health])
		var status: String = _wolf._status_label.text
		_check(status.contains("BLEED"), "bar lists bleeding", status)
		_check(status.contains("LOST"), "bar lists the lost limb", status)
		_refresh_camera()
		var away: Dictionary = _player._aimed_weak_spot([_wolf], 4.0)
		_check(away.is_empty(), "looking away finds no weak spot")
		var hud := get_tree().get_first_node_in_group("player_hud")
		_check(hud == null or not bool(hud.get("weak_spot_ready")), "crosshair hint clears when looking away")
		print("PROBE_WEAK status_text=\"%s\"" % status)
		_finish()

func _setup() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_player = GameManager.player
	if _player == null:
		_check(false, "player present")
		_finish()
		return
	var noise := TerrainNoise.new(GameManager.world_seed)
	var fwd: Vector3 = -_player.global_transform.basis.z
	var point: Vector3 = _player.global_position + fwd * 2.6
	point.y = noise.get_height(point.x, point.z) + 0.2
	_spot = point
	_wolf = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
	_wolf.max_hp = 300.0
	_wolf.monster_id = "grey_wolf"
	_wolf.display_name = "Grey Wolf"
	_wolf.level = 3
	_wolf.aggro_range = 0.0
	_main.add_child(_wolf)
	_wolf.global_position = _spot
	_stage = 1
	_check(_wolf._weak_spots.has("legs"), "weak spots exist on spawn")

func _spot_def(id: String) -> Dictionary:
	return _wolf._weak_spots.get(id, {})

func _set_aim(spot_id: String, index: int = 0) -> void:
	for spot_variant in _wolf.available_weak_spots():
		var spot: Dictionary = spot_variant
		if str(spot["id"]) != spot_id:
			continue
		_aim_world = _wolf.to_global((spot["anchors"] as Array)[index])
		return

func _refresh_camera() -> void:
	if _aim_world != Vector3.ZERO and _player.camera:
		_player.camera.look_at(_aim_world, Vector3.UP)

func _count_rigid(parent: Node) -> int:
	if parent == null:
		return 0
	var n := 0
	for child in parent.get_children():
		if child is RigidBody3D:
			n += 1
	return n

func _finish() -> void:
	print("PROBE_WEAK RESULT pass=%d fail=%d" % [_checks - _failures, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
