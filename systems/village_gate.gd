# VillageGate - a working gate in a settlement wall.
# Doors swing open through the day for traffic, are barred at night, and the
# player can ask the watch to open or close a gate at any hour. The gate owns its
# leaves so interactions keep working even when the wall mesh is rebuilt.
class_name VillageGate
extends Node3D

@export var gate_name: String = "South Gate"
@export var settlement: String = "Elyndor"
@export var auto_schedule: bool = true
@export var open_hour: float = 5.5
@export var close_hour: float = 21.5

var interact_range: float = 5.2
var is_open: bool = false

var _leaf_a: AnimatableBody3D
var _leaf_b: AnimatableBody3D
var _closed_a: float = 0.0
var _closed_b: float = 0.0
var _open_a: float = 0.0
var _open_b: float = 0.0
var _manual_hold: float = 0.0
var _schedule_poll: float = 0.0
var _day: Node = null
var _busy: bool = false
var _ready_to_animate: bool = false

func _ready() -> void:
	add_to_group("interactable")
	_day = get_tree().get_first_node_in_group("day_night")
	set_process(true)

# Called once the builder has added both leaves. Open by the schedule on the
# first frame so a daytime arrival never finds the town sealed.
func register_doors(a: AnimatableBody3D, b: AnimatableBody3D, open_a: float, open_b: float) -> void:
	_leaf_a = a
	_leaf_b = b
	_closed_a = a.rotation.y
	_closed_b = b.rotation.y
	_open_a = open_a
	_open_b = open_b
	is_open = false
	_ready_to_animate = true
	var hour: float = _hour()
	var should_open: bool = hour >= open_hour and hour < close_hour
	_apply_pose(should_open, false)
	is_open = should_open

func register_postern(leaf: AnimatableBody3D, open_yaw: float) -> void:
	_leaf_a = leaf
	_closed_a = leaf.rotation.y
	_open_a = open_yaw
	is_open = false
	_ready_to_animate = true
	var hour: float = _hour()
	var should_open: bool = hour >= open_hour and hour < close_hour
	_apply_pose(should_open, false)
	is_open = should_open

func _hour() -> float:
	if _day == null or not is_instance_valid(_day):
		_day = get_tree().get_first_node_in_group("day_night")
	if _day != null and _day.get("time_of_day") != null:
		return fmod(float(_day.get("time_of_day")) * 24.0 + 24.0, 24.0)
	return 9.0

func _process(delta: float) -> void:
	if not _ready_to_animate:
		return
	if _manual_hold > 0.0:
		_manual_hold -= delta
		if _manual_hold <= 0.0:
			_schedule_poll = 0.0
		return
	if not auto_schedule:
		return
	_schedule_poll -= delta
	if _schedule_poll > 0.0:
		return
	_schedule_poll = 0.6
	var hour: float = _hour()
	var should_open: bool = hour >= open_hour and hour < close_hour
	if should_open != is_open and not _busy:
		_apply_pose(should_open, true)

func can_interact() -> bool:
	return _ready_to_animate

func get_prompt() -> String:
	return ("Open the %s" if not is_open else "Close the %s") % gate_name

func interact(player: Node3D) -> void:
	if not _ready_to_animate or _busy:
		return
	var opening: bool = not is_open
	_manual_hold = 70.0
	_schedule_poll = 0.0
	_apply_pose(opening, false)
	EventBus.toast.emit("%s %s." % [gate_name, "swings open" if opening else "bars shut"], "info")

## Sets the visible pose. announce=true is reserved for the automatic day/night
## routine, which reads as the town's own watch working the gate.
func _apply_pose(open: bool, announce: bool) -> void:
	is_open = open
	_busy = true
	var target_a: float = _open_a if open else _closed_a
	if _leaf_a != null and is_instance_valid(_leaf_a):
		var tw := create_tween()
		tw.tween_property(_leaf_a, "rotation:y", target_a, 1.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if _leaf_b != null and is_instance_valid(_leaf_b):
		var target_b: float = _open_b if open else _closed_b
		var tw2 := create_tween()
		tw2.tween_property(_leaf_b, "rotation:y", target_b, 1.35).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if announce:
		EventBus.activity.emit("%s %s." % [gate_name, "opens for the day" if open else "is barred for the night"], "world")
	var timer := get_tree().create_timer(1.45)
	timer.timeout.connect(func() -> void: _busy = false)
