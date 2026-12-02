# Builds the Starting Village (Elyndor) and Magic School (Arcane Spire).
# Real Coder: layouts are authored in LOCAL coordinates around each settlement's centre;
# the terrain generator flattens the ground under both places, so nothing floats or sinks.
extends Node3D
class_name SettlementBuilder

const NPC_SCENE = preload("res://scenes/npc.tscn")
const PROP_INTERACTION = preload("res://systems/prop_interaction.gd")
const LOOSE_PROPS = preload("res://systems/loose_props.gd")

const MAJOR_BUILD_RADIUS := 260.0
const MAJOR_UNLOAD_RADIUS := 440.0
const MAJOR_RECONCILE_SECONDS := 0.5
const MAJOR_SITES: Array = [
	{"id": "village", "center": TerrainNoise.VILLAGE_CENTER},
	{"id": "spire", "center": TerrainNoise.SPIRE_CENTER},
	{"id": "city", "center": TerrainNoise.CITY_CENTER},
	{"id": "highvale", "center": TerrainNoise.HIGHVALE_CENTER},
]

var noise: TerrainNoise
var _village: Node3D
var _spire: Node3D
var _city: Node3D
var _highvale: Node3D
var _major_clock := 0.0
var _authored_npc_state: Dictionary = {}

func _ready() -> void:
	noise = TerrainNoise.new(GameManager.world_seed)
	_build_elyndor_bridge()
	_build_elyndor_hunting_camp()
	_build_region_identity_gates()
	call_deferred("_register_detail_roots")
	call_deferred("_reconcile_major_settlements")
	ChronicleSystem.chapter_unlocked.connect(_on_story_chapter_unlocked)
	ChronicleSystem.chronicle_changed.connect(_on_chronicle_changed)
	PlayerData.quests_changed.connect(_on_player_quests_changed)
	print("[SettlementBuilder] river crossing, hunting camp and regional identity gates created; major settlements occupancy-gated")

func _process(delta: float) -> void:
	_major_clock += delta
	if _major_clock >= MAJOR_RECONCILE_SECONDS:
		_major_clock = 0.0
		_reconcile_major_settlements()

func _exit_tree() -> void:
	_authored_npc_state.clear()

func _reconcile_major_settlements() -> void:
	var director := get_tree().get_first_node_in_group("world_detail_director")
	for site_variant in MAJOR_SITES:
		var site: Dictionary = site_variant
		var site_id := str(site["id"])
		var center: Vector2 = site["center"]
		var distance := MAJOR_UNLOAD_RADIUS + 1.0
		if director and director.has_method("nearest_player_distance_xz"):
			distance = float(director.call("nearest_player_distance_xz", center.x, center.y))
		elif GameManager.player is Node3D:
			var player_position: Vector3 = GameManager.player.global_position
			distance = center.distance_to(Vector2(player_position.x, player_position.z))
		var root := _major_root(site_id)
		if is_instance_valid(root):
			if distance > MAJOR_UNLOAD_RADIUS:
				_unload_major_settlement(site_id, root)
		elif distance <= MAJOR_BUILD_RADIUS:
			_build_major_settlement(site_id)

func _major_root(site_id: String) -> Node3D:
	match site_id:
		"village":
			return _village
		"spire":
			return _spire
		"city":
			return _city
		"highvale":
			return _highvale
	return null

func _set_major_root(site_id: String, root: Node3D) -> void:
	match site_id:
		"village":
			_village = root
		"spire":
			_spire = root
		"city":
			_city = root
		"highvale":
			_highvale = root

func _build_major_settlement(site_id: String) -> void:
	match site_id:
		"village":
			_build_elyndor_village()
		"spire":
			_build_arcane_spire()
		"city":
			_build_aurelian_city()
		"highvale":
			_build_highvale_city()
	var root := _major_root(site_id)
	if root == null:
		return
	root.add_to_group("detail_root")
	root.set_meta("detail_visible_range", 420.0)
	_restore_authored_npcs(root)
	if site_id == "city" or site_id == "highvale":
		_add_crowd(site_id, root)
	if site_id == "village":
		_spawn_story_actors()
	print("[SettlementBuilder] built %s for nearby occupant" % site_id)

## Everyday townsfolk for the two cities. The street graph mirrors the streets
## laid down by the city builders, in city-local coordinates.
func _add_crowd(site_id: String, root: Node3D) -> void:
	var waypoints: Array = []
	var hubs: Array = []
	var count: int = 0
	if site_id == "city":
		count = 72
		for along in [76.0, 66.0, 56.0, 46.0, 38.0, 30.0, 22.0, 14.0]:
			waypoints.append(_cpoint(along, 0.0))
		for lateral in [-21.0, -10.5, 10.5, 21.0]:
			waypoints.append(_cpoint(38.0, lateral))
		for along in [-14.0, -26.0, -34.0]:
			waypoints.append(_cpoint(along, 0.0))
		for lateral in [-34.0, -17.0, 17.0, 34.0]:
			waypoints.append(_cpoint(-34.0, lateral))
		var ring_start: float = _city_axis.angle()
		for k in range(8):
			waypoints.append(Vector2.from_angle(ring_start + float(k) * PI * 0.25) * 12.0)
		waypoints.append(_cpoint(62.0, 12.0))
		waypoints.append(_cpoint(66.0, 18.0))
		waypoints.append(_cpoint(-24.0, -9.0))
		hubs = [Vector2.ZERO, _cpoint(62.0, 16.0), _cpoint(66.0, 22.0), _cpoint(-24.0, -14.0)]
	else:
		count = 36
		for along in [54.0, 44.0, 34.0, 24.0, 16.0]:
			waypoints.append(_cpoint(along, 0.0))
		for lateral in [-32.0, -16.0, 16.0, 32.0]:
			waypoints.append(_cpoint(34.0, lateral))
		for along in [-12.0, -22.0]:
			waypoints.append(_cpoint(along, 0.0))
		var high_ring: float = _city_axis.angle()
		for k in range(8):
			waypoints.append(Vector2.from_angle(high_ring + float(k) * PI * 0.25) * 10.0)
		waypoints.append(_cpoint(30.0, -12.0))
		hubs = [Vector2.ZERO, _cpoint(30.0, -16.0)]
	var height_fn := func(v: Vector2) -> float:
		return noise.get_height(root.position.x + v.x, root.position.z + v.y) - root.position.y
	CityCrowd.spawn(root, waypoints, hubs, count, absi(site_id.hash()), height_fn)

func _unload_major_settlement(site_id: String, root: Node3D) -> void:
	_remember_authored_npcs(root)
	_set_major_root(site_id, null)
	root.queue_free()

func _remember_authored_npcs(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is NPC:
			var npc := node as NPC
			var life: Dictionary = LivingWorldSystem.get_npc_life(npc.npc_name)
			if bool(life.get("alive", true)) and str(life.get("location_state", "home")) == "home":
				_authored_npc_state[npc.npc_name] = {
					"position": npc.global_position,
					"rotation": npc.rotation,
					"will_state": npc.will_state,
					"will_timer": npc._will_timer,
					"wander_target": npc._wander_target,
					"delivery_state": npc._delivery_state.duplicate(true),
					"asleep": npc.asleep,
					"health": npc.health.current_health,
					"look_target": npc.look_target,
					"has_look_target": npc.has_look_target,
				}
		for child in node.get_children():
			stack.append(child)

func _restore_authored_npcs(root: Node) -> void:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		if node is NPC:
			var npc := node as NPC
			if _authored_npc_state.has(npc.npc_name):
				var state: Dictionary = _authored_npc_state[npc.npc_name]
				npc.global_position = state["position"]
				npc.rotation = state["rotation"]
				npc.will_state = state["will_state"]
				npc._will_timer = state["will_timer"]
				npc._wander_target = state["wander_target"]
				npc._delivery_state = state["delivery_state"].duplicate(true)
				npc.asleep = state["asleep"]
				npc.health.current_health = state["health"]
				npc.look_target = state["look_target"]
				npc.has_look_target = state["has_look_target"]
		for child in node.get_children():
			stack.append(child)

func _on_story_chapter_unlocked(_index: int) -> void:
	call_deferred("_spawn_story_actors")

func _on_chronicle_changed() -> void:
	# Cheap and guarded: this is how the epilogue actors appear after the
	# player accepts "The Second Line" following a good ending.
	call_deferred("_spawn_story_actors")

func _on_player_quests_changed() -> void:
	call_deferred("_spawn_story_actors")

func _spawn_story_actors() -> void:
	if _village == null:
		return
	# Sect envoys arrive when the world begins to notice the player (Chapter 3).
	if ChronicleSystem.chapter_index() >= 3:
		_spawn_envoy(
			"Azure Envoy", "swordmaster",
			[
				"The Azure Sword Hall has watched you since the Old Road.",
				"We do not ask twice. Walk our forms, and we will teach you where the line ends."
			],
			Vector2(-6.0, 7.5),
			[[6.0, Vector2(-6.0, 7.5)], [13.0, Vector2(-3.0, 9.0)], [18.5, Vector2(6.0, 7.5)], [20.5, Vector2(-12.0, 9.0), true]]
		)
		_spawn_envoy(
			"Crimson Envoy", "mage",
			[
				"The Crimson Phoenix Pavilion remembers who accepted its warmth.",
				"Burn brightly, unwritten one. Leave nothing unspoken."
			],
			Vector2(6.0, 8.0),
			[[7.0, Vector2(6.0, 8.0)], [13.0, Vector2(9.0, 5.0)], [18.5, Vector2(-6.0, 7.5)], [20.5, Vector2(13.0, 9.0), true]]
		)
	# The Second Line: three new Unwritten arrive after a good ending.
	if ChronicleSystem.needs_epilogue_actors():
		var spots: Array = [Vector2(48.0, -4.0), Vector2(40.0, 12.0), Vector2(32.0, -14.0)]
		var actors: Array = StoryDB.EPILOGUE_ACTORS
		for index in range(mini(actors.size(), spots.size())):
			_spawn_epilogue_actor(actors[index], spots[index])

func _spawn_envoy(actor_name: String, role: String, lines: Array, at: Vector2, routine: Array) -> void:
	if _has_story_actor(actor_name):
		return
	_spawn_npc(_village, actor_name, role, lines, at, routine)
	ChronicleSystem.mark_story_actor_spawned(actor_name)

func _spawn_epilogue_actor(actor: Dictionary, spot: Vector2) -> void:
	var actor_name := str(actor.get("name", ""))
	if actor_name == "" or _has_story_actor(actor_name):
		return
	var routine: Array = [
		[6.0, spot],
		[12.0, spot + Vector2(4.0, 3.0)],
		[18.0, spot + Vector2(-3.0, 2.0)],
		[20.5, spot + Vector2(2.0, 6.0), true],
	]
	_spawn_npc(_village, actor_name, str(actor.get("role", "villager")), actor.get("lines", []), spot, routine)
	ChronicleSystem.mark_story_actor_spawned(actor_name)

## Story actors are rebuilt with the world, so their live nodes are the real
## duplicate guard. The saved "spawned" list only records that they arrived; it
## must not prevent them from being recreated when a save is loaded.
func _has_story_actor(actor_name: String) -> bool:
	for node in get_tree().get_nodes_in_group("npc"):
		if str(node.get("npc_name")) == actor_name:
			return true
	return false

# Places `node` under `root` at local (x, z), resting on the real terrain height.
func _put(root: Node3D, node: Node3D, x: float, z: float, yaw: float = 0.0, lift: float = 0.0) -> Node3D:
	var wx: float = root.position.x + x
	var wz: float = root.position.z + z
	node.position = Vector3(x, noise.get_height(wx, wz) - root.position.y + lift, z)
	node.rotation.y = yaw
	root.add_child(node)
	return node

func _facing(from: Vector2, toward: Vector2) -> float:
	# rotation.y that makes local +Z point at `toward` (buildings: door side)
	var d: Vector2 = toward - from
	return atan2(d.x, d.y)

# Attaches an E-prompt to a built prop so it is furniture you can use rather
# than scenery you walk through.
func _use(prop: Node3D, kind: String, range_m: float = 3.0, lines: PackedStringArray = PackedStringArray()) -> void:
	var it: Node3D = PROP_INTERACTION.new()
	it.set("kind", kind)
	it.set("interact_range", range_m)
	it.set("lines", lines)
	it.position = Vector3(0.0, 0.5, 0.0)
	prop.add_child(it)

# Stock a person can shoulder aside: a full barrel is 45 kg, a crate 30 kg and
# a hay bale 28 kg, so they move with visible weight rather than like props in
# a game where everything weighs nothing.
func _loose_barrel(prop: Node3D) -> Node3D:
	var shape := CylinderShape3D.new()
	shape.radius = 0.36
	shape.height = 0.96
	return LOOSE_PROPS.make_rigid(prop, 45.0, shape, Vector3(0.0, 0.48, 0.0))

func _loose_crate(prop: Node3D, sz: float = 0.9) -> Node3D:
	var shape := BoxShape3D.new()
	shape.size = Vector3(sz, sz * 0.9, sz)
	return LOOSE_PROPS.make_rigid(prop, 30.0 if sz > 0.8 else 18.0, shape, Vector3(0.0, sz * 0.45, 0.0))

func _loose_bale(prop: Node3D) -> Node3D:
	var shape := CylinderShape3D.new()
	shape.radius = 0.5
	shape.height = 1.1
	return LOOSE_PROPS.make_rigid(prop, 28.0, shape, Vector3(0.0, 0.5, 0.0), Vector3(0.0, 0.0, PI * 0.5))

# Split firewood lying by the stack: 12 kg rounds that roll when kicked.
func _loose_log(root: Node3D, x: float, z: float, yaw: float) -> void:
	var body := RigidBody3D.new()
	body.name = "LooseLog"
	body.mass = 12.0
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = Constants.LAYER_WORLD | Constants.LAYER_PLAYER | Constants.LAYER_NPC | Constants.LAYER_CREATURE
	body.continuous_cd = true
	body.linear_damp = 0.5
	body.angular_damp = 0.2
	body.add_to_group(LOOSE_PROPS.PUSH_GROUP)
	var mat := PhysicsMaterial.new()
	mat.friction = 0.9
	mat.bounce = 0.08
	body.physics_material_override = mat
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.15
	mesh.bottom_radius = 0.18
	mesh.height = 1.15
	mesh.radial_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.rotation.z = PI * 0.5
	mi.position.y = 0.18
	mi.material_override = BuildingKit.get_material("wood")
	body.add_child(mi)
	var shape := CylinderShape3D.new()
	shape.radius = 0.17
	shape.height = 1.15
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.rotation.z = PI * 0.5
	cs.position.y = 0.18
	body.add_child(cs)
	_put(root, body, x, z, yaw)
	LOOSE_PROPS.attach_settle(body)

func _look_yaw(from: Vector2, toward: Vector2) -> float:
	# rotation.y that makes local -Z (character forward) point at `toward`
	var d: Vector2 = toward - from
	return atan2(-d.x, -d.y)

func _make_root(root_name: String, center: Vector2, height: float) -> Node3D:
	var r := Node3D.new()
	r.name = root_name
	r.position = Vector3(center.x, height, center.y)
	add_child(r)
	return r

## Minor landmarks stay authored; major settlements are built only when occupied.
func _register_detail_roots() -> void:
	for child in get_children():
		if not child is Node3D or child.get_child_count() == 0:
			continue
		child.add_to_group("detail_root")
		child.set_meta("detail_visible_range", 260.0)

func _tree(root: Node3D, x: float, z: float, kind: String, scl: float) -> void:
	var wx: float = root.position.x + x
	var wz: float = root.position.z + z
	var xf := Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3.ONE * scl), Vector3(x, noise.get_height(wx, wz) - root.position.y - 0.15, z))
	var t := PackedColorArray([Color(1.0, 1.0, 1.0, 1.0)])
	root.add_child(VegetationKit.make_multimesh(kind, [xf], t, 400.0, true))
	var cs := StaticBody3D.new()
	cs.collision_layer = Constants.LAYER_WORLD
	cs.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.5 * scl
	cyl.height = 4.0
	shape.shape = cyl
	shape.position = Vector3(0, 2.0, 0)
	cs.add_child(shape)
	_put(root, cs, x, z)

