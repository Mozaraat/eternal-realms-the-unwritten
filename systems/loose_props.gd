# LooseProps - turns built village stock into real rigid bodies so barrels,
# crates and bales can be shoved, tipped and rolled instead of behaving like
# painted-on scenery. Mass and friction do the storytelling: a shoulder stops a
# hay bale, a walk barely nudges a full barrel.
extends RefCounted

const PUSH_GROUP := "loose_prop"

static func make_rigid(prop: Node3D, mass: float, shape: Shape3D, shape_pos: Vector3, shape_rot: Vector3 = Vector3.ZERO) -> RigidBody3D:
	var parent: Node = prop.get_parent()
	if parent == null:
		return null
	var body := RigidBody3D.new()
	body.name = str(prop.name) + "Loose"
	body.mass = mass
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = Constants.LAYER_WORLD | Constants.LAYER_PLAYER | Constants.LAYER_NPC | Constants.LAYER_CREATURE
	body.continuous_cd = true
	body.linear_damp = 0.6
	body.angular_damp = 1.0
	var mat := PhysicsMaterial.new()
	mat.friction = 0.65
	mat.bounce = 0.05
	body.physics_material_override = mat
	body.transform = prop.transform
	body.add_to_group(PUSH_GROUP)
	var visuals: Array[Node] = []
	for child in prop.get_children():
		if child is StaticBody3D:
			continue
		visuals.append(child)
	for v in visuals:
		prop.remove_child(v)
		body.add_child(v)
	parent.remove_child(prop)
	prop.queue_free()
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = shape_pos
	cs.rotation = shape_rot
	body.add_child(cs)
	parent.add_child(body)
	attach_settle(body)
	return body

## Props sit on streamed chunks. Freeze them until that ground (and its
## collision) exists, and lift any body that lost its footing while its chunk
## was unloaded, so leaving and returning to a village never drops the stock.
static func attach_settle(body: RigidBody3D) -> void:
	body.freeze = true
	var settle := Timer.new()
	settle.wait_time = 0.5
	settle.autostart = true
	body.add_child(settle)
	settle.timeout.connect(func() -> void:
		var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
		if cm == null:
			return
		var pos: Vector3 = body.global_position
		var ground_y: float = cm.get_height(pos.x, pos.z)
		if pos.y < ground_y - 3.0:
			body.global_position = Vector3(pos.x, ground_y + 0.6, pos.z)
			body.linear_velocity = Vector3.ZERO
			body.angular_velocity = Vector3.ZERO
		if not cm.is_ground_ready(pos):
			body.freeze = true
			return
		if body.freeze and body.global_position.y >= ground_y - 1.0:
			body.freeze = false
	)
