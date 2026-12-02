# SettlementWall - the stone curtain wall, towers and working gates around a settlement.
# Historically a market hamlet of this size walls the built-up core, keeps fields
# and orchards outside, and puts its gates where the roads actually leave. Every
# piece is seated on sampled terrain, has real world collision, and the gate leaves
# swing on hinges while the watch posts guards.
class_name SettlementWall
extends Node3D

const NPC_SCENE = preload("res://scenes/npc.tscn")

const RING_RADIUS: float = 34.0
const WALL_HEIGHT: float = 3.1
const WALL_THICK: float = 1.3
const SEGMENT_STEP: float = 11.0

var _center: Vector2 = TerrainNoise.VILLAGE_CENTER
var _noise: TerrainNoise
var _gates: Array = []
var _tower_count: int = 0

# ---------------------------------------------------------------------------
# Public entry point
# ---------------------------------------------------------------------------
func build(center: Vector2, noise: TerrainNoise) -> void:
	_center = center
	_noise = noise
	name = "ElyndorWall"
	# The south side of the village runs into the ridge foot, so it gets plain
	# curtain wall: a gate there would open straight into an unwalkable slope.
	# Every gate below stands on an actual road or service arrival.
	var specs: Array = [
		{"name": "South Gate", "plaque": "ELYNDOR", "dir": (Vector2(72.0, 112.0) - center).normalized(), "kind": "main", "guard": "Harlan the Gatewarden", "sect": "south-east"},
		{"name": "Old Road Gate", "plaque": "OLD ROAD", "dir": (Vector2(-112.0, -82.0) - center).normalized(), "kind": "main", "guard": "Wystan of the Watch", "sect": "north-west"},
		{"name": "Woodland Gate", "plaque": "WOODLAND ROAD", "dir": (Vector2(-92.0, 42.0) - center).normalized(), "kind": "main", "guard": "Merra the Gatewatch", "sect": "south-west"},
		{"name": "Stable Postern", "plaque": "", "dir": Vector2(30.0, -39.0).normalized(), "kind": "postern", "guard": "Pell the Stablehand"},
	]
	for spec in specs:
		var kind: String = str(spec.get("kind", "main"))
		if kind == "postern":
			_build_postern(spec)
		else:
			_build_gate(spec)
	_gates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["angle"]) < float(b["angle"]))
	_build_curtain()
	_build_watch_towers()
	print("[SettlementWall] Elyndor wall, %d gates and %d towers built" % [_gates.size(), _tower_count])

# ---------------------------------------------------------------------------
# Wall sections
# ---------------------------------------------------------------------------
func _build_curtain() -> void:
	if _gates.size() < 2:
		return
	var built: int = 0
	for i in range(_gates.size()):
		var g0: Dictionary = _gates[i]
		var g1: Dictionary = _gates[(i + 1) % _gates.size()]
		var start: float = float(g0["angle"]) + float(g0["half"])
		var end: float = float(g1["angle"]) - float(g1["half"])
		if end <= start:
			end += TAU
		var arc: float = end - start
		if arc <= 0.02:
			continue
		var count: int = maxi(1, int(ceil(arc / deg_to_rad(SEGMENT_STEP))))
		for j in range(count):
			var a0: float = start + arc * float(j) / float(count)
			var a1: float = start + arc * float(j + 1) / float(count)
			_build_segment(_ring_point(a0), _ring_point(a1))
			built += 1
	# The wall is a circuit, but a little static prop clutter against the outside
	# foot reads as a lived-in, repaired frontier wall rather than a pristine set.
	print("[SettlementWall] curtain sections: %d" % built)

func _ring_point(angle: float) -> Vector2:
	return _center + Vector2(cos(angle), sin(angle)) * RING_RADIUS

