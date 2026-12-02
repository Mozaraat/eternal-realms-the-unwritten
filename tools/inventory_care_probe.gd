extends Node

# Development probe: appraising and repairing items from the inventory, both
# through the systems directly and through the Inventory tab's buttons.

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D
var _sword_slot := -1

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_CARE %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_run_system_checks()
	elif _stage == 1 and _t >= 4.6:
		_stage = 2
		_run_ui_checks()
		_finish()

func _run_system_checks() -> void:
	var player: Player = GameManager.player
	if player == null:
		_check(false, "player present")
		return
	PlayerData.add_gold(600)
	PlayerData.add_item("iron_sword", 1, 2, 20.0)
	for i in range(PlayerData.slots.size()):
		var it: Dictionary = PlayerData.item_at(i)
		if not it.is_empty() and str(it.get("id", "")) == "iron_sword" and float(it.get("dur", 0.0)) <= 20.0:
			_sword_slot = i
			break
	_check(_sword_slot >= 0, "damaged iron sword placed in the pack", "slot=%d" % _sword_slot)
	if _sword_slot < 0:
		return
	var sword: Dictionary = PlayerData.item_at(_sword_slot)
	var before_skill: float = player.skills.get_value("appraisal")
	var report: Dictionary = AppraisalSystem.appraise_item(sword)
	var details: Array = report.get("details", [])
	_check(bool(report.get("ok", false)), "appraisal succeeds on a carried item")
	_check(bool(sword.get("appraised", false)), "appraisal is remembered on the item")
	_check(not details.is_empty(), "appraisal returns readable findings", "lines=%d" % details.size())
	_check(float(report.get("quality", 0.0)) >= 0.25, "appraisal reports a confidence", "%.2f" % float(report.get("quality", 0.0)))
	_check(player.skills.get_value("appraisal") > before_skill, "appraising a first item trains Appraisal", "%.2f -> %.2f" % [before_skill, player.skills.get_value("appraisal")])
	var remembered: Variant = sword.get("appraisal_details", [])
	_check(remembered is Array and not (remembered as Array).is_empty(), "findings are stored on the item instance")
	var repeat: Dictionary = AppraisalSystem.appraise_item(sword)
	_check(bool(repeat.get("ok", false)) and (repeat.get("details", []) as Array).size() == details.size(), "a repeat appraisal returns the same notes")

	var gear_upgrade: Node = get_tree().get_first_node_in_group("gear_upgrade")
	_check(gear_upgrade != null, "gear upgrade service is present")
	if gear_upgrade != null:
		var cost: int = int(gear_upgrade.call("repair_cost", sword))
		var max_dur: float = ItemDB.max_durability(sword)
		_check(cost > 0, "a damaged blade has a repair price", "%dg" % cost)
		var gold_before: int = PlayerData.gold
		var repaired: bool = bool(gear_upgrade.call("repair_item", _sword_slot))
		_check(repaired and float(sword.get("dur", 0.0)) >= max_dur, "backpack repair restores full durability", "%.0f/%.0f" % [float(sword.get("dur", 0.0)), max_dur])
		_check(PlayerData.gold == gold_before - cost, "repair spends exactly the quoted gold", "%d -> %d" % [gold_before, PlayerData.gold])
		_check(int(gear_upgrade.call("repair_cost", sword)) == 0, "a sound blade has no repair price")
		_check(not bool(gear_upgrade.call("repair_item", _sword_slot)), "repairing a sound blade is refused")

		PlayerData.equipment["weapon"] = ItemDB.make("iron_sword", 1, 1, 12.0)
		var equipped_cost: int = int(gear_upgrade.call("repair_cost", PlayerData.equipment["weapon"]))
		_check(equipped_cost > 0, "equipped blade can also be priced for repair", "%dg" % equipped_cost)
		var equipped_ok: bool = bool(gear_upgrade.call("repair_slot", "weapon"))
		_check(equipped_ok and float(PlayerData.equipment["weapon"].get("dur", 0.0)) >= ItemDB.max_durability(PlayerData.equipment["weapon"]), "equipped repair restores durability")

func _run_ui_checks() -> void:
	var menu: GameMenu = get_tree().get_first_node_in_group("game_menu") as GameMenu
	_check(menu != null, "game menu present")
	if menu == null or _sword_slot < 0:
		return
	var sword: Dictionary = PlayerData.item_at(_sword_slot)
	sword["dur"] = 25.0
	sword.erase("appraised")
	sword.erase("appraisal_details")
	sword.erase("appraisal_quality")
	menu.set("_sel_slot", _sword_slot)
	menu.set("_sel_equip", "")
	menu.open_tab(GameMenu.Tab.INVENTORY)
	var blob: String = _control_blob(menu)
	_check(blob.contains("Appraise"), "inventory detail offers Appraise")
	_check(blob.contains("Repair ·"), "damaged gear offers Repair with its price")
	var appraise_button: Button = _find_button(menu, "Appraise")
	_check(appraise_button != null, "Appraise button exists")
	if appraise_button != null:
		appraise_button.pressed.emit()
	menu.open_tab(GameMenu.Tab.INVENTORY)
	var after_appraise: String = _control_blob(menu)
	_check(bool(sword.get("appraised", false)), "pressing Appraise identifies the selected item")
	_check(after_appraise.contains("APPRAISAL"), "the inventory panel shows the appraisal findings")
	var repair_button: Button = _find_button(menu, "Repair ·")
	_check(repair_button != null, "Repair button exists")
	if repair_button != null:
		var gold_before: int = PlayerData.gold
		repair_button.pressed.emit()
		_check(float(sword.get("dur", 0.0)) >= ItemDB.max_durability(sword), "pressing Repair restores the backpack item")
		_check(PlayerData.gold < gold_before, "pressing Repair deducts gold")
	menu.open_tab(GameMenu.Tab.INVENTORY)
	var after_repair: String = _control_blob(menu)
	_check(not after_repair.contains("Repair ·"), "repaired gear no longer offers a repair")

func _find_button(node: Node, text_fragment: String) -> Button:
	if node is Button and (node as Button).text.contains(text_fragment):
		return node as Button
	for child in node.get_children():
		var found: Button = _find_button(child, text_fragment)
		if found != null:
			return found
	return null

func _control_blob(node: Node) -> String:
	var out := ""
	if node is Label or node is Button or node is RichTextLabel:
		out += str(node.get("text")) + "\n"
	for child in node.get_children():
		out += _control_blob(child)
	return out

func _finish() -> void:
	print("PROBE_CARE RESULT checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