# ---------------------------------------------------------------------------
# Elyndor
# ---------------------------------------------------------------------------

func _build_elyndor_village() -> void:
	_village = _make_root("ElyndorVillage", TerrainNoise.VILLAGE_CENTER, TerrainNoise.VILLAGE_HEIGHT)
	var plaza := Vector2.ZERO

	# Houses: [door point (local), depth, w, wall_h, wall mat, roof mat, tint]
	var houses: Array = [
		[Vector2(-14, -9), 5.0, 6.4, 2.8, "plaster_cream", "roof_clay", Color(1, 1, 1)],
		[Vector2(12, -10), 5.6, 5.2, 2.9, "plaster_yellow", "thatch", Color(0.96, 0.92, 0.86)],
		[Vector2(-13, 10), 5.4, 7.0, 3.0, "plaster_rose", "roof_clay", Color(1, 0.97, 0.95)],
		[Vector2(13, 9), 6.0, 5.6, 3.7, "plaster_blue", "roof_blue", Color(1, 1, 1)],
	]
	for h in houses:
		var door_pt: Vector2 = h[0]
		var outward: Vector2 = door_pt.normalized()
		var depth: float = h[1]
		var center: Vector2 = door_pt + outward * (depth * 0.5 + 0.9)
		var house: Node3D = BuildingKit.make_house(h[2], depth, h[3], h[4], h[5], h[6], int(absf(door_pt.x * 31.0 + door_pt.y * 57.0)) + 1)
		_put(_village, house, center.x, center.y, _facing(center, plaza))

	# Plaza: fountain, benches, lamps
	var fountain: Node3D = BuildingKit.make_fountain()
	_put(_village, fountain, 0, 0)
	_use(fountain, "fountain", 3.8)
	for i in range(4):
		var a: float = TAU * float(i) / 4.0 + 0.0
		var p := Vector2(cos(a), sin(a)) * 5.5
		var bench: Node3D = BuildingKit.make_bench()
		_put(_village, bench, p.x, p.y, atan2(p.x, p.y))
		_use(bench, "bench", 2.2)
	var lamps: Array[Vector2] = [Vector2(6.2, 6.2), Vector2(-6.2, 6.2), Vector2(6.2, -6.2), Vector2(-6.2, -6.2),
		Vector2(-3.0, 16.0), Vector2(3.0, 16.0), Vector2(9.5, 0.0), Vector2(-9.5, 0.0), Vector2(0, -16.0)]
	for l in lamps:
		_put(_village, BuildingKit.make_lamp_post(), l.x, l.y)

	# Market
	var stall_red: Node3D = BuildingKit.make_market_stall("cloth_red")
	_put(_village, stall_red, 9.6, -3.2, _facing(Vector2(9.6, -3.2), plaza))
	_use(stall_red, "stall", 3.0)
	var stall_blue: Node3D = BuildingKit.make_market_stall("cloth_blue")
	_put(_village, stall_blue, 9.8, 2.8, _facing(Vector2(9.8, 2.8), plaza))
	_use(stall_blue, "stall", 3.0)
	var market_barrel: Node3D = BuildingKit.make_barrel()
	_put(_village, market_barrel, 11.8, -1.0)
	market_barrel = _loose_barrel(market_barrel)
	_use(market_barrel, "barrel", 2.2)
	var market_barrel_two: Node3D = _put(_village, BuildingKit.make_barrel(), 12.6, -0.3)
	market_barrel_two = _loose_barrel(market_barrel_two)
	_use(market_barrel_two, "barrel", 2.2)
	var market_crate: Node3D = BuildingKit.make_crate()
	_put(_village, market_crate, 11.9, 0.9)
	market_crate = _loose_crate(market_crate)
	_use(market_crate, "crate", 2.2)
	var market_crate_two: Node3D = _put(_village, BuildingKit.make_crate(0.7), 12.2, 1.9, 0.5)
	market_crate_two = _loose_crate(market_crate_two, 0.7)
	_use(market_crate_two, "crate", 2.2)

	# Smithy + alchemy table (crafting stations)
	var smithy_c := Vector2(-6.5, -14.5)
	var smithy: Node3D = BuildingKit.make_smithy()
	_put(_village, smithy, smithy_c.x, smithy_c.y, _facing(smithy_c, plaza))
	var forge_station := CraftingStation.new()
	forge_station.station_type = "forge"
	forge_station.prompt = "Use the Forge"
	forge_station.position = Vector3(0.5, 0.0, 1.2)
	smithy.add_child(forge_station)
	var alch_c := Vector2(-8.0, 9.5)
	var alch: Node3D = BuildingKit.make_alchemy_table()
	_put(_village, alch, alch_c.x, alch_c.y, _facing(alch_c, plaza))
	var alch_station := CraftingStation.new()
	alch_station.station_type = "alchemy"
	alch_station.prompt = "Use the Alchemy Table"
	alch_station.position = Vector3(1.0, 0.0, 1.1)
	alch.add_child(alch_station)

	# Village campfire (cooking)
	var fire := WorldProps.make_campfire()
	var fire_station := CraftingStation.new()
	fire_station.station_type = "campfire"
	fire_station.prompt = "Cook at Campfire"
	fire_station.position = Vector3(0, 0, 0)
	fire.add_child(fire_station)
	_put(_village, fire, 1.5, -8.5)

	# Well, notice board, supplies by houses
	var well: Node3D = BuildingKit.make_well()
	_put(_village, well, -9.0, 3.0)
	_use(well, "well", 3.1)
	var notice_board: Node3D = BuildingKit.make_notice_board()
	_put(_village, notice_board, 2.5, 11.5, 0.0)
	_use(notice_board, "notice_board", 3.0)
	var house_barrel: Node3D = BuildingKit.make_barrel()
	_put(_village, house_barrel, -19.5, -6.0)
	house_barrel = _loose_barrel(house_barrel)
	_use(house_barrel, "barrel", 2.2)
	var house_crate: Node3D = BuildingKit.make_crate()
	_put(_village, house_crate, -20.5, -5.0, 0.4)
	house_crate = _loose_crate(house_crate)
	_use(house_crate, "crate", 2.2)
	var square_barrel: Node3D = BuildingKit.make_barrel()
	_put(_village, square_barrel, 17.5, 7.0)
	square_barrel = _loose_barrel(square_barrel)
	_use(square_barrel, "barrel", 2.2)

	# Farm
	var crop_field: Node3D = BuildingKit.make_crop_field(14.0, 8.0)
	_put(_village, crop_field, 0, -24.0)
	_use(crop_field, "crop_field", 4.5)
	var scarecrow: Node3D = BuildingKit.make_scarecrow()
	_put(_village, scarecrow, 0, -24.0, 0.3)
	_use(scarecrow, "scarecrow", 2.6)
	var fences: Array = [[0.0, -28.4, 14.8, 0.0], [-7.4, -24.0, 8.8, PI * 0.5], [7.4, -24.0, 8.8, PI * 0.5],
		[-4.8, -19.6, 5.2, 0.0], [4.8, -19.6, 5.2, 0.0]]
	for f in fences:
		_put(_village, BuildingKit.make_fence(f[2]), f[0], f[1], f[3])
	for hay_spot in [[10.0, -19.0, 0.3], [11.4, -19.8, -0.4], [10.6, -17.7, 0.1]]:
		var bale: Node3D = BuildingKit.make_hay_bale()
		_put(_village, bale, hay_spot[0], hay_spot[1], hay_spot[2])
		bale = _loose_bale(bale)
		_use(bale, "hay", 2.4)

	# A few big shade trees
	_tree(_village, -22.0, -2.0, "broadleaf", 1.35)
	_tree(_village, 22.0, -6.0, "broadleaf", 1.25)
	_tree(_village, -21.0, 15.0, "broadleaf", 1.30)
	_tree(_village, 23.0, 14.0, "broadleaf", 1.20)
	_tree(_village, 14.0, -24.0, "broadleaf", 1.25)
	_tree(_village, -15.0, -22.0, "broadleaf", 1.15)

	# The village grows beyond a handful of houses: an inn, a stable yard,
	# produce storage and a small roadside gathering place give the settlement
	# believable working spaces without changing its existing NPC/job logic.
	var inn_center := Vector2(24.0, -20.0)
	var inn := BuildingKit.make_house(10.5, 8.5, 4.0, "plaster_cream", "roof_clay", Color(1.0, 0.96, 0.86), 7103)
	_put(_village, inn, inn_center.x, inn_center.y, _facing(inn_center, plaza))
	var inn_sign := Label3D.new()
	inn_sign.text = "THE WAYFARER'S REST"
	inn_sign.font_size = 22
	inn_sign.modulate = Color(1.0, 0.82, 0.48)
	inn_sign.position = Vector3(0.0, 4.1, -4.55)
	inn.add_child(inn_sign)
	var inn_stall: Node3D = BuildingKit.make_market_stall("cloth_red")
	_put(_village, inn_stall, 22.0, -11.5, PI)
	_use(inn_stall, "stall", 3.0, PackedStringArray([
		"The inn's board: mutton stew, black bread and small beer.",
		"Rooms upstairs. The Wayfarer's Rest keeps a fire all night.",
	]))
	var inn_barrel: Node3D = BuildingKit.make_barrel()
	_put(_village, inn_barrel, 29.0, -17.0)
	inn_barrel = _loose_barrel(inn_barrel)
	_use(inn_barrel, "barrel", 2.2)
	var inn_crate: Node3D = BuildingKit.make_crate()
	_put(_village, inn_crate, 29.8, -16.2, 0.3)
	inn_crate = _loose_crate(inn_crate)
	_use(inn_crate, "crate", 2.2)
	# Stable enclosure: timber rails, feed and hitching posts make mounts feel
	# like part of the world rather than inventory-only objects. The old north
	# hollow floods to a pond, so the yard sits on the flat walled south meadow,
	# west of the South Gate road so no rail crosses the traffic line.
	var stable_center := Vector2(2.0, 26.0)
	var stable := Node3D.new()
	stable.name = "ElyndorStableYard"
	_put(_village, stable, stable_center.x, stable_center.y)
	for fence_data in [[0.0, -5.0, 12.0, 0.0], [0.0, 5.0, 12.0, 0.0], [-6.0, 0.0, 10.0, PI * 0.5], [6.0, 0.0, 10.0, PI * 0.5]]:
		stable.add_child(BuildingKit.make_fence(float(fence_data[2])))
		stable.get_child(stable.get_child_count() - 1).position = Vector3(float(fence_data[0]), 0.0, float(fence_data[1]))
		stable.get_child(stable.get_child_count() - 1).rotation.y = float(fence_data[3])
	# Loose feed stays packed by the rails; the yard sits on uneven ground
	# outside the flattened village core, so these remain stacked, not rolling.
	var feed := BuildingKit.make_hay_bale()
	feed.position = Vector3(-3.5, 0.0, -2.5)
	stable.add_child(feed)
	_use(feed, "hay", 2.2)
	var feed_two := BuildingKit.make_hay_bale()
	feed_two.position = Vector3(-2.2, 0.0, -2.5)
	stable.add_child(feed_two)
	_use(feed_two, "hay", 2.2)
	for post_x in [-4.0, 4.0]:
		var post := MeshInstance3D.new()
		var post_mesh := BoxMesh.new(); post_mesh.size = Vector3(0.22, 1.8, 0.22)
		post.mesh = post_mesh
		post.position = Vector3(post_x, 0.9, 0.0)
		var post_mat := StandardMaterial3D.new(); post_mat.albedo_color = Color(0.28, 0.19, 0.12); post_mat.roughness = 0.94
		post.material_override = post_mat
		stable.add_child(post)
	# A small orchard and woodpile soften the village edge and frame the farm road.
	# The trees stand on the dry meadow east of the wall; the north hollow is pond.
	for orchard_point in [Vector2(36.0, 10.0), Vector2(40.0, 13.0), Vector2(35.0, 16.0), Vector2(39.0, 19.0)]:
		_tree(_village, orchard_point.x, orchard_point.y, "cherry", 0.88)
	var farm_barrel: Node3D = _put(_village, BuildingKit.make_barrel(), -23.0, -16.0)
	_use(farm_barrel, "barrel", 2.2)
	var farm_crate: Node3D = _put(_village, BuildingKit.make_crate(0.75), -21.8, -16.2, 0.25)
	_use(farm_crate, "crate", 2.2)

	# --- Set dressing -------------------------------------------------------
	# The square now reads as a working village: a named gateway, hauling
	# carts, washing, firewood and market clutter frame every approach.
	var arch: Node3D = WorldProps.make_arch("ELYNDOR")
	_put(_village, arch, 0.0, 18.8, 0.0)
	_use(arch, "arch", 3.2)
	_put(_village, BuildingKit.make_lamp_post(), -3.6, 18.6)
	_put(_village, BuildingKit.make_lamp_post(), 3.6, 18.6)
	var signpost: Node3D = WorldProps.make_signpost([
		{"text": "ELYNDOR", "dir": Vector2(0, -1)},
		{"text": "ARCANE SPIRE", "dir": Vector2(-1, -0.7)},
		{"text": "WHISPERING WOODS", "dir": Vector2(-0.75, 0.65)},
	])
	_put(_village, signpost, 5.2, 15.9)
	_use(signpost, "signpost", 2.8, PackedStringArray([
		"You trace the carved boards: ELYNDOR - the square.",
		"ARCANE SPIRE - uphill, north-west.",
		"WHISPERING WOODS - west, along the river.",
		"TRADE ROAD - south-east gate. OLD ROAD - north-west gate.",
	]))
	_village.add_child(WorldProps.make_bunting(Vector3(-6.2, 3.08, 6.2), Vector3(6.2, 3.08, 6.2), 0.42))
	_village.add_child(WorldProps.make_bunting(Vector3(-6.2, 3.08, -6.2), Vector3(6.2, 3.08, -6.2), 0.42))
	var loaded_cart: Node3D = WorldProps.make_cart(true)
	_put(_village, loaded_cart, 18.6, -15.2, 1.25)
	_use(loaded_cart, "cart", 3.6)
	var market_cart: Node3D = WorldProps.make_cart(true)
	_put(_village, market_cart, 14.2, 6.4, -0.85)
	_use(market_cart, "cart", 3.6)
	var empty_cart: Node3D = WorldProps.make_cart(false)
	_put(_village, empty_cart, -7.4, -20.4, 0.5)
	_use(empty_cart, "cart_empty", 3.4)
	var woodpile: Node3D = WorldProps.make_woodpile()
	_put(_village, woodpile, -11.6, -17.4, 0.15)
	_use(woodpile, "woodpile", 2.8)
	for log_spot in [[-12.6, -18.4, 0.3], [-11.5, -18.9, -0.4], [-12.1, -19.7, 1.1], [-10.7, -19.9, 0.7]]:
		_loose_log(_village, log_spot[0], log_spot[1], log_spot[2])
	var laundry_one: Node3D = WorldProps.make_laundry_line(4.6)
	_put(_village, laundry_one, -16.2, -1.2, PI * 0.5)
	_use(laundry_one, "laundry", 3.2)
	var laundry_two: Node3D = WorldProps.make_laundry_line(4.2)
	_put(_village, laundry_two, 22.4, 11.8, 1.0)
	_use(laundry_two, "laundry", 3.2)
	var trough: Node3D = WorldProps.make_trough()
	_put(_village, trough, 26.6, -36.2, 0.0)
	_use(trough, "trough", 3.0)
	for planter_point in [Vector2(-15.6, -6.4), Vector2(9.4, -7.4), Vector2(-14.8, 7.2), Vector2(15.4, 6.0)]:
		var planter: Node3D = WorldProps.make_planter()
		_put(_village, planter, planter_point.x, planter_point.y)
		_use(planter, "planter", 2.4)
	for sack_point in [Vector2(13.6, 4.6), Vector2(-2.9, -18.8), Vector2(27.8, -22.2)]:
		var sacks: Node3D = WorldProps.make_sack_pile()
		_put(_village, sacks, sack_point.x, sack_point.y)
		_use(sacks, "sacks", 2.4)

	# Villagers - each follows a daily routine: [hour, local position, sleeps there?]
	_spawn_npc(_village, "Elara", "villager", [
		"Welcome to Elyndor, child.",
		"The fields need tending when you grow stronger.",
		"Have you seen the glowing tower on the hill?"
	], plaza, [[6.0, Vector2(-7.0, 5.0)], [9.0, Vector2(-3.8, 4.6)], [13.0, Vector2(7.0, 0.3)],
		[17.0, Vector2(-3.8, 4.6)], [20.5, Vector2(-12.0, 9.0), true]])
	_spawn_npc(_village, "Borin", "farmer", [
		"The soil here is kind if you respect it.",
		"Farming is honest work. Chopping, planting, harvesting."
	], Vector2(0, -24), [[6.0, Vector2(9.5, -23.5)], [12.0, Vector2(-9.0, -22.0)], [16.0, Vector2(9.5, -23.5)],
		[18.5, Vector2(4.0, 6.0)], [20.5, Vector2(12.0, -8.5), true]])
	_spawn_npc(_village, "Old Man Thoren", "elder", [
		"No ink on you at all. Not a line.",
		"The world remembers, child. Every swing of the axe leaves a mark.",
		"Grow wisely. You will become what you practice."
	], plaza, [[7.0, Vector2(3.8, -4.2)], [11.0, Vector2(2.5, 9.0)], [15.0, Vector2(3.8, -4.2)],
		[19.0, Vector2(3.8, 4.6)], [21.0, Vector2(12.0, 7.5), true]])
	_spawn_npc(_village, "Gorrim the Smith", "smith", [
		"Steel, sweat and patience. That's smithing.",
		"Every skill grows by doing. Swing the hammer, and the hammer teaches you."
	], smithy_c, [[6.5, Vector2(-5.3, -11.2)], [18.0, Vector2(3.8, -3.8)], [20.0, Vector2(-13.0, -8.0), true]])
	_spawn_npc(_village, "Mira", "merchant", [
		"Welcome, welcome! Potions, tonics, ore, whatever you need.",
		"Sell me your spoils and I'll pay fair coin."
	], Vector2(0, -3.2), [[7.0, Vector2(11.4, -3.2)], [18.5, Vector2(11.4, -3.2)], [20.0, Vector2(13.0, 8.5), true]])

	_spawn_npc(_village, "Tomas the Guard", "villager", [
		"I walk the fence line dawn to dusk.",
		"Keep your eyes open on the roads."
	], plaza, [[6.0, Vector2(14.0, 2.0)], [12.0, Vector2(-14.0, 2.0)], [18.0, Vector2(14.0, -10.0)],
		[21.0, Vector2(-10.0, -6.0), true]])
	_spawn_npc(_village, "Sera the Herbalist", "villager", [
		"Moonpetal loves the meadow edge.",
		"Bring me herbs and I'll teach you a thing or two."
	], Vector2(-3.8, 4.6), [[7.0, Vector2(-16.0, 6.0)], [11.0, Vector2(8.0, -16.0)], [16.0, Vector2(-3.8, 4.6)],
		[20.5, Vector2(-14.0, 8.0), true]])
	_spawn_npc(_village, "Junn the Fisher", "villager", [
		"The river still gives if you're patient.",
		"Try your luck with a rod near the banks."
	], Vector2(10, -5), [[6.5, Vector2(18.0, -12.0)], [13.0, Vector2(16.0, 8.0)], [19.0, Vector2(10.0, -5.0)],
		[21.0, Vector2(12.0, 6.0), true]])
	_spawn_npc(_village, "Pia", "farmer", [
		"Bread starts in the dirt, not the oven.",
		"The scarecrow does half my worrying for me."
	], Vector2(0, -24), [[6.0, Vector2(-8.0, -26.0)], [10.0, Vector2(6.0, -22.0)], [15.0, Vector2(-4.0, -24.0)],
		[20.0, Vector2(8.0, -10.0), true]])
	_spawn_npc(_village, "Mistress Aline", "teacher", [
		"Every child in Elyndor learns letters, numbers and how to carry themselves.",
		"Strength and wind are taught before steel. A body that cannot recover cannot fight.",
		"Enrol, and we will find the discipline that fits you."
	], Vector2(2.5, 11.5), [[7.0, Vector2(2.5, 11.5)], [11.0, Vector2(-4.0, 8.5)], [14.0, Vector2(4.5, 12.5)],
		[18.0, Vector2(2.5, 11.5)], [20.5, Vector2(-14.0, 10.0), true]])

	_spawn_npc(_village, "Rellan the Stablehand", "villager", [
		"The road is kinder when your mount is well cared for.",
		"Keep a little feed in your pack. Long journeys test every beast."
	], stable_center, [[6.0, Vector2(14.0, 15.0)], [11.0, Vector2(18.0, 20.0)], [16.0, Vector2(11.0, 23.0)], [20.5, Vector2(24.0, -20.0), true]])
	_build_elyndor_wall()

