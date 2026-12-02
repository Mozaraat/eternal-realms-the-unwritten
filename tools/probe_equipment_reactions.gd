extends Node

# Development probe: townsfolk and gate guards notice a drawn blade, worn mail
# and a champion's weapon, and offer a way to sheathe before entering.

var _t := 0.0
var _wait := 0.0
var _step := 0
var _fails: Array = []
var _player: Node3D = null
var _guard: NPC = null
var _villager: NPC = null

func _check(label: String, ok: bool) -> void:
	print("GEAR_CHECK %s: %s" % [label, "PASS" if ok else "FAIL"])
	if not ok:
		_fails.append(label)

func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	_wait = 5.0

func _equip(item_id: String) -> bool:
	if PlayerData.add_item(item_id, 1) > 0:
		return false
	for i in range(PlayerData.slots.size()):
		if str(PlayerData.slots[i].get("id", "")) == item_id:
			PlayerData.equip_from_slot(i)
			return true
	return false

func _has_line(lines: PackedStringArray, needle: String) -> bool:
	for line in lines:
		if line.to_lower().contains(needle):
			return true
	return false

func _find_gate_guard() -> NPC:
	for n in get_tree().get_nodes_in_group("npc"):
		var npc := n as NPC
		if npc == null or npc.asleep:
			continue
		if npc.npc_name in ["Harlan the Gatewarden", "Wystan of the Watch", "Merra the Gatewatch"]:
			return npc
	return null

func _find_townsfolk() -> NPC:
	for n in get_tree().get_nodes_in_group("npc"):
		var npc := n as NPC
		if npc == null or npc.asleep or npc.combat_profession:
			continue
		if npc.role in ["villager", "farmer", "merchant", "fisher", "smith", "herbalist", "healer"]:
			return npc
	return null

func _choices_for(npc: NPC) -> Array:
	var choices: Array = []
	npc.call("_add_role_choices", choices)
	return choices

func _has_choice(choices: Array, wanted: String) -> bool:
	for c in choices:
		if str(c.get("id", "")) == wanted:
			return true
	return false

func _process(delta: float) -> void:
	_t += delta
	if _t < _wait:
		return
	match _step:
		0:
			_player = get_tree().get_first_node_in_group("player") as Node3D
			_guard = _find_gate_guard()
			_villager = _find_townsfolk()
			_check("player found", _player != null)
			_check("gate guard found", _guard != null)
			_check("townsfolk found", _villager != null)
			if _player == null or _guard == null or _villager == null:
				print("GEAR_RESULT failures=%d" % _fails.size())
				get_tree().quit()
				return
			_check("weapon starts relaxed", not bool(_player.call("is_weapon_drawn")))
			_player.call("_try_attack")
			_check("attacking leaves the weapon drawn", bool(_player.call("is_weapon_drawn")))
			var guard_lines: PackedStringArray = _guard.equipment_reactions(_player)
			var villager_lines: PackedStringArray = _villager.equipment_reactions(_player)
			print("GEAR_GUARD_LINES %s" % str(guard_lines))
			print("GEAR_VILLAGER_LINES %s" % str(villager_lines))
			_check("guard warns about drawn steel", _has_line(guard_lines, "sheathed"))
			_check("townsfolk ask for the blade to be put away", _has_line(villager_lines, "put that away"))
			_check("guard offers a sheathe choice", _has_choice(_choices_for(_guard), "sheathe_weapon"))
			_step = 1
			_wait = _t + 0.6
		1:
			_check("iron plate can be worn", _equip("iron_chestplate"))
			_check("armour value reflects the plate", PlayerData.armor_value() >= 4.0)
			var guarded: PackedStringArray = _guard.equipment_reactions(_player)
			print("GEAR_ARMOR_LINES %s" % str(guarded))
			_check("guard reads the mail", _has_line(guarded, "mail"))
			_check("champion weapon can be equipped", _equip("deepforged_cleaver"))
			_player.call("sheathe_weapon")
			_check("sheathe clears the combat stance", not bool(_player.call("is_weapon_drawn")))
			var calm: PackedStringArray = _guard.equipment_reactions(_player)
			print("GEAR_CALM_LINES %s" % str(calm))
			_check("guard notices the champion's blade", _has_line(calm, "farmer's blade"))
			_check("no sheathe option once calm", not _has_choice(_choices_for(_guard), "sheathe_weapon"))
			# Walk up to the guard and let the street react on its own.
			_player.set_physics_process(false)
			var inward := Vector3(TerrainNoise.VILLAGE_CENTER.x, _guard.global_position.y, TerrainNoise.VILLAGE_CENTER.y) - _guard.global_position
			inward.y = 0.0
			var spot := _guard.global_position - inward.normalized() * 2.4
			_player.global_position = Vector3(spot.x, _guard.global_position.y + 0.25, spot.z)
			_player.set("_weapon_ready_t", 6.0)
			_wait = _t + 0.8
			_step = 2
		2:
			var bubble := _guard.get("_bubble") as Label3D
			var bark: String = bubble.text.to_lower() if bubble != null else ""
			print("GEAR_BARK visible=%s text=%s" % [bubble != null and bubble.visible, bark])
			_check("guard barks at the drawn weapon unprompted", bubble != null and bubble.visible and ("steel" in bark or "sheath" in bark))
			print("GEAR_RESULT failures=%d" % _fails.size())
			get_tree().quit()