func _build_segment(a: Vector2, b: Vector2) -> void:
	var mid: Vector2 = (a + b) * 0.5
	var d: Vector2 = b - a
	var length: float = d.length()
	if length < 0.35:
		return
	var ground: float = _noise.get_height(mid.x, mid.y)
	var root := Node3D.new()
	root.name = "WallSection"
	root.position = Vector3(mid.x, ground, mid.y)
	root.rotation.y = atan2(-d.y, d.x)
	add_child(root)

	var outward: Vector2 = (mid - _center).normalized()
	# local +Z in world = (sin yaw, cos yaw)
	var side: float = 1.0 if (sin(root.rotation.y) * outward.x + cos(root.rotation.y) * outward.y) >= 0.0 else -1.0

	var mb := MeshBatch.new()
	var stone := mb.surface("stone")
	var cobble := mb.surface("cobble")
	var dark := mb.surface("wood_dark")

	# Broad footing course, upper wall, and the wall-walk cap.
	MeshKit.box_at(stone, Vector3(0, -0.26, 0), Vector3(length + 0.24, 0.9, WALL_THICK + 0.55), Color(0.74, 0.74, 0.76), Color.WHITE)
	MeshKit.box_at(stone, Vector3(0, WALL_HEIGHT * 0.5 + 0.14, 0), Vector3(length, WALL_HEIGHT, WALL_THICK), Color(0.64, 0.64, 0.66), Color(0.95, 0.95, 0.96))
	MeshKit.box_at(cobble, Vector3(0, WALL_HEIGHT + 0.22, 0), Vector3(length + 0.04, 0.16, WALL_THICK + 0.22), Color(0.8, 0.8, 0.8), Color.WHITE)

	# Merlons stand on the outer lip; a low parapet rails the wall-walk inside.
	var count: int = maxi(2, int(floor(length / 1.5)))
	var gap: float = length / float(count)
	for i in range(count):
		var x: float = -length * 0.5 + gap * (float(i) + 0.5)
		MeshKit.box_at(stone, Vector3(x, WALL_HEIGHT + 0.66, side * (WALL_THICK * 0.5 - 0.34)),
			Vector3(0.62, 0.78, 0.58), Color(0.6, 0.6, 0.62), Color(0.92, 0.92, 0.94))
	MeshKit.box_at(cobble, Vector3(0, WALL_HEIGHT + 0.44, -side * (WALL_THICK * 0.5 - 0.1)), Vector3(length, 0.5, 0.22))

	# Arrow slits and inner buttresses break the long faces up close.
	var slit_count: int = maxi(1, int(length / 3.2))
	for i in range(slit_count):
		var x2: float = -length * 0.5 + (float(i) + 0.5) * (length / float(slit_count))
		MeshKit.box_at(dark, Vector3(x2, 1.85, side * (WALL_THICK * 0.5 + 0.016)), Vector3(0.14, 0.72, 0.05))
	var brace_count: int = maxi(1, int(length / 3.6))
	for i in range(brace_count):
		var x3: float = -length * 0.5 + (float(i) + 0.5) * (length / float(brace_count))
		MeshKit.box_at(stone, Vector3(x3, 1.05, -side * (WALL_THICK * 0.5 + 0.18)), Vector3(0.36, 2.1, 0.42), Color(0.58, 0.58, 0.6), Color.WHITE)

	var body := StaticBody3D.new()
	body.name = "Wall"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mb.commit(BuildingKit.get_material)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(length + 0.25, WALL_HEIGHT + 2.05, WALL_THICK + 0.6)
	cs.shape = shape
	cs.position = Vector3(0, WALL_HEIGHT * 0.5 - 0.25, 0)
	body.add_child(cs)
	root.add_child(body)

# ---------------------------------------------------------------------------
# Towers
# ---------------------------------------------------------------------------
func _build_watch_towers() -> void:
	# Towers punctuate the long unbroken stretches, exactly where a real wall
	# needs enfilading fire: the south ridge foot, the north and east fields,
	# and the west flank.
	for a_deg in [175.0, 245.0, 282.0, 345.0, 8.0, 78.0, 110.0]:
		var angle: float = deg_to_rad(a_deg)
		var p: Vector2 = _ring_point(angle)
		_make_tower(p, 6.0, 1.85, PI * 0.5 - angle, false)
		_tower_count += 1

