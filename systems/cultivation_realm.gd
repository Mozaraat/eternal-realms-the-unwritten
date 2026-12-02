# The Immortal Peaks: the cultivation realm where the six sects keep their compounds.
# It floats far outside the mortal map so sect life never intrudes on the starter
# region. The only way in is the sealed gate beside the Arcane Spire.
extends Node3D
class_name CultivationRealm

const NPC_SCENE = preload("res://scenes/npc.tscn")

const ORIGIN: Vector3 = Vector3(2600.0, 430.0, -2600.0)
const PLATFORM_RADIUS: float = 74.0
const COMPOUND_RADIUS: float = 46.0
const ARRIVAL_RADIUS: float = 58.0
const MORTAL_GATE_OFFSET: Vector2 = Vector2(14.0, 0.0)

const SECTS: Array[Dictionary] = [
	{"id":"azure_sword_hall", "name":"Azure Sword Hall", "master":"Master Shen Rui", "region":"Elyndor Heartlands", "tint":Color(0.30,0.55,0.92), "role":"Sword Intent"},
	{"id":"crimson_pavilion", "name":"Crimson Phoenix Pavilion", "master":"Elder Yan Huo", "region":"Ashen Reach", "tint":Color(0.88,0.25,0.16), "role":"Crimson Flame"},
	{"id":"stillwater_monastery", "name":"Stillwater Monastery", "master":"Abbess Lian", "region":"Misty Basin", "tint":Color(0.22,0.68,0.78), "role":"Azure Tide"},
	{"id":"stormspire_order", "name":"Stormspire Order", "master":"Lord Qiao Lei", "region":"Thunder Peaks", "tint":Color(0.65,0.52,0.95), "role":"Storm Vein"},
	{"id":"veiled_moon_covenant", "name":"Veiled Moon Covenant", "master":"Warden Yue", "region":"Whispering Wilds", "tint":Color(0.40,0.38,0.62), "role":"Shadow Step"},
	{"id":"rootbound_circle", "name":"Rootbound Circle", "master":"Grandmother Moss", "region":"Elderwood", "tint":Color(0.30,0.62,0.34), "role":"Nature Harmony"}
]

const OWNER_PALETTE: Dictionary = {
	"azure_sword_hall": Color(0.22,0.48,0.95),
	"crimson_pavilion": Color(0.88,0.24,0.19),
	"stillwater_monastery": Color(0.18,0.65,0.78),
	"stormspire_order": Color(0.62,0.45,0.92),
	"veiled_moon_covenant": Color(0.36,0.32,0.58),
	"rootbound_circle": Color(0.28,0.62,0.32)
}

var _terrain: TerrainNoise
var _built: bool = false
var _player_in_realm: bool = false
var _return_point: Vector3 = Vector3.ZERO
var _realm_root: Node3D
var _occupancy_clock: float = 0.0

func _ready() -> void:
	_terrain = TerrainNoise.new(GameManager.world_seed)
	_build_mortal_gate()

func _process(delta: float) -> void:
	# The peaks only exist on screen while a cultivator is up there. Once the
	# realm is built, leaving it hides and stops the whole subtree instead of
	# paying to render and simulate empty sect compounds far above the map.
	_occupancy_clock -= delta
	if _occupancy_clock <= 0.0:
		_occupancy_clock = 1.0
		_sync_occupancy()
	if not _player_in_realm:
		return
	var player: Node3D = GameManager.player
	if player == null or not is_instance_valid(player):
		_resume_streaming()
		return
	# Death, respawn or any non-gate teleport ends the visit. Never leave the
	# overworld's chunk streaming disabled once the player is back outside.
	var here := Vector2(player.global_position.x, player.global_position.z)
	var center := Vector2(ORIGIN.x, ORIGIN.z)
	if here.distance_to(center) > 360.0 or player.global_position.y < ORIGIN.y - 160.0:
		_resume_streaming()

func use_portal(player: Node3D, returning: bool) -> void:
	if returning:
		_leave_realm(player)
		return
	if not CultivationDiscovery.is_cultivation_unlocked():
		EventBus.toast.emit("The Immortal Gate is sealed. Awaken a cultivation method before the peaks will answer.", "warning")
		return
	_enter_realm(player)

