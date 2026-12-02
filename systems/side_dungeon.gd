# SideDungeon - small exploration complexes scattered across the overworld.
#
# These are not raid floors. Each one is a short chain of rock chambers joined
# by crawling tunnels, seeded with harvestable resource nodes, a lit vault and
# a rare cache at the end. They exist so the mortal world has places worth
# digging into for ore, reagents and relics.
class_name SideDungeon
extends RefCounted

const ROOM_HEIGHT: float = 6.0
const MONSTER_SCENE = preload("res://scenes/monster.tscn")

const MONSTER_NAMES := {
	"cave_slime": "Cave Slime",
	"dungeon_rat": "Dungeon Rat",
	"prism_stalker": "Prism Stalker",
	"night_wisp": "Night Wisp",
	"cinder_hound": "Cinder Hound",
	"crystal_mimic": "Crystal Mimic",
	"spore_moth": "Spore Moth",
	"grave_hound": "Grave Hound",
	"bone_skitter": "Bone Skitter",
	"frost_lynx": "Frost Lynx",
	"shadow_bat": "Shadow Bat",
	"void_jelly": "Void Jelly",
	"tide_serpent": "Tide Serpent",
	"ember_wyrm": "Ember Wyrm",
}

static func _rock_material(color: Color) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.95
	mat.metallic = 0.0
	return mat

static func _solid_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _rock_material(color)
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	parent.add_child(body)
	return body

static func _deco_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	mesh.name = node_name
	var box := BoxMesh.new()
	box.size = size
	mesh.mesh = box
	mesh.material_override = _rock_material(color)
	mesh.position = pos
	parent.add_child(mesh)
	return mesh

static func _glowing_material(color: Color, energy: float = 1.6) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.roughness = 0.25
	return mat

# --- Dungeon identity -------------------------------------------------------
## Each ranked dungeon gets its own rock, floor and dressing so no two delves
## read alike. Everything here is visual only: no theme adds collision, so the
## walk lanes, portals and clearings the chamber builder protects stay open.
const THEMES := {
	"ashen_hollow": {"rock": Color(0.21, 0.12, 0.10), "floor": Color(0.12, 0.07, 0.06), "accent": Color(1.0, 0.36, 0.10), "decor": "cracks"},
	"mosslight_grotto": {"rock": Color(0.10, 0.18, 0.14), "floor": Color(0.07, 0.14, 0.10), "accent": Color(0.36, 0.95, 0.55), "decor": "mushrooms"},
	"singing_cavern": {"rock": Color(0.14, 0.17, 0.30), "floor": Color(0.09, 0.11, 0.21), "accent": Color(0.40, 0.70, 1.0), "decor": "crystals"},
	"sunscorch_cistern": {"rock": Color(0.40, 0.31, 0.20), "floor": Color(0.30, 0.23, 0.14), "accent": Color(0.95, 0.85, 0.55), "decor": "salt"},
	"mirefen_vault": {"rock": Color(0.10, 0.16, 0.15), "floor": Color(0.07, 0.12, 0.12), "accent": Color(0.30, 0.65, 0.70), "decor": "puddles"},
	"frostveil_hoard": {"rock": Color(0.52, 0.64, 0.76), "floor": Color(0.38, 0.50, 0.62), "accent": Color(0.75, 0.92, 1.0), "decor": "icicles"},
	"dreadmaw_sanctum": {"rock": Color(0.23, 0.21, 0.20), "floor": Color(0.14, 0.13, 0.13), "accent": Color(0.88, 0.85, 0.76), "decor": "bones"},
	"verdant_reliquary": {"rock": Color(0.14, 0.21, 0.11), "floor": Color(0.10, 0.15, 0.08), "accent": Color(0.55, 0.85, 0.30), "decor": "roots"},
	"ironback_delve": {"rock": Color(0.27, 0.26, 0.29), "floor": Color(0.13, 0.13, 0.15), "accent": Color(1.0, 0.62, 0.22), "decor": "ore"},
}