func _make_tower(pos: Vector2, height: float, radius: float, yaw: float, flag: bool, seat_y: float = -99999.0) -> Node3D:
	var ground: float = _noise.get_height(pos.x, pos.y) if seat_y <= -90000.0 else seat_y
	var tower := Node3D.new()
	tower.name = "WatchTower"
	tower.position = Vector3(pos.x, ground, pos.y)
	tower.rotation.y = yaw
	add_child(tower)

	var mb := MeshBatch.new()
	var stone := mb.surface("stone")
	var cobble := mb.surface("cobble")
	var wood := mb.surface("wood_dark")
	var iron := mb.surface("iron")

	MeshKit.cylinder_at(stone, Vector3(0, -0.9, 0), radius + 0.22, radius + 0.18, 2.6, 14, Color(0.72, 0.72, 0.74), Color.WHITE)
	MeshKit.cylinder_at(stone, Vector3(0, height * 0.5, 0), radius + 0.16, radius, height, 14, Color(0.62, 0.62, 0.64), Color(0.96, 0.96, 0.97))
	MeshKit.cylinder_at(cobble, Vector3(0, height - 0.04, 0), radius + 0.3, radius + 0.3, 0.3, 14)
	MeshKit.cylinder_at(stone, Vector3(0, height + 0.75, 0), radius - 0.06, radius - 0.14, 1.4, 14, Color(0.66, 0.66, 0.68), Color(0.98, 0.98, 0.99))
	MeshKit.cylinder_at(cobble, Vector3(0, height + 1.48, 0), radius + 0.05, radius + 0.05, 0.18, 14)

	# Crenellations and arrow slits.
	for i in range(8):
		var ang: float = TAU * float(i) / 8.0
		var px: float = cos(ang) * (radius + 0.02)
		var pz: float = sin(ang) * (radius + 0.02)
		MeshKit.box(stone, Transform3D(Basis(Vector3.UP, -ang - PI * 0.5), Vector3(px, height + 1.82, pz)), Vector3(0.62, 0.62, 0.42), Color(0.62, 0.62, 0.64), Color(0.95, 0.95, 0.96))
	for k in range(4):
		var ang2: float = TAU * float(k) / 4.0 + PI * 0.25
		var sx: float = cos(ang2) * (radius + 0.035)
		var sz: float = sin(ang2) * (radius + 0.035)
		MeshKit.box(wood, Transform3D(Basis(Vector3.UP, -ang2 - PI * 0.5), Vector3(sx, 2.7, sz)), Vector3(0.14, 0.66, 0.05))

	# Ground-floor door facing the settlement, and a hanging banner on the field side.
	MeshKit.box_at(wood, Vector3(0, 1.12, -(radius + 0.035)), Vector3(0.95, 2.1, 0.12))
	MeshKit.box_at(iron, Vector3(0, 1.35, -(radius + 0.1)), Vector3(0.09, 0.09, 0.05))
	if flag:
		MeshKit.box_at(mb.surface("cloth_red"), Vector3(0, height - 1.35, radius + 0.05), Vector3(0.95, 1.55, 0.06))
		MeshKit.box_at(mb.surface("gold"), Vector3(0, height - 0.48, radius + 0.06), Vector3(0.95, 0.16, 0.07))

	var body := StaticBody3D.new()
	body.name = "TowerBody"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit(BuildingKit.get_material)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius + 0.16
	shape.height = height + 3.4
	cs.shape = shape
	cs.position = Vector3(0, height * 0.5, 0)
	body.add_child(cs)
	tower.add_child(body)
	BuildingKit.add_light(tower, Vector3(0, height - 0.6, 0), Color(1.0, 0.72, 0.34), 2.4, 13.0, 0.05, false)
	return tower

