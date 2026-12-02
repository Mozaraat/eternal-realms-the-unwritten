# Duelist - the light-blade build that wins by never letting the rhythm break.
#
# A duelist fights in light or medium armour with a melee weapon. Consecutive
# landed hits build Tempo; taking a hit or letting the rhythm lapse clears it.
# At full Tempo a perfect guard or dodge arms Flowing Reprise, a decisive
# counter-strike. The build is paid for by giving up plate: HeavyKnight and
# Duelist are deliberately mutually exclusive.
extends RefCounted
class_name Duelist

const MELEE_CLASSES: Array[String] = ["sword", "dagger", "axe", "blunt", "spear"]
const MAX_STACKS := 5
const DAMAGE_PER_STACK := 0.03
const TEMPO_SECONDS := 4.0
const REPRISE_SECONDS := 2.0
const REPRISE_MULT := 1.6
const REPRISE_SKILL := 12.0
const REPRISE_EVASION := 6.0
const REPRISE_COOLDOWN := 8.0

static func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

static func _weapon_class() -> String:
	var equipped: Dictionary = PlayerData.equipment.get("weapon", {})
	if equipped.is_empty():
		return "unarmed"
	return str(ItemDB.def(str(equipped.get("id", ""))).get("weapon_class", "sword"))

static func is_active() -> bool:
	if HeavyKnight.is_heavy():
		return false
	return _weapon_class() in MELEE_CLASSES

static func stacks(player: Node) -> int:
	if not is_active():
		return 0
	if _now() >= float(player.get_meta("duelist_tempo_until", 0.0)):
		return 0
	return clampi(int(player.get_meta("duelist_tempo", 0)), 0, MAX_STACKS)

static func damage_mult(player: Node) -> float:
	return 1.0 + float(stacks(player)) * DAMAGE_PER_STACK

static func reprise_ready(player: Node) -> bool:
	return _now() < float(player.get_meta("duelist_reprise_until", 0.0))

## Called when a melee blow lands. Builds one Tempo stack and refreshes the window.
static func on_hit_landed(player: Node) -> void:
	if not is_active():
		return
	var now: float = _now()
	var current: int = stacks(player)
	var next: int = mini(current + 1, MAX_STACKS)
	player.set_meta("duelist_tempo", next)
	player.set_meta("duelist_tempo_until", now + TEMPO_SECONDS)
	if next == MAX_STACKS and current < MAX_STACKS:
		EventBus.activity.emit("Tempo at full — a guard or dodge will open Flowing Reprise", "combat")

## A real blow landed. The rhythm breaks.
static func on_hit_taken(player: Node) -> void:
	if int(player.get_meta("duelist_tempo", 0)) <= 0 and not reprise_ready(player):
		return
	player.set_meta("duelist_tempo", 0)
	player.set_meta("duelist_tempo_until", 0.0)
	player.set_meta("duelist_reprise_until", 0.0)

## Perfect guard or successful dodge. At full Tempo this arms the counter.
static func on_evade(player: Node) -> void:
	if not is_active():
		return
	if stacks(player) < MAX_STACKS:
		return
	var skills: Object = player.get("skills")
	if skills == null:
		return
	var now: float = _now()
	if now < float(player.get_meta("duelist_reprise_ready_at", 0.0)):
		return
	var known: bool = bool(skills.discovered_techniques.has("flowing_reprise"))
	if not known and float(skills.get_value("strength")) >= REPRISE_SKILL and float(skills.get_value("evasion")) >= REPRISE_EVASION:
		known = bool(skills.discover_technique("flowing_reprise", "perfect guard"))
	if not known:
		return
	player.set_meta("duelist_reprise_until", now + REPRISE_SECONDS)
	player.set_meta("duelist_reprise_ready_at", now + REPRISE_COOLDOWN)
	EventBus.toast.emit("Flowing Reprise armed — strike now", "levelup")
	EventBus.activity.emit("Tempo held through a guard; the counter is open", "combat")

## Consumes the armed counter. The caller applies REPRISE_MULT to the strike.
static func consume_reprise(player: Node) -> bool:
	if not reprise_ready(player):
		return false
	player.set_meta("duelist_reprise_until", 0.0)
	player.set_meta("duelist_reprise_ready_at", _now() + REPRISE_COOLDOWN)
	var skills: Object = player.get("skills")
	if skills != null:
		skills.record_technique_practice("flowing_reprise", true)
	EventBus.activity.emit("Flowing Reprise: the counter lands", "combat")
	return true