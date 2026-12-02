extends RigidBody3D
class_name DestructibleProp

const MATERIALS: Dictionary = {
	"wood": {"density": 650.0, "strength_pa": 42000000.0, "toughness": 650.0, "minimum_energy": 150.0, "friction": 0.72, "restitution": 0.08},
	"stone": {"density": 2600.0, "strength_pa": 90000000.0, "toughness": 1800.0, "minimum_energy": 600.0, "friction": 0.82, "restitution": 0.05},
	"crystal": {"density": 2200.0, "strength_pa": 55000000.0, "toughness": 2200.0, "minimum_energy": 120.0, "friction": 0.58, "restitution": 0.12},
	"glass": {"density": 2500.0, "strength_pa": 50000000.0, "toughness": 900.0, "minimum_energy": 20.0, "friction": 0.42, "restitution": 0.18},
	"masonry": {"density": 2100.0, "strength_pa": 120000000.0, "toughness": 750.0, "minimum_energy": 1800.0, "friction": 0.86, "restitution": 0.03},
	"clay": {"density": 1700.0, "strength_pa": 18000000.0, "toughness": 450.0, "minimum_energy": 60.0, "friction": 0.76, "restitution": 0.06},
	"metal": {"density": 7800.0, "strength_pa": 250000000.0, "toughness": 12000.0, "minimum_energy": 3000.0, "friction": 0.48, "restitution": 0.12},
}

var stable_id: String = ""
var display_name: String = "Breakable Prop"
var material_id: String = "wood"
var prop_size: Vector3 = Vector3.ONE
var prop_color: Color = Color(0.45, 0.32, 0.18)
var shape_kind: String = "box"
var fill_fraction: float = 1.0
var mass_override: float = 0.0
var drop_item: String = ""
var drop_quantity: int = 0
var _contact_cooldown: Dictionary = {}
var _registered: bool = false

func configure(config: Dictionary) -> void:
	stable_id = str(config.get("id", ""))
	display_name = str(config.get("name", display_name))
	material_id = str(config.get("material", material_id))
	var size_value: Variant = config.get("size", prop_size)
	if size_value is Vector3:
		prop_size = size_value
	prop_color = config.get("color", prop_color)
	shape_kind = str(config.get("shape", shape_kind))
	fill_fraction = clampf(float(config.get("fill_fraction", fill_fraction)), 0.01, 1.0)
	mass_override = maxf(0.0, float(config.get("mass", mass_override)))
	drop_item = str(config.get("drop", ""))
	drop_quantity = maxi(0, int(config.get("quantity", 0)))

func _ready() -> void:
	add_to_group("destructible_prop")
	collision_layer = Constants.LAYER_WORLD
	collision_mask = Constants.LAYER_WORLD | Constants.LAYER_PLAYER | Constants.LAYER_NPC | Constants.LAYER_CREATURE
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 6
	can_sleep = true
	var material: Dictionary = MATERIALS.get(material_id, MATERIALS["wood"])
	var volume: float = maxf(prop_size.x * prop_size.y * prop_size.z, 0.002)
	if shape_kind in ["boulder", "sphere", "bottle", "pot"]:
		volume = PI / 6.0 * volume
	mass = mass_override if mass_override > 0.0 else maxf(0.1, volume * float(material["density"]) * fill_fraction)
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.friction = float(material["friction"])
	physics_material_override.bounce = float(material["restitution"])
	_build_visual()
	_build_collision()
	body_entered.connect(_on_body_entered)
	sleeping = true
	DestructibleWorld.register_prop(self, {
		"id": stable_id,
		"name": display_name,
		"material": material_id,
		"mass": mass,
		"volume": volume,
		"contact_area": collision_area(),
		"color": prop_color,
		"size": prop_size,
		"shape": shape_kind,
		"drop": drop_item,
		"quantity": drop_quantity,
	})

func _exit_tree() -> void:
	if _registered:
		DestructibleWorld.unregister_prop(stable_id, self)
		_registered = false

func mark_registered() -> void:
	_registered = true

func apply_broken_state() -> void:
	visible = false
	set_meta("destroyed", true)
	set_deferred("sleeping", true)
	for child in get_children():
		if child is CollisionShape3D:
			child.set_deferred("disabled", true)

func collision_area() -> float:
	if shape_kind in ["boulder", "sphere", "bottle", "pot"]:
		return PI * 0.25 * maxf(prop_size.x, prop_size.z) * maxf(prop_size.x, prop_size.z)
	return maxf(0.0005, prop_size.x * prop_size.z)

