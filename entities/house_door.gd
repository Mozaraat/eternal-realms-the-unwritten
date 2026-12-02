# A real hinged door. The leaf swings on its hinge; the collider fills the
# doorway only while the door is shut, so a house is something you open and walk
# into rather than painted-on scenery.
class_name HouseDoor
extends Node3D

var door_width: float = 1.5
var door_height: float = 2.1
var interact_range: float = 2.3
var door_label: String = "door"
var is_open: bool = false

var _pivot: Node3D
var _collider: CollisionShape3D
var _busy: bool = false

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("house_door")
	_build()

func _build() -> void:
	_pivot = Node3D.new()
	_pivot.name = "Hinge"
	add_child(_pivot)
	var leaf := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(door_width, door_height, 0.12)
	leaf.mesh = box
	leaf.material_override = BuildingKit.get_material("wood_dark")
	leaf.position = Vector3(door_width * 0.5, door_height * 0.5, 0.0)
	_pivot.add_child(leaf)
	var inset := MeshInstance3D.new()
	var inset_box := BoxMesh.new()
	inset_box.size = Vector3(door_width * 0.72, door_height * 0.78, 0.04)
	inset.mesh = inset_box
	inset.material_override = BuildingKit.get_material("wood")
	inset.position = Vector3(door_width * 0.5, door_height * 0.5, 0.08)
	_pivot.add_child(inset)
	var handle := MeshInstance3D.new()
	var handle_mesh := BoxMesh.new()
	handle_mesh.size = Vector3(0.07, 0.07, 0.16)
	handle.mesh = handle_mesh
	handle.material_override = BuildingKit.get_material("gold")
	handle.position = Vector3(door_width * 0.84, door_height * 0.47, 0.17)
	_pivot.add_child(handle)
	var body := StaticBody3D.new()
	body.name = "DoorCollision"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	_collider = CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(door_width, door_height, 0.16)
	_collider.shape = shape
	_collider.position = Vector3(door_width * 0.5, door_height * 0.5, 0.0)
	body.add_child(_collider)
	_pivot.add_child(body)

func can_interact() -> bool:
	return not _busy

func get_prompt() -> String:
	return "Close %s" % door_label if is_open else "Open %s" % door_label

func interact(_player: Node = null) -> void:
	if _busy:
		return
	if is_open and _player != null and _player is Node3D:
		var doorway: Vector3 = to_global(Vector3(door_width * 0.5, 0, 0))
		if (_player as Node3D).global_position.distance_to(doorway) < 0.9:
			EventBus.toast.emit("The doorway is occupied.", "warning")
			return
	_busy = true
	var opening := not is_open
	if opening:
		_collider.set_deferred("disabled", true)
	var target: float = -PI * 0.5 if opening else 0.0
	var tw := create_tween()
	tw.tween_property(_pivot, "rotation:y", target, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.finished.connect(func() -> void:
		is_open = opening
		_busy = false
		if not opening:
			_collider.set_deferred("disabled", false)
		EventBus.activity.emit("The %s %s" % [door_label, "swings open" if opening else "shuts"], "life"))
	if opening:
		EventBus.interaction_cleared.emit()
