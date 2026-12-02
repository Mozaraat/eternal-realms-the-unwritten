extends Node

# Development probe: verifies age-gated combat — a child's blows barely dent
# beasts past their league, adults hit at full weight, weak spots follow the
# same rule, boss challenges wait for young adulthood, and the HUD shows stage.

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D
var _player: Player
var _near: Monster
var _far: Monster
var _toasts: Array[String] = []

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	EventBus.toast.connect(func(text: String, _kind: String) -> void: _toasts.append(text))

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_MATURITY %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _t > 40.0:
		print("PROBE_MATURITY timeout at stage %d" % _stage)
		_finish()
		return
	if GameManager.current_state != GameManager.GameState.PLAYING:
		GameManager.current_state = GameManager.GameState.PLAYING
	if _stage == 0 and _t >= 5.0:
		_setup()
	elif _stage == 1 and _t >= 6.5:
		_stage = 2
		_age_checks()
	elif _stage == 2 and _t >= 8.0:
		_stage = 3
		_adult_checks()
	elif _stage == 3 and _t >= 9.5:
		_stage = 4
		_boss_checks()
		_finish()

func _setup() -> void:
	_player = GameManager.player
	if _player == null:
		_check(false, "player present")
		_finish()
		return
	_player.health.max_health = 100000000.0
	_player.health.current_health = 100000000.0
	_player.set_physics_process(false)
	_player.current_age = 5.0
	_player.previous_age = 5.0
	var noise := TerrainNoise.new(GameManager.world_seed)
	var fwd: Vector3 = -_player.global_transform.basis.z
	_near = _spawn_wolf(3, _player.global_position + fwd * 3.0 + Vector3.RIGHT * 2.0, noise)
	_far = _spawn_wolf(30, _player.global_position + fwd * 3.0 + Vector3.LEFT * 2.0, noise)
	_stage = 1
	_check(_player.maturity_stage_name() == "Childhood", "age 5 is childhood", _player.maturity_stage_name())

func _spawn_wolf(level: int, at: Vector3, noise: TerrainNoise) -> Monster:
	var wolf: Monster = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
	wolf.max_hp = 5000.0
	wolf.monster_id = "grey_wolf"
	wolf.display_name = "Grey Wolf"
	wolf.level = level
	wolf.aggro_range = 0.0
	_main.add_child(wolf)
	at.y = noise.get_height(at.x, at.z) + 0.3
	wolf.global_position = at
	wolf.velocity = Vector3.ZERO
	return wolf

func _age_checks() -> void:
	_check(absf(_player.combat_power_mult() - 0.35) < 0.01, "child deals 35% damage", "%.2f" % _player.combat_power_mult())
	_check(_player.can_challenge(_near), "child may fight a level 3 wolf")
	_far.level = 6
	_check(_player.can_challenge(_far), "child may fight within the calm tier")
	_far.level = 7
	_check(not _player.can_challenge(_far), "child is stopped at the low tier")
	_far.level = 30
	_check(not _player.can_challenge(_far), "child may not challenge a level 30 beast")

	var near_before: float = _near.health.current_health
	_near.take_damage(100.0, _player)
	var near_hit: float = near_before - _near.health.current_health
	_check(absf(near_hit - 35.0) < 2.0, "child blow on a rookie lands at 35", "%.1f" % near_hit)

	var far_before: float = _far.health.current_health
	_toasts.clear()
	_far.take_damage(100.0, _player)
	var far_hit: float = far_before - _far.health.current_health
	_check(absf(far_hit - 5.25) < 1.0, "child blow on a giant is blunted to 5.25", "%.2f" % far_hit)
	_check(_has_toast("beyond your years"), "blunted blow explains itself", str(_toasts))

	var spot_before: float = float(_far._weak_spot_hp.get("legs", 0.0))
	_far.register_weak_spot_hit("legs", 100.0, _player)
	_check(absf(float(_far._weak_spot_hp.get("legs", 0.0)) - spot_before) < 0.01, "child cannot ruin a giant's joint")
	var near_spot_before: float = float(_near._weak_spot_hp.get("legs", 0.0))
	_near.register_weak_spot_hit("legs", 50.0, _player)
	_check(float(_near._weak_spot_hp.get("legs", 0.0)) < near_spot_before, "child can still wear down a rookie's joint")

	var hud := get_tree().get_first_node_in_group("player_hud")
	var status := ""
	if hud != null:
		var label: Label = hud.get("active_status_label")
		if label != null:
			status = label.text
	_check(status.contains("CHILDHOOD"), "HUD names the child stage", status)

	_player.current_age = 18.0
	_player.previous_age = 17.0
	_check(_player.maturity_stage_name() == "Adult", "age 18 is adult", _player.maturity_stage_name())

func _adult_checks() -> void:
	_check(absf(_player.combat_power_mult() - 1.0) < 0.01, "adult deals full damage", "%.2f" % _player.combat_power_mult())
	_check(_player.can_challenge(_far), "adult may challenge a level 30 beast")
	var far_before: float = _far.health.current_health
	_far.take_damage(100.0, _player)
	var far_hit: float = far_before - _far.health.current_health
	_check(absf(far_hit - 100.0) < 2.0, "adult blow lands at full weight", "%.1f" % far_hit)
	_toasts.clear()
	_player.previous_age = 17.99
	_player._announce_maturity_milestones()
	_check(_has_toast("come of age"), "coming of age is announced", str(_toasts))

func _boss_checks() -> void:
	_near.is_boss = true
	_player.current_age = 13.0
	_check(not _player.can_challenge(_near), "youth is held back from bosses")
	_player.current_age = 16.0
	_player.previous_age = 15.0
	_check(_player.can_challenge(_near), "young adult may face bosses")
	_near.is_boss = false

func _has_toast(fragment: String) -> bool:
	for line in _toasts:
		if line.contains(fragment):
			return true
	return false

func _finish() -> void:
	print("PROBE_MATURITY RESULT pass=%d fail=%d" % [_checks - _failures, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
