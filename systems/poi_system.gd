# Points of interest: shrines, ruins, rare nodes
extends Node3D
class_name POISystem

var noise: TerrainNoise

func _ready() -> void:
	add_to_group("poi")
	noise = TerrainNoise.new(GameManager.world_seed)
	await get_tree().process_frame
	_place_all()

func _place_all() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = GameManager.world_seed + 777
	_place_shrine(Vector2(-40, -50), "Forest Shrine")
	_place_shrine(Vector2(25, -85), "Lakeside Shrine")
	_place_ruin(Vector2(-70, -70), "Old Watch Ruin")
	_place_ruin(Vector2(55, -30), "Broken Arch")
	_place_rare_node(Vector2(-10, -95), "Crystal Vein")
	_place_rare_node(Vector2(35, 10), "Moonpetal Grove")
	_place_waystone(Vector2(540, -55), "Dreadwood Threshold")
	_place_rare_node(Vector2(620, -30), "Dreadheart Bloom", "orchid")
	_place_rare_node(Vector2(690, -85), "Dreadstone Vein", "crystal")
	_place_spiritual_landmarks()
	_place_far_waystones()
	print("[POI] Shrines, ruins, rare nodes, waystones and spiritual landmarks placed")

## Waystones mark the long roads out of the heartland: one every ~1.2 km along
## eight bearings, five tiers deep, so a journey to the far country is a string
## of real landmarks rather than empty walking.
func _place_far_waystones() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = GameManager.world_seed + 5151
	var bearings: Array = [
		["North", Vector2(0.0, -1.0)],
		["Northeast", Vector2(0.7071, -0.7071)],
		["East", Vector2(1.0, 0.0)],
		["Southeast", Vector2(0.7071, 0.7071)],
		["South", Vector2(0.0, 1.0)],
		["Southwest", Vector2(-0.7071, 0.7071)],
		["West", Vector2(-1.0, 0.0)],
		["Northwest", Vector2(-0.7071, -0.7071)],
	]
	var roman := ["I", "II", "III", "IV", "V"]
	var placed: Array[Vector2] = []
	for entry in bearings:
		var direction: Vector2 = entry[1]
		var drift := rng.randf_range(-0.22, 0.22)
		for tier in range(1, 6):
			# Wander off the bearing and thin the line so the beacons read as
			# scattered trail markers, not a ring of identical spokes.
			drift += rng.randf_range(-0.15, 0.15)
			if tier > 1 and rng.randf() < 0.15:
				continue
			var base_distance: float = 950.0 + float(tier - 1) * 1180.0 + rng.randf_range(-420.0, 420.0)
			var found := Vector2.INF
			for attempt in range(22):
				var distance: float = base_distance + rng.randf_range(-150.0, 150.0)
				var bearing: float = direction.angle() + drift + rng.randf_range(-0.12, 0.12)
				var candidate: Vector2 = TerrainNoise.VILLAGE_CENTER + Vector2(cos(bearing), sin(bearing)) * distance
				var h: float = noise.get_height(candidate.x, candidate.y)
				if h < 2.0 or h > 38.0:
					continue
				if noise.settlement_mask(candidate.x, candidate.y) > 0.03:
					continue
				var dx: float = (noise.get_height(candidate.x + 3.0, candidate.y) - noise.get_height(candidate.x - 3.0, candidate.y)) / 6.0
				var dz: float = (noise.get_height(candidate.x, candidate.y + 3.0) - noise.get_height(candidate.x, candidate.y - 3.0)) / 6.0
				if sqrt(dx * dx + dz * dz) > 0.22:
					continue
				var crowded := false
				for other in placed:
					if candidate.distance_to(other) < 350.0:
						crowded = true
						break
				if crowded:
					continue
				found = candidate
				break
			if found == Vector2.INF:
				continue
			placed.append(found)
			_place_waystone(found, "%s Waystone %s" % [str(entry[0]), roman[tier - 1]])

func _place_waystone(xz: Vector2, label: String) -> void:
	var n := Area3D.new()
	n.name = label.replace(" ", "")
	n.position = Vector3(xz.x, _ground(xz.x, xz.y), xz.y)
	n.add_to_group("poi_waystone")
	n.add_to_group("interactable")
	n.set_meta("poi_type", "waystone")
	n.set_meta("poi_name", label)
	n.set_meta("interact_range", 4.0)
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.46, 0.48, 0.46)
	stone.roughness = 0.88
	var pillar := MeshInstance3D.new()
	var body := BoxMesh.new()
	body.size = Vector3(1.0, 3.6, 0.9)
	pillar.mesh = body
	pillar.position.y = 1.8
	pillar.material_override = stone
	n.add_child(pillar)
	var plinth := MeshInstance3D.new()
	var base := CylinderMesh.new()
	base.top_radius = 1.3
	base.bottom_radius = 1.6
	base.height = 0.35
	plinth.mesh = base
	plinth.position.y = 0.17
	plinth.material_override = stone
	n.add_child(plinth)
	var rune := MeshInstance3D.new()
	var rune_mesh := BoxMesh.new()
	rune_mesh.size = Vector3(0.26, 1.7, 0.06)
	rune.mesh = rune_mesh
	rune.position = Vector3(0.0, 2.1, -0.47)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.55, 0.82, 0.95)
	glow.emission_enabled = true
	glow.emission = Color(0.35, 0.68, 1.0)
	glow.emission_energy_multiplier = 1.35
	rune.material_override = glow
	n.add_child(rune)
	var light := OmniLight3D.new()
	light.name = "RuneLight"
	light.light_color = Color(0.45, 0.72, 1.0)
	light.light_energy = 0.55
	light.omni_range = 6.5
	light.position = Vector3(0.0, 2.2, -0.5)
	n.add_child(light)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.8, 3.4, 1.6)
	cs.shape = shape
	cs.position.y = 1.7
	n.add_child(cs)
	n.set_script(load("res://entities/poi_interact.gd"))
	add_child(n)

func _place_spiritual_landmarks() -> void:
	var landmarks: Array[Dictionary] = [
		{"id":"ember_vein","name":"Ember Vein Crucible","element":"fire","pos":Vector2(-118, 48),"color":Color(1.0, 0.34, 0.12),"lore":"A warm pulse travels through the stone. The fire here is disciplined, not wild.","technique":"starfall_burst"},
		{"id":"tideglass_well","name":"Tideglass Heartwell","element":"water","pos":Vector2(83, -6),"color":Color(0.16, 0.68, 1.0),"lore":"Water remembers every shape it has held. Your breath begins to follow its rhythm.","technique":""},
		{"id":"gale_sky_seal","name":"Gale Sky-Seal","element":"wind","pos":Vector2(-32, -122),"color":Color(0.48, 0.95, 0.77),"lore":"A current circles the stones without disturbing the grass. Your movements feel lighter.","technique":"void_step"},
		{"id":"mountain_root","name":"Mountain Root Pillar","element":"earth","pos":Vector2(108, 66),"color":Color(0.74, 0.54, 0.31),"lore":"Deep roots bind the rock below. Stand quietly and feel the weight settle through your feet.","technique":"dragon_piercer"},
		{"id":"stormscar_obelisk","name":"Stormscar Obelisk","element":"lightning","pos":Vector2(-116, -94),"color":Color(1.0, 0.88, 0.28),"lore":"The stone hums with a distant storm. A single clear intention can carry force like lightning.","technique":"eclipse_counter"},
		{"id":"frost_lotus_pool","name":"Frost Lotus Pool","element":"ice","pos":Vector2(82, -112),"color":Color(0.62, 0.88, 1.0),"lore":"The still water does not freeze. It holds the silence between one thought and the next.","technique":""}
	]
	for spec in landmarks:
		var landmark := SpiritualLandmark.new()
		landmark.name = str(spec.id).capitalize()
		landmark.landmark_id = str(spec.id)
		landmark.landmark_name = str(spec.name)
		landmark.element = str(spec.element)
		landmark.glow_color = spec.color
		landmark.lore = str(spec.lore)
		landmark.rare_technique = str(spec.technique)
		landmark.position = Vector3(spec.pos.x, _ground(spec.pos.x, spec.pos.y), spec.pos.y)
		add_child(landmark)

func _ground(x: float, z: float) -> float:
	return noise.get_height(x, z)

func _place_shrine(xz: Vector2, label: String) -> void:
	var shrines := {
		"Forest Shrine": {
			"lore": "Moss closes over the old carving. The grove gives freely to those who leave the roots standing.",
			"offering": {"moonpetal": 3, "amber_resin": 1}
		},
		"Lakeside Shrine": {
			"lore": "The shrine faces the water. Something in the shallows answers a quiet prayer with a token of the lake.",
			"offering": {"pearl": 1, "coral_fragment": 2}
		}
	}
	var spec: Dictionary = shrines.get(label, {})
	var n := Area3D.new()
	n.name = label
	n.position = Vector3(xz.x, _ground(xz.x, xz.y), xz.y)
	n.add_to_group("poi_shrine")
	n.add_to_group("interactable")
	n.set_meta("poi_type", "shrine")
	n.set_meta("poi_name", label)
	n.set_meta("interact_range", 3.5)
	n.set_meta("shrine_lore", str(spec.get("lore", "The stone remembers every hand that has rested here.")))
	n.set_meta("shrine_offering", spec.get("offering", {"mana_crystal": 1}))
	var mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.35
	cyl.bottom_radius = 0.5
	cyl.height = 1.6
	mesh.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.7, 0.75, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.4, 0.6, 1.0)
	mat.emission_energy_multiplier = 0.8
	mesh.material_override = mat
	mesh.position.y = 0.8
	n.add_child(mesh)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 1.2
	cs.shape = sh
	n.add_child(cs)
	# duck-typed interact
	n.set_script(load("res://entities/poi_interact.gd"))
	add_child(n)

func _place_ruin(xz: Vector2, label: String) -> void:
	# Ruins are not scenery: searching one pries out a one-time relic and wakes
	# the wardens still bound to the site. The nested stones stay walkable.
	var ruins := {
		"Old Watch Ruin": {
			"lore": "A border watch post of the old legion. The stones still hold the shape of an oath no one now remembers.",
			"guardians": ["grave_knight", "grave_knight"],
			"reward": {"rune_fragment": 2, "mana_crystal": 1, "gold": 20}
		},
		"Broken Arch": {
			"lore": "The arch once carried travellers between two vanished roads. Its keystone rune answers a hand that still remembers the way.",
			"guardians": ["rune_stalker", "rune_stalker"],
			"reward": {"prism_shard": 2, "amber_resin": 2, "gold": 25}
		}
	}
	var spec: Dictionary = ruins.get(label, {})
	var n := Area3D.new()
	n.name = label
	n.position = Vector3(xz.x, _ground(xz.x, xz.y), xz.y)
	n.collision_layer = 0
	n.collision_mask = 0
	n.add_to_group("poi_ruin")
	n.add_to_group("interactable")
	n.set_meta("poi_type", "ruin")
	n.set_meta("poi_name", label)
	n.set_meta("interact_range", 4.2)
	n.set_meta("ruin_lore", str(spec.get("lore", "Old stones, older silence.")))
	n.set_meta("ruin_guardians", spec.get("guardians", ["rune_stalker"]))
	n.set_meta("ruin_reward", spec.get("reward", {"rune_fragment": 1, "gold": 10}))
	for i in range(3):
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(1.2 + randf(), 1.0 + randf() * 1.5, 0.5)
		m.mesh = b
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.45, 0.42, 0.38)
		m.material_override = mat
		m.position = Vector3(randf_range(-2, 2), b.size.y * 0.5, randf_range(-2, 2))
		m.rotation.y = randf() * TAU
		n.add_child(m)
	# A low altar holds the find, and its rune is what the interaction reads.
	var altar := MeshInstance3D.new()
	var altar_mesh := BoxMesh.new()
	altar_mesh.size = Vector3(1.5, 0.55, 1.0)
	altar.mesh = altar_mesh
	altar.position = Vector3(0.0, 0.28, 0.0)
	var altar_mat := StandardMaterial3D.new()
	altar_mat.albedo_color = Color(0.38, 0.36, 0.34)
	altar_mat.roughness = 1.0
	altar.material_override = altar_mat
	n.add_child(altar)
	var rune := MeshInstance3D.new()
	var rune_mesh := BoxMesh.new()
	rune_mesh.size = Vector3(0.55, 0.06, 0.34)
	rune.mesh = rune_mesh
	rune.position = Vector3(0.0, 0.58, 0.0)
	var rune_mat := StandardMaterial3D.new()
	rune_mat.albedo_color = Color(0.72, 0.62, 0.38)
	rune_mat.emission_enabled = true
	rune_mat.emission = Color(0.55, 0.42, 0.18)
	rune_mat.emission_energy_multiplier = 0.9
	rune.material_override = rune_mat
	n.add_child(rune)
	n.set_script(load("res://entities/poi_interact.gd"))
	add_child(n)

func _place_rare_node(xz: Vector2, label: String, kind_override: String = "") -> void:
	var node := ResourceNode.new()
	# These are the rich, slow-growing seams rather than ordinary roadside ore.
	if kind_override.is_empty():
		node.kind = "moonpetal_grove" if "Moon" in label else "crystal_vein"
	else:
		node.kind = kind_override
	node.position = Vector3(xz.x, _ground(xz.x, xz.y), xz.y)
	node.name = label
	node.set_meta("rare_poi", true)
	node.add_to_group("poi_rare")
	add_child(node)

func get_map_markers() -> Array:
	var out: Array = []
	for n in get_tree().get_nodes_in_group("poi_shrine"):
		if n is Node3D:
			out.append({"name": str(n.get_meta("poi_name", n.name)), "pos": Vector2(n.global_position.x, n.global_position.z), "kind": "poi", "title": "Shrine", "color": Color(0.5, 0.7, 1.0)})
	for n in get_tree().get_nodes_in_group("poi_ruin"):
		if n is Node3D:
			out.append({"name": str(n.get_meta("poi_name", n.name)), "pos": Vector2(n.global_position.x, n.global_position.z), "kind": "poi", "title": "Ruin", "color": Color(0.7, 0.55, 0.4)})
	for n in get_tree().get_nodes_in_group("poi_waystone"):
		if n is Node3D:
			out.append({"name": str(n.get_meta("poi_name", n.name)), "pos": Vector2(n.global_position.x, n.global_position.z), "kind": "waystone", "title": "Waystone", "color": Color(0.55, 0.82, 0.96)})
	for n in get_tree().get_nodes_in_group("poi_rare"):
		if n is Node3D:
			out.append({"name": str(n.name), "pos": Vector2(n.global_position.x, n.global_position.z), "kind": "rare", "title": "Rare Growth", "color": Color(0.62, 0.86, 0.44)})
	for n in get_tree().get_nodes_in_group("spirit_landmark"):
		if n is Node3D:
			out.append({"name": str(n.get("landmark_name")), "pos": Vector2(n.global_position.x, n.global_position.z), "kind": "spirit", "title": str(n.get("element")).capitalize() + " Resonance", "color": n.get("glow_color")})
	# The System's ranked dungeons are charted landmarks, not hidden scenery.
	for n in get_tree().get_nodes_in_group("world_dungeon"):
		if not n is Node3D:
			continue
		var rank_index: int = int(n.get_meta("dungeon_rank_index", 0))
		var rank: String = str(n.get_meta("dungeon_rank", "F"))
		out.append({
			"name": str(n.get_meta("dungeon_name", "Dungeon")),
			"pos": Vector2((n as Node3D).global_position.x, (n as Node3D).global_position.z),
			"kind": "dungeon",
			"title": "Rank %s Dungeon" % rank,
			"color": RankedDungeon.rank_color(rank_index),
			"level": rank_index + 1,
			"rank": rank,
			"cleared": bool(n.get_meta("dungeon_cleared", false)),
		})
	return out