# A stone curtain wall with road gates encloses the built-up core. Fields,
# orchard and paddock stay outside, as they would on Earth: walls are for people
# and stores, not for grazing. The wall is a separate system so its gates can
# animate and be worked by the player independently of the static buildings.
func _build_elyndor_wall() -> void:
	var wall := SettlementWall.new()
	_village.add_child(wall)
	# Wall geometry is authored in world space; cancel the owner root's offset.
	wall.position = -_village.position
	wall.build(TerrainNoise.VILLAGE_CENTER, noise)

func _build_elyndor_bridge() -> void:
	# A walkable timber crossing spans the authored north-south river where the
	# eastern trade road fords it; deck, road grade and abutments share one height.
	var bridge := Node3D.new()
	bridge.name = "ElyndorRiverBridge"
	# Deck follows the trade road's crossing direction so the road grade and the
	# walkable deck stay aligned; the collision top is set flush with the road
	# profile height so there is no lip at either abutment.
	bridge.position = Vector3(TerrainNoise.BRIDGE_CENTER.x, noise.bridge_deck_height() - 0.13, TerrainNoise.BRIDGE_CENTER.y)
	bridge.rotation.y = -atan2(TerrainNoise.BRIDGE_DIR.y, TerrainNoise.BRIDGE_DIR.x)
	add_child(bridge)
	var timber := StandardMaterial3D.new()
	timber.albedo_color = Color(0.34, 0.23, 0.14)
	timber.roughness = 0.92
	var worn_plank := StandardMaterial3D.new()
	worn_plank.albedo_color = Color(0.48, 0.35, 0.22)
	worn_plank.roughness = 0.88
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.37, 0.39, 0.36)
	stone.roughness = 0.98
	var deck_body := StaticBody3D.new()
	deck_body.name = "BridgeDeckCollision"
	deck_body.collision_layer = Constants.LAYER_WORLD
	deck_body.collision_mask = 0
	var deck_shape := CollisionShape3D.new()
	var deck_box := BoxShape3D.new(); deck_box.size = Vector3(72.8, 0.42, 4.8)
	deck_shape.shape = deck_box
	deck_shape.position.y = -0.08
	deck_body.add_child(deck_shape)
	bridge.add_child(deck_body)
	for i in range(93):
		var plank := MeshInstance3D.new()
		var mesh := BoxMesh.new(); mesh.size = Vector3(0.72, 0.20, 4.8)
		plank.mesh = mesh
		plank.position = Vector3(-35.9 + float(i) * 0.78, 0.0, 0.0)
		plank.material_override = worn_plank if i % 3 == 0 else timber
		bridge.add_child(plank)
	for side in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var rail_mesh := BoxMesh.new(); rail_mesh.size = Vector3(72.8, 0.22, 0.24)
		rail.mesh = rail_mesh
		rail.position = Vector3(0.0, 1.18, side * 2.32)
		rail.material_override = timber
		bridge.add_child(rail)
		for post_index in range(42):
			var post := MeshInstance3D.new()
			var post_mesh := BoxMesh.new(); post_mesh.size = Vector3(0.24, 1.35, 0.24)
			post.mesh = post_mesh
			post.position = Vector3(-35.7 + float(post_index) * 1.74, 0.65, side * 2.32)
			post.material_override = timber
			bridge.add_child(post)
	# Masonry abutments and two piers visibly carry the bridge load.
	for x_pos in [-35.0, 35.0]:
		var abutment := MeshInstance3D.new()
		var abutment_mesh := BoxMesh.new(); abutment_mesh.size = Vector3(1.0, 1.0, 5.4)
		abutment.mesh = abutment_mesh
		abutment.position = Vector3(x_pos, -0.42, 0.0)
		abutment.material_override = stone
		bridge.add_child(abutment)
	for x_pos in [-29.5, -17.5, -5.5, 5.5, 17.5, 29.5]:
		var pier := MeshInstance3D.new()
		var pier_mesh := BoxMesh.new()
		var base: Vector2 = Vector2(bridge.position.x, bridge.position.z) + Vector2(cos(bridge.rotation.y), -sin(bridge.rotation.y)) * x_pos
		var bed: float = minf(Constants.WATER_LEVEL, noise.get_height(base.x, base.y))
		var pier_height: float = maxf(1.2, bridge.position.y - bed + 0.4)
		pier_mesh.size = Vector3(0.9, pier_height, 1.0)
		pier.mesh = pier_mesh
		pier.position = Vector3(x_pos, -pier_height * 0.5 - 0.12, 0.0)
		pier.material_override = stone
		bridge.add_child(pier)