func _on_body_entered(body: Node) -> void:
	if body == null or not is_instance_valid(body) or not (body is PhysicsBody3D):
		return
	var collider_id: int = body.get_rid().get_id()
	var now: int = Time.get_ticks_msec()
	if int(_contact_cooldown.get(collider_id, 0)) > now:
		return
	_contact_cooldown[collider_id] = now + 350
	var other_mass: float = 70.0
	var other_velocity: Vector3 = Vector3.ZERO
	if body is RigidBody3D:
		other_mass = maxf(0.01, (body as RigidBody3D).mass)
		other_velocity = (body as RigidBody3D).linear_velocity
	elif body is CharacterBody3D:
		other_velocity = (body as CharacterBody3D).velocity
	var relative_velocity: Vector3 = other_velocity - linear_velocity
	if body is RigidBody3D and physics_material_override != null:
		relative_velocity = -relative_velocity / maxf(0.05, physics_material_override.bounce)
	var reduced_mass: float = mass * other_mass / maxf(mass + other_mass, 0.01)
	var energy: float = 0.5 * reduced_mass * relative_velocity.length_squared()
	if energy < 12.0:
		return
	var direction: Vector3 = -relative_velocity.normalized() if relative_velocity.length_squared() > 0.01 else Vector3.UP
	var peer_id: int = int(body.get_meta("network_peer_id", 0))
	DestructibleWorld.apply_impact(stable_id, energy, body.global_position, direction, peer_id)

func _build_collision() -> void:
	var shape := CollisionShape3D.new()
	shape.name = "CollisionShape3D"
	shape.scale = Vector3(prop_size.x, prop_size.z, prop_size.y) if shape_kind == "log" else prop_size
	match shape_kind:
		"boulder", "sphere":
			var sphere := SphereShape3D.new()
			sphere.radius = 0.5
			shape.shape = sphere
		"log":
			var capsule := CapsuleShape3D.new()
			capsule.radius = 0.5
			capsule.height = 1.0
			shape.shape = capsule
			shape.rotation.x = PI * 0.5
		"bottle":
			var capsule := CapsuleShape3D.new()
			capsule.radius = 0.5
			capsule.height = 1.0
			shape.shape = capsule
		"pot":
			var cylinder := CylinderShape3D.new()
			cylinder.radius = 0.5
			cylinder.height = 1.0
			shape.shape = cylinder
		_:
			var box := BoxShape3D.new()
			box.size = Vector3.ONE
			shape.shape = box
	add_child(shape)

func _build_visual() -> void:
	var visual := Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	var material := StandardMaterial3D.new()
	material.albedo_color = prop_color
	material.roughness = 0.28 if material_id in ["glass", "crystal", "metal"] else 0.86
	if material_id == "glass":
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		material.albedo_color.a = 0.68
		material.metallic = 0.08
	if material_id == "crystal":
		material.emission_enabled = true
		material.emission = prop_color
		material.emission_energy_multiplier = 0.28
	var mesh_instance := MeshInstance3D.new()
	match shape_kind:
		"boulder", "sphere":
			var mesh := SphereMesh.new()
			mesh.radius = 0.5
			mesh.height = 1.0
			mesh.radial_segments = 9
			mesh.rings = 5
			mesh_instance.mesh = mesh
		"log":
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.5
			mesh.bottom_radius = 0.5
			mesh.height = 1.0
			mesh.radial_segments = 9
			mesh_instance.mesh = mesh
			mesh_instance.rotation.x = PI * 0.5
		"bottle":
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.18
			mesh.bottom_radius = 0.5
			mesh.height = 0.78
			mesh.radial_segments = 12
			mesh_instance.mesh = mesh
			mesh_instance.position.y = -0.08
			var neck := MeshInstance3D.new()
			var neck_mesh := CylinderMesh.new()
			neck_mesh.top_radius = 0.18
			neck_mesh.bottom_radius = 0.18
			neck_mesh.height = 0.3
			neck_mesh.radial_segments = 12
			neck.mesh = neck_mesh
			neck.material_override = material
			neck.position.y = 0.46
			visual.add_child(neck)
		"pot":
			var mesh := CylinderMesh.new()
			mesh.top_radius = 0.38
			mesh.bottom_radius = 0.5
			mesh.height = 0.86
			mesh.radial_segments = 12
			mesh_instance.mesh = mesh
			mesh_instance.position.y = -0.05
		"crystal":
			var mesh := PrismMesh.new()
			mesh.size = Vector3.ONE
			mesh_instance.mesh = mesh
			mesh_instance.rotation.z = 0.16
		_:
			var mesh := BoxMesh.new()
			mesh.size = Vector3.ONE
			mesh_instance.mesh = mesh
	mesh_instance.scale = Vector3(prop_size.x, prop_size.z, prop_size.y) if shape_kind == "log" else prop_size
	mesh_instance.material_override = material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	visual.add_child(mesh_instance)