func _enter_realm(player: Node3D) -> void:
	if player == null or not is_instance_valid(player):
		return
	_ensure_built()
	_set_realm_active(true)
	_return_point = player.global_position
	var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
	if cm != null:
		cm.set_streaming_enabled(false)
	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO
	player.global_position = ORIGIN + Vector3(0.0, 1.4, ARRIVAL_RADIUS)
	_player_in_realm = true
	EventBus.toast.emit("You step onto the Immortal Peaks. The mortal air falls away.", "discovery")
	EventBus.activity.emit("Entered the cultivation realm through the Spire gate", "discovery")

func _leave_realm(player: Node3D) -> void:
	if player == null or not is_instance_valid(player):
		return
	if player is CharacterBody3D:
		player.velocity = Vector3.ZERO
	var destination: Vector3 = _return_point
	if destination == Vector3.ZERO:
		destination = Vector3(
			TerrainNoise.SPIRE_CENTER.x + MORTAL_GATE_OFFSET.x,
			TerrainNoise.SPIRE_HEIGHT + 0.4,
			TerrainNoise.SPIRE_CENTER.y + MORTAL_GATE_OFFSET.y)
	player.global_position = destination + Vector3(0.0, 0.4, 0.0)
	_resume_streaming()
	EventBus.toast.emit("The peaks recede. You return to the mortal world.", "info")
	EventBus.activity.emit("Returned from the cultivation realm", "discovery")

func _resume_streaming() -> void:
	_player_in_realm = false
	_sync_occupancy()
	var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
	if cm != null:
		cm.set_streaming_enabled(true)

## A player node sitting on or above the peaks counts as an occupant, so a
## remote cultivator keeps the realm alive even when the local player is below.
func _realm_occupied() -> bool:
	for node in get_tree().get_nodes_in_group("player"):
		var actor: Node3D = node as Node3D
		if actor == null or not is_instance_valid(actor):
			continue
		var flat := Vector2(actor.global_position.x, actor.global_position.z)
		if flat.distance_to(Vector2(ORIGIN.x, ORIGIN.z)) < 360.0 \
				and actor.global_position.y > ORIGIN.y - 160.0:
			return true
	return false

func _sync_occupancy() -> void:
	if not _built or _realm_root == null or not is_instance_valid(_realm_root):
		return
	var occupied := _realm_occupied()
	if _realm_root.visible != occupied:
		_set_realm_active(occupied)

func _set_realm_active(active: bool) -> void:
	if _realm_root == null or not is_instance_valid(_realm_root):
		return
	_realm_root.visible = active
	_realm_root.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED

# ---------------------------------------------------------------------------
# Mortal gate (lives beside the Arcane Spire)
# ---------------------------------------------------------------------------
func _build_mortal_gate() -> void:
	var gate_x: float = TerrainNoise.SPIRE_CENTER.x + MORTAL_GATE_OFFSET.x
	var gate_z: float = TerrainNoise.SPIRE_CENTER.y + MORTAL_GATE_OFFSET.y
	var ground: float = _terrain.get_height(gate_x, gate_z)
	var root := Node3D.new()
	root.name = "ImmortalGate"
	root.position = Vector3(gate_x, ground, gate_z)
	add_child(root)
	_build_arch(root, Color(0.55, 0.42, 0.95))
	var title := Label3D.new()
	title.text = "IMMORTAL PEAKS"
	title.font_size = 40
	title.pixel_size = 0.006
	title.position = Vector3(0.0, 6.4, 0.0)
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	title.no_depth_test = true
	title.modulate = Color(0.86, 0.80, 1.0)
	root.add_child(title)
	var subtitle := Label3D.new()
	subtitle.text = "CULTIVATION GATE  •  SEALED TO THE UNREFINED"
	subtitle.font_size = 20
	subtitle.pixel_size = 0.005
	subtitle.position = Vector3(0.0, 5.4, 0.0)
	subtitle.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	subtitle.no_depth_test = true
	subtitle.modulate = Color(0.72, 0.68, 0.86)
	root.add_child(subtitle)
	var portal := RealmPortal.new()
	portal.realm = self
	portal.returning = false
	portal.interact_range = 5.0
	portal.position = Vector3(0.0, 0.0, -1.8)
	root.add_child(portal)

