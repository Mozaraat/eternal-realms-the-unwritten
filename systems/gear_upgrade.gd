# Repair + upgrade gear using materials (uses existing equipment slots)
extends Node
class_name GearUpgrade

func _ready() -> void:
	add_to_group("gear_upgrade")

## Gold needed to restore a damaged weapon or armour piece. Zero means the item
## cannot be repaired (not gear, or already sound).
func repair_cost(inst: Dictionary) -> int:
	if inst.is_empty() or not ItemDB.is_gear(str(inst.get("id", ""))):
		return 0
	var max_dur: float = ItemDB.max_durability(inst)
	if max_dur <= 0.0:
		return 0
	var cur: float = float(inst.get("dur", max_dur))
	if cur >= max_dur * 0.99:
		return 0
	return maxi(int((max_dur - cur) * 0.4), 5)

## Repair a piece carried in the backpack, without needing to equip it first.
func repair_item(slot_index: int) -> bool:
	var it: Dictionary = PlayerData.item_at(slot_index)
	if it.is_empty():
		EventBus.toast.emit("Nothing selected to repair", "info")
		return false
	if not ItemDB.is_gear(str(it.get("id", ""))):
		EventBus.toast.emit("Only weapons and armour can be repaired", "info")
		return false
	var cost: int = repair_cost(it)
	if cost <= 0:
		EventBus.toast.emit("Already in good condition", "info")
		return false
	if not PlayerData.spend_gold(cost):
		EventBus.toast.emit("Need %d gold to repair" % cost, "warning")
		return false
	it["dur"] = ItemDB.max_durability(it)
	PlayerData.inventory_changed.emit()
	EventBus.toast.emit("Repaired %s (%dg)" % [ItemDB.display_name(it), cost], "info")
	return true

## Repair equipped weapon/armor for gold
func repair_slot(slot: String) -> bool:
	var it: Dictionary = PlayerData.equipment.get(slot, {})
	if it.is_empty():
		EventBus.toast.emit("Nothing equipped in %s" % slot, "warning")
		return false
	var cost: int = repair_cost(it)
	if cost <= 0:
		EventBus.toast.emit("Already in good condition", "info")
		return false
	if not PlayerData.spend_gold(cost):
		EventBus.toast.emit("Need %d gold to repair" % cost, "warning")
		return false
	it["dur"] = ItemDB.max_durability(it)
	PlayerData.equipment[slot] = it
	PlayerData.equipment_changed.emit()
	EventBus.toast.emit("Repaired %s (%dg)" % [str(ItemDB.def(str(it["id"])).get("name", it["id"])), cost], "info")
	return true

## Repair every worn armour piece for gold. Returns true if anything was mended.
func repair_all_armor() -> bool:
	var repaired: int = 0
	var spent: int = 0
	for slot in ItemDB.ARMOR_SLOTS:
		var it: Dictionary = PlayerData.equipment.get(slot, {})
		if it.is_empty():
			continue
		var cost: int = repair_cost(it)
		if cost <= 0:
			continue
		if not PlayerData.spend_gold(cost):
			break
		it["dur"] = ItemDB.max_durability(it)
		PlayerData.equipment[slot] = it
		repaired += 1
		spent += cost
	if repaired > 0:
		PlayerData.equipment_changed.emit()
		EventBus.toast.emit("Repaired %d armour pieces (%dg)" % [repaired, spent], "info")
	else:
		EventBus.toast.emit("Your armour is already in good condition", "info")
	return repaired > 0

## Upgrade grade by 1 using rare mats
func upgrade_slot(slot: String) -> bool:
	var it: Dictionary = PlayerData.equipment.get(slot, {})
	if it.is_empty():
		EventBus.toast.emit("Nothing equipped", "warning")
		return false
	var g: int = int(it.get("grade", 0))
	if g >= 5:
		EventBus.toast.emit("Already maximum grade", "warning")
		return false
	var need_id := "mana_crystal" if g >= 3 else "iron_ingot"
	var need_n: int = 1 + g
	if PlayerData.count_item(need_id) < need_n:
		EventBus.toast.emit("Need %d %s" % [need_n, need_id], "warning")
		return false
	if not PlayerData.spend_gold(30 + g * 25):
		EventBus.toast.emit("Not enough gold", "warning")
		return false
	PlayerData.remove_item(need_id, need_n)
	it["grade"] = g + 1
	PlayerData.equipment[slot] = it
	PlayerData.equipment_changed.emit()
	EventBus.toast.emit("Upgraded to %s!" % str(ItemDB.grade_info(g + 1).get("name", "higher")), "levelup")
	var skills: Variant = GameManager.player.get("skills") if GameManager.player else null
	if skills != null and skills.has_method("train"):
		skills.call("train", "smithing", 0.45)
	return true
