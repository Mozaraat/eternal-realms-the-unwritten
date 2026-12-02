# Arcanist - the caster build that wins by rotating the elements instead of
# repeating one answer.
#
# A staff or wand caster builds Attunement by shaping a different element than
# the last one. Repeating the same element refreshes the window but adds no
# stack. At full Attunement an elemental spell echoes a moment after impact for
# a share of its damage and returns a little spirit. The build rewards breath,
# timing and variety, not a single spammed projectile.
extends RefCounted
class_name Arcanist

const CASTER_CLASSES: Array[String] = ["staff", "wand"]
const MAX_STACKS := 3
const DAMAGE_PER_STACK := 0.06
const ATTUNEMENT_SECONDS := 8.0
const ECHO_RATIO := 0.30
const ECHO_DELAY := 0.35
const ECHO_COOLDOWN := 1.2
const SPIRIT_REFUND := 3.0
const ECHO_SKILL := 12.0
const ECHO_ATTUNEMENT := 6.0

static func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

static func _weapon_class() -> String:
	var equipped: Dictionary = PlayerData.equipment.get("weapon", {})
	if equipped.is_empty():
		return "unarmed"
	return str(ItemDB.def(str(equipped.get("id", ""))).get("weapon_class", "sword"))

static func is_active() -> bool:
	return _weapon_class() in CASTER_CLASSES

static func stacks(player: Node) -> int:
	if not is_active():
		return 0
	if _now() >= float(player.get_meta("arcanist_attunement_until", 0.0)):
		return 0
	return clampi(int(player.get_meta("arcanist_attunement", 0)), 0, MAX_STACKS)

static func spell_damage_mult(player: Node) -> float:
	return 1.0 + float(stacks(player)) * DAMAGE_PER_STACK

## Called as a spell is shaped. Different element adds a stack; the same element
## only refreshes the window. Returns true when this cast should echo.
static func on_element_cast(player: Node, element: String) -> bool:
	if not is_active():
		return false
	var now: float = _now()
	var current: int = stacks(player)
	var last_element: String = str(player.get_meta("arcanist_last_element", ""))
	if last_element == element:
		current = maxi(current, 1)
	else:
		current = mini(current + 1, MAX_STACKS)
	player.set_meta("arcanist_attunement", current)
	player.set_meta("arcanist_attunement_until", now + ATTUNEMENT_SECONDS)
	player.set_meta("arcanist_last_element", element)
	if current < MAX_STACKS:
		return false
	var skills: Object = player.get("skills")
	if skills == null:
		return false
	var known: bool = bool(skills.discovered_techniques.has("arcane_echo"))
	if not known and float(skills.get_value("elemental_magic")) >= ECHO_SKILL and float(skills.get_value("arcane_attunement")) >= ECHO_ATTUNEMENT:
		known = bool(skills.discover_technique("arcane_echo", "full attunement"))
	if not known:
		return false
	if now >= float(player.get_meta("arcanist_echo_ready_at", 0.0)):
		player.set_meta("arcanist_echo_ready_at", now + ECHO_COOLDOWN)
		return true
	return false

## Schedules the delayed echo after an elemental projectile connects.
static func on_spell_hit(source: Node, target: Node, damage: float, element: String, ratio: float) -> void:
	if ratio <= 0.0 or source == null or not is_instance_valid(source):
		return
	if target == null or not is_instance_valid(target):
		return
	var tree: SceneTree = source.get_tree()
	if tree == null:
		return
	tree.create_timer(ECHO_DELAY).timeout.connect(_apply_echo.bind(target, source, damage * ratio, element))

static func _apply_echo(target: Node, source: Node, damage: float, element: String) -> void:
	if target == null or not is_instance_valid(target) or not target.has_method("take_elemental_damage"):
		return
	if source == null or not is_instance_valid(source):
		return
	target.take_elemental_damage(damage, source, element, false)
	var skills: Object = source.get("skills")
	if skills != null:
		skills.record_technique_practice("arcane_echo", true)
	var current_spirit: Variant = source.get("spiritual_energy")
	var max_spirit: Variant = source.get("max_spiritual_energy")
	if current_spirit != null and max_spirit != null:
		source.spiritual_energy = minf(float(max_spirit), float(current_spirit) + SPIRIT_REFUND)
	EventBus.activity.emit("Arcane Echo: %d damage repeats and %d spirit returns" % [int(round(damage)), int(SPIRIT_REFUND)], "cultivation")