# ---------------------------------------------------------------------------
# Main gatehouses
# ---------------------------------------------------------------------------
func _build_gate(spec: Dictionary) -> void:
	var dir: Vector2 = (spec["dir"] as Vector2).normalized()
	var angle: float = atan2(dir.y, dir.x)
	var pos: Vector2 = _center + dir * RING_RADIUS
	var ground: float = _noise.get_height(pos.x, pos.y)
	var gate: VillageGate = VillageGate.new()
	gate.name = "Gate_" + str(spec["name"]).replace(" ", "_")
	gate.gate_name = str(spec["name"])
	gate.position = Vector3(pos.x, ground, pos.y)
	gate.rotation.y = atan2(dir.x, dir.y)
	add_child(gate)

	var half_passage: float = 2.85
	var tower_r: float = 2.05
	var tower_x: float = half_passage + 1.75
	var mb := MeshBatch.new()
	var stone := mb.surface("stone")
	var cobble := mb.surface("cobble")
	var dark := mb.surface("wood_dark")

	# Paved apron through the gatehouse. It is short enough to stay close to the
	# road grade; a buried stone footing keeps the outer lip from floating where
	# the lane falls away.
	MeshKit.box_at(cobble, Vector3(0, 0.05, 0), Vector3(half_passage * 2.0 + 2.3, 0.14, 7.0), Color(0.8, 0.8, 0.8), Color.WHITE)
	MeshKit.box_at(stone, Vector3(0, -0.7, 0), Vector3(half_passage * 2.0 + 1.9, 1.5, 6.7), Color(0.5, 0.5, 0.52), Color.WHITE)

	# Side walls tying the towers into one structure, and the lintel over the road.
	for sx in [-1.0, 1.0]:
		MeshKit.box_at(stone, Vector3(sx * (half_passage + 0.83), 2.15, 0), Vector3(1.7, 4.3, 2.5), Color(0.62, 0.62, 0.64), Color(0.98, 0.98, 0.99))
		MeshKit.box_at(stone, Vector3(sx * 2.55, 3.32, 0), Vector3(0.55, 0.55, 2.55), Color(0.6, 0.6, 0.62), Color.WHITE)
	MeshKit.box_at(stone, Vector3(0, 3.98, 0), Vector3(half_passage * 2.0 + 0.3, 0.95, 2.5), Color(0.62, 0.62, 0.64), Color(0.98, 0.98, 0.99))
	MeshKit.box_at(stone, Vector3(0, 4.95, 0), Vector3(half_passage * 2.0 + 2.1, 1.05, 1.95), Color(0.66, 0.66, 0.68), Color.WHITE)
	# Machicolations under the parapet and a fighting platform above the arch.
	for i in range(6):
		var x: float = -2.5 + float(i)
		MeshKit.box_at(stone, Vector3(x, 4.36, 1.24), Vector3(0.55, 0.5, 0.34), Color(0.56, 0.56, 0.58), Color.WHITE)
	for i in range(5):
		var x2: float = -2.4 + float(i) * 1.2
		MeshKit.box_at(stone, Vector3(x2, 5.78, 0.55), Vector3(0.7, 0.66, 0.7), Color(0.6, 0.6, 0.62), Color(0.95, 0.95, 0.96))
	# Painted plaque board.
	MeshKit.box_at(dark, Vector3(0, 4.95, 1.03), Vector3(3.4, 0.72, 0.1))
	MeshKit.box_at(mb.surface("gold"), Vector3(0, 4.95, 1.09), Vector3(3.55, 0.12, 0.03))

	var body := StaticBody3D.new()
	body.name = "GatehouseBody"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit(BuildingKit.get_material)
	body.add_child(mi)
	for sx in [-1.0, 1.0]:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.75, 5.4, 2.5)
		cs.shape = shape
		cs.position = Vector3(sx * (half_passage + 0.83), 2.2, 0)
		body.add_child(cs)
	gate.add_child(body)

	# Flanking towers sit on the gatehouse datum so their bases line up with the arch.
	var tower_a: Node3D = _make_tower(pos + Vector2(cos(angle + PI * 0.5), sin(angle + PI * 0.5)) * tower_x, 6.35, tower_r, gate.rotation.y, true, ground)
	var tower_b: Node3D = _make_tower(pos + Vector2(cos(angle - PI * 0.5), sin(angle - PI * 0.5)) * tower_x, 6.35, tower_r, gate.rotation.y, true, ground)
	# Re-parent the towers to the gate so they rotate and telegraph with it.
	for tower in [tower_a, tower_b]:
		var world_pos: Vector3 = tower.position
		var world_rot: float = tower.rotation.y
		remove_child(tower)
		gate.add_child(tower)
		tower.position = gate.to_local(world_pos)
		tower.rotation.y = world_rot - gate.rotation.y

	# Working double doors, hinged at the passage sides.
	var leaf_a := _make_door_leaf(2.8, 1.0, 3.0, gate)
	leaf_a.position = Vector3(-half_passage - 0.08, 0.06, 0.28)
	gate.add_child(leaf_a)
	var leaf_b := _make_door_leaf(2.8, -1.0, 3.0, gate)
	leaf_b.position = Vector3(half_passage + 0.08, 0.06, 0.28)
	gate.add_child(leaf_b)
	gate.register_doors(leaf_a, leaf_b, 1.94, -1.94)

	# Name plaque, readable from the road outside.
	var plaque := Label3D.new()
	plaque.text = str(spec.get("plaque", spec["name"])).to_upper()
	plaque.font_size = 34
	plaque.modulate = Color(1.0, 0.84, 0.5)
	plaque.outline_size = 6
	plaque.outline_modulate = Color(0.12, 0.08, 0.04, 0.9)
	plaque.position = Vector3(0, 4.95, 1.11)
	plaque.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	gate.add_child(plaque)

	# Gate lamps glow after dusk, when the doors are barred.
	for sx in [-1.0, 1.0]:
		BuildingKit.add_light(gate, Vector3(sx * 3.4, 3.4, 1.4), Color(1.0, 0.7, 0.34), 2.3, 11.0, 0.06, false)

	var half_angle: float = asin((tower_x + tower_r) / RING_RADIUS)
	_gates.append({"angle": angle, "half": half_angle, "node": gate, "dir": dir, "pos": pos})
	_spawn_gate_guard(str(spec.get("guard", "Gatewarden")), pos, dir, angle, "main")