func _build_elyndor_hunting_camp() -> void:
	# A modest working camp marks the transition from safe farmland to the
	# Whispering Woods hunting grounds. Hunting remains ordinary RPG gameplay.
	var center := Vector2(-88.0, 24.0)
	var camp := _make_root("ElyndorWhisperingWoodsHuntingCamp", center, noise.get_height(center.x, center.y))
	var shelter := BuildingKit.make_house(6.8, 5.8, 2.7, "wood", "thatch", Color(0.92, 0.88, 0.76), 2361)
	_put(camp, shelter, -2.8, -2.0, PI * 0.5)
	var camp_crate: Node3D = BuildingKit.make_crate()
	_put(camp, camp_crate, 3.2, -1.8)
	_use(camp_crate, "crate", 2.2)
	var camp_barrel: Node3D = BuildingKit.make_barrel()
	_put(camp, camp_barrel, 4.1, -1.0)
	_use(camp_barrel, "barrel", 2.2)
	_put(camp, BuildingKit.make_fence(5.5), -1.0, 4.0, 0.0)
	_put(camp, BuildingKit.make_fence(5.5), 4.5, 4.0, 0.0)
	# A timber drying rack and hide frame make the hunting profession legible.
	for side in [-1.0, 1.0]:
		var upright := MeshInstance3D.new()
		var upright_mesh := BoxMesh.new(); upright_mesh.size = Vector3(0.16, 2.2, 0.16)
		upright.mesh = upright_mesh
		upright.position = Vector3(side * 1.35, 1.1, 2.0)
		upright.material_override = BuildingKit.get_material("wood_dark")
		camp.add_child(upright)
	var rack_bar := MeshInstance3D.new()
	var rack_mesh := BoxMesh.new(); rack_mesh.size = Vector3(2.9, 0.16, 0.16)
	rack_bar.mesh = rack_mesh
	rack_bar.position = Vector3(0.0, 2.0, 2.0)
	rack_bar.material_override = BuildingKit.get_material("wood")
	camp.add_child(rack_bar)
	var hide := MeshInstance3D.new()
	var hide_mesh := QuadMesh.new(); hide_mesh.size = Vector2(1.8, 1.2)
	hide.mesh = hide_mesh
	hide.position = Vector3(0.0, 1.35, 2.08)
	var hide_mat := StandardMaterial3D.new(); hide_mat.albedo_color = Color(0.48, 0.31, 0.20); hide_mat.roughness = 1.0; hide_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	hide.material_override = hide_mat
	camp.add_child(hide)
	var camp_fire: Node3D = WorldProps.make_campfire()
	var camp_station := CraftingStation.new()
	camp_station.station_type = "campfire"
	camp_station.prompt = "Cook at Campfire"
	camp_station.position = Vector3(0, 0, 0)
	camp_fire.add_child(camp_station)
	_put(camp, camp_fire, 3.2, 2.8)
	var camp_wood: Node3D = WorldProps.make_woodpile()
	_put(camp, camp_wood, -6.6, 2.4, 0.35)
	_use(camp_wood, "woodpile", 2.6)
	var camp_sign: Node3D = WorldProps.make_signpost([
		{"text": "ELYNDOR", "dir": Vector2(0.6, -0.8)},
		{"text": "WHISPERING WOODS", "dir": Vector2(-0.9, 0.4)},
	])
	_put(camp, camp_sign, -4.9, 5.2)
	_use(camp_sign, "signpost", 2.6, PackedStringArray([
		"You read the weathered boards: ELYNDOR - back east along the trail.",
		"WHISPERING WOODS - west, into the hunt.",
	]))
	var camp_trough: Node3D = WorldProps.make_trough()
	_put(camp, camp_trough, 5.6, 0.4, PI * 0.5)
	_use(camp_trough, "trough", 2.8)
	_spawn_npc(camp, "Tarin the Tracker", "hunter", [
		"The woods are generous, but never careless. Read the tracks before you loose an arrow.",
		"A clean hunt leaves the forest healthy enough to feed the next season.",
		"Follow the broken fern stems west. Something large passed through before dawn."
	], Vector2(0.0, 0.0), [[6.0, Vector2(1.0, 0.5)], [10.0, Vector2(-8.0, 6.0)], [14.0, Vector2(-15.0, 11.0)], [18.0, Vector2(1.0, 0.5)], [21.0, Vector2(-2.8, -2.0), true]])

## A regional gate is an entrance, so it must stand on dry, walkable ground.
## Spiral out from the atlas anchor and take the first dry site with a sane
## approach slope; fall back to the flattest dry site if the region is all cliff.
func _gate_footing(preferred: Vector2) -> Vector2:
	var best := preferred
	var best_slope := INF
	for ring in range(0, 9):
		var radius := float(ring) * 7.0
		var samples: int = 1 if ring == 0 else 8 + ring * 2
		for k in range(samples):
			var a: float = TAU * float(k) / float(samples)
			var p: Vector2 = preferred + Vector2(cos(a), sin(a)) * radius
			var h: float = noise.get_height(p.x, p.y)
			if h < Constants.WATER_LEVEL + 0.6:
				continue
			var slope: float = maxf(
				absf(noise.get_height(p.x + 3.0, p.y) - h),
				absf(noise.get_height(p.x, p.y + 3.0) - h))
			if slope < best_slope:
				best_slope = slope
				best = p
			if slope <= 0.9:
				return p
	return best

