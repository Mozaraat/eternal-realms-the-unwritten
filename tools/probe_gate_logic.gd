extends Node

# Development probe: exercises the village gate controller (manual use + schedule).

var _t := 0.0
var _wait := 0.0
var _step := 0
var _gate: Node = null
var _day: Node = null
var _fails: Array = []

func _check(label: String, ok: bool) -> void:
	print("GATE_CHECK %s: %s" % [label, "PASS" if ok else "FAIL"])
	if not ok:
		_fails.append(label)

func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	_wait = 4.0

func _process(delta: float) -> void:
	_t += delta
	if _step >= 0 and _t < _wait:
		return
	match _step:
		0:
			_gate = get_tree().get_root().find_child("Gate_South_Gate", true, false)
			_day = get_tree().get_first_node_in_group("day_night")
			_check("gate found", _gate != null)
			_check("day cycle found", _day != null)
			if _gate == null or _day == null:
				get_tree().quit()
				return
			_step = 1
			_wait = _t + 1.6
		1:
			_check("schedule open by day", bool(_gate.is_open))
			_check("interactable", (_gate as Node).is_in_group("interactable") and _gate.can_interact())
			print("GATE_PROMPT before: %s" % _gate.get_prompt())
			_gate.interact(null)
			_check("prompt flips to open", _gate.get_prompt().begins_with("Open the"))
			_step = 2
			_wait = _t + 1.8
		2:
			_check("manual close shut the leaves", not bool(_gate.is_open))
			_gate.interact(null)
			_step = 3
			_wait = _t + 1.8
		3:
			_check("manual open restored daylight state", bool(_gate.is_open))
			_gate._manual_hold = 0.0
			_day.time_of_day = 0.02
			_step = 4
			_wait = _t + 2.4
		4:
			_check("schedule barred the gate at night", not bool(_gate.is_open))
			_day.time_of_day = 0.4
			_step = 5
			_wait = _t + 2.4
		5:
			_check("schedule reopened the gate in the morning", bool(_gate.is_open))
			print("GATE_RESULT failures=%d" % _fails.size())
			get_tree().quit()