func _make_door_leaf(width: float, sign: float, door_h: float, _gate: Node3D) -> AnimatableBody3D:
	var body := AnimatableBody3D.new()
	body.name = "DoorLeaf"
	body.sync_to_physics = true
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	var mb := MeshBatch.new()
	var wood := mb.surface("wood")
	var dark := mb.surface("wood_dark")
	var iron := mb.surface("iron")
	var planks: int = 5
	var pw: float = width / float(planks)
	for i in range(planks):
		var x: float = sign * (pw * (float(i) + 0.5))
		var shade: Color = Color(0.78, 0.78, 0.78) if i % 2 == 0 else Color(0.68, 0.68, 0.68)
		MeshKit.box_at(wood, Vector3(x, door_h * 0.5, 0), Vector3(pw - 0.02, door_h, 0.13), shade, Color.WHITE)
	MeshKit.box_at(dark, Vector3(sign * 0.08, door_h * 0.5, 0.02), Vector3(0.17, door_h + 0.05, 0.16))
	MeshKit.box_at(dark, Vector3(sign * (width - 0.08), door_h * 0.5, 0.02), Vector3(0.17, door_h + 0.05, 0.16))
	MeshKit.box_at(dark, Vector3(sign * width * 0.5, door_h - 0.1, 0.02), Vector3(width, 0.18, 0.16))
	for band_y in [door_h * 0.28, door_h * 0.72]:
		MeshKit.box_at(iron, Vector3(sign * width * 0.5, band_y, 0.09), Vector3(width - 0.1, 0.12, 0.05))
	var brace_ang: float = atan2(door_h * 0.62, width * 0.8)
	MeshKit.box(dark, Transform3D(Basis(Vector3.BACK, sign * brace_ang), Vector3(sign * width * 0.5, door_h * 0.5, 0.075)), Vector3(sqrt(width * width * 0.64 + door_h * door_h * 0.38), 0.15, 0.06))
	MeshKit.box_at(iron, Vector3(sign * (width - 0.35), door_h * 0.52, 0.13), Vector3(0.09, 0.34, 0.09))
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mb.commit(BuildingKit.get_material)
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(width, door_h, 0.22)
	cs.shape = shape
	cs.position = Vector3(sign * width * 0.5, door_h * 0.5, 0)
	body.add_child(cs)
	return body