func _build_region_identity_gates() -> void:
	# Ten regional entrance monuments establish distinct architectural identities
	# as players travel outward from Elyndor. These are landmarks, not substitutes
	# for the future full capital/settlement builds in each territory.
	var palettes: Array[Color] = [
		Color(0.55, 0.76, 0.91), Color(0.34, 0.27, 0.24), Color(0.24, 0.62, 0.70),
		Color(0.72, 0.66, 0.52), Color(0.31, 0.49, 0.34), Color(0.68, 0.43, 0.25),
		Color(0.43, 0.47, 0.51), Color(0.39, 0.35, 0.26), Color(0.77, 0.59, 0.34),
		Color(0.43, 0.25, 0.22)
	]
	for i in range(TerrainNoise.REGIONS.size()):
		var data: Dictionary = TerrainNoise.REGIONS[i]
		var region_center: Vector2 = data["center"]
		var rx: float = float(data["rx"])
		var rz: float = float(data["rz"])
		var offset := Vector2(rx * 0.66, rz * 0.10)
		var point := _gate_footing(region_center + offset)
		# Monuments sit on a poured foundation so no pillar floats over a slope.
		var min_h := INF
		var max_h := -INF
		for dx in [-4.6, 0.0, 4.6]:
			for dz in [-1.8, 0.0, 1.8]:
				var sample_h: float = noise.get_height(point.x + dx, point.y + dz)
				min_h = minf(min_h, sample_h)
				max_h = maxf(max_h, sample_h)
		var pad_top := max_h + 0.12
		var root := Node3D.new()
		root.name = "RegionGate_%02d_%s" % [i + 1, str(data["name"]).replace(" ", "_")]
		root.position = Vector3(point.x, pad_top, point.y)
		add_child(root)
		var foundation := MeshInstance3D.new()
		var foundation_mesh := CylinderMesh.new()
		foundation_mesh.top_radius = 4.8
		foundation_mesh.bottom_radius = 5.6
		foundation_mesh.height = pad_top - min_h + 1.6
		foundation_mesh.radial_segments = 28
		foundation.mesh = foundation_mesh
		foundation.position.y = -(foundation_mesh.height * 0.5) + 0.06
		foundation.material_override = BuildingKit.get_material("stone")
		root.add_child(foundation)
		var pad_body := StaticBody3D.new()
		pad_body.collision_layer = Constants.LAYER_WORLD
		pad_body.collision_mask = 0
		var pad_shape := CollisionShape3D.new()
		var pad_cylinder := CylinderShape3D.new()
		pad_cylinder.radius = 4.8
		pad_cylinder.height = foundation_mesh.height
		pad_shape.shape = pad_cylinder
		pad_shape.position.y = foundation.position.y
		pad_body.add_child(pad_shape)
		root.add_child(pad_body)
		var stone := StandardMaterial3D.new()
		stone.albedo_color = palettes[i % palettes.size()]
		stone.roughness = 0.86
		var accent := StandardMaterial3D.new()
		accent.albedo_color = palettes[i % palettes.size()].lightened(0.22)
		accent.emission_enabled = i in [0, 1, 2, 8, 9]
		accent.emission = palettes[i % palettes.size()] * 0.22
		accent.roughness = 0.52
		var pillar_width := 1.05 if i not in [6, 7] else 1.45
		for side in [-1.0, 1.0]:
			var pillar := MeshInstance3D.new()
			var pillar_mesh := BoxMesh.new(); pillar_mesh.size = Vector3(pillar_width, 5.4, 1.15)
			pillar.mesh = pillar_mesh
			pillar.position = Vector3(side * 3.1, 2.7, 0.0)
			pillar.material_override = stone
			root.add_child(pillar)
			var cap := MeshInstance3D.new()
			var cap_mesh := PrismMesh.new(); cap_mesh.size = Vector3(2.0, 1.0, 1.55)
			cap.mesh = cap_mesh
			cap.position = Vector3(side * 3.1, 5.85, 0.0)
			cap.material_override = accent
			root.add_child(cap)
		var lintel := MeshInstance3D.new()
		var lintel_mesh := BoxMesh.new(); lintel_mesh.size = Vector3(7.2, 0.9, 1.35)
		lintel.mesh = lintel_mesh
		lintel.position = Vector3(0.0, 5.35, 0.0)
		lintel.material_override = stone
		root.add_child(lintel)
		var crest := MeshInstance3D.new()
		if i in [0, 2, 4, 5, 8]:
			var crest_mesh := CylinderMesh.new(); crest_mesh.top_radius = 0.25; crest_mesh.bottom_radius = 0.95; crest_mesh.height = 1.7
			crest.mesh = crest_mesh
		else:
			var crest_mesh := PrismMesh.new(); crest_mesh.size = Vector3(1.35, 2.0, 1.35)
			crest.mesh = crest_mesh
		crest.position = Vector3(0.0, 6.55, 0.0)
		crest.material_override = accent
		root.add_child(crest)
		# Architectural language changes by region, not just by paint colour.
		match i:
			0: # Frostveil: faceted ice obelisks
				for side in [-1.0, 1.0]:
					var shard := MeshInstance3D.new()
					var shard_mesh := PrismMesh.new(); shard_mesh.size = Vector3(0.72, 3.4, 0.72)
					shard.mesh = shard_mesh
					shard.position = Vector3(side * 4.3, 2.0, 0.0)
					shard.material_override = accent
					root.add_child(shard)
			1: # Cinderwake: three jagged furnace spires
				for shard_index in range(3):
					var spire := MeshInstance3D.new()
					var spire_mesh := PrismMesh.new(); spire_mesh.size = Vector3(0.85, 3.0 + float(shard_index) * 0.8, 0.85)
					spire.mesh = spire_mesh
					spire.position = Vector3(-1.0 + float(shard_index), 1.5 + float(shard_index) * 0.4, 1.1)
					spire.material_override = accent
					root.add_child(spire)
			2: # Mirrorwater: reflective basin at the threshold
				var basin := MeshInstance3D.new()
				var basin_mesh := CylinderMesh.new(); basin_mesh.top_radius = 3.0; basin_mesh.bottom_radius = 3.2; basin_mesh.height = 0.18; basin_mesh.radial_segments = 32
				basin.mesh = basin_mesh
				basin.position.y = 0.08
				basin.material_override = BuildingKit.get_material("water_basin")
				root.add_child(basin)
			3: # Elyndor: timber cross-beams and a welcoming roofline
				var beam := MeshInstance3D.new()
				var beam_mesh := BoxMesh.new(); beam_mesh.size = Vector3(8.0, 0.22, 0.22)
				beam.mesh = beam_mesh
				beam.position.y = 4.35
				beam.material_override = BuildingKit.get_material("wood_dark")
				root.add_child(beam)
			4: # Whispering Woods: living canopy crown
				var canopy := MeshInstance3D.new()
				var canopy_mesh := SphereMesh.new(); canopy_mesh.radius = 2.0; canopy_mesh.height = 2.8; canopy_mesh.radial_segments = 16; canopy_mesh.rings = 8
				canopy.mesh = canopy_mesh
				canopy.position.y = 7.0
				canopy.material_override = accent
				root.add_child(canopy)
			5: # Amberleaf: broad pitched stone roof
				var roof := MeshInstance3D.new()
				var roof_mesh := PrismMesh.new(); roof_mesh.size = Vector3(8.2, 1.8, 2.3)
				roof.mesh = roof_mesh
				roof.position.y = 6.15
				roof.material_override = accent
				root.add_child(roof)
			6: # Ironback: heavy stepped plinths
				for side in [-1.0, 1.0]:
					var base := MeshInstance3D.new()
					var base_mesh := BoxMesh.new(); base_mesh.size = Vector3(2.2, 0.7, 1.8)
					base.mesh = base_mesh
					base.position = Vector3(side * 3.1, 0.35, 0.0)
					base.material_override = accent
					root.add_child(base)
			7: # Mirefen: raised boardwalk threshold on timber stilts
				var boardwalk := MeshInstance3D.new()
				var board_mesh := BoxMesh.new(); board_mesh.size = Vector3(9.0, 0.28, 2.8)
				boardwalk.mesh = board_mesh
				boardwalk.position = Vector3(0.0, 0.5, 2.2)
				boardwalk.material_override = BuildingKit.get_material("wood")
				root.add_child(boardwalk)
				for side in [-1.0, 1.0]:
					var stilt := MeshInstance3D.new()
					var stilt_mesh := CylinderMesh.new(); stilt_mesh.top_radius = 0.16; stilt_mesh.bottom_radius = 0.2; stilt_mesh.height = 1.3
					stilt.mesh = stilt_mesh
					stilt.position = Vector3(side * 3.6, -0.15, 2.2)
					stilt.material_override = BuildingKit.get_material("wood_dark")
					root.add_child(stilt)
			8: # Sunscorch: flat sandstone sunshade
				var shade := MeshInstance3D.new()
				var shade_mesh := BoxMesh.new(); shade_mesh.size = Vector3(8.6, 0.42, 2.6)
				shade.mesh = shade_mesh
				shade.position.y = 6.35
				shade.material_override = accent
				root.add_child(shade)
			9: # Emberfall: glowing basalt shard crown
				for shard_index in range(4):
					var shard := MeshInstance3D.new()
					var shard_mesh := PrismMesh.new(); shard_mesh.size = Vector3(0.55, 2.0 + float(shard_index % 2), 0.55)
					shard.mesh = shard_mesh
					shard.position = Vector3(-1.5 + float(shard_index), 6.8, 0.5)
					shard.material_override = accent
					root.add_child(shard)
		var title := Label3D.new()
		title.text = str(data["name"]).to_upper()
		title.font_size = 22
		title.modulate = palettes[i % palettes.size()].lightened(0.35)
		title.position = Vector3(0.0, 7.9, 0.0)
		title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		root.add_child(title)

# ---------------------------------------------------------------------------
# Arcane Spire
# ---------------------------------------------------------------------------
func _build_arcane_spire() -> void:
	_spire = _make_root("ArcaneSpire", TerrainNoise.SPIRE_CENTER, TerrainNoise.SPIRE_HEIGHT)
	_spire.add_child(BuildingKit.make_spire())
	_spawn_npc(_spire, "Archmage Lira", "mage", [
		"The Ledger-glass has been whispering about you.",
		"The first new entry in an age, and it is still being written.",
		"Magic answers those who respect it."
	], Vector2(0, 30), [[0.0, Vector2(0, 10.5)]])
	_spawn_npc(_spire, "Apprentice Kael", "mage", [
		"I only started last season...",
		"The books float if you ask nicely."
	], Vector2(0, 10.5), [[6.0, Vector2(-6.5, 6.5)], [12.0, Vector2(6.5, 6.5)], [18.0, Vector2(0.0, 8.0)]])
	_spawn_npc(_spire, "Master Ren", "swordmaster", [
		"A blade is not the path. It is the question you ask with your whole body.",
		"Bring me proof of your discipline, not tales of imagined talent.",
		"The old counter-form is dangerous. Learn to read intent before you attempt it."
	], Vector2(-10.0, -4.0), [[7.0, Vector2(-8.0, -5.5)], [13.0, Vector2(-6.0, -3.5)], [18.0, Vector2(-8.0, -5.5)]])
	_spawn_npc(_spire, "Vein Reader Yun", "spirit_master", [
		"The world is threaded with currents that cannot be seen by ordinary sight.",
		"A spiritual root is a beginning, not a destiny.",
		"Listen at the landmarks. The old techniques are scattered through the land."
	], Vector2(10.0, -4.0), [[7.0, Vector2(8.0, -5.5)], [13.0, Vector2(6.0, -3.5)], [18.0, Vector2(8.0, -5.5)]])

# ---------------------------------------------------------------------------
# Aurelian Reach — the great city of Goldvale Downs
# ---------------------------------------------------------------------------
const CITY_WALL_RADIUS: float = 80.0
const CITY_GATE_HALF_OPENING: float = 7.5

var _city_axis: Vector2 = Vector2.DOWN
var _city_side: Vector2 = Vector2.RIGHT

## City-local coordinates: `along` runs from the plaza toward the gate,
## `lateral` is the left-hand side of that approach.
func _cpoint(along: float, lateral: float) -> Vector2:
	return _city_axis * along + _city_side * lateral

