# NpcMemorySystem - people remember what you do.
#
# Listens to the world's damage and death events and teaches every NPC who
# was hurt, or who saw it, what the player did: attacking a villager makes an
# enemy of them and frightens whoever watched; killing a monster that threatened
# a settlement earns the gratitude of everyone nearby. The result lives in each
# NPC's Psyche, is saved with their life record, and changes how they treat you.
extends Node
class_name NpcMemorySystem

const WITNESS_RANGE := 14.0
const DEFENDED_RANGE := 16.0
const DEED_COOLDOWN := 1.0

func _ready() -> void:
	EventBus.entity_damaged.connect(_on_damaged)
	EventBus.entity_died.connect(_on_died)

static func _now() -> float:
	return float(Time.get_ticks_msec()) / 1000.0

static func psyche_of(node: Node) -> Psyche:
	if node == null or not is_instance_valid(node):
		return null
	var value: Variant = node.get("psyche")
	return value as Psyche if value is Psyche else null

## Moves the established affinity score without its toast and world-memory entry,
## which would fire once per hit or per witness.
func _nudge_affinity(npc: Node, amount: int) -> void:
	var rep: Node = get_tree().get_first_node_in_group("reputation")
	if rep == null or not "npc_affinity" in rep:
		return
	var key: String = str(npc.get("npc_name"))
	if key.is_empty():
		return
	rep.npc_affinity[key] = clampi(int(rep.npc_affinity.get(key, 0)) + amount, -100, 100)

func _npcs_near(point: Vector3, radius: float) -> Array:
	var found: Array = []
	for npc in get_tree().get_nodes_in_group("npc"):
		if npc is Node3D and (npc as Node3D).global_position.distance_to(point) <= radius:
			found.append(npc)
	return found

func _on_damaged(target: Node, amount: float, source: Node) -> void:
	if amount <= 0.0 or target == null or not is_instance_valid(target):
		return
	var player: Node = GameManager.player
	if player == null or source != player or not target.is_in_group("npc"):
		return
	var victim := psyche_of(target)
	if victim == null:
		return
	var now := _now()
	if now < float(target.get_meta("deed_ready_at", 0.0)):
		return
	target.set_meta("deed_ready_at", now + DEED_COOLDOWN)
	victim.remember_deed("attacked_me", -clampf(0.25 + amount / 40.0, 0.25, 0.7))
	_nudge_affinity(target, -4)
	for witness in _npcs_near((target as Node3D).global_position, WITNESS_RANGE):
		if witness == target:
			continue
		var mind := psyche_of(witness)
		if mind != null:
			mind.remember_deed("saw_violence", -0.2)
			mind.on_witness_violence()
			_nudge_affinity(witness, -1)

func _on_died(entity: Node) -> void:
	if entity == null or not is_instance_valid(entity) or not entity.is_in_group("enemy"):
		return
	var player: Node = GameManager.player
	if player == null or not player is Node3D or not entity is Node3D:
		return
	var at: Vector3 = (entity as Node3D).global_position
	if (player as Node3D).global_position.distance_to(at) > DEFENDED_RANGE:
		return
	var weight: float = 0.5 if bool(entity.get("is_boss")) else 0.25
	for npc in _npcs_near(at, DEFENDED_RANGE):
		var mind := psyche_of(npc)
		if mind != null:
			mind.remember_deed("defended_us", weight)
			_nudge_affinity(npc, 2 if weight < 0.4 else 5)
