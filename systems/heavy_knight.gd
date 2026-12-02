# HeavyKnight - the build that wins by being the thing nobody can move.
#
# A character in plate trains Heavy Armour by taking hits. Mastery makes the
# plate count for more, turns a share of everything it absorbs back on the
# attacker (Iron Retort), and once a minute lets a nearly-beaten knight hold the
# line with halved damage (Last Stand). Every payoff needs real plate: the
# build is paid for in the weight you choose to wear.
extends RefCounted
class_name HeavyKnight

const HEAVY_ARMOR_IDS: Array[String] = ["iron_chestplate", "steel_cuirass", "guardian_plate", "warden_heartplate"]
const RETORT_MIN := 10.0
const LAST_STAND_MIN := 20.0
const LAST_STAND_HP := 0.30
const LAST_STAND_SECONDS := 4.0
const LAST_STAND_COOLDOWN := 90.0
const RETORT_COOLDOWN := 0.9
const RETORT_REACH := 6.0
const MAX_ARMOR_BONUS := 0.45

static func is_heavy() -> bool:
	var armor: Dictionary = PlayerData.equipment.get("chest", {})
	if armor.is_empty():
		return false
	if bool(armor.get("heavy", false)):
		return true
	return str(armor.get("id", "")) in HEAVY_ARMOR_IDS

static func level(skills: Object) -> float:
	if skills == null or not skills.has_method("get_value"):
		return 0.0
	return float(skills.get_value("heavy_armor"))

## Plate counts for more the better you wear it. Light armour gets nothing.
static func armor_multiplier(skills: Object) -> float:
	if not is_heavy():
		return 1.0
	return 1.0 + minf(level(skills) * 0.006, MAX_ARMOR_BONUS)

## Masters of plate also shrug off a share of every blow that gets through,
## up to 15% at high mastery. Flat armour alone is too small to feel like a tank.
static func damage_factor(skills: Object) -> float:
	if not is_heavy():
		return 1.0
	return 1.0 - minf(level(skills) * 0.003, 0.15)

static func retort_share(skills: Object) -> float:
	return clampf(0.30 + level(skills) * 0.006, 0.30, 0.60)

static func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

## 0.5 while a Last Stand is holding, otherwise 1.0.
static func last_stand_factor(player: Node) -> float:
	return 0.5 if _now() < float(player.get_meta("last_stand_until", 0.0)) else 1.0

static func last_stand_active(player: Node) -> bool:
	return last_stand_factor(player) < 1.0

## Called after a blow lands. `raw` is what reached the armour, `reduced` what got through.
static func on_hit_taken(player: Node, source: Node, raw: float, reduced: float) -> void:
	if not is_heavy():
		return
	var skills: Object = player.get("skills")
	if skills == null:
		return
	var absorbed: float = maxf(raw - reduced, 0.0)
	skills.train("heavy_armor", 0.08 + minf(absorbed, 12.0) * 0.02, true)
	var lvl: float = level(skills)
	if lvl >= RETORT_MIN and not skills.discovered_techniques.has("iron_retort"):
		skills.discover_technique("iron_retort", "heavy armour")
	if skills.discovered_techniques.has("iron_retort"):
		_retort(player, skills, source, absorbed)
	if lvl >= LAST_STAND_MIN:
		_maybe_last_stand(player)

static func _retort(player: Node, skills: Object, source: Node, absorbed: float) -> void:
	if absorbed < 0.5 or source == null or not is_instance_valid(source) or not source is Node3D:
		return
	if not source.has_method("take_damage"):
		return
	if not (source.is_in_group("enemy") or source.is_in_group("hostile_wildlife")):
		return
	var distance: float = (player as Node3D).global_position.distance_to((source as Node3D).global_position)
	if distance > RETORT_REACH:
		return
	var now: float = _now()
	if now < float(player.get_meta("retort_ready_at", 0.0)):
		return
	player.set_meta("retort_ready_at", now + RETORT_COOLDOWN)
	var reflected: float = maxf(absorbed * retort_share(skills), 1.0)
	source.take_damage(reflected, player, false)
	skills.record_technique_practice("iron_retort", true)
	EventBus.activity.emit("Iron Retort: your armour turned %d damage back on the attacker" % int(round(reflected)), "combat")

static func _maybe_last_stand(player: Node) -> void:
	var health: Object = player.get("health")
	if health == null or health.max_health <= 0.0:
		return
	if health.current_health / health.max_health >= LAST_STAND_HP:
		return
	var now: float = _now()
	if now < float(player.get_meta("last_stand_ready_at", 0.0)):
		return
	player.set_meta("last_stand_until", now + LAST_STAND_SECONDS)
	player.set_meta("last_stand_ready_at", now + LAST_STAND_COOLDOWN)
	EventBus.toast.emit("Last Stand: your armour holds firm. Damage halved.", "levelup")
	EventBus.activity.emit("Last Stand: damage halved for %d seconds" % int(LAST_STAND_SECONDS), "combat")