func _build_aurelian_city() -> void:
	_city = _make_root("AurelianReach", TerrainNoise.CITY_CENTER, TerrainNoise.CITY_HEIGHT)
	var gate_dir: Vector2 = (TerrainNoise.VILLAGE_CENTER - TerrainNoise.CITY_CENTER).normalized()
	_city_axis = gate_dir
	_city_side = Vector2(-gate_dir.y, gate_dir.x)
	var gate_angle: float = gate_dir.angle()
	var gate_local: Vector2 = gate_dir * CITY_WALL_RADIUS
	_build_city_wall(_city, gate_angle, CITY_WALL_RADIUS, CITY_GATE_HALF_OPENING)
	_city_gatehouse(_city, gate_angle, CITY_WALL_RADIUS, CITY_GATE_HALF_OPENING, "AURELIAN REACH", "CITY OF GOLDVALE DOWNS")

	# The boulevard runs from the gate straight into the civic plaza. The school
	# and the university face each other across it so the approach stays open.
	_paving(_city, Vector2.ZERO, 22.0, 0.06)
	_city_street(_city, gate_local, Vector2.ZERO, 8.0)
	_city_street(_city, _cpoint(38.0, 0.0), _cpoint(38.0, 21.0), 5.0)
	_city_street(_city, _cpoint(38.0, 0.0), _cpoint(38.0, -21.0), 5.0)
	_city_street(_city, Vector2.ZERO, _cpoint(-40.0, 0.0), 6.0)
	_city_street(_city, _cpoint(-34.0, -34.0), _cpoint(-34.0, 34.0), 5.0)

	var fountain: Node3D = BuildingKit.make_fountain()
	_put(_city, fountain, 0, 0)
	_use(fountain, "fountain", 3.8)
	for i in range(6):
		var a: float = TAU * float(i) / 6.0
		var p := Vector2(cos(a), sin(a)) * 7.4
		var bench: Node3D = BuildingKit.make_bench()
		_put(_city, bench, p.x, p.y, atan2(p.x, p.y))
		_use(bench, "bench", 2.2)
	for i in range(12):
		var a: float = TAU * float(i) / 12.0
		_put(_city, BuildingKit.make_lamp_post(), cos(a) * 19.5, sin(a) * 19.5)
	for s in [54.0, 70.0]:
		for side in [-1.0, 1.0]:
			var lamp_at := _cpoint(s, 9.0 * side)
			_put(_city, BuildingKit.make_lamp_post(), lamp_at.x, lamp_at.y)

	# The University crowns the city's academic quarter. The Grand School now
	# stands in its own city at Highvale; here the old school hall became the
	# public library, so the quarter still has two civic fronts.
	var library_c := _cpoint(38.0, 32.0)
	var university_c := _cpoint(38.0, -32.0)
	var boulevard_mid := _cpoint(38.0, 0.0)
	_city_hall(_city, library_c, 24.0, 17.0, 6.4, "AURELIAN LIBRARY", "stone", "roof_blue", Color(0.92, 0.88, 0.78), _facing(library_c, boulevard_mid))
	_city_hall(_city, _cpoint(22.0, 50.0), 13.0, 9.0, 4.8, "", "plaster_cream", "roof_clay", Color(0.98, 0.94, 0.86), _facing(_cpoint(22.0, 50.0), _cpoint(22.0, 0.0)))
	_city_hall(_city, university_c, 34.0, 22.0, 8.8, "AURELIAN UNIVERSITY", "stone", "roof_blue", Color(0.82, 0.86, 0.96), _facing(university_c, boulevard_mid))
	var spire_at := _cpoint(38.0, -50.0)
	var university_spire: Node3D = BuildingKit.make_spire()
	_put(_city, university_spire, spire_at.x, spire_at.y, _facing(spire_at, Vector2.ZERO))
	university_spire.scale = Vector3(0.6, 0.6, 0.6)

	# Study benches and notice boards line the boulevard outside both halls.
	for s in [28.0, 38.0, 48.0]:
		for side in [-1.0, 1.0]:
			var bench_at := _cpoint(s, 21.5 * side)
			_put(_city, BuildingKit.make_bench(), bench_at.x, bench_at.y, _facing(bench_at, _cpoint(s, 0.0)))
	var school_board_at := _cpoint(24.0, 17.0)
	var school_board: Node3D = BuildingKit.make_notice_board()
	_put(_city, school_board, school_board_at.x, school_board_at.y, _facing(school_board_at, _cpoint(24.0, 0.0)))
	_use(school_board, "notice_board", 3.0)
	var university_board_at := _cpoint(24.0, -17.0)
	var university_board: Node3D = BuildingKit.make_notice_board()
	_put(_city, university_board, university_board_at.x, university_board_at.y, _facing(university_board_at, _cpoint(24.0, 0.0)))
	_use(university_board, "notice_board", 3.0)

	# Market square just inside the gate, with city smithy, well and alchemy table.
	for item in [["cloth_red", 62.0, 16.0], ["cloth_blue", 66.0, 22.0]]:
		var stall_at := _cpoint(float(item[1]), float(item[2]))
		var stall: Node3D = BuildingKit.make_market_stall(str(item[0]))
		_put(_city, stall, stall_at.x, stall_at.y, _facing(stall_at, _cpoint(float(item[1]), 0.0)))
		_use(stall, "stall", 3.0)
	for prop in [[58.0, 12.0, "barrel"], [68.0, 14.0, "crate"], [70.0, 18.0, "barrel"]]:
		var prop_at := _cpoint(float(prop[0]), float(prop[1]))
		var item: Node3D = BuildingKit.make_barrel() if str(prop[2]) == "barrel" else BuildingKit.make_crate()
		_put(_city, item, prop_at.x, prop_at.y)
		item = _loose_barrel(item) if str(prop[2]) == "barrel" else _loose_crate(item)
		_use(item, str(prop[2]), 2.2)
	var smithy_c := _cpoint(-30.0, 26.0)
	var smithy: Node3D = BuildingKit.make_smithy()
	_put(_city, smithy, smithy_c.x, smithy_c.y, _facing(smithy_c, Vector2.ZERO))
	var forge_station := CraftingStation.new()
	forge_station.station_type = "forge"
	forge_station.prompt = "Use the City Forge"
	forge_station.position = Vector3(0.5, 0.0, 1.2)
	smithy.add_child(forge_station)
	var well_at := _cpoint(-24.0, -14.0)
	var well: Node3D = BuildingKit.make_well()
	_put(_city, well, well_at.x, well_at.y)
	_use(well, "well", 3.1)
	var alch_c := _cpoint(10.0, -30.0)
	var alch: Node3D = BuildingKit.make_alchemy_table()
	_put(_city, alch, alch_c.x, alch_c.y, _facing(alch_c, university_c))
	var alch_station := CraftingStation.new()
	alch_station.station_type = "alchemy"
	alch_station.prompt = "Use the University Alchemy Table"
	alch_station.position = Vector3(1.0, 0.0, 1.1)
	alch.add_child(alch_station)

	# Homes fill the ring between the institutions, facing the civic centre.
	# [along, lateral, width, depth, wall height, wall, roof, tint]
	var houses: Array = [
		[-54.0, 10.0, 7.0, 6.0, 3.2, "plaster_yellow", "roof_orange", Color(1, 1, 1)],
		[-50.0, -26.0, 6.4, 5.4, 3.0, "plaster_white", "roof_slate", Color(0.96, 0.93, 0.88)],
		[-26.0, 46.0, 6.6, 5.6, 3.3, "plaster_rose", "roof_clay", Color(1, 0.97, 0.94)],
		[-14.0, -52.0, 5.8, 5.0, 2.9, "plaster_sage", "thatch", Color(0.98, 0.95, 0.9)],
		[6.0, 60.0, 7.2, 6.2, 3.5, "plaster_blue", "roof_blue", Color(1, 1, 1)],
		[-40.0, 38.0, 6.4, 5.4, 3.1, "plaster_peach", "roof_green", Color(1, 1, 1)],
		[8.0, -60.0, 7.0, 5.8, 3.4, "plaster_cream", "roof_orange", Color(0.97, 0.94, 0.9)],
		[60.0, -30.0, 6.0, 5.2, 3.0, "plaster_rose", "roof_brown", Color(1, 0.96, 0.92)],
		[64.0, -14.0, 6.0, 5.0, 2.9, "plaster_yellow", "thatch", Color(1, 1, 1)],
		[-62.0, -6.0, 7.4, 6.0, 3.4, "plaster_blue", "roof_slate", Color(1, 1, 1)],
		[-20.0, 64.0, 6.4, 5.4, 3.1, "plaster_sage", "roof_clay", Color(0.98, 0.95, 0.9)],
		[-58.0, 28.0, 6.8, 5.6, 3.2, "plaster_peach", "roof_blue", Color(1, 0.97, 0.94)],
	]
	for h in houses:
		var hp := _cpoint(float(h[0]), float(h[1]))
		var house: Node3D = BuildingKit.make_house(h[2], h[3], h[4], h[5], h[6], h[7], int(absf(hp.x * 13.0 + hp.y * 29.0)) + 1)
		_put(_city, house, hp.x, hp.y, _facing(hp, Vector2.ZERO))

	# Citizens and the two heads of the university. The Grand School's own
	# faculty live in Highvale.
	_spawn_npc(_city, "Rector Maelis", "scholar", [
		"Aurelian University does not teach answers. It teaches better questions.",
		"Advanced cultivation, the elemental affinities, ancient history — the deep studies live here.",
		"Come back when you are old enough to carry them, and stubborn enough to keep them."
	], _cpoint(28.0, 0.0), [[6.5, _cpoint(28.0, -24.0)], [10.0, _cpoint(31.0, -22.0)], [13.5, _cpoint(27.0, -26.0)], [17.5, _cpoint(29.0, -25.0)], [21.0, _cpoint(28.0, -24.0), true]])
	_spawn_npc(_city, "Professor Dain", "scholar", [
		"The tower is older than the city's walls. Some of what it knows is still being written down.",
		"Study, observe, and test the theory. The three together are worth more than any one."
	], _cpoint(46.0, 0.0), [[7.0, _cpoint(46.0, -28.0)], [11.5, _cpoint(48.0, -26.0)], [15.0, _cpoint(44.0, -29.0)], [20.5, _cpoint(46.0, -28.0), true]])
	_spawn_npc(_city, "Captain Sorel", "guard", [
		"Keep your weapons sheathed inside the walls and you will have no trouble from me.",
		"The road from Elyndor is long. Most who reach Aurelian Reach have already earned the right to be here."
	], _cpoint(80.0, 0.0), [[6.0, _cpoint(70.0, -8.0)], [9.0, _cpoint(66.0, -6.0)], [13.0, _cpoint(72.0, -10.0)], [18.0, _cpoint(68.0, -8.0)], [21.0, _cpoint(70.0, -8.0), true]])
	_spawn_npc(_city, "Merchant Odo", "merchant", [
		"Silk from the coast, ore from the eastern hills, and gossip from everywhere in between.",
		"A city this far out survives on trade. Buy something and keep the road worth walking."
	], _cpoint(62.0, 0.0), [[7.0, _cpoint(62.0, 18.0)], [12.0, _cpoint(60.0, 20.0)], [17.0, _cpoint(64.0, 17.0)]])
	_spawn_npc(_city, "Beron the City Smith", "villager", [
		"The university buys more iron than the whole village of Elyndor.",
		"Bring your own ore and I will not ask where it came from."
	], _cpoint(-26.0, 0.0), [[7.0, _cpoint(-26.0, 24.0)], [12.0, _cpoint(-28.0, 22.0)], [17.0, _cpoint(-24.0, 25.0)]])
	_spawn_npc(_city, "Archivist Selene", "villager", [
		"Every student's name is recorded here, from the first chancellor to the last arrival.",
		"Yours is not written yet. That is usually a good sign."
	], _cpoint(14.0, 0.0), [[7.0, _cpoint(14.0, -20.0)], [11.0, _cpoint(16.0, -18.0)], [16.0, _cpoint(13.0, -22.0)]])
	var tree_a := _cpoint(14.0, 30.0)
	var tree_b := _cpoint(-10.0, -34.0)
	var tree_c := _cpoint(-44.0, 20.0)
	var tree_d := _cpoint(50.0, -20.0)
	_tree(_city, tree_a.x, tree_a.y, "broadleaf", 1.35)
	_tree(_city, tree_b.x, tree_b.y, "broadleaf", 1.25)
	_tree(_city, tree_c.x, tree_c.y, "broadleaf", 1.2)
	_tree(_city, tree_d.x, tree_d.y, "broadleaf", 1.15)