static func _plain_material(color: Color, rough: float, metal: float = 0.0, glow: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	mat.metallic = metal
	if glow > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = glow
	return mat

static func _decor_piece(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

## Purely decorative dressing, scattered across the chamber floor, walls and
## ceiling. Keeps off the central walk lane so routes stay visually readable.
static func _dress_chamber(parent: Node3D, center: Vector3, size: Vector2, theme: Dictionary, rng: RandomNumberGenerator) -> void:
	if theme.is_empty():
		return
	var accent: Color = theme.get("accent", Color(0.6, 0.7, 1.0))
	var kind: String = str(theme.get("decor", ""))
	var half := Vector2(size.x * 0.5 - 1.2, size.y * 0.5 - 1.2)
	var count: int = clampi(int(size.x * size.y / 14.0), 14, 44)
	var glow_mat := _plain_material(accent, 0.3, 0.0, 2.0)
	var soft_mat := _plain_material(accent.darkened(0.15), 0.9)
	for i in range(count):
		var x: float = rng.randf_range(-half.x, half.x)
		var z: float = rng.randf_range(-half.y, half.y)
		if absf(z) < 2.5 and kind != "cracks":
			continue
		var yaw: float = rng.randf_range(0.0, TAU)
		match kind:
			"cracks":
				var crack := BoxMesh.new()
				crack.size = Vector3(rng.randf_range(1.4, 4.2), 0.02, rng.randf_range(0.08, 0.2))
				_decor_piece(parent, crack, glow_mat, center + Vector3(x, 0.03, z), Vector3(0.0, yaw, 0.0))
			"mushrooms":
				var h: float = rng.randf_range(0.4, 1.3)
				var stem := CylinderMesh.new()
				stem.top_radius = 0.06
				stem.bottom_radius = 0.1
				stem.height = h
				_decor_piece(parent, stem, soft_mat, center + Vector3(x, h * 0.5, z))
				var cap := SphereMesh.new()
				cap.radius = rng.randf_range(0.22, 0.5)
				cap.height = cap.radius
				_decor_piece(parent, cap, glow_mat, center + Vector3(x, h, z))
			"crystals":
				var shard := PrismMesh.new()
				var sh: float = rng.randf_range(0.5, 1.6)
				shard.size = Vector3(rng.randf_range(0.2, 0.45), sh, rng.randf_range(0.2, 0.45))
				_decor_piece(parent, shard, glow_mat, center + Vector3(x, sh * 0.5, z), Vector3(rng.randf_range(-0.25, 0.25), yaw, rng.randf_range(-0.25, 0.25)))
			"salt":
				var lump := BoxMesh.new()
				lump.size = Vector3(rng.randf_range(0.2, 0.7), rng.randf_range(0.1, 0.35), rng.randf_range(0.2, 0.7))
				_decor_piece(parent, lump, soft_mat, center + Vector3(x, lump.size.y * 0.5, z), Vector3(0.0, yaw, 0.0))
			"puddles":
				var pool := CylinderMesh.new()
				var pr: float = rng.randf_range(0.6, 1.9)
				pool.top_radius = pr
				pool.bottom_radius = pr
				pool.height = 0.02
				_decor_piece(parent, pool, _plain_material(accent.darkened(0.45), 0.05, 0.6), center + Vector3(x, 0.03, z))
			"icicles":
				var spike := PrismMesh.new()
				var ih: float = rng.randf_range(0.8, 2.2)
				spike.size = Vector3(rng.randf_range(0.2, 0.45), ih, rng.randf_range(0.2, 0.45))
				_decor_piece(parent, spike, glow_mat, center + Vector3(x, ROOM_HEIGHT - 0.9 - ih * 0.5, z), Vector3(PI, yaw, 0.0))
			"bones":
				var bone := CapsuleMesh.new()
				bone.radius = rng.randf_range(0.05, 0.11)
				bone.height = rng.randf_range(0.5, 1.4)
				_decor_piece(parent, bone, soft_mat, center + Vector3(x, bone.radius, z), Vector3(PI * 0.5, yaw, 0.0))
			"roots":
				var root_mesh := CylinderMesh.new()
				var rh: float = rng.randf_range(1.5, 4.0)
				root_mesh.top_radius = 0.05
				root_mesh.bottom_radius = rng.randf_range(0.1, 0.22)
				root_mesh.height = rh
				_decor_piece(parent, root_mesh, _plain_material(Color(0.20, 0.14, 0.09), 0.95), center + Vector3(x, ROOM_HEIGHT - 0.9 - rh * 0.5, z), Vector3(rng.randf_range(-0.15, 0.15), 0.0, rng.randf_range(-0.15, 0.15)))
			"ore":
				var fleck := BoxMesh.new()
				fleck.size = Vector3(rng.randf_range(0.15, 0.4), rng.randf_range(0.15, 0.4), rng.randf_range(0.15, 0.4))
				var on_north: bool = rng.randf() < 0.5
				var wall_z: float = (size.y * 0.5 - 0.05) * (1.0 if on_north else -1.0)
				_decor_piece(parent, fleck, glow_mat, center + Vector3(x, rng.randf_range(0.5, ROOM_HEIGHT - 1.4), wall_z), Vector3(0.0, yaw, 0.0))

# --- Chamber construction --------------------------------------------------

## Rock formations are solid but their random placement must never close a route:
## portals, the descent platform, the cache and the exit stay clear.
static func _build_chamber(parent: Node3D, center: Vector3, size: Vector2, tint: Color, rng: RandomNumberGenerator, west_portal: float = INF, east_portal: float = INF, clearings: Array = [], theme: Dictionary = {}) -> Array:
	var half := Vector2(size.x * 0.5, size.y * 0.5)
	var rock: Color = theme.get("rock", Color(0.17, 0.18, 0.20))
	var floor: Color = theme.get("floor", Color(0.13, 0.14, 0.16))
	_solid_box(parent, "CaveFloor", center + Vector3(0, -0.6, 0), Vector3(size.x, 1.2, size.y), floor)
	# Perimeter rock walls with a jagged inner face.
	for side in [-1.0, 1.0]:
		var portal := west_portal if side < 0.0 else east_portal
		var wall_x: float = side * (half.x + 0.9)
		if is_inf(portal):
			_solid_box(parent, "CaveWall", center + Vector3(wall_x, ROOM_HEIGHT * 0.5 - 0.6, 0), Vector3(1.8, ROOM_HEIGHT + 1.2, size.y + 3.6), rock)
		else:
			var wall_start := -half.y - 1.8
			var wall_end := half.y + 1.8
			var gap_start := portal - 2.5
			var gap_end := portal + 2.5
			_solid_box(parent, "PortalWall", center + Vector3(wall_x, 2.4, (wall_start + gap_start) * 0.5), Vector3(1.8, 7.2, gap_start - wall_start), rock)
			_solid_box(parent, "PortalWall", center + Vector3(wall_x, 2.4, (gap_end + wall_end) * 0.5), Vector3(1.8, 7.2, wall_end - gap_end), rock)
			_solid_box(parent, "PortalLintel", center + Vector3(wall_x, 4.35, portal), Vector3(1.8, 3.3, 5.0), rock)
		_solid_box(parent, "CaveWall", center + Vector3(0, ROOM_HEIGHT * 0.5 - 0.6, side * (half.y + 0.9)), Vector3(size.x + 3.6, ROOM_HEIGHT + 1.2, 1.8), rock)
	# A rough ceiling slab keeps the chamber roofed without a perfect dome.
	_solid_box(parent, "CaveCeiling", center + Vector3(0, ROOM_HEIGHT - 0.4, 0), Vector3(size.x + 2.4, 1.4, size.y + 2.4), rock.darkened(0.12))
	# Boulders and stalagmites break up the flat floor. They are solid, so every
	# candidate is checked against the walk lanes and cleared focal points first.
	var pillars: Array = []
	var boulder_target: int = int(size.x * size.y / 26.0)
	for _attempt in range(maxi(boulder_target * 8, 8)):
		if pillars.size() >= boulder_target:
			break
		var radius: float = rng.randf_range(0.5, 1.4)
		var px: float = rng.randf_range(-half.x + radius + 0.6, half.x - radius - 0.6)
		var pz: float = rng.randf_range(-half.y + radius + 0.6, half.y - radius - 0.6)
		var spot := Vector2(px, pz)
		if absf(pz) < 4.0:
			continue
		if _pillar_blocked(spot, radius, half, west_portal, east_portal, clearings, pillars):
			continue
		_solid_boulder(parent, center + Vector3(px, radius * 0.35, pz), radius, rng.randf_range(0.7, 1.2), rock.lightened(rng.randf_range(-0.04, 0.06)))
		pillars.append(Vector3(px, pz, radius))
	var spire_target: int = int(size.x * size.y / 42.0)
	var spires_placed := 0
	for _attempt in range(maxi(spire_target * 8, 8)):
		if spires_placed >= spire_target:
			break
		var base_radius: float = rng.randf_range(0.28, 0.55)
		var sx: float = rng.randf_range(-half.x + base_radius + 0.6, half.x - base_radius - 0.6)
		var sz: float = rng.randf_range(-half.y + base_radius + 0.6, half.y - base_radius - 0.6)
		var spot := Vector2(sx, sz)
		if absf(sz) < 4.0:
			continue
		if _pillar_blocked(spot, base_radius, half, west_portal, east_portal, clearings, pillars):
			continue
		var height: float = rng.randf_range(1.2, 3.0)
		_solid_spire(parent, center + Vector3(sx, height * 0.5, sz), base_radius, height, rock.lightened(0.04))
		pillars.append(Vector3(sx, sz, base_radius))
		spires_placed += 1
	_dress_chamber(parent, center, size, theme, rng)
	return pillars

static func _solid_pillar(parent: Node3D, node_name: String, pos: Vector3, mesh: Mesh, material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	var visual := MeshInstance3D.new()
	visual.mesh = mesh
	visual.material_override = material
	body.add_child(visual)
	var shape := CollisionShape3D.new()
	shape.shape = mesh.create_convex_shape()
	body.add_child(shape)
	parent.add_child(body)
	return body

static func _solid_boulder(parent: Node3D, pos: Vector3, radius: float, squash: float, color: Color) -> void:
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 1.7 * squash
	sphere.radial_segments = 10
	sphere.rings = 6
	_solid_pillar(parent, "Boulder", pos, sphere, _rock_material(color))

static func _solid_spire(parent: Node3D, pos: Vector3, bottom_radius: float, height: float, color: Color) -> void:
	var cone := CylinderMesh.new()
	cone.top_radius = 0.05
	cone.bottom_radius = bottom_radius
	cone.height = height
	cone.radial_segments = 8
	_solid_pillar(parent, "Stalagmite", pos, cone, _rock_material(color))

static func _pillar_blocked(spot: Vector2, radius: float, half: Vector2, west_portal: float, east_portal: float, clearings: Array, pillars: Array) -> bool:
	for value in clearings:
		var clearing: Vector3 = value
		if spot.distance_to(Vector2(clearing.x, clearing.y)) < clearing.z + radius:
			return true
	if _blocked_by_discs(spot, radius, _portal_lanes(half, west_portal, east_portal)):
		return true
	return _blocked_by_discs(spot, radius + 0.3, pillars)

## Clear circles covering each portal mouth and the walk line between them.
static func _portal_lanes(half: Vector2, west_portal: float, east_portal: float) -> Array:
	var lanes: Array = []
	if not is_inf(west_portal):
		lanes.append(Vector3(-half.x, west_portal, 4.0))
	if not is_inf(east_portal):
		lanes.append(Vector3(half.x, east_portal, 4.0))
	if not is_inf(west_portal) and not is_inf(east_portal):
		var a := Vector2(-half.x, west_portal)
		var b := Vector2(half.x, east_portal)
		var steps: int = maxi(int(a.distance_to(b) / 2.0), 1)
		for i in range(steps + 1):
			var point: Vector2 = a.lerp(b, float(i) / float(steps))
			lanes.append(Vector3(point.x, point.y, 3.0))
	return lanes

static func _blocked_by_discs(spot: Vector2, clearance: float, discs: Array) -> bool:
	for value in discs:
		var disc: Vector3 = value
		if spot.distance_to(Vector2(disc.x, disc.y)) < disc.z + clearance:
			return true
	return false

static func _build_crystal_vein(parent: Node3D, pos: Vector3, tint: Color, count: int, rng: RandomNumberGenerator) -> void:
	for i in range(count):
		var shard := MeshInstance3D.new()
		var prism := PrismMesh.new()
		var height: float = rng.randf_range(0.8, 2.3)
		prism.size = Vector3(rng.randf_range(0.3, 0.6), height, rng.randf_range(0.3, 0.6))
		shard.mesh = prism
		shard.material_override = _glowing_material(tint.lightened(rng.randf_range(0.0, 0.2)), 2.2)
		shard.position = pos + Vector3(rng.randf_range(-1.1, 1.1), height * 0.5, rng.randf_range(-1.1, 1.1))
		shard.rotation.y = rng.randf_range(-0.5, 0.5)
		shard.rotation.z = rng.randf_range(-0.2, 0.2)
		parent.add_child(shard)
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 1.35
	light.omni_range = 13.0
	light.position = pos + Vector3(0, 1.4, 0)
	parent.add_child(light)

static func _build_wall_torch(parent: Node3D, pos: Vector3, tint: Color) -> void:
	var bracket := _deco_box(parent, "CaveTorchBracket", pos, Vector3(0.18, 0.5, 0.5), Color(0.12, 0.11, 0.10))
	bracket.rotation.y = PI * 0.5
	var flame := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.17
	sphere.height = 0.36
	flame.mesh = sphere
	flame.material_override = _glowing_material(tint, 3.0)
	flame.position = pos + Vector3(0, 0.25, 0)
	parent.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 2.0
	light.omni_range = 16.0
	light.position = pos + Vector3(0, 0.45, 0)
	parent.add_child(light)

static func _build_chamber_lamp(room: Node3D, center: Vector3, tint: Color) -> void:
	# One hanging crystal per chamber keeps the rock and floor readable without
	# flattening the underground mood; wall torches only reach the rim.
	var lantern := MeshInstance3D.new()
	lantern.name = "ChamberLamp"
	var sphere := SphereMesh.new()
	sphere.radius = 0.28
	sphere.height = 0.56
	lantern.mesh = sphere
	lantern.material_override = _glowing_material(tint.lightened(0.15), 2.6)
	lantern.position = center + Vector3(0, 6.4, 0)
	room.add_child(lantern)
	var light := OmniLight3D.new()
	light.light_color = tint.lerp(Color(1, 1, 1), 0.35)
	light.light_energy = 1.5
	light.omni_range = 32.0
	light.omni_attenuation = 1.4
	light.position = center + Vector3(0, 6.0, 0)
	room.add_child(light)

# --- Resource nodes --------------------------------------------------------

static func _resource_node(parent: Node3D, pos: Vector3, node_name: String, drop: String, quantity: int, color: Color, hp: int, rng: RandomNumberGenerator) -> Dictionary:
	# Harvestable nodes are ordinary props the player can break for materials.
	var node := Node3D.new()
	node.name = node_name
	node.position = pos
	parent.add_child(node)
	for i in range(rng.randi_range(2, 4)):
		var chunk := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		var radius: float = rng.randf_range(0.35, 0.75)
		sphere.radius = radius
		sphere.height = radius * 1.5
		sphere.radial_segments = 10
		sphere.rings = 6
		chunk.mesh = sphere
		chunk.material_override = _rock_material(color.lightened(rng.randf_range(-0.05, 0.08)))
		chunk.position = Vector3(rng.randf_range(-0.7, 0.7), radius * 0.7, rng.randf_range(-0.7, 0.7))
		chunk.scale = Vector3(1.0, rng.randf_range(0.8, 1.3), 1.0)
		node.add_child(chunk)
	var label := Label3D.new()
	label.text = node_name
	label.font_size = 18
	label.position.y = 1.5
	label.modulate = color.lightened(0.35)
	label.outline_size = 5
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.add_child(label)
	return {"name": node_name, "node": node, "hp": hp, "broken": false, "drop": drop, "quantity": quantity, "color": color}

static func _build_cache(parent: Node3D, pos: Vector3, drop: String, quantity: int, rng: RandomNumberGenerator) -> Dictionary:
	# A sealed stone cache: the reward at the end of the complex.
	var node := Node3D.new()
	node.name = "Sealed Cache"
	node.position = pos
	parent.add_child(node)
	var plinth := _deco_box(node, "CachePlinth", Vector3(0, 0.3, 0), Vector3(2.0, 0.6, 1.6), Color(0.20, 0.20, 0.22))
	plinth.rotation.y = 0.12
	var lid := _deco_box(node, "CacheLid", Vector3(0, 0.82, 0), Vector3(1.5, 0.45, 1.1), Color(0.26, 0.22, 0.18))
	lid.rotation.y = 0.12
	var seal := MeshInstance3D.new()
	var prism := PrismMesh.new()
	prism.size = Vector3(0.34, 0.6, 0.34)
	seal.mesh = prism
	seal.material_override = _glowing_material(Color(0.55, 0.85, 1.0), 2.6)
	seal.position = Vector3(0, 1.2, 0)
	node.add_child(seal)
	var light := OmniLight3D.new()
	light.light_color = Color(0.55, 0.85, 1.0)
	light.light_energy = 1.5
	light.omni_range = 11.0
	light.position = Vector3(0, 1.4, 0)
	node.add_child(light)
	var label := Label3D.new()
	label.text = "SEALED CACHE"
	label.font_size = 20
	label.position.y = 1.9
	label.modulate = Color(0.6, 0.9, 1.0)
	label.outline_size = 5
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	node.add_child(label)
	return {"name": "Sealed Cache", "node": node, "hp": 4, "broken": false, "drop": drop, "quantity": quantity, "color": Color(0.4, 0.7, 0.95)}

# --- Guardians -------------------------------------------------------------

static func spawn_guardians(host: Node3D, ids: Array, tint: Color, rng: RandomNumberGenerator, spread: float = 6.0, blocked: Array = [], tier: int = 0, dungeon_id: String = "") -> Array:
	# The denizens that make a side dungeon risky rather than merely a mine.
	# Higher-ranked dungeons keep the same species but field older, meaner
	# specimens: rank colours the danger without inventing new monsters.
	var power: float = 1.0 + float(maxi(tier, 0)) * 0.55
	var spawned: Array = []
	for i in range(ids.size()):
		var monster: Monster = MONSTER_SCENE.instantiate()
		var monster_id: String = str(ids[i])
		monster.monster_id = monster_id
		monster.display_name = str(MONSTER_NAMES.get(monster_id, monster_id.replace("_", " ").capitalize()))
		monster.body_color = tint.lightened(0.18)
		monster.max_hp = (44.0 + float(i) * 9.0) * power
		monster.damage = (9.0 + float(i) * 1.6) * power
		monster.move_speed = 3.0 + float(i) * 0.3
		monster.aggro_range = 15.0
		monster.attack_range = 2.1
		monster.leash_range = 24.0
		monster.xp_train = 0.5
		monster.gold_min = 3
		monster.gold_max = 11
		var spot := Vector3(rng.randf_range(-spread, spread), 0.4, rng.randf_range(-spread, spread))
		for _attempt in range(12):
			if not _blocked_by_discs(Vector2(spot.x, spot.z), 0.7, blocked):
				break
			spot = Vector3(rng.randf_range(-spread, spread), 0.4, rng.randf_range(-spread, spread))
		monster.position = spot
		monster.set_meta("subterranean", true)
		if dungeon_id != "":
			monster.set_meta("ranked_dungeon_id", dungeon_id)
		host.add_child(monster)
		spawned.append(monster)
	return spawned

static func spawn_warden(host: Node3D, boss_id: String, display_name: String, tint: Color, rng: RandomNumberGenerator, spread: float, blocked: Array, tier: int, dungeon_id: String) -> Monster:
	# The dungeon's warden. Killing it is the System's clear condition; it is
	# visibly larger and carries the dungeon tag so the clear can be credited.
	var monster: Monster = MONSTER_SCENE.instantiate()
	monster.monster_id = boss_id
	monster.display_name = display_name
	monster.is_boss = true
	monster.body_color = tint.lightened(0.1)
	var power: float = 1.0 + float(maxi(tier, 0)) * 0.55
	monster.max_hp = 240.0 * power
	monster.damage = 15.0 * power
	monster.move_speed = 2.8 + float(tier) * 0.12
	monster.aggro_range = 20.0
	monster.attack_range = 2.6
	monster.leash_range = 40.0
	monster.xp_train = 2.0
	monster.gold_min = 30 + tier * 15
	monster.gold_max = 70 + tier * 25
	monster.set_meta("ranked_dungeon_id", dungeon_id)
	monster.set_meta("dungeon_warden", true)
	monster.scale = Vector3.ONE * (1.12 + float(tier) * 0.05)
	var spot := Vector3(rng.randf_range(-1.5, 1.5), 0.4, rng.randf_range(-1.5, 1.5))
	for _attempt in range(12):
		if not _blocked_by_discs(Vector2(spot.x, spot.z), 0.9, blocked):
			break
		spot = Vector3(rng.randf_range(-spread, spread), 0.4, rng.randf_range(-spread, spread))
	monster.position = spot
	monster.set_meta("subterranean", true)
	host.add_child(monster)
	return monster

# --- Arrival platform ------------------------------------------------------

static func _build_rope_platform(parent: Node3D, tint: Color) -> Node3D:
	# The way down: a stone disc slung on chains from a shaft in the rock. The
	# player arrives here, so the descent is visible rather than implied.
	var platform := Node3D.new()
	platform.name = "DescentPlatform"
	platform.position = Vector3(0, 0, 5.0)
	parent.add_child(platform)
	var disc := _deco_box(platform, "PlatformDisc", Vector3(0, 0.16, 0), Vector3(4.6, 0.32, 4.6), Color(0.22, 0.22, 0.24))
	disc.rotation.y = PI * 0.25
	var rim := _deco_box(platform, "PlatformRim", Vector3(0, 0.34, 0), Vector3(5.0, 0.12, 5.0), Color(0.30, 0.24, 0.18))
	rim.rotation.y = PI * 0.25
	for corner in [Vector3(-1.9, 0, -1.9), Vector3(1.9, 0, -1.9), Vector3(-1.9, 0, 1.9), Vector3(1.9, 0, 1.9)]:
		var chain := _deco_box(platform, "PlatformChain", corner + Vector3(0, 2.9, 0), Vector3(0.09, 5.4, 0.09), Color(0.30, 0.29, 0.27))
		chain.rotation.z = 0.02
	var lantern := _make_glowing_sphere(platform, Vector3(0, 2.4, 1.6), 0.2, tint)
	lantern.name = "PlatformLantern"
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 1.6
	light.omni_range = 14.0
	light.position = Vector3(0, 2.5, 1.6)
	platform.add_child(light)
	return platform

static func _make_glowing_sphere(parent: Node3D, pos: Vector3, radius: float, tint: Color) -> MeshInstance3D:
	var mesh := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	sphere.radial_segments = 12
	sphere.rings = 7
	mesh.mesh = sphere
	mesh.material_override = _glowing_material(tint, 2.6)
	mesh.position = pos
	parent.add_child(mesh)
	return mesh

# --- Complex layout --------------------------------------------------------

static func build_complex(parent: Node3D, origin: Vector3, tint: Color, seed_value: int, chamber_names: Array, resources: Array, cache_drop: String, yaw: float = 0.0, monster_ids: Array = []) -> Dictionary:
	# Entry hall, resource chamber and vault in a line, joined by crawling
	# tunnels. The player digs through, harvests the veins and opens the cache.
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var root := Node3D.new()
	root.name = "SideDungeon"
	root.position = origin
	root.rotation.y = yaw
	parent.add_child(root)

	var breakables: Array[Dictionary] = []
	var room_size := Vector2(22.0, 18.0)
	var hall_center := Vector3(0, 0, 0)
	var resource_center := Vector3(42.0, 0, 6.0)
	var vault_center := Vector3(80.0, 0, -4.0)

	var hall := Node3D.new()
	hall.name = "EntryHall"
	hall.position = hall_center
	root.add_child(hall)
	var hall_pillars: Array = _build_chamber(hall, Vector3.ZERO, room_size, tint, rng, INF, 3.0, [Vector3(0, 5, 4.0)])
	_build_crystal_vein(hall, Vector3(-room_size.x * 0.5 + 2.6, 0, room_size.y * 0.5 - 2.6), tint, 4, rng)
	_build_wall_torch(hall, Vector3(-room_size.x * 0.5 + 1.4, 2.4, -4.0), tint)
	_build_wall_torch(hall, Vector3(room_size.x * 0.5 - 1.4, 2.4, 4.0), tint)
	var hall_label := Label3D.new()
	hall_label.text = str(chamber_names[0]) if chamber_names.size() > 0 else "ENTRY HALL"
	hall_label.font_size = 24
	hall_label.position = Vector3(0, 4.6, -room_size.y * 0.5 + 1.2)
	hall_label.modulate = tint.lightened(0.35)
	hall_label.outline_size = 6
	hall_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hall.add_child(hall_label)
	_build_rope_platform(hall, tint)

	var resource_room := Node3D.new()
	resource_room.name = "ResourceChamber"
	resource_room.position = resource_center
	root.add_child(resource_room)
	var resource_pillars: Array = _build_chamber(resource_room, Vector3.ZERO, Vector2(26.0, 22.0), tint, rng, -3.0, -5.0)
	_build_crystal_vein(resource_room, Vector3(9.0, 0, -7.0), tint, 6, rng)
	_build_crystal_vein(resource_room, Vector3(-8.0, 0, 6.0), tint.lightened(0.1), 5, rng)
	_build_wall_torch(resource_room, Vector3(0, 2.6, 11.4), tint)
	_build_wall_torch(resource_room, Vector3(-13.4, 2.6, 0), tint)
	var resource_label := Label3D.new()
	resource_label.text = str(chamber_names[1]) if chamber_names.size() > 1 else "RESOURCE CHAMBER"
	resource_label.font_size = 24
	resource_label.position = Vector3(0, 4.8, -11.6)
	resource_label.modulate = tint.lightened(0.35)
	resource_label.outline_size = 6
	resource_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	resource_room.add_child(resource_label)

	var vault := Node3D.new()
	vault.name = "Vault"
	vault.position = vault_center
	root.add_child(vault)
	var vault_pillars: Array = _build_chamber(vault, Vector3.ZERO, Vector2(18.0, 18.0), tint, rng, 5.0, INF, [Vector3(0, 7, 4.0), Vector3(4.6, 2.6, 3.0)])
	_build_crystal_vein(vault, Vector3(-5.6, 0, -5.6), tint, 5, rng)
	_build_wall_torch(vault, Vector3(5.6, 2.6, 5.6), tint)
	var vault_label := Label3D.new()
	vault_label.text = str(chamber_names[2]) if chamber_names.size() > 2 else "VAULT"
	vault_label.font_size = 24
	vault_label.position = Vector3(0, 4.4, -9.6)
	vault_label.modulate = tint.lightened(0.35)
	vault_label.outline_size = 6
	vault_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	vault.add_child(vault_label)

	# Crawling tunnels join the three chambers with continuous walkable floor.
	_build_tunnel(root, Vector3(20.0, 0, 3.0), tint, rng)
	_build_tunnel(root, Vector3(63.0, 0, 1.0), tint, rng)

	# Resource nodes spread through the complex, never inside a rock formation.
	var resource_specs: Array = resources
	for i in range(resource_specs.size()):
		var spec: Dictionary = resource_specs[i]
		var host: Node3D = hall if i % 3 == 0 else (resource_room if i % 3 == 1 else vault)
		var host_pillars: Array = hall_pillars if host == hall else (resource_pillars if host == resource_room else vault_pillars)
		var node_pos := Vector3(rng.randf_range(-7.0, 7.0), 0.0, rng.randf_range(-6.0, 6.0))
		for _attempt in range(12):
			if not _blocked_by_discs(Vector2(node_pos.x, node_pos.z), 0.8, host_pillars):
				break
			node_pos = Vector3(rng.randf_range(-7.0, 7.0), 0.0, rng.randf_range(-6.0, 6.0))
		breakables.append(_resource_node(host, node_pos, str(spec.get("name", "Resource Vein")), str(spec.get("drop", "iron_ore")), int(spec.get("qty", 2)), spec.get("color", Color(0.5, 0.5, 0.52)), int(spec.get("hp", 3)), rng))
	breakables.append(_build_cache(vault, Vector3(4.6, 0, 2.6), cache_drop, 1, rng))

	# Guardians: most hold the resource chamber, one waits over the cache.
	var guardians: Array = []
	if monster_ids.size() > 0:
		var vault_guards: int = 1 if monster_ids.size() > 1 else 0
		var chamber_guards: Array = monster_ids.slice(0, monster_ids.size() - vault_guards)
		guardians = spawn_guardians(resource_room, chamber_guards, tint, rng, 7.0, resource_pillars)
		if vault_guards > 0:
			guardians.append_array(spawn_guardians(vault, monster_ids.slice(monster_ids.size() - vault_guards), tint, rng, 4.0, vault_pillars))

	var exit_marker := MeshInstance3D.new()
	var exit_sphere := SphereMesh.new()
	exit_sphere.radius = 0.28
	exit_sphere.height = 0.56
	exit_marker.mesh = exit_sphere
	exit_marker.material_override = _glowing_material(Color(0.45, 0.82, 0.95), 2.0)
	exit_marker.position = Vector3(0, 1.0, 7.0)
	vault.add_child(exit_marker)
	var exit_label := Label3D.new()
	exit_label.text = "EXIT — INTERACT"
	exit_label.font_size = 20
	exit_label.position = Vector3(0, 2.0, 7.0)
	exit_label.modulate = Color(0.5, 0.85, 0.95)
	exit_label.outline_size = 5
	exit_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	vault.add_child(exit_label)

	return {
		"root": root,
		"hall": hall,
		"resource_room": resource_room,
		"vault": vault,
		"breakables": breakables,
		"guardians": guardians,
		"start": origin + (Basis(Vector3.UP, yaw) * (hall_center + Vector3(0, 0, 4.0))),
		"exit": origin + (Basis(Vector3.UP, yaw) * (vault_center + Vector3(0, 0, 7.0))),
	}

static func _build_tunnel(parent: Node3D, center: Vector3, tint: Color, rng: RandomNumberGenerator, length: float = 20.0) -> void:
	var tunnel := Node3D.new()
	tunnel.name = "CaveTunnel"
	tunnel.position = center
	parent.add_child(tunnel)
	_solid_box(tunnel, "TunnelFloor", Vector3(0, -0.6, 0), Vector3(length, 1.2, 5.0), Color(0.12, 0.13, 0.15))
	_solid_box(tunnel, "TunnelRoof", Vector3(0, 3.2, 0), Vector3(length, 1.0, 5.0), Color(0.11, 0.12, 0.14))
	for side in [-1.0, 1.0]:
		_solid_box(tunnel, "TunnelWall", Vector3(0, 1.3, side * 2.9), Vector3(length, 4.6, 0.8), Color(0.12, 0.13, 0.15))
	_build_crystal_vein(tunnel, Vector3(rng.randf_range(-6.0, 6.0), 0, rng.randf_range(-1.6, 1.6)), tint, 3, rng)

# --- Ranked dungeon layout -------------------------------------------------
# The System's normal dungeons: a gate hall, two combat chambers, a reliquary
# and a warden's arena, in a straight delving line. Unlike the short resource
# grottos, these carry a rank, a clear condition and a sealed end cache.

static func _build_system_board(room: Node3D, spec: Dictionary) -> Node3D:
	var board := Node3D.new()
	board.name = "SystemBoard"
	board.position = Vector3(0, 0, -8.35)
	room.add_child(board)
	var tint: Color = spec.get("tint", Color(0.55, 0.8, 1.0))
	var slab := _deco_box(board, "BoardSlab", Vector3(0, 2.45, 0), Vector3(5.6, 3.0, 0.24), Color(0.06, 0.07, 0.09))
	slab.rotation.y = 0.0
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.03, 0.04, 0.06)
	glow.emission_enabled = true
	glow.emission = tint
	glow.emission_energy_multiplier = 0.35
	var face := MeshInstance3D.new()
	var face_box := BoxMesh.new()
	face_box.size = Vector3(5.1, 2.5, 0.06)
	face.mesh = face_box
	face.material_override = glow
	face.position = Vector3(0, 2.45, 0.17)
	board.add_child(face)
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 1.1
	light.omni_range = 9.0
	light.position = Vector3(0, 2.6, 1.0)
	board.add_child(light)
	var label := Label3D.new()
	label.name = "SystemText"
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.font_size = 22
	label.pixel_size = 0.012
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.outline_size = 4
	label.modulate = tint.lightened(0.35)
	label.position = Vector3(0, 2.45, 0.22)
	label.text = str(spec.get("system_text", "THE SYSTEM\nUNKNOWN DUNGEON"))
	label.width = 400.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	board.add_child(label)
	return board

static func _build_warden_dais(room: Node3D, tint: Color) -> void:
	var dais := MeshInstance3D.new()
	dais.name = "WardenDais"
	var disc := CylinderMesh.new()
	disc.top_radius = 5.2
	disc.bottom_radius = 5.6
	disc.height = 0.45
	dais.mesh = disc
	dais.material_override = _rock_material(Color(0.20, 0.20, 0.23))
	dais.position = Vector3(0, 0.22, 0)
	room.add_child(dais)
	# A rune ring marks the warden's ground: the System's clear boundary.
	for i in range(16):
		var a := TAU * float(i) / 16.0
		var rune := MeshInstance3D.new()
		var prism := PrismMesh.new()
		prism.size = Vector3(0.24, 0.9, 0.24)
		rune.mesh = prism
		rune.material_override = _glowing_material(tint, 2.1)
		rune.position = Vector3(cos(a) * 6.6, 0.5, sin(a) * 6.6)
		rune.rotation.y = a
		room.add_child(rune)
	var light := OmniLight3D.new()
	light.light_color = tint
	light.light_energy = 1.7
	light.omni_range = 18.0
	light.position = Vector3(0, 3.4, 0)
	room.add_child(light)
	for side in [-1.0, 1.0]:
		_build_wall_torch(room, Vector3(-8.6, 2.8, side * 7.4), tint)

static func build_ranked_complex(parent: Node3D, origin: Vector3, spec: Dictionary, seed_value: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var root := Node3D.new()
	root.name = "RankedDungeon"
	root.position = origin
	root.rotation.y = float(spec.get("yaw", 0.0))
	parent.add_child(root)
	var tint: Color = spec.get("tint", Color(0.35, 0.65, 1.0))
	var rank_index: int = int(spec.get("rank_index", 0))
	var dungeon_id: String = str(spec.get("id", "dungeon"))
	var names: Array = spec.get("chambers", [])
	var chambers: Array[Dictionary] = [
		{"name": str(names[0]) if names.size() > 0 else "THRESHOLD", "center": Vector3(0, 0, 0), "size": Vector2(20.0, 18.0), "west": INF, "east": 0.0,
			"clearings": [Vector3(0, 5, 4.5), Vector3(0, -7, 2.6)]},
		{"name": str(names[1]) if names.size() > 1 else "FIRST HALL", "center": Vector3(32, 0, 0), "size": Vector2(26.0, 22.0), "west": 0.0, "east": 0.0,
			"clearings": [Vector3(0, 0, 3.2)]},
		{"name": str(names[2]) if names.size() > 2 else "SECOND HALL", "center": Vector3(64, 0, 0), "size": Vector2(26.0, 22.0), "west": 0.0, "east": 0.0,
			"clearings": [Vector3(0, 0, 3.2)]},
		{"name": str(names[3]) if names.size() > 3 else "RELIQUARY", "center": Vector3(96, 0, 0), "size": Vector2(20.0, 18.0), "west": 0.0, "east": 0.0,
			"clearings": [Vector3(0, 0, 5.0)]},
		{"name": str(names[4]) if names.size() > 4 else "WARDEN ARENA", "center": Vector3(136, 0, 0), "size": Vector2(34.0, 30.0), "west": 0.0, "east": INF,
			"clearings": [Vector3(0, 0, 6.6), Vector3(14, 0, 2.2)]},
	]
	var built: Array[Dictionary] = []
	for c in chambers:
		var room := Node3D.new()
		room.name = str(c["name"]).replace(" ", "")
		room.position = c["center"]
		root.add_child(room)
		var pillars: Array = _build_chamber(room, Vector3.ZERO, c["size"], tint, rng, c["west"], c["east"], c["clearings"], THEMES.get(dungeon_id, {}))
		var label := Label3D.new()
		label.text = str(c["name"])
		label.font_size = 22
		label.position = Vector3(0, 4.4, -float(c["size"].y) * 0.5 + 1.0)
		label.modulate = tint.lightened(0.35)
		label.outline_size = 6
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		room.add_child(label)
		_build_wall_torch(room, Vector3(-float(c["size"].x) * 0.5 + 1.4, 2.6, 2.0), tint)
		_build_wall_torch(room, Vector3(float(c["size"].x) * 0.5 - 1.4, 2.6, -2.0), tint)
		_build_chamber_lamp(room, Vector3.ZERO, tint)
		built.append({"node": room, "pillars": pillars})

	# Crawling tunnels join the five chambers along the delving line.
	_build_tunnel(root, Vector3(14.5, 0, 0), tint, rng, 14.0)
	_build_tunnel(root, Vector3(48.0, 0, 0), tint, rng, 14.0)
	_build_tunnel(root, Vector3(80.0, 0, 0), tint, rng, 14.0)
	_build_tunnel(root, Vector3(111.0, 0, 0), tint, rng, 16.0)

	var hall := built[0]["node"] as Node3D
	var hall_a := built[1]["node"] as Node3D
	var hall_b := built[2]["node"] as Node3D
	var vault := built[3]["node"] as Node3D
	var boss_room := built[4]["node"] as Node3D

	# Entry hall: crystal light, the ranking board, and the descent platform.
	_build_crystal_vein(hall, Vector3(-7.6, 0, 6.4), tint, 5, rng)
	_build_rope_platform(hall, tint)
	_build_system_board(hall, spec)

	# Canopy of crystal in the first combat hall, and a forge-cold vein in the second.
	_build_crystal_vein(hall_a, Vector3(-9.4, 0, -7.6), tint, 6, rng)
	_build_crystal_vein(hall_b, Vector3(9.4, 0, 7.6), tint.lightened(0.12), 5, rng)

	# Reliquary: the sealed cache and its light.
	var cache := _build_cache(vault, Vector3(0, 0, 0), str(spec.get("cache", "iron_ore")), 1, rng)
	cache["requires_clear"] = dungeon_id
	var breakables: Array[Dictionary] = [cache]
	var resources: Array = spec.get("resources", [])
	for i in range(resources.size()):
		var res: Dictionary = resources[i]
		var hosts: Array[Node3D] = [hall_a, hall_b, vault]
		var host: Node3D = hosts[i % hosts.size()]
		var pillar_set: Array = built[1]["pillars"] if host == hall_a else (built[2]["pillars"] if host == hall_b else built[3]["pillars"])
		var node_pos := Vector3(rng.randf_range(-7.0, 7.0), 0.0, rng.randf_range(-6.0, 6.0))
		for _attempt in range(12):
			if not _blocked_by_discs(Vector2(node_pos.x, node_pos.z), 0.9, pillar_set):
				break
			node_pos = Vector3(rng.randf_range(-7.0, 7.0), 0.0, rng.randf_range(-6.0, 6.0))
		breakables.append(_resource_node(host, node_pos, str(res.get("name", "Resource Vein")), str(res.get("drop", "iron_ore")), int(res.get("qty", 2)), res.get("color", tint), int(res.get("hp", 3)), rng))

	# The warden waits on the rune dais; two guards hold the arena mouth.
	_build_warden_dais(boss_room, tint)
	var monsters: Array = spec.get("monsters", [])
	var guardians: Array = []
	if monsters.size() > 0:
		var split: int = int(ceil(float(monsters.size()) * 0.5))
		guardians.append_array(spawn_guardians(hall_a, monsters.slice(0, split), tint, rng, 8.5, built[1]["pillars"], rank_index, dungeon_id))
		guardians.append_array(spawn_guardians(hall_b, monsters.slice(split), tint, rng, 8.5, built[2]["pillars"], rank_index, dungeon_id))
	guardians.append_array(spawn_guardians(boss_room, monsters.slice(0, mini(2, monsters.size())), tint, rng, 9.5, [Vector3(0, 0, 7.0)], rank_index, dungeon_id))
	var boss_spec: Dictionary = spec.get("boss", {})
	var boss: Monster = null
	if not boss_spec.is_empty():
		boss = spawn_warden(boss_room, str(boss_spec.get("id", "boss_bone_tyrant")), str(boss_spec.get("name", "The Warden")), tint, rng, 2.0, [], rank_index, dungeon_id)

	# Exit gate on the far side of the arena opens only after the warden falls.
	var exit_marker := MeshInstance3D.new()
	var exit_sphere := SphereMesh.new()
	exit_sphere.radius = 0.3
	exit_sphere.height = 0.6
	exit_marker.mesh = exit_sphere
	exit_marker.material_override = _glowing_material(tint.lightened(0.3), 2.2)
	exit_marker.position = Vector3(14.0, 1.1, 0.0)
	boss_room.add_child(exit_marker)
	var exit_label := Label3D.new()
	exit_label.text = "EXIT — INTERACT"
	exit_label.font_size = 20
	exit_label.position = Vector3(14.0, 2.1, 0.0)
	exit_label.modulate = tint.lightened(0.35)
	exit_label.outline_size = 5
	exit_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	boss_room.add_child(exit_label)

	return {
		"root": root,
		"hall": hall,
		"resource_room": hall_a,
		"second_hall": hall_b,
		"vault": vault,
		"boss_room": boss_room,
		"breakables": breakables,
		"guardians": guardians,
		"boss": boss,
		"cache": cache,
		"start": origin + (Basis(Vector3.UP, float(spec.get("yaw", 0.0))) * Vector3(0, 0, 5.0)),
		"exit": origin + (Basis(Vector3.UP, float(spec.get("yaw", 0.0))) * Vector3(150.0, 0, 0)),
	}