# ---------------------------------------------------------------------------
# Stable postern - a small wicket the stablehand uses, not a road gate
# ---------------------------------------------------------------------------
func _build_postern(spec: Dictionary) -> void:
	var dir: Vector2 = (spec["dir"] as Vector2).normalized()
	var angle: float = atan2(dir.y, dir.x)
	var pos: Vector2 = _center + dir * RING_RADIUS
	var ground: float = _noise.get_height(pos.x, pos.y)
	var gate: VillageGate = VillageGate.new()
	gate.name = "Gate_Stable_Postern"
	gate.gate_name = str(spec["name"])
	gate.position = Vector3(pos.x, ground, pos.y)
	gate.rotation.y = atan2(dir.x, dir.y)
	add_child(gate)

	var mb := MeshBatch.new()
	var stone := mb.surface("stone")
	var cobble := mb.surface("cobble")
	var dark := mb.surface("wood_dark")
	for sx in [-1.0, 1.0]:
		MeshKit.box_at(stone, Vector3(sx * 1.52, 1.45, 0), Vector3(0.6, 2.9, 1.3), Color(0.64, 0.64, 0.66), Color(0.98, 0.98, 0.99))
	MeshKit.box_at(stone, Vector3(0, 2.92, 0), Vector3(3.7, 0.5, 1.5), Color(0.62, 0.62, 0.64), Color(0.96, 0.96, 0.97))
	MeshKit.box_at(cobble, Vector3(0, 0.04, 0), Vector3(3.5, 0.12, 4.2), Color(0.78, 0.78, 0.78), Color.WHITE)
	MeshKit.box_at(stone, Vector3(0, -0.52, 0), Vector3(3.1, 1.2, 4.0), Color(0.5, 0.5, 0.52), Color.WHITE)
	MeshKit.box_at(dark, Vector3(0, 3.25, 0.66), Vector3(1.5, 0.42, 0.08))

	var body := StaticBody3D.new()
	body.name = "PosternFrame"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	var mi := MeshInstance3D.new()
	mi.mesh = mb.commit(BuildingKit.get_material)
	body.add_child(mi)
	for sx in [-1.0, 1.0]:
		var cs := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = Vector3(0.62, 3.4, 1.3)
		cs.shape = shape
		cs.position = Vector3(sx * 1.52, 1.5, 0)
		body.add_child(cs)
	gate.add_child(body)

	var leaf := _make_door_leaf(2.35, 1.0, 2.25, gate)
	leaf.position = Vector3(-1.2, 0.04, 0.2)
	gate.add_child(leaf)
	gate.register_postern(leaf, 1.9)

	var label := Label3D.new()
	label.text = "STABLE WAY"
	label.font_size = 24
	label.modulate = Color(0.96, 0.86, 0.62)
	label.outline_size = 5
	label.position = Vector3(0, 3.25, 0.74)
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	gate.add_child(label)

	var half_angle: float = 2.05 / RING_RADIUS
	_gates.append({"angle": angle, "half": half_angle, "node": gate, "dir": dir, "pos": pos})
	_spawn_gate_guard(str(spec.get("guard", "Postern Keeper")), pos, dir, angle, "postern")

# ---------------------------------------------------------------------------
# Gate watch
# ---------------------------------------------------------------------------
func _spawn_gate_guard(guard_name: String, gate_pos: Vector2, dir: Vector2, angle: float, kind: String) -> void:
	var tangent := Vector2(-dir.y, dir.x)
	var post: Vector2 = gate_pos - dir * (4.2 if kind == "main" else 2.4) + tangent * (2.3 if kind == "main" else 0.0)
	var sleep_pos: Vector2 = gate_pos - dir * 9.0
	var ground: float = _noise.get_height(post.x, post.y)
	var npc: NPC = NPC_SCENE.instantiate()
	npc.npc_name = guard_name
	npc.role = "guard"
	npc.free_will = false
	npc.wander_radius = 2.4
	var lines := PackedStringArray([
		"The gate opens with the light and bars at nightfall.",
		"Keep your steel sheathed inside the walls, friend.",
		"Wolves and worse press the treeline. The wall holds, for now.",
	])
	if kind == "postern":
		lines = PackedStringArray([
			"Mind the horses when you pass through.",
			"This wicket is for the stable, not for carts.",
			"The orchard and paddock sit outside the wall. That is the price of grazing.",
		])
	npc.dialogue_lines = lines
	npc.schedule = [
		{"h": 5.5, "pos": post},
		{"h": 20.8, "pos": post},
		{"h": 21.0, "pos": sleep_pos, "sleep": true},
		{"h": 24.0, "pos": post},
	]
	npc.home_center = Vector3(post.x, ground, post.y)
	npc.look_target = Vector2(gate_pos.x + dir.x * 14.0, gate_pos.y + dir.y * 14.0)
	npc.has_look_target = true
	npc.position = Vector3(post.x, ground + 0.05, post.y)
	npc.rotation.y = atan2(-dir.x, -dir.y)
	add_child(npc)