# ---------------------------------------------------------------------------
# Highvale — the Grand School's city, smaller than Aurelian Reach
# ---------------------------------------------------------------------------
const HIGHVALE_WALL_RADIUS: float = 60.0
const HIGHVALE_GATE_OPENING: float = 6.0

func _build_highvale_city() -> void:
	_highvale = _make_root("Highvale", TerrainNoise.HIGHVALE_CENTER, TerrainNoise.HIGHVALE_HEIGHT)
	var approach := Vector2(TerrainNoise.HIGHVALE_CENTER.x, TerrainNoise.HIGHVALE_CENTER.y - 105.0)
	var gate_dir: Vector2 = (approach - TerrainNoise.HIGHVALE_CENTER).normalized()
	_city_axis = gate_dir
	_city_side = Vector2(-gate_dir.y, gate_dir.x)
	var gate_angle: float = gate_dir.angle()
	var gate_local: Vector2 = gate_dir * HIGHVALE_WALL_RADIUS
	_build_city_wall(_highvale, gate_angle, HIGHVALE_WALL_RADIUS, HIGHVALE_GATE_OPENING)
	_city_gatehouse(_highvale, gate_angle, HIGHVALE_WALL_RADIUS, HIGHVALE_GATE_OPENING, "HIGHVALE", "SEAT OF THE GRAND SCHOOL")

	# One broad approach, one civic plaza, and a short spine up to the school.
	_paving(_highvale, Vector2.ZERO, 17.0, 0.06)
	_city_street(_highvale, gate_local, Vector2.ZERO, 7.0)
	_city_street(_highvale, Vector2.ZERO, _cpoint(-22.0, 0.0), 5.2)
	_city_street(_highvale, _cpoint(34.0, -32.0), _cpoint(34.0, 32.0), 4.0)

	var fountain: Node3D = BuildingKit.make_fountain()
	_put(_highvale, fountain, 0, 0)
	_use(fountain, "fountain", 3.8)
	for i in range(4):
		var a: float = TAU * float(i) / 4.0 + PI * 0.25
		var p := Vector2(cos(a), sin(a)) * 6.8
		var bench: Node3D = BuildingKit.make_bench()
		_put(_highvale, bench, p.x, p.y, atan2(p.x, p.y))
		_use(bench, "bench", 2.2)
	for i in range(10):
		var a: float = TAU * float(i) / 10.0
		_put(_highvale, BuildingKit.make_lamp_post(), cos(a) * 20.5, sin(a) * 20.5)

	# The Grand School closes the view from the gate. The library and the
	# scholars' hall flank the square but stay below the school's roofline.
	var school_c := _cpoint(-34.0, 0.0)
	var plaza_edge := _cpoint(-10.0, 0.0)
	_city_hall(_highvale, school_c, 28.0, 19.0, 7.2, "GRAND SCHOOL OF HIGHVALE", "stone", "roof_blue", Color(0.94, 0.9, 0.8), _facing(school_c, plaza_edge))
	var library_c := _cpoint(-8.0, 28.0)
	_city_hall(_highvale, library_c, 15.0, 10.0, 4.6, "HIGHVALE LIBRARY", "stone", "roof_clay", Color(0.96, 0.92, 0.84), _facing(library_c, Vector2.ZERO))
	var dorm_c := _cpoint(-8.0, -28.0)
	_city_hall(_highvale, dorm_c, 16.0, 10.0, 4.4, "SCHOLARS' HALL", "plaster_cream", "roof_brown", Color(0.97, 0.94, 0.88), _facing(dorm_c, Vector2.ZERO))

	for s in [12.0, 22.0]:
		for side in [-1.0, 1.0]:
			var bench_at := _cpoint(s, 13.5 * side)
			_put(_highvale, BuildingKit.make_bench(), bench_at.x, bench_at.y, _facing(bench_at, _cpoint(s, 0.0)))
	var board_at := _cpoint(-8.0, 13.0)
	var board: Node3D = BuildingKit.make_notice_board()
	_put(_highvale, board, board_at.x, board_at.y, _facing(board_at, Vector2.ZERO))
	_use(board, "notice_board", 3.0)

	# A market of two stalls, plus the well and an alchemy bench for students.
	for item in [["cloth_blue", 42.0, 14.0], ["cloth_red", 44.0, 22.0]]:
		var stall_at := _cpoint(float(item[1]), float(item[2]))
		var stall: Node3D = BuildingKit.make_market_stall(str(item[0]))
		_put(_highvale, stall, stall_at.x, stall_at.y, _facing(stall_at, _cpoint(float(item[1]), 0.0)))
		_use(stall, "stall", 3.0)
	for prop in [[46.0, 10.0, "barrel"], [48.0, 18.0, "crate"]]:
		var prop_at := _cpoint(float(prop[0]), float(prop[1]))
		var item: Node3D = BuildingKit.make_barrel() if str(prop[2]) == "barrel" else BuildingKit.make_crate()
		_put(_highvale, item, prop_at.x, prop_at.y)
		item = _loose_barrel(item) if str(prop[2]) == "barrel" else _loose_crate(item)
		_use(item, str(prop[2]), 2.2)
	var well_at := _cpoint(30.0, -16.0)
	var well: Node3D = BuildingKit.make_well()
	_put(_highvale, well, well_at.x, well_at.y)
	_use(well, "well", 3.1)
	var alch_c := _cpoint(4.0, 24.0)
	var alch: Node3D = BuildingKit.make_alchemy_table()
	_put(_highvale, alch, alch_c.x, alch_c.y, _facing(alch_c, school_c))
	var alch_station := CraftingStation.new()
	alch_station.station_type = "alchemy"
	alch_station.prompt = "Use the School Alchemy Bench"
	alch_station.position = Vector3(1.0, 0.0, 1.1)
	alch.add_child(alch_station)

	# Homes fill the ring between the school and the wall.
	# [along, lateral, width, depth, wall height, wall, roof, tint]
	var houses: Array = [
		[46.0, -30.0, 6.6, 5.6, 3.2, "plaster_cream", "roof_clay", Color(1, 1, 1)],
		[48.0, 26.0, 6.4, 5.4, 3.0, "plaster_white", "roof_brown", Color(0.96, 0.93, 0.88)],
		[10.0, 46.0, 6.8, 5.8, 3.3, "plaster_rose", "roof_clay", Color(1, 0.97, 0.94)],
		[12.0, -46.0, 6.0, 5.2, 3.0, "plaster_cream", "roof_brown", Color(0.98, 0.95, 0.9)],
		[-8.0, 50.0, 7.0, 6.0, 3.4, "plaster_blue", "roof_blue", Color(1, 1, 1)],
		[-10.0, -48.0, 6.2, 5.4, 3.1, "plaster_white", "roof_clay", Color(1, 1, 1)],
		[30.0, 40.0, 6.6, 5.6, 3.2, "plaster_cream", "roof_brown", Color(0.97, 0.94, 0.9)],
		[32.0, -42.0, 6.0, 5.2, 3.0, "plaster_rose", "roof_clay", Color(1, 0.96, 0.92)],
		[-44.0, 26.0, 6.4, 5.4, 3.1, "plaster_white", "roof_brown", Color(1, 1, 1)],
		[-44.0, -28.0, 6.8, 5.6, 3.2, "plaster_blue", "roof_blue", Color(1, 1, 1)],
		[-54.0, 8.0, 6.0, 5.2, 3.0, "plaster_cream", "roof_clay", Color(0.98, 0.95, 0.9)],
		[-54.0, -10.0, 6.2, 5.4, 3.1, "plaster_rose", "roof_brown", Color(1, 0.97, 0.94)],
	]
	for h in houses:
		var hp := _cpoint(float(h[0]), float(h[1]))
		var house: Node3D = BuildingKit.make_house(h[2], h[3], h[4], h[5], h[6], h[7], int(absf(hp.x * 17.0 + hp.y * 41.0)) + 1)
		_put(_highvale, house, hp.x, hp.y, _facing(hp, Vector2.ZERO))

	# Faculty, staff and townsfolk. The Chancellor still teaches the widest
	# curriculum in the realm; she simply does it from Highvale now.
	_spawn_npc(_highvale, "Chancellor Vey", "scholar", [
		"Welcome to Highvale, and to the Grand School. Every trade and every letter begins here.",
		"We teach the widest curriculum in the realm — if you can name it, some hall here studies it.",
		"Enrol, and the school will open disciplines you could not have found alone."
	], _cpoint(-16.0, 0.0), [[6.5, _cpoint(-18.0, 0.0)], [9.5, _cpoint(-26.0, 4.0)], [13.0, _cpoint(-14.0, 6.0)], [17.0, _cpoint(-24.0, 2.0)], [21.0, _cpoint(-16.0, 0.0), true]])
	_spawn_npc(_highvale, "Professor Orla", "scholar", [
		"Chancellor Vey keeps the curriculum. I keep the students from sleeping through it.",
		"Practice what you are taught. A lesson remembered is not yet a skill earned."
	], _cpoint(-22.0, 8.0), [[7.0, _cpoint(-22.0, 9.0)], [11.0, _cpoint(-18.0, 12.0)], [15.0, _cpoint(-26.0, 10.0)], [20.5, _cpoint(-22.0, 9.0), true]])
	_spawn_npc(_highvale, "Novice Tamsin", "scholar", [
		"I came for the letters and stayed for the library. There is always another shelf.",
		"Students here come from every road. Nobody asks what you were before Highvale."
	], _cpoint(-8.0, -9.0), [[7.0, _cpoint(-8.0, -9.0)], [11.0, _cpoint(-4.0, -12.0)], [15.0, _cpoint(-12.0, -7.0)], [20.5, _cpoint(-8.0, -9.0), true]])
	_spawn_npc(_highvale, "Groundskeeper Pell", "villager", [
		"The school's roofs are slate and its paths are cobble, but the gardens still need a man with a rake.",
		"Students trample the beds every spring. I plant them again every spring."
	], _cpoint(-30.0, -16.0), [[6.0, _cpoint(-30.0, -16.0)], [10.0, _cpoint(-26.0, -18.0)], [14.0, _cpoint(-34.0, -13.0)], [21.0, _cpoint(-30.0, -16.0), true]])
	_spawn_npc(_highvale, "Captain Ardin", "guard", [
		"Highvale's wall is smaller than Aurelian's, but the road is watched all the same.",
		"Scholars bring books, merchants bring coin, and both bring trouble. Keep your weapon sheathed."
	], _cpoint(52.0, 0.0), [[6.0, _cpoint(48.0, -6.0)], [9.0, _cpoint(44.0, -4.0)], [13.0, _cpoint(49.0, -8.0)], [18.0, _cpoint(46.0, -6.0)], [21.0, _cpoint(48.0, -6.0), true]])
	_spawn_npc(_highvale, "Merchant Sable", "merchant", [
		"Paper, ink, lamp oil and a little of everything the students forget to bring.",
		"Trade follows the school. Where else would a merchant find so many people who need books?"
	], _cpoint(38.0, 8.0), [[7.0, _cpoint(38.0, 9.0)], [12.0, _cpoint(42.0, 12.0)], [17.0, _cpoint(36.0, 11.0)]])

	var tree_a := _cpoint(26.0, 24.0)
	var tree_b := _cpoint(-42.0, 20.0)
	var tree_c := _cpoint(50.0, -12.0)
	var tree_d := _cpoint(-8.0, -52.0)
	_tree(_highvale, tree_a.x, tree_a.y, "broadleaf", 1.3)
	_tree(_highvale, tree_b.x, tree_b.y, "broadleaf", 1.2)
	_tree(_highvale, tree_c.x, tree_c.y, "broadleaf", 1.25)
	_tree(_highvale, tree_d.x, tree_d.y, "broadleaf", 1.15)


func _build_city_wall(root: Node3D, gate_angle: float, wall_radius: float = CITY_WALL_RADIUS, gate_half_opening: float = CITY_GATE_HALF_OPENING) -> void:
	# The ring starts and ends exactly at the gate, so the gatehouse towers sit
	# flush against both wall ends instead of leaving an uneven notch.
	var segments := 32
	var half_gap: float = asin(gate_half_opening / wall_radius)
	var span: float = TAU - half_gap * 2.0
	for i in range(segments):
		var a0: float = gate_angle + half_gap + span * float(i) / float(segments)
		var a1: float = gate_angle + half_gap + span * float(i + 1) / float(segments)
		_city_wall_segment(root, Vector2(cos(a0), sin(a0)) * wall_radius, Vector2(cos(a1), sin(a1)) * wall_radius, 5.2, 1.25)

func _city_gatehouse(root: Node3D, gate_angle: float, wall_radius: float = CITY_WALL_RADIUS, gate_half_opening: float = CITY_GATE_HALF_OPENING, title_text: String = "AURELIAN REACH", subtitle_text: String = "CITY OF GOLDVALE DOWNS") -> void:
	var outward := Vector2(cos(gate_angle), sin(gate_angle))
	var tangent := Vector2(-sin(gate_angle), cos(gate_angle))
	var gate_pos := outward * wall_radius
	var tower_offset: float = gate_half_opening + 2.6
	for side in [-1.0, 1.0]:
		_city_tower(root, gate_pos + tangent * tower_offset * side + outward * 0.7, 10.0, 3.2)

	var lintel_len: float = tower_offset * 2.0 + 3.0
	var lintel := StaticBody3D.new()
	lintel.collision_layer = Constants.LAYER_WORLD
	lintel.collision_mask = 0
	lintel.position = Vector3(gate_pos.x + outward.x * 0.4, 7.5, gate_pos.y + outward.y * 0.4)
	lintel.rotation.y = atan2(tangent.x, tangent.y)
	var beam := MeshInstance3D.new()
	var beam_mesh := BoxMesh.new()
	beam_mesh.size = Vector3(3.4, 2.2, lintel_len)
	beam.mesh = beam_mesh
	beam.material_override = BuildingKit.get_material("stone")
	lintel.add_child(beam)
	var lintel_collision := CollisionShape3D.new()
	var lintel_shape := BoxShape3D.new()
	lintel_shape.size = Vector3(3.4, 2.2, lintel_len)
	lintel_collision.shape = lintel_shape
	lintel.add_child(lintel_collision)
	for offset in [-6.0, 0.0, 6.0]:
		var merlon := MeshInstance3D.new()
		var merlon_mesh := BoxMesh.new()
		merlon_mesh.size = Vector3(3.8, 0.8, 1.2)
		merlon.mesh = merlon_mesh
		merlon.position = Vector3(0.0, 1.5, offset)
		merlon.material_override = BuildingKit.get_material("stone")
		lintel.add_child(merlon)
	root.add_child(lintel)

	var title := Label3D.new()
	title.text = title_text
	title.font_size = 80
	title.pixel_size = 0.02
	title.modulate = Color(1.0, 0.84, 0.42)
	title.outline_size = 16
	title.outline_modulate = Color(0.08, 0.06, 0.04)
	title.position = Vector3(gate_pos.x + outward.x * 0.9, 11.3, gate_pos.y + outward.y * 0.9)
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(title)
	var subtitle := Label3D.new()
	subtitle.text = subtitle_text
	subtitle.font_size = 40
	subtitle.pixel_size = 0.012
	subtitle.modulate = Color(0.92, 0.88, 0.76)
	subtitle.outline_size = 8
	subtitle.outline_modulate = Color(0.08, 0.06, 0.04)
	subtitle.position = Vector3(gate_pos.x + outward.x, 10.0, gate_pos.y + outward.y)
	subtitle.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	root.add_child(subtitle)

func _city_wall_segment(root: Node3D, a: Vector2, b: Vector2, height: float, thickness: float) -> void:
	var mid: Vector2 = (a + b) * 0.5
	var dir: Vector2 = b - a
	var body := StaticBody3D.new()
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = Vector3(mid.x, height * 0.5, mid.y)
	body.rotation.y = atan2(dir.x, dir.y)
	var length: float = dir.length() + 0.35
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(thickness, height, length)
	mesh.mesh = box
	mesh.material_override = BuildingKit.get_material("stone")
	body.add_child(mesh)
	var cap := MeshInstance3D.new()
	var cap_box := BoxMesh.new()
	cap_box.size = Vector3(thickness + 0.45, 0.28, length + 0.35)
	cap.mesh = cap_box
	cap.position.y = height * 0.5 + 0.14
	cap.material_override = BuildingKit.get_material("stone")
	body.add_child(cap)
	for offset in [-length * 0.34, 0.0, length * 0.34]:
		var merlon := MeshInstance3D.new()
		var merlon_box := BoxMesh.new()
		merlon_box.size = Vector3(thickness * 0.9, 0.9, 1.1)
		merlon.mesh = merlon_box
		merlon.position = Vector3(0.0, height * 0.5 + 0.72, offset)
		merlon.material_override = BuildingKit.get_material("stone")
		body.add_child(merlon)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(thickness, height, length)
	collision.shape = shape
	body.add_child(collision)
	root.add_child(body)

func _city_tower(root: Node3D, p: Vector2, height: float, radius: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = Vector3(p.x, 0.0, p.y)
	var tower := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.92
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 14
	tower.mesh = mesh
	tower.position.y = height * 0.5
	tower.material_override = BuildingKit.get_material("stone")
	body.add_child(tower)
	var roof := MeshInstance3D.new()
	var roof_mesh := CylinderMesh.new()
	roof_mesh.top_radius = 0.0
	roof_mesh.bottom_radius = radius * 1.35
	roof_mesh.height = 2.6
	roof_mesh.radial_segments = 14
	roof.mesh = roof_mesh
	roof.position.y = height + 1.3
	roof.material_override = BuildingKit.get_material("roof_blue")
	body.add_child(roof)
	var collision := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	collision.shape = shape
	collision.position.y = height * 0.5
	body.add_child(collision)
	BuildingKit.add_light(body, Vector3(0.0, 4.2, 0.0), Color(1.0, 0.68, 0.3), 2.4, 12.0, 0.08)
	root.add_child(body)

func _city_hall(root: Node3D, p: Vector2, w: float, d: float, wall_h: float, title: String, wall_mat: String, roof_mat: String, tint: Color, yaw: float) -> Node3D:
	var hall: Node3D = BuildingKit.make_house(w, d, wall_h, wall_mat, roof_mat, tint, int(absf(p.x * 23.0 + p.y * 37.0 + w * 11.0)) + 1)
	_put(root, hall, p.x, p.y, yaw)
	var front_z: float = d * 0.5 + 1.8
	var column_h: float = wall_h * 0.82
	for cx in [-w * 0.31, -w * 0.11, w * 0.11, w * 0.31]:
		var column := StaticBody3D.new()
		column.collision_layer = Constants.LAYER_WORLD
		column.collision_mask = 0
		column.position = Vector3(cx, 0.0, front_z)
		var shaft := MeshInstance3D.new()
		var shaft_mesh := CylinderMesh.new()
		shaft_mesh.top_radius = 0.36
		shaft_mesh.bottom_radius = 0.46
		shaft_mesh.height = column_h
		shaft_mesh.radial_segments = 12
		shaft.mesh = shaft_mesh
		shaft.position.y = column_h * 0.5
		shaft.material_override = BuildingKit.get_material("stone")
		column.add_child(shaft)
		var foot := MeshInstance3D.new()
		var foot_mesh := BoxMesh.new()
		foot_mesh.size = Vector3(1.15, 0.3, 1.15)
		foot.mesh = foot_mesh
		foot.position.y = 0.15
		foot.material_override = BuildingKit.get_material("stone")
		column.add_child(foot)
		var column_collision := CollisionShape3D.new()
		var column_shape := CylinderShape3D.new()
		column_shape.radius = 0.46
		column_shape.height = column_h
		column_collision.shape = column_shape
		column_collision.position.y = column_h * 0.5
		column.add_child(column_collision)
		hall.add_child(column)
	var slab := StaticBody3D.new()
	slab.collision_layer = Constants.LAYER_WORLD
	slab.collision_mask = 0
	slab.position = Vector3(0.0, column_h + 0.25, front_z)
	var slab_mesh := MeshInstance3D.new()
	var slab_box := BoxMesh.new()
	slab_box.size = Vector3(w * 0.82, 0.5, 3.8)
	slab_mesh.mesh = slab_box
	slab_mesh.material_override = BuildingKit.get_material("stone")
	slab.add_child(slab_mesh)
	var slab_collision := CollisionShape3D.new()
	var slab_shape := BoxShape3D.new()
	slab_shape.size = Vector3(w * 0.82, 0.5, 3.8)
	slab_collision.shape = slab_shape
	slab.add_child(slab_collision)
	hall.add_child(slab)
	var steps := MeshInstance3D.new()
	var steps_mesh := BoxMesh.new()
	steps_mesh.size = Vector3(w * 0.7, 0.3, 1.6)
	steps.mesh = steps_mesh
	steps.position = Vector3(0.0, 0.15, front_z + 2.4)
	steps.material_override = BuildingKit.get_material("stone")
	hall.add_child(steps)
	if title != "":
		var sign := Label3D.new()
		sign.text = title
		sign.font_size = 72
		sign.pixel_size = 0.016
		sign.modulate = Color(1.0, 0.86, 0.46)
		sign.outline_size = 10
		sign.outline_modulate = Color(0.08, 0.07, 0.05)
		# Sit clear of the portico roof: a billboard tucked under the eaves is
		# clipped by the overhang whenever the hall is seen at an angle.
		sign.position = Vector3(0.0, column_h + 1.0, front_z + 2.4)
		sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		hall.add_child(sign)
	return hall

func _paving(root: Node3D, p: Vector2, radius: float, lift: float) -> void:
	# A CylinderMesh cap's UVs are normalised 0..1 across the whole disc, so the cobble
	# shader's voronoi is stretched to the plaza's diameter and a 44 m square reads as
	# one flat grey sett. MeshKit emits metre-space UVs, so setts keep real size.
	var b := MeshBatch.new()
	MeshKit.cylinder_at(b.surface("cobble"), Vector3(p.x, lift - 0.06, p.y), radius, radius, 0.12, 40)
	var disc := MeshInstance3D.new()
	disc.mesh = b.commit(BuildingKit.get_material)
	root.add_child(disc)

func _city_street(root: Node3D, a: Vector2, b: Vector2, width: float) -> void:
	var mid: Vector2 = (a + b) * 0.5
	var dir: Vector2 = b - a
	# Same metre-space UV reason as _paving: a BoxMesh's 0..1 face UVs smear a 70 m
	# avenue into a single stretched cobble smudge.
	var batch := MeshBatch.new()
	var yaw: float = atan2(dir.x, dir.y)
	MeshKit.box(batch.surface("cobble"), Transform3D(Basis(Vector3.UP, yaw), Vector3(mid.x, 0.055, mid.y)), Vector3(width, 0.1, dir.length()))
	var lane := MeshInstance3D.new()
	lane.mesh = batch.commit(BuildingKit.get_material)
	root.add_child(lane)

func _spawn_npc(root: Node3D, npc_name: String, role: String, lines: Array, look_at: Vector2, routine: Array) -> void:
	var npc: NPC = NPC_SCENE.instantiate()
	npc.npc_name = npc_name
	npc.role = role
	npc.dialogue_lines = PackedStringArray(lines)
	var sched: Array = []
	for r in routine:
		var lp: Vector2 = r[1]
		sched.append({"h": float(r[0]), "pos": Vector2(root.position.x + lp.x, root.position.z + lp.y), "sleep": r.size() > 2 and bool(r[2])})
	npc.schedule = sched
	npc.free_will = true
	npc.home_center = Vector3(root.position.x + routine[0][1].x, root.position.y, root.position.z + routine[0][1].y)
	npc.wander_radius = 18.0
	var first: Vector2 = routine[0][1]
	npc.look_target = Vector2(root.position.x + look_at.x, root.position.z + look_at.y)
	npc.has_look_target = true
	_put(root, npc, first.x, first.y, _look_yaw(first, look_at))
