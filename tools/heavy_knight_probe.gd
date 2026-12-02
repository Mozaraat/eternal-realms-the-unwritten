extends Node

# Development probe: Heavy Armour mastery, Iron Retort and Last Stand on the real player.
const WorldTeardown := preload("res://tools/world_teardown.gd")

var _checks := 0
var _failures := 0
var _main: Node3D

func _ready() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await get_tree().create_timer(4.0).timeout
	await _run()

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_KNIGHT %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " - " + detail)])

func _lose(player: Player, amount: float) -> float:
	player.health.current_health = player.health.max_health
	player.set("_invuln", 0.0)
	player.set("_last_hit_outcome", "hit")
	player.take_damage(amount, null)
	return player.health.max_health - player.health.current_health

func _run() -> void:
	var player: Player = GameManager.player
	player.set_physics_process(false)
	var skills: Object = player.skills

	# --- the skill exists, trains and ages like any other ---
	_check(SkillSystem.SKILLS.has("heavy_armor"), "Heavy Armour is a registered skill")
	_check(SkillSystem.TECHNIQUE_REQUIREMENTS.has("iron_retort") and SkillSystem.TECHNIQUE_NAMES.has("iron_retort"), "Iron Retort is a registered technique")
	var before: float = skills.get_value("heavy_armor")
	skills.train("heavy_armor", 5.0, true)
	_check(skills.get_value("heavy_armor") > before, "Heavy Armour trains", "%.2f -> %.2f" % [before, skills.get_value("heavy_armor")])

	# --- only real plate counts ---
	PlayerData.equipment["chest"] = ItemDB.make("cloth_tunic")
	_check(not HeavyKnight.is_heavy(), "a tunic is not heavy armour")
	_check(is_equal_approx(HeavyKnight.armor_multiplier(skills), 1.0), "light armour gets no mastery bonus")
	PlayerData.equipment["chest"] = ItemDB.make("iron_chestplate")
	_check(HeavyKnight.is_heavy(), "an iron chestplate is heavy armour")

	# --- mastery makes plate count for more ---
	var novice_loss := _lose(player, 30.0)
	for i in range(400):
		if skills.get_value("heavy_armor") >= 30.0:
			break
		skills.train("heavy_armor", 50.0, true)
	var mastered: float = skills.get_value("heavy_armor")
	_check(mastered >= 25.0, "mastery can be reached", "level %.1f" % mastered)
	_check(HeavyKnight.armor_multiplier(skills) > 1.1, "plate counts for more at high mastery", "x%.2f" % HeavyKnight.armor_multiplier(skills))
	var master_loss := _lose(player, 30.0)
	_check(master_loss < novice_loss * 0.93, "a master takes clearly less damage from the same blow", "%.2f vs %.2f" % [novice_loss, master_loss])
	_check(HeavyKnight.damage_factor(skills) < 0.9, "mastery shrugs off a share of every blow", "x%.3f" % HeavyKnight.damage_factor(skills))
	PlayerData.equipment["chest"] = ItemDB.make("cloth_tunic")
	var tunic_loss := _lose(player, 30.0)
	PlayerData.equipment["chest"] = ItemDB.make("iron_chestplate")
	_check(master_loss < tunic_loss, "plate beats a tunic", "%.2f vs %.2f" % [master_loss, tunic_loss])

	# --- Iron Retort: absorbed damage strikes back ---
	_check(skills.discovered_techniques.has("iron_retort"), "Iron Retort is discovered through play")
	var foe: Monster = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
	foe.monster_id = "stone_crawler"
	foe.position = player.global_position + Vector3(1.5, 0.0, 0.0)
	_main.add_child(foe)
	await get_tree().process_frame
	foe.global_position = player.global_position + Vector3(1.5, 0.0, 0.0)
	var foe_hp: float = foe.health.current_health
	player.set_meta("retort_ready_at", 0.0)
	HeavyKnight.on_hit_taken(player, foe, 30.0, 12.0)
	_check(foe.health.current_health < foe_hp, "a blow on plate hurts the attacker", "%.1f -> %.1f" % [foe_hp, foe.health.current_health])
	var after_first: float = foe.health.current_health
	HeavyKnight.on_hit_taken(player, foe, 30.0, 12.0)
	_check(is_equal_approx(foe.health.current_health, after_first), "Iron Retort has a short cooldown")
	PlayerData.equipment["chest"] = ItemDB.make("cloth_tunic")
	player.set_meta("retort_ready_at", 0.0)
	HeavyKnight.on_hit_taken(player, foe, 30.0, 12.0)
	_check(is_equal_approx(foe.health.current_health, after_first), "light armour cannot retort")
	PlayerData.equipment["chest"] = ItemDB.make("iron_chestplate")

	# --- Last Stand: nearly beaten, the plate holds ---
	player.set_meta("last_stand_ready_at", 0.0)
	player.set_meta("last_stand_until", 0.0)
	player.health.current_health = player.health.max_health * 0.2
	player.set("_invuln", 0.0)
	player.take_damage(2.0, null)
	_check(HeavyKnight.last_stand_active(player), "dropping low triggers Last Stand")
	player.health.current_health = player.health.max_health
	player.set("_invuln", 0.0)
	var held := _lose(player, 40.0)
	player.set_meta("last_stand_until", 0.0)
	var unheld := _lose(player, 40.0)
	_check(held < unheld, "damage is lower during Last Stand", "%.2f vs %.2f" % [held, unheld])
	player.set_meta("last_stand_until", 0.0)
	player.health.current_health = player.health.max_health * 0.2
	player.set("_invuln", 0.0)
	player.take_damage(2.0, null)
	_check(not HeavyKnight.last_stand_active(player), "Last Stand cannot be chained")

	print("PROBE_KNIGHT RESULT checks=%d failures=%d" % [_checks, _failures])
	await WorldTeardown.drain(get_tree(), _main)
	get_tree().quit(1 if _failures > 0 else 0)
