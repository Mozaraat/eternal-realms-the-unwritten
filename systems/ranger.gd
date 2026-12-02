# Ranger - the bow build that wins by holding a line instead of chasing.
#
# A ranger trains Steady Aim by loosing arrows without giving up ground. Each
# planted shot builds a stack; moving between shots resets the rhythm. At full
# Aim the next arrow carries Hunter's Mark, a short window in which the marked
# target takes more bow damage. The build trades burst mobility for reach and
# patience, and only works with a bow in hand.
extends RefCounted
class_name Ranger

const MAX_STACKS := 3
const DAMAGE_PER_STACK := 0.04
const CRIT_PER_STACK := 0.02
const AIM_SECONDS := 6.0
const MOVE_RESET_DISTANCE := 1.5
const MARK_SECONDS := 6.0
const MARK_DAMAGE_MULT := 1.2
const MARK_ARCHERY := 12.0
const MARK_TRACKING := 6.0

static func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

static func _weapon_class() -> String:
	var equipped: Dictionary = PlayerData.equipment.get("weapon", {})
	if equipped.is_empty():
		return "unarmed"
	return str(ItemDB.def(str(equipped.get("id", ""))).get("weapon_class", "sword"))

static func is_active() -> bool:
	return _weapon_class() == "bow"

static func stacks(player: Node) -> int:
	if not is_active():
		return 0
	if _now() >= float(player.get_meta("ranger_aim_until", 0.0)):
		return 0
	return clampi(int(player.get_meta("ranger_aim", 0)), 0, MAX_STACKS)

static func damage_mult(player: Node) -> float:
	return 1.0 + float(stacks(player)) * DAMAGE_PER_STACK

static func crit_bonus(player: Node) -> float:
	return float(stacks(player)) * CRIT_PER_STACK

## Called when the bow actually looses a shot. Planted shots build Aim; a shot
## taken after moving more than MOVE_RESET_DISTANCE starts over at one stack.
static func on_shot(player: Node) -> int:
	if not is_active():
		return 0
	var now: float = _now()
	var current: int = stacks(player)
	var previous_position: Variant = player.get_meta("ranger_last_shot_pos", null)
	if previous_position is Vector3:
		var previous: Vector3 = previous_position
		if (player.global_position - previous).length() > MOVE_RESET_DISTANCE:
			current = 0
	current = mini(current + 1, MAX_STACKS)
	player.set_meta("ranger_aim", current)
	player.set_meta("ranger_aim_until", now + AIM_SECONDS)
	player.set_meta("ranger_last_shot_pos", player.global_position)
	var skills: Object = player.get("skills")
	if current >= MAX_STACKS and skills != null:
		if not bool(skills.discovered_techniques.has("hunters_mark")) \
			and float(skills.get_value("archery")) >= MARK_ARCHERY \
			and float(skills.get_value("tracking")) >= MARK_TRACKING:
			skills.discover_technique("hunters_mark", "steady aim")
	return current

## Called after a bow projectile damages a target. At full Aim the arrow marks.
static func on_projectile_hit(source: Node, target: Node) -> void:
	if source == null or target == null or not is_instance_valid(source) or not is_instance_valid(target):
		return
	if not is_active() or stacks(source) < MAX_STACKS:
		return
	var skills: Object = source.get("skills")
	if skills == null or not bool(skills.discovered_techniques.has("hunters_mark")):
		return
	target.set_meta("hunters_mark_until", _now() + MARK_SECONDS)
	target.set_meta("hunters_mark_owner", source)
	skills.record_technique_practice("hunters_mark", true)
	EventBus.activity.emit("Hunter's Mark: the target is marked for six seconds", "combat")

## Extra bow damage against a target this ranger has marked.
static func mark_damage_mult(target: Node, source: Node) -> float:
	if target == null or source == null or not is_instance_valid(target) or not is_instance_valid(source):
		return 1.0
	if _now() >= float(target.get_meta("hunters_mark_until", 0.0)):
		return 1.0
	var owner: Variant = target.get_meta("hunters_mark_owner", null)
	if owner == null or not is_instance_valid(owner) or owner != source:
		return 1.0
	return MARK_DAMAGE_MULT

static func is_marked(target: Node, source: Node) -> bool:
	return mark_damage_mult(target, source) > 1.0