# ---------------------------------------------------------------------------
# Realm construction (lazy: only when a cultivator first steps through)
# ---------------------------------------------------------------------------
func _ensure_built() -> void:
	if _built:
		return
	_built = true
	var realm_root := Node3D.new()
	realm_root.name = "ImmortalPeaks"
	realm_root.position = ORIGIN
	realm_root.visible = false
	realm_root.process_mode = Node.PROCESS_MODE_DISABLED
	add_child(realm_root)
	_realm_root = realm_root
	_build_platform(realm_root)
	_build_grand_hall(realm_root)
	for i in range(SECTS.size()):
		_build_compound(realm_root, SECTS[i], i)
	_build_arrival_portal(realm_root)
	_build_scenery(realm_root)
	print("[CultivationRealm] Immortal Peaks built")

func _build_platform(root: Node3D) -> void:
	var body := StaticBody3D.new()
	body.name = "PeakFoundation"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = PLATFORM_RADIUS + 2.0
	cylinder.height = 12.0
	shape.shape = cylinder
	shape.position.y = -6.0
	body.add_child(shape)
	root.add_child(body)

	var base := MeshInstance3D.new()
	base.name = "PeakBoulder"
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = PLATFORM_RADIUS + 1.0
	base_mesh.bottom_radius = PLATFORM_RADIUS - 16.0
	base_mesh.height = 18.0
	base_mesh.radial_segments = 48
	base.mesh = base_mesh
	base.position.y = -9.2
	base.material_override = BuildingKit.get_material("stone")
	root.add_child(base)

	var top := MeshInstance3D.new()
	top.name = "PeakMeadow"
	var top_mesh := CylinderMesh.new()
	top_mesh.top_radius = PLATFORM_RADIUS + 1.0
	top_mesh.bottom_radius = PLATFORM_RADIUS + 1.0
	top_mesh.height = 0.6
	top_mesh.radial_segments = 64
	top.mesh = top_mesh
	top.position.y = -0.3
	var meadow := StandardMaterial3D.new()
	meadow.albedo_color = Color(0.34, 0.52, 0.30)
	meadow.roughness = 1.0
	top.material_override = meadow
	root.add_child(top)

	var rim := MeshInstance3D.new()
	rim.name = "PeakRim"
	var rim_mesh := TorusMesh.new()
	rim_mesh.inner_radius = PLATFORM_RADIUS - 0.4
	rim_mesh.outer_radius = PLATFORM_RADIUS + 1.6
	rim.mesh = rim_mesh
	rim.position.y = 0.02
	rim.material_override = BuildingKit.get_material("cobble_blue")
	root.add_child(rim)

	# A cloud sea hides the mortal landmass far below and sells the altitude.
	var clouds := MeshInstance3D.new()
	clouds.name = "CloudSea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(2600.0, 2600.0)
	clouds.mesh = plane
	clouds.position.y = -34.0
	clouds.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var cloud_mat := StandardMaterial3D.new()
	cloud_mat.albedo_color = Color(0.93, 0.95, 0.99, 0.72)
	cloud_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cloud_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cloud_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	clouds.material_override = cloud_mat
	root.add_child(clouds)

func _build_grand_hall(root: Node3D) -> void:
	var dais := MeshInstance3D.new()
	var dais_mesh := CylinderMesh.new()
	dais_mesh.top_radius = 17.0
	dais_mesh.bottom_radius = 18.0
	dais_mesh.height = 0.18
	dais_mesh.radial_segments = 48
	dais.mesh = dais_mesh
	dais.position.y = 0.09
	dais.material_override = BuildingKit.get_material("cobble_blue")
	root.add_child(dais)

	var hall: Node3D = BuildingKit.make_house(16.0, 12.0, 5.2, "plaster_white", "roof_blue", Color(0.86, 0.92, 1.0), 8801)
	hall.position = Vector3(0.0, 0.18, 0.0)
	root.add_child(hall)
	var upper: Node3D = BuildingKit.make_house(10.0, 7.5, 3.6, "plaster_white", "roof_blue", Color(0.78, 0.86, 1.0), 8802)
	upper.position = Vector3(0.0, 5.38, 0.0)
	root.add_child(upper)

	var crystal := MeshInstance3D.new()
	crystal.mesh = BuildingKit.make_crystal_mesh(0.9, 2.2)
	crystal.position = Vector3(0.0, 2.2, 11.4)
	crystal.material_override = BuildingKit.get_material("crystal")
	root.add_child(crystal)
	BuildingKit.add_light(root, Vector3(0.0, 3.2, 11.4), Color(0.45, 0.62, 1.0), 1.8, 16.0, 0.0, true)

	for i in range(6):
		var angle: float = TAU * float(i) / 6.0
		var lamp: Node3D = BuildingKit.make_lamp_post()
		lamp.position = Vector3(cos(angle) * 12.5, 0.18, sin(angle) * 12.5)
		root.add_child(lamp)

	var title := Label3D.new()
	title.text = "IMMORTAL PEAKS"
	title.font_size = 64
	title.pixel_size = 0.008
	title.position = Vector3(0.0, 15.5, 0.0)
	title.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	title.no_depth_test = true
	title.modulate = Color(0.90, 0.88, 1.0)
	root.add_child(title)

func _build_compound(root: Node3D, data: Dictionary, index: int) -> void:
	var angle: float = TAU * float(index) / float(SECTS.size())
	var center := Vector3(cos(angle), 0.0, sin(angle)) * COMPOUND_RADIUS
	var compound := Node3D.new()
	compound.name = "Sect_" + str(data.id)
	compound.position = center
	# Local +Z faces the central hall so every sect greets the shared plaza.
	compound.rotation.y = atan2(-center.x, -center.z)
	root.add_child(compound)

	var tint: Color = data.tint
	var sect_state: Dictionary = PlayerData.stats.get("sect_state", {})
	var occupation: Dictionary = sect_state.get("settlement_ownership", {}).get(str(data.id), {})
	var stone_color: Color = OWNER_PALETTE.get(str(occupation.get("owner", "")), tint) if bool(occupation.get("captured", false)) else tint

	var hall: Node3D = BuildingKit.make_house(8.2, 6.2, 3.6, "plaster_white", "roof_blue", tint.lightened(0.65), 8811)
	hall.position = Vector3(0.0, 0.0, -5.0)
	compound.add_child(hall)
	for side in [-1.0, 1.0]:
		var wing: Node3D = BuildingKit.make_house(5.4, 4.6, 2.8, "plaster_white", "roof_brown", Color(0.96, 0.95, 0.92), 8812 + int(side))
		wing.position = Vector3(side * 8.6, 0.0, 1.6)
		wing.rotation.y = -side * 0.35
		compound.add_child(wing)
		var lamp: Node3D = BuildingKit.make_lamp_post()
		lamp.position = Vector3(side * 5.0, 0.0, 6.4)
		compound.add_child(lamp)

	var altar := MeshInstance3D.new()
	var am := CylinderMesh.new()
	am.top_radius = 1.5
	am.bottom_radius = 1.9
	am.height = 0.7
	altar.mesh = am
	altar.position = Vector3(0.0, 0.35, 3.6)
	altar.material_override = BuildingKit.get_material("cobble_blue")
	compound.add_child(altar)
	var crystal := MeshInstance3D.new()
	crystal.mesh = BuildingKit.make_crystal_mesh(0.55, 1.3)
	crystal.position = Vector3(0.0, 2.0, 3.6)
	crystal.material_override = BuildingKit.get_material("crystal")
	compound.add_child(crystal)
	BuildingKit.add_light(compound, Vector3(0.0, 2.6, 3.6), tint, 1.4, 12.0, 0.0, true)

	var banner := MeshInstance3D.new()
	banner.name = "FactionOwnershipBanner"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 4.2, 2.0)
	banner.mesh = bm
	banner.position = Vector3(0.0, 2.6, 8.6)
	var banner_mat := StandardMaterial3D.new()
	banner_mat.albedo_color = stone_color
	banner_mat.roughness = 0.78
	banner_mat.emission_enabled = true
	banner_mat.emission = stone_color * 0.2
	banner.material_override = banner_mat
	compound.add_child(banner)

	var label := Label3D.new()
	label.text = str(data.name) + "\n" + str(data.role) + "  •  " + str(data.region)
	label.font_size = 30
	label.pixel_size = 0.005
	label.position = Vector3(0.0, 7.4, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = Color(1.0, 0.94, 0.78)
	compound.add_child(label)

	# Sect life: the master walks the courtyard and two disciples train beside the altar.
	var master: NPC = NPC_SCENE.instantiate()
	master.npc_name = str(data.master)
	master.role = "sect_master"
	master.sect_id = str(data.id)
	master.realm_actor = true
	master.dialogue_lines = PackedStringArray([
		"I am %s of %s." % [str(data.master), str(data.name)],
		"Cultivation is earned through discipline, not haste.",
		"Prove your foundation in the examination grounds and we may speak of the Dao."
	])
	master.schedule = [
		{"h":6.0, "pos": _world_xz(compound, Vector3(-3.0, 0.0, 1.0))},
		{"h":10.0, "pos": _world_xz(compound, Vector3(0.0, 0.0, 4.2))},
		{"h":14.0, "pos": _world_xz(compound, Vector3(4.0, 0.0, 7.4))},
		{"h":18.0, "pos": _world_xz(compound, Vector3(-3.0, 0.0, 1.0))},
		{"h":22.0, "pos": _world_xz(compound, Vector3(-3.0, 0.0, 1.0)), "sleep":true}
	]
	master.home_center = compound.to_global(Vector3(-3.0, 0.0, 1.0))
	master.position = Vector3(-3.0, 0.0, 1.0)
	compound.add_child(master)
	for j in range(2):
		var disciple: NPC = NPC_SCENE.instantiate()
		disciple.npc_name = "Disciple %s" % (index * 2 + j + 1)
		disciple.role = "sect_disciple"
		disciple.sect_id = str(data.id)
		disciple.realm_actor = true
		disciple.dialogue_lines = PackedStringArray([
			"I train beneath %s." % str(data.master),
			"The sect grounds are open to those who respect our rules."
		])
		var home := Vector3(-4.5 + float(j) * 9.0, 0.0, 5.4)
		disciple.schedule = [
			{"h":6.0, "pos": _world_xz(compound, home)},
			{"h":12.0, "pos": _world_xz(compound, Vector3(home.x, 0.0, 2.0))},
			{"h":18.0, "pos": _world_xz(compound, home)}
		]
		disciple.home_center = compound.to_global(home)
		disciple.position = home
		compound.add_child(disciple)

func _build_arrival_portal(root: Node3D) -> void:
	var gate := Node3D.new()
	gate.name = "ReturnGate"
	gate.position = Vector3(0.0, 0.0, ARRIVAL_RADIUS + 6.0)
	root.add_child(gate)
	_build_arch(gate, Color(0.35, 0.85, 0.80))
	var label := Label3D.new()
	label.text = "MORTAL GATE"
	label.font_size = 30
	label.pixel_size = 0.005
	label.position = Vector3(0.0, 6.0, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = Color(0.78, 1.0, 0.96)
	gate.add_child(label)
	var portal := RealmPortal.new()
	portal.realm = self
	portal.returning = true
	portal.interact_range = 5.0
	portal.position = Vector3(0.0, 0.0, 1.8)
	gate.add_child(portal)

func _build_arch(root: Node3D, glow: Color) -> void:
	var pad := MeshInstance3D.new()
	var pad_mesh := CylinderMesh.new()
	pad_mesh.top_radius = 4.4
	pad_mesh.bottom_radius = 4.8
	pad_mesh.height = 0.24
	pad.mesh = pad_mesh
	pad.position.y = 0.12
	pad.material_override = BuildingKit.get_material("cobble")
	root.add_child(pad)
	for side in [-1.0, 1.0]:
		var pillar := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.9, 4.6, 0.9)
		pillar.mesh = pm
		pillar.position = Vector3(side * 2.9, 2.3, 0.0)
		pillar.material_override = BuildingKit.get_material("stone_blue")
		root.add_child(pillar)
	var lintel := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(6.9, 0.7, 1.1)
	lintel.mesh = lm
	lintel.position = Vector3(0.0, 4.75, 0.0)
	lintel.material_override = BuildingKit.get_material("stone_blue")
	root.add_child(lintel)
	var ring := MeshInstance3D.new()
	var rm := TorusMesh.new()
	rm.inner_radius = 1.55
	rm.outer_radius = 1.95
	ring.mesh = rm
	ring.position = Vector3(0.0, 2.5, 0.0)
	ring.rotation.x = PI * 0.5
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = glow.lightened(0.2)
	ring_mat.emission_enabled = true
	ring_mat.emission = glow
	ring_mat.emission_energy_multiplier = 1.0
	ring.material_override = ring_mat
	root.add_child(ring)
	var veil := MeshInstance3D.new()
	var veil_mesh := CylinderMesh.new()
	veil_mesh.top_radius = 1.9
	veil_mesh.bottom_radius = 1.9
	veil_mesh.height = 0.04
	veil_mesh.radial_segments = 28
	veil.mesh = veil_mesh
	veil.position = Vector3(0.0, 2.5, 0.0)
	veil.rotation.x = PI * 0.5
	var veil_mat := StandardMaterial3D.new()
	veil_mat.albedo_color = Color(glow.r, glow.g, glow.b, 0.30)
	veil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	veil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	veil_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	veil.material_override = veil_mat
	root.add_child(veil)
	BuildingKit.add_light(root, Vector3(0.0, 2.5, 0.0), glow, 1.2, 9.0, 0.0, true)

func _build_scenery(root: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 61803
	var tree_kinds: Array[String] = ["cherry", "broadleaf", "pine"]
	var tree_sets: Dictionary = {}
	for kind in tree_kinds:
		tree_sets[kind] = []
	for i in range(26):
		var angle: float = rng.randf() * TAU
		var radius: float = rng.randf_range(20.0, PLATFORM_RADIUS - 9.0)
		if radius > COMPOUND_RADIUS - 12.0 and radius < COMPOUND_RADIUS + 12.0:
			continue
		var p := Vector3(cos(angle) * radius, -0.15, sin(angle) * radius)
		var scale_value: float = rng.randf_range(0.85, 1.35)
		tree_sets[tree_kinds[i % tree_kinds.size()]].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_value), p))
	for kind in tree_kinds:
		var xforms: Array[Transform3D] = []
		xforms.assign(tree_sets[kind])
		if xforms.is_empty():
			continue
		var tints := PackedColorArray()
		for _i in range(xforms.size()):
			tints.append(Color(1, 1, 1, 1))
		root.add_child(VegetationKit.make_multimesh(kind, xforms, tints, 900.0, true, false))
	# Boulder ring on the rim and floating islets beyond the edge.
	var rocks_x: Array[Transform3D] = []
	var rocks_t := PackedColorArray()
	for i in range(30):
		var angle: float = TAU * float(i) / 30.0 + rng.randf_range(-0.06, 0.06)
		var radius: float = PLATFORM_RADIUS - rng.randf_range(1.0, 3.0)
		rocks_x.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.5, 1.6)), Vector3(cos(angle) * radius, -0.3, sin(angle) * radius)))
		rocks_t.append(Color(1, 1, 1, 1))
	for i in range(12):
		var angle: float = rng.randf() * TAU
		var radius: float = rng.randf_range(PLATFORM_RADIUS + 14.0, PLATFORM_RADIUS + 48.0)
		var scale_value: float = rng.randf_range(2.5, 7.0)
		rocks_x.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * scale_value), Vector3(cos(angle) * radius, rng.randf_range(-14.0, 8.0), sin(angle) * radius)))
		rocks_t.append(Color(1, 1, 1, 1))
	root.add_child(VegetationKit.make_multimesh("rock", rocks_x, rocks_t, 1400.0, true, false))
	var grass_x: Array[Transform3D] = []
	var grass_t := PackedColorArray()
	var flower_x: Array[Transform3D] = []
	var flower_t := PackedColorArray()
	for i in range(420):
		var angle: float = rng.randf() * TAU
		var radius: float = rng.randf_range(6.0, PLATFORM_RADIUS - 2.0)
		var p := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		grass_x.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.3)), p))
		grass_t.append(Color(1, 1, 1, 1))
	for i in range(70):
		var angle: float = rng.randf() * TAU
		var radius: float = rng.randf_range(12.0, PLATFORM_RADIUS - 4.0)
		var p := Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
		flower_x.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p))
		flower_t.append(Color(1.0, 0.9, 0.95, 1.0))
	root.add_child(VegetationKit.make_multimesh("grass", grass_x, grass_t, 300.0, false, false))
	root.add_child(VegetationKit.make_multimesh("flower", flower_x, flower_t, 200.0, false, false))

func _world_xz(compound: Node3D, local: Vector3) -> Vector2:
	var world: Vector3 = compound.to_global(local)
	return Vector2(world.x, world.z)

# A simple E-interaction shared by both sides of the gate.
class RealmPortal extends Node3D:
	var realm: Node3D
	var returning: bool = false
	var interact_range: float = 5.0

	func _ready() -> void:
		add_to_group("interactable")

	func can_interact() -> bool:
		return true

	func get_prompt() -> String:
		if returning:
			return "Return to the mortal world"
		if CultivationDiscovery.is_cultivation_unlocked():
			return "Enter the Immortal Peaks"
		return "The Immortal Gate is sealed"

	func interact(player: Node3D) -> void:
		if realm != null:
			realm.call("use_portal", player, returning)
