extends Node

# Development probe: ambient predators are live combatants - damageable by the
# player, territorial outside rookie ground, able to bite, and harvestable.

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D
var _player: Player
var _wild_wolf: Critter
var _health_before := 0.0

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	_player = _main.get_node("Player") as Player

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_PREDATOR %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_run_village_checks()
	elif _stage == 1 and _t >= 4.4:
		_stage = 2
		_relocate_to_wilds()
	elif _stage == 2 and _t >= 6.6:
		_stage = 3
		_check_wild_aggro()
	elif _stage == 3 and _t >= 9.4:
		_stage = 4
		_check_bite()
		_finish()

func _spawn_wolf(offset: Vector3) -> Critter:
	var wolf := (load("res://entities/critter.gd") as GDScript).new() as Critter
	wolf.kind = "grey_wolf"
	_main.add_child(wolf)
	wolf.global_position = _player.global_position + offset
	wolf.home = wolf.global_position
	return wolf

func _run_village_checks() -> void:
	if _player == null:
		_check(false, "player present")
		return
	var wolf := _spawn_wolf(Vector3(1.6, 0.0, 0.0))
	_check(wolf.is_in_group("wildlife_predator"), "wolf is a wildlife predator")
	_check(wolf.is_in_group("hostile_wildlife"), "wolf joins the player-fightable wildlife group")
	_check(not wolf.is_in_group("enemy"), "wildlife stays out of the Monster enemy group")
	_check(float(wolf.get("_max_health")) > 0.0, "wolf has health", "%.0f" % float(wolf.get("_max_health")))
	var health_before: float = float(wolf.get("_health"))

	# Kick should land because the wolf is in the hostile-wildlife group and close.
	var forward: Vector3 = -_player.global_transform.basis.z
	forward.y = 0.0
	wolf.global_position = _player.global_position + forward.normalized() * 1.5
	wolf.home = wolf.global_position
	_player.call("_try_kick")
	_check(float(wolf.get("_health")) < health_before, "player kick damages a predator", "%.1f -> %.1f" % [health_before, float(wolf.get("_health"))])
	_check(float(wolf.get("_provoked_t")) > 0.0, "a struck predator is provoked")
	_check(not bool(wolf.get("_aggro")), "predators do not aggro inside rookie ground")

	var table: LootTable = wolf.call("_loot_table")
	var guaranteed: Array = table.roll(1.0)
	var ids: Array[String] = []
	for drop in guaranteed:
		ids.append(str(drop.get("id", "")))
	_check(ids.has("wolf_pelt"), "wolf loot table yields pelts", "drops=%s" % str(ids))
	_check(table.roll_gold() > 0, "wolf carries a gold reward")

	var kills_before: int = int(PlayerData.stats.get("kills", 0))
	var target_health: float = float(wolf.get("_health"))
	wolf.take_damage(target_health + 1.0, _player)
	_check(bool(wolf.get("_carcass")), "a slain predator becomes a carcass")
	_check(wolf.is_in_group("wildlife_carcass"), "carcass is registered for the ecosystem")
	_check(not wolf.is_in_group("hostile_wildlife"), "carcass is no longer a combat target")
	_check(int(PlayerData.stats.get("kills", 0)) == kills_before + 1, "player kill is recorded")

func _relocate_to_wilds() -> void:
	var noise := TerrainNoise.new(GameManager.world_seed)
	var spot := Vector2(-150.0, 112.0)
	_player.global_position = Vector3(spot.x, noise.get_height(spot.x, spot.y) + 1.2, spot.y)
	_player.velocity = Vector3.ZERO
	_health_before = float(_player.health.current_health)
	_wild_wolf = _spawn_wolf(Vector3(7.0, 0.0, 0.0))
	_wild_wolf.global_position.y = noise.get_height(_wild_wolf.global_position.x, _wild_wolf.global_position.z) + 1.0
	_wild_wolf.home = _wild_wolf.global_position

func _check_wild_aggro() -> void:
	if _wild_wolf == null:
		_check(false, "wild wolf spawned")
		return
	_check(bool(_wild_wolf.get("_aggro")), "territorial predator engages a player in the wilds")
	if _wild_wolf.get("_nameplate") != null:
		_check(bool((_wild_wolf.get("_nameplate") as Label3D).visible), "engaged predator shows its nameplate")

func _check_bite() -> void:
	if _wild_wolf == null or _player == null:
		_check(false, "wild wolf present for bite check")
		return
	var health_now: float = float(_player.health.current_health)
	_check(health_now < _health_before, "territorial predator lands bites", "%.0f -> %.0f" % [_health_before, health_now])
	_check(not bool(_player.health.is_dead), "player survives the probe bites")

func _finish() -> void:
	print("PROBE_PREDATOR RESULT checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
