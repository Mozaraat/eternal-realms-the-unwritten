extends CanvasLayer
## SAO-style teleport gate. A cleared floor becomes a real choice: return to
## Elyndor, stay and rest inside the safe ring, or keep descending.

var dungeon = null
var _closed := false

func _ready() -> void:
	layer = 9
	_build()
	if not UIStack.push("dungeon_teleport", _close):
		queue_free()

func _build() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.015, 0.03, 0.045, 0.62)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(shade)
	var panel := UIKit.panel()
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.offset_left = -300
	panel.offset_right = 300
	panel.offset_top = -235
	panel.offset_bottom = 235
	root.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var floor_no: int = int(dungeon.get("current_floor")) + 1
	var total: int = int(dungeon.FLOORS)
	var palette: Dictionary = dungeon._floor_palette(floor_no - 1)
	column.add_child(UIKit.label("TELEPORT GATE  ·  FLOOR %03d" % floor_no, 21, UIKit.GOLD, false, true))
	column.add_child(UIKit.label("%s  ·  %s" % [str(palette.get("name", "")), str(palette.get("civilization", ""))], 14, UIKit.DIM, false, true))
	column.add_child(UIKit.label("A warded landing of the lost civilizations. Inside the pale ring nothing can wound you, and resting restores health and guard.", 14, UIKit.DIM, false, true))
	var cleared: bool = bool(dungeon.is_boss_defeated())
	column.add_child(UIKit.label("Guardian defeated — the gate accepts travel." if cleared else "The guardian still anchors the gate. Descend no further.", 15, UIKit.GOOD if cleared else UIKit.BAD, false, true))
	var deepest: int = int(dungeon.deepest_cleared)
	var record := "Deepest cleared: none"
	if deepest > 0:
		record = "Deepest cleared: Floor %d" % deepest
	column.add_child(UIKit.label(record, 13, UIKit.DIM, false, true))
	var final_floor: bool = floor_no >= total
	if not final_floor:
		var descend := UIKit.button("Descend to Floor %03d" % (floor_no + 1), 17, UIKit.TEAL)
		descend.name = "DescendButton"
		descend.disabled = not cleared
		descend.pressed.connect(_descend)
		column.add_child(descend)
	var leave := UIKit.button("Return to Elyndor" if not final_floor else "Leave the Depths — all floors cleared", 17)
	leave.name = "LeaveButton"
	leave.disabled = not cleared
	leave.pressed.connect(_leave)
	column.add_child(leave)
	var stay := UIKit.button("Stay on this floor", 16)
	stay.name = "StayButton"
	stay.pressed.connect(_close)
	column.add_child(stay)
	column.add_child(UIKit.label("Esc — stay on this floor", 13, UIKit.DIM))

func _descend() -> void:
	var target = dungeon
	_close()
	if target != null and is_instance_valid(target):
		target.try_advance_or_exit()

func _leave() -> void:
	var target = dungeon
	if target != null and is_instance_valid(target):
		var final_floor: bool = int(target.get("current_floor")) >= int(target.FLOORS) - 1
		_close()
		target.exit_dungeon(final_floor)
		return
	_close()

func _close() -> void:
	if _closed:
		return
	_closed = true
	UIStack.pop("dungeon_teleport")
	queue_free()
