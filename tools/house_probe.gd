extends Node

# Development probe for walk-in houses: a real doorway (not a painted-on door),
# a hinged leaf that blocks and then frees the gap, wall collision either side of
# it, interior light and furniture, a walkable stoop, and per-house variation.

var _checks := 0
var _failures := 0
var _house: Node3D
var _door
var _walker: Walker
var _door_x: float
var _depth: float = 5.0
const DoorScript := preload("res://entities/house_door.gd")

class Walker extends CharacterBody3D:
	var moving := false
	func _physics_process(delta: float) -> void:
		if not moving:
			return
		velocity.x = 0.0
		velocity.z = -2.6
		velocity.y -= 20.0 * delta
		move_and_slide()

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_run()

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_HOUSE %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _physics_frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame

func _ray(from: Vector3, to: Vector3) -> Dictionary:
	var space: PhysicsDirectSpaceState3D = get_viewport().world_3d.direct_space_state
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = false
	q.collision_mask = Constants.LAYER_WORLD
	return space.intersect_ray(q)

func _run() -> void:
	_build_ground()
	_house = BuildingKit.make_house(6.4, 5.0, 2.8, "plaster_cream", "roof_clay", Color(1, 1, 1), 7)
	add_child(_house)
	_door = null
	for c in _house.get_children():
		if c.get_script() == DoorScript:
			_door = c
	_check(_door != null, "house has a hinged door")
	if _door == null:
		_finish()
		return
	_door_x = _door.position.x + _door.door_width * 0.5

	_walker = Walker.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.35
	cap.height = 1.7
	var col := CollisionShape3D.new()
	col.shape = cap
	_walker.add_child(col)
	_walker.collision_layer = Constants.LAYER_PLAYER
	_walker.collision_mask = Constants.LAYER_WORLD
	add_child(_walker)
	_walker.global_position = Vector3(_door_x, 1.0, _depth * 0.5 + 2.0)
	await _physics_frames(10)

	var body: StaticBody3D = _house.get_node_or_null("Body")
	_check(body != null, "house compound body exists")
	var shape_count := 0
	var mesh_node: MeshInstance3D = null
	if body:
		for c in body.get_children():
			if c is CollisionShape3D:
				shape_count += 1
			elif c is MeshInstance3D:
				mesh_node = c
	_check(shape_count >= 10, "walls, floor, furniture and roof have colliders", "%d shapes" % shape_count)
	if mesh_node:
		var aabb: AABB = mesh_node.get_aabb()
		_check(aabb.size.y > 3.6, "roof rises above the walls", "%.2fm tall" % aabb.size.y)
		_check(aabb.size.x > 6.4, "roof overhangs the walls", "%.2fm wide" % aabb.size.x)

	var lights := 0
	for n in _house.find_children("*", "OmniLight3D", true, false):
		if (n as OmniLight3D).light_energy > 0.2:
			lights += 1
	_check(lights >= 1, "interior is lit", "%d lamps on" % lights)

	_check(_door.get_prompt() == "Open door", "prompt offers the door", _door.get_prompt())
	_check(is_equal_approx(_door.door_width, 1.5), "doorway is 1.5m wide", "%.2fm" % _door.door_width)
	_check(_door.door_height >= 2.0, "doorway clears the player", "%.2fm" % _door.door_height)

	# Closed door: the leaf blocks the doorway; the wall blocks either side.
	var eye := 1.2
	var hit := _ray(Vector3(_door_x, eye, 7.0), Vector3(_door_x, eye, -4.0))
	_check(not hit.is_empty() and hit.position.z > 2.0, "closed door blocks the entry", "hit z=%.2f" % (hit.get("position", Vector3.ZERO).z))
	var wall_hit := _ray(Vector3(_door_x - 2.1, eye, 7.0), Vector3(_door_x - 2.1, eye, -4.0))
	_check(not wall_hit.is_empty() and wall_hit.position.z > 2.2 and wall_hit.position.z < 3.0, "front wall blocks beside the door", "hit z=%.2f" % (wall_hit.get("position", Vector3.ZERO).z))

	# A closed door stops a body walking in.
	_walker.global_position = Vector3(_door_x, 1.0, _depth * 0.5 + 2.0)
	_walker.velocity = Vector3.ZERO
	_walker.moving = true
	await get_tree().create_timer(2.2).timeout
	_walker.moving = false
	_check(_walker.global_position.z > 2.2, "closed house is not walk-through", "stopped at z=%.2f" % _walker.global_position.z)

	# Open it and check the gap is genuinely free.
	_door.interact(null)
	await get_tree().create_timer(0.7).timeout
	_check(_door.is_open, "door swings open")
	_check(_door.get_prompt() == "Close door", "prompt flips to close", _door.get_prompt())
	var open_hit := _ray(Vector3(_door_x, eye, 7.0), Vector3(_door_x, eye, -4.0))
	_check(not open_hit.is_empty() and open_hit.position.z < -1.5, "open doorway leads to the back wall", "hit z=%.2f" % (open_hit.get("position", Vector3.ZERO).z))
	var interior_hit := _ray(Vector3(_door_x, eye, 1.5), Vector3(_door_x, eye, -1.5))
	_check(interior_hit.is_empty() or interior_hit.position.z < -0.8, "interior floor is open once inside", "hit z=%.2f" % (interior_hit.get("position", Vector3.ZERO).z))

	# Walk a capsule through the open doorway onto the floor.
	_walker.global_position = Vector3(_door_x, 1.0, _depth * 0.5 + 2.0)
	_walker.velocity = Vector3.ZERO
	_walker.moving = true
	await get_tree().create_timer(2.4).timeout
	_walker.moving = false
	var wp := _walker.global_position
	_check(wp.z < 1.2, "player walks through the open door", "reached z=%.2f" % wp.z)
	_check(wp.y > 0.9, "player stands on the raised interior floor", "y=%.2f" % wp.y)
	_check(_walker.is_on_floor(), "walker is grounded inside")

	# Close it behind a player who has stepped away again.
	_walker.global_position = Vector3(_door_x, 1.0, _depth * 0.5 + 3.0)
	await _physics_frames(2)
	_door.interact(null)
	await get_tree().create_timer(0.7).timeout
	_check(not _door.is_open, "door closes again")
	var reclosed := _ray(Vector3(_door_x, eye, 7.0), Vector3(_door_x, eye, -4.0))
	_check(not reclosed.is_empty() and reclosed.position.z > 2.0, "closed door reliably blocks again", "hit z=%.2f" % (reclosed.get("position", Vector3.ZERO).z))

	# Variation: same dimensions, different seed → different house. Same seed →
	# identical door placement, so the world stays deterministic.
	var other: Node3D = BuildingKit.make_house(6.4, 5.0, 2.8, "plaster_cream", "roof_clay", Color(1, 1, 1), 8)
	other.position.x = 24.0
	add_child(other)
	var twin: Node3D = BuildingKit.make_house(6.4, 5.0, 2.8, "plaster_cream", "roof_clay", Color(1, 1, 1), 7)
	twin.position.x = 48.0
	add_child(twin)
	var other_door: Node3D = null
	var twin_door: Node3D = null
	for c in other.get_children():
		if c.get_script() == DoorScript:
			other_door = c
	for c in twin.get_children():
		if c.get_script() == DoorScript:
			twin_door = c
	if other_door and twin_door:
		var dx := absf(other_door.position.x - _door.position.x)
		_check(dx > 0.001, "different seed builds a different house", "door offset %.3fm" % dx)
		_check(is_equal_approx(twin_door.position.x, _door.position.x), "same seed reproduces the same house")
		var dy := absf(_mesh_aabb(other).size.y - _mesh_aabb(_house).size.y)
		_check(dy > 0.004, "seed also varies the roof pitch", "height differs %.3fm" % dy)
	else:
		_check(false, "variant houses both have doors")

	_finish()

func _mesh_aabb(h: Node3D) -> AABB:
	var body: Node3D = h.get_node_or_null("Body")
	if body:
		for c in body.get_children():
			if c is MeshInstance3D:
				return (c as MeshInstance3D).get_aabb()
	return AABB()

func _build_ground() -> void:
	var ground := StaticBody3D.new()
	ground.name = "ProbeGround"
	ground.collision_layer = Constants.LAYER_WORLD
	ground.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(80, 1, 80)
	col.shape = box
	col.position = Vector3(20, -0.5, 0)
	ground.add_child(col)
	add_child(ground)

func _finish() -> void:
	print("PROBE_HOUSE SUMMARY %d/%d pass" % [_checks - _failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)
