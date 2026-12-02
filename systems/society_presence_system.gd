# Visible, inspectable farms, workshops, livestock pens and faction checkpoints.
# Geometry is deterministic from settlement records; herd populations are shared-world state.
extends Node3D
class_name SocietyPresenceSystem

const HERD_SECTION := "society_presence"
const HERD_KEY := "livestock_v2_individuals"
const FARM_KEY := "settlement_farms_v1"
const HERD_TICK_SECONDS := 75.0
# Data for every settlement keeps simulating; only the geometry of settlements
# near a player is instantiated. Walking toward a far town builds it on arrival.
const SITE_BUILD_RADIUS := 230.0
const SITE_UNLOAD_RADIUS := 340.0

var _terrain: TerrainNoise
var _built_sites: Dictionary = {}
var _herds: Dictionary = {}
var _farms: Dictionary = {}
var _farm_visuals: Dictionary = {}
var _tick := 0.0
var _visuals: Dictionary = {}
# Forge embers are the only per-frame visual in this system. Cache the lights as
# they are built so the frame loop never resolves a "Forge/Ember" node path per
# settlement per frame.
var _ember_lights: Array[OmniLight3D] = []
var _growth_node: Node = null
var _smoke_clock := 0.0
var _herds_restored := false
var _status_clock := 0.0
var _site_clock := 0.0
var _detail_node: Node = null

static func get_herd_count(settlement_id: String) -> int:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return 0
	var manager := tree.get_first_node_in_group("society_presence")
	if manager and manager is SocietyPresenceSystem:
		return int(manager._herds.get(settlement_id, {}).get("count", 0))
	return 0

func _ready() -> void:
	add_to_group("society_presence")
	_terrain = TerrainNoise.new(GameManager.world_seed)
	_restore_herds()
	call_deferred("_reconcile_sites")

func _process(delta: float) -> void:
	_smoke_clock += delta
	var ember_energy: float = 0.55 + absf(sin(_smoke_clock * 2.1)) * 0.45
	var ember_count: int = _ember_lights.size()
	var write: int = 0
	for i in range(ember_count):
		var ember: OmniLight3D = _ember_lights[i]
		if is_instance_valid(ember):
			ember.light_energy = ember_energy
			_ember_lights[write] = ember
			write += 1
	if write != ember_count:
		_ember_lights.resize(write)
	if not _herds_restored:
		_restore_herds()
		if _herds_restored:
			_reconcile_sites()
	_site_clock += delta
	if _site_clock >= 3.0:
		_site_clock = 0.0
		_reconcile_sites()
	_status_clock += delta
	if _status_clock >= 12.0:
		_status_clock = 0.0
		_refresh_site_conditions()
	if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
		return
	_tick += delta
	if _tick >= HERD_TICK_SECONDS:
		_tick = 0.0
		_update_herds()
		_reconcile_sites()

## Cached settlement-growth lookup; the growth manager is created once per world
## and is queried every few seconds (and by several helpers).
func _growth() -> Node:
	if _growth_node == null or not is_instance_valid(_growth_node):
		_growth_node = get_tree().get_first_node_in_group("settlement_growth")
	return _growth_node

func _detail() -> Node:
	if _detail_node == null or not is_instance_valid(_detail_node):
		_detail_node = get_tree().get_first_node_in_group("world_detail_director")
	return _detail_node

func _reconcile_sites() -> void:
	var growth := _growth()
	if growth == null or not ("settlements" in growth):
		return
	var director := _detail()
	for settlement_id_variant in growth.settlements.keys():
		var settlement_id := str(settlement_id_variant)
		var settlement: Dictionary = growth.settlements[settlement_id]
		var center: Vector2 = settlement.get("center", Vector2.ZERO)
		_ensure_settlement_farm(settlement_id, center)
		var distance := 0.0
		if director and director.has_method("nearest_player_distance_xz"):
			distance = float(director.call("nearest_player_distance_xz", center.x, center.y))
		if _built_sites.has(settlement_id):
			if director and distance > SITE_UNLOAD_RADIUS:
				_unload_site_visuals(settlement_id)
			continue
		if director and distance > SITE_BUILD_RADIUS:
			continue
		_build_settlement_sites(settlement_id, str(settlement.get("name", settlement_id)), center)

func _unload_site_visuals(settlement_id: String) -> void:
	var root: Node3D = _visuals.get(settlement_id)
	_visuals.erase(settlement_id)
	_farm_visuals.erase(settlement_id)
	_built_sites.erase(settlement_id)
	if root and is_instance_valid(root):
		root.queue_free()

func _build_settlement_sites(settlement_id: String, display_name: String, center: Vector2) -> void:
	var region_id := WorldLifeSimulation.region_id_at(center.x, center.y)
	if region_id.is_empty():
		region_id = "elyndor"
	var root := Node3D.new()
	root.name = "Society_%s" % settlement_id
	root.position = Vector3(center.x, _terrain.get_height(center.x, center.y), center.y)
	add_child(root)
	root.add_to_group("detail_root")
	root.set_meta("detail_visible_range", SITE_UNLOAD_RADIUS)
	_visuals[settlement_id] = root
	var offsets := {
		"farm": Vector2(-34.0, 17.0),
		"workshop": Vector2(22.0, -22.0),
		"livestock": Vector2(42.0, 24.0),
		"checkpoint": Vector2(-64.0, -6.0)
	}
	for kind in ["farm", "workshop", "livestock", "checkpoint"]:
		var offset: Vector2 = offsets[kind]
		var x := center.x + offset.x
		var z := center.y + offset.y
		var site_root := Node3D.new()
		site_root.name = kind.capitalize()
		site_root.position = Vector3(x - center.x, _terrain.get_height(x, z) - root.position.y, z - center.y)
		root.add_child(site_root)
		match kind:
			"farm": _build_farm(site_root, settlement_id)
			"workshop": _build_workshop(site_root)
			"livestock": _build_livestock_pen(site_root, settlement_id)
			"checkpoint": _build_checkpoint(site_root)
		_add_site_interaction(site_root, kind, settlement_id, region_id, "%s %s" % [display_name, kind.capitalize()])
	_built_sites[settlement_id] = true

func _add_site_interaction(root: Node3D, kind: String, settlement_id: String, region_id: String, title: String) -> void:
	var area := Area3D.new()
	area.name = "InspectSite"
	area.set_script(load("res://entities/society_site.gd"))
	area.set("site_kind", kind)
	area.set("settlement_id", settlement_id)
	area.set("region_id", region_id)
	area.set("site_title", title)
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 2.6
	shape.shape = sphere
	shape.position.y = 1.0
	area.add_child(shape)
	root.add_child(area)
	var label := Label3D.new()
	label.text = title.to_upper()
	label.font_size = 15
	label.outline_size = 5
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position.y = 3.4
	label.modulate = Color(0.92, 0.82, 0.58)
	root.add_child(label)
	var status := Label3D.new()
	status.name = "Status"
	status.font_size = 13
	status.outline_size = 5
	status.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	status.position.y = 2.85
	status.modulate = Color(0.72, 0.9, 0.62)
	root.add_child(status)

func _refresh_site_conditions() -> void:
	for settlement_id_variant in _visuals.keys():
		var settlement_id := str(settlement_id_variant)
		var root := _visuals[settlement_id] as Node3D
		if not is_instance_valid(root):
			continue
		var region_id := WorldLifeSimulation.region_id_at(root.global_position.x, root.global_position.z)
		var report := WorldLifeSimulation.get_region_report(region_id)
		var food := float(report.get("economy", {}).get("food", 0.0))
		var event: Dictionary = report.get("event", {})
		var event_title := str(event.get("title", ""))
		var farm_status := root.get_node_or_null("Farm/Status") as Label3D
		if farm_status:
			var ripe_plots := 0
			for plot in _farms.get(settlement_id, {}).get("plots", []):
				if int(plot.get("stage", 0)) >= 3:
					ripe_plots += 1
			if food < 6.0:
				farm_status.text = "FOOD SHORTAGE"
			elif ripe_plots > 0:
				farm_status.text = "READY TO HARVEST: %d" % ripe_plots
			elif food < 16.0:
				farm_status.text = "LOW STORES"
			else:
				farm_status.text = "CROPS GROWING"
			farm_status.modulate = Color(1.0, 0.3, 0.2) if food < 6.0 else (Color(1.0, 0.72, 0.28) if ripe_plots > 0 or food < 16.0 else Color(0.58, 0.9, 0.48))
		var workshop_status := root.get_node_or_null("Workshop/Status") as Label3D
		if workshop_status:
			var economy: Dictionary = report.get("economy", {})
			var supplied := float(economy.get("ore", 0.0)) >= 1.0 and float(economy.get("timber", 0.0)) >= 0.5
			workshop_status.text = "PRODUCTION ACTIVE" if supplied else "AWAITING MATERIALS"
			workshop_status.modulate = Color(0.58, 0.9, 0.48) if supplied else Color(1.0, 0.68, 0.28)
		var herd_status := root.get_node_or_null("Livestock/Status") as Label3D
		if herd_status:
			var herd_count := int(_herds.get(settlement_id, {}).get("count", 0))
			herd_status.text = "HERD: %d" % herd_count if herd_count > 0 else "NO LIVESTOCK"
			herd_status.modulate = Color(0.58, 0.9, 0.48) if herd_count > 0 else Color(1.0, 0.68, 0.28)
		var checkpoint_status := root.get_node_or_null("Checkpoint/Status") as Label3D
		if checkpoint_status:
			var dangerous := not event.is_empty() or "bandit" in event_title.to_lower() or "war" in event_title.to_lower()
			checkpoint_status.text = "ROAD ALERT" if dangerous else "ROAD OPEN"
			checkpoint_status.modulate = Color(1.0, 0.3, 0.2) if dangerous else Color(0.58, 0.9, 0.48)

func _build_farm(root: Node3D, settlement_id: String) -> void:
	var soil := _mat(Color(0.22, 0.14, 0.075))
	var crop := _mat(Color(0.42, 0.58, 0.22))
	var ripe := _mat(Color(0.78, 0.62, 0.22))
	var records: Array = _farms.get(settlement_id, {}).get("plots", [])
	var visuals: Array[Node3D] = []
	for row in range(5):
		var bed := _box(Vector3(2.3, 0.12, 10.0), soil)
		bed.position = Vector3(-5.0 + row * 2.5, 0.08, 0.0)
		root.add_child(bed)
		for plant_index in range(8):
			var plot_index := row * 8 + plant_index
			var stage := int(records[plot_index].get("stage", 0)) if plot_index < records.size() else 0
			var plant := _sphere(Vector3(0.18, 0.52, 0.18), ripe if stage >= 3 else crop)
			plant.name = "Crop_%02d" % plot_index
			plant.position = Vector3(-5.0 + row * 2.5, 0.34, -4.2 + plant_index * 1.2)
			plant.scale = Vector3(0.75, _crop_visual_height(stage), 0.75)
			plant.visible = stage > 0
			root.add_child(plant)
			visuals.append(plant)
	for x in [-6.4, 6.4]:
		root.add_child(_solid_rail(Vector3(0.16, 0.9, 11.5), _mat(Color(0.34, 0.23, 0.13)), Vector3(x, 0.5, 0.0)))
	for z in [-5.7, 5.7]:
		root.add_child(_solid_rail(Vector3(12.8, 0.9, 0.16), _mat(Color(0.34, 0.23, 0.13)), Vector3(0.0, 0.5, z)))
	_farm_visuals[settlement_id] = visuals
	_refresh_farm_visuals(settlement_id)

func _crop_visual_height(stage: int) -> float:
	match stage:
		1: return 0.42
		2: return 0.72
		3: return 1.0
	return 0.12

func _refresh_farm_visuals(settlement_id: String) -> void:
	var visuals: Array = _farm_visuals.get(settlement_id, [])
	var records: Array = _farms.get(settlement_id, {}).get("plots", [])
	for i in range(mini(visuals.size(), records.size())):
		var plant := visuals[i] as Node3D
		if not is_instance_valid(plant):
			continue
		var stage := int(records[i].get("stage", 0))
		plant.visible = stage > 0
		plant.scale = Vector3(0.75, _crop_visual_height(stage), 0.75)
		var mesh := plant as MeshInstance3D
		if mesh:
			mesh.material_override = _mat(Color(0.78, 0.62, 0.22) if stage >= 3 else Color(0.42, 0.58, 0.22))

func _build_workshop(root: Node3D) -> void:
	var stone := _mat(Color(0.32, 0.31, 0.29))
	var timber := _mat(Color(0.29, 0.18, 0.1))
	var roof := _mat(Color(0.24, 0.19, 0.16))
	var body := _box(Vector3(6.0, 3.2, 5.0), stone)
	body.position.y = 1.6
	root.add_child(body)
	var roof_mesh := _box(Vector3(6.8, 0.35, 5.8), roof)
	roof_mesh.position.y = 3.35
	root.add_child(roof_mesh)
	var chimney := _box(Vector3(0.8, 2.1, 0.8), timber)
	chimney.position = Vector3(2.1, 4.25, -1.2)
	root.add_child(chimney)
	var forge := Node3D.new()
	forge.name = "Forge"
	forge.position = Vector3(0.0, 0.5, 3.0)
	root.add_child(forge)
	var hearth := _box(Vector3(1.8, 0.8, 1.4), stone)
	hearth.position.y = 0.4
	forge.add_child(hearth)
	var ember := OmniLight3D.new()
	ember.name = "Ember"
	ember.position.y = 1.1
	ember.light_color = Color(1.0, 0.32, 0.08)
	ember.light_energy = 0.8
	ember.omni_range = 5.0
	forge.add_child(ember)
	_ember_lights.append(ember)
	var anvil := _box(Vector3(1.0, 0.45, 0.55), _mat(Color(0.18, 0.2, 0.22)))
	anvil.position = Vector3(-1.7, 0.35, 2.7)
	root.add_child(anvil)

func _build_livestock_pen(root: Node3D, settlement_id: String) -> void:
	var fence_mat := _mat(Color(0.38, 0.25, 0.13))
	for x in [-4.5, 4.5]:
		root.add_child(_solid_rail(Vector3(0.18, 1.1, 9.0), fence_mat, Vector3(x, 0.55, 0.0)))
	for z in [-4.5, 4.5]:
		root.add_child(_solid_rail(Vector3(9.0, 1.1, 0.18), fence_mat, Vector3(0.0, 0.55, z)))
	var animals: Array = _herds.get(settlement_id, {}).get("animals", [])
	for i in range(mini(animals.size(), 8)):
		var animal_record: Dictionary = animals[i]
		var animal := _build_cow(i, animal_record)
		animal.position = Vector3(-2.7 + float(i % 3) * 2.5, 0.0, -2.2 + float(i / 3) * 2.6)
		root.add_child(animal)

func _build_cow(index: int, record: Dictionary = {}) -> Node3D:
	var cow := Node3D.new()
	cow.name = str(record.get("animal_id", "Livestock_%d" % index))
	cow.set_meta("society_livestock", true)
	cow.set_meta("society_livestock", true)
	var age_days := int(record.get("age_days", 365 * 3))
	var juvenile := age_days < 365
	var coat := _mat(Color(0.68, 0.58, 0.43) if index % 2 == 0 else Color(0.82, 0.78, 0.68))
	var dark := _mat(Color(0.22, 0.18, 0.14))
	var body := _sphere(Vector3(0.62, 0.42, 0.95), coat)
	body.position.y = 0.95
	cow.add_child(body)
	var head := _sphere(Vector3(0.34, 0.38, 0.35), coat)
	head.position = Vector3(0.0, 1.05, -0.62)
	cow.add_child(head)
	for x in [-0.34, 0.34]:
		for z in [-0.5, 0.48]:
			var leg := _box(Vector3(0.14, 0.68, 0.16), dark)
			leg.position = Vector3(x, 0.38, z)
			cow.add_child(leg)
	cow.scale = Vector3.ONE * (0.58 if juvenile else 1.0)
	return cow

func _build_checkpoint(root: Node3D) -> void:
	var timber := _mat(Color(0.31, 0.21, 0.12))
	var stone := _mat(Color(0.35, 0.34, 0.31))
	for x in [-3.2, 3.2]:
		var post := _box(Vector3(0.55, 3.2, 0.55), timber)
		post.position = Vector3(x, 1.6, 0.0)
		root.add_child(post)
	var lintel := _box(Vector3(7.2, 0.45, 0.65), timber)
	lintel.position.y = 3.1
	root.add_child(lintel)
	var barrier := _box(Vector3(5.0, 0.2, 0.35), stone)
	barrier.position = Vector3(0.0, 1.15, 0.4)
	root.add_child(barrier)
	for i in range(2):
		var guard := Node3D.new()
		guard.position = Vector3(-2.0 + i * 4.0, 0.0, 1.8)
		root.add_child(guard)
		var body := _capsule(0.25, 1.2, _mat(Color(0.22, 0.29, 0.34)))
		body.position.y = 0.95
		guard.add_child(body)
		var head := _sphere(Vector3(0.2, 0.2, 0.2), _mat(Color(0.68, 0.52, 0.38)))
		head.position.y = 1.72
		guard.add_child(head)

func _restore_herds() -> void:
	if not is_instance_valid(MMORPGWorldState):
		return
	if WorldDeploymentGuard.production_mode and not MMORPGWorldState.central_hydration_complete:
		return
	var saved: Variant = MMORPGWorldState.get_world_value(HERD_SECTION, HERD_KEY, {})
	if not saved is Dictionary or saved.is_empty():
		# Migrate the earlier count-only herd record without discarding population.
		saved = MMORPGWorldState.get_world_value(HERD_SECTION, "livestock_v1", {})
	if saved is Dictionary:
		_herds = saved.duplicate(true)
	for settlement_id in ["elyndor", "arcane_spire"]:
		if not _herds.has(settlement_id):
			_herds[settlement_id] = {"count": 4, "revision": 1, "animals": [], "last_simulated_day": LivingWorldSystem.get_world_day()}
	for settlement_id_variant in _herds.keys():
		_migrate_herd(str(settlement_id_variant))
	var saved_farms: Variant = MMORPGWorldState.get_world_value(HERD_SECTION, FARM_KEY, {})
	if saved_farms is Dictionary:
		_farms = saved_farms.duplicate(true)
	_herds_restored = true
	_persist_herds()
	_persist_farms()
	call_deferred("_refresh_all_society_visuals")

func _migrate_herd(settlement_id: String) -> void:
	var herd: Dictionary = _herds.get(settlement_id, {}).duplicate(true)
	var animals: Array = herd.get("animals", [])
	var sequence := int(herd.get("animal_sequence", 0))
	if animals.is_empty():
		var old_count := clampi(int(herd.get("count", 4)), 0, 18)
		for _i in range(old_count):
			sequence += 1
			var initial_age := randi_range(365, 365 * 7)
			var birth_day := LivingWorldSystem.get_world_day() - initial_age
			animals.append(_new_herd_animal(settlement_id, birth_day, "", "", sequence, initial_age))
	else:
		for animal in animals:
			if not animal.has("animal_id"):
				sequence += 1
				animal["animal_id"] = "%s_cattle_%d" % [settlement_id, sequence]
			if not animal.has("sex"): animal["sex"] = "female" if randf() < 0.5 else "male"
			if not animal.has("age_days"): animal["age_days"] = 365 * 3
			if not animal.has("health"): animal["health"] = 100.0
			if not animal.has("pregnant_until_day"): animal["pregnant_until_day"] = -1
			if not animal.has("last_breeding_day"): animal["last_breeding_day"] = -10000
	herd["animals"] = animals
	herd["animal_sequence"] = sequence
	herd["count"] = animals.size()
	herd["last_simulated_day"] = int(herd.get("last_simulated_day", LivingWorldSystem.get_world_day()))
	herd["revision"] = int(herd.get("revision", 1))
	_herds[settlement_id] = herd

func _new_herd_animal(settlement_id: String, birth_day: int, mother_id: String, father_id: String, sequence: int, initial_age_days: int = 0) -> Dictionary:
	return {
		"animal_id": "%s_cattle_%d" % [settlement_id, sequence],
		"sex": "female" if randf() < 0.5 else "male",
		"age_days": maxi(0, initial_age_days),
		"birth_day": birth_day,
		"health": 100.0,
		"mother_id": mother_id,
		"father_id": father_id,
		"pregnant_until_day": -1,
		"last_breeding_day": -10000
	}

func _update_herds() -> void:
	if not _herds_restored or not MMORPGNetwork.is_authority():
		return
	var growth := _growth()
	if growth == null or not ("settlements" in growth):
		return
	for settlement_id_variant in growth.settlements.keys():
		var settlement_id := str(settlement_id_variant)
		var settlement: Dictionary = growth.settlements[settlement_id]
		var center: Vector2 = settlement.get("center", Vector2.ZERO)
		var region_id := WorldLifeSimulation.region_id_at(center.x, center.y)
		if region_id.is_empty():
			continue
		var report := WorldLifeSimulation.get_region_report(region_id)
		var food := float(report.get("economy", {}).get("food", 0.0))
		var populations: Dictionary = report.get("populations", {})
		var predator_pressure := 0.0
		for species in ["grey_wolf", "frost_lynx", "cinder_hound", "cinder_wolf"]:
			predator_pressure += float(populations.get(species, 0.0))
		if not _herds.has(settlement_id):
			_herds[settlement_id] = {"count": 2, "revision": 1, "animals": [], "last_simulated_day": LivingWorldSystem.get_world_day()}
			_migrate_herd(settlement_id)
		var herd: Dictionary = _herds.get(settlement_id, {"count": 4, "revision": 1, "animals": []}).duplicate(true)
		var animals: Array = herd.get("animals", [])
		var current_day := LivingWorldSystem.get_world_day()
		var previous_day := int(herd.get("last_simulated_day", current_day))
		var elapsed_days := mini(maxi(0, current_day - previous_day), 30)
		for day_offset in range(elapsed_days):
			var sim_day := previous_day + day_offset + 1
			var newborns: Array[Dictionary] = []
			for animal in animals:
				animal["age_days"] = int(animal.get("age_days", 0)) + 1
				var health := float(animal.get("health", 100.0))
				if food < 6.0:
					health -= 1.0
				elif food > 20.0:
					health = minf(100.0, health + 0.12)
				if predator_pressure > 48.0:
					health -= 0.08
				if int(animal.get("age_days", 0)) > 18 * 365:
					health -= 0.35 + float(int(animal.get("age_days", 0)) - 18 * 365) / 3650.0
				animal["health"] = clampf(health, 0.0, 100.0)
				if int(animal.get("pregnant_until_day", -1)) > 0 and sim_day >= int(animal.get("pregnant_until_day", -1)):
					var next_sequence := int(herd.get("animal_sequence", animals.size())) + 1
					herd["animal_sequence"] = next_sequence
					newborns.append(_new_herd_animal(settlement_id, sim_day, str(animal.get("animal_id", "")), str(animal.get("father_id", "")), next_sequence, 0))
					animal["pregnant_until_day"] = -1
					animal["last_breeding_day"] = sim_day
			for animal in animals:
				if animals.size() >= 18:
					break
				if float(animal.get("health", 100.0)) < 65.0 or int(animal.get("age_days", 0)) < 2 * 365 or str(animal.get("sex", "female")) != "female":
					continue
				if food < 18.0 or int(animal.get("pregnant_until_day", -1)) > sim_day or sim_day - int(animal.get("last_breeding_day", -10000)) < 365:
					continue
				for mate in animals:
					if str(mate.get("sex", "female")) == "male" and int(mate.get("age_days", 0)) >= 2 * 365 and float(mate.get("health", 100.0)) >= 65.0:
						animal["pregnant_until_day"] = sim_day + 280
						animal["father_id"] = str(mate.get("animal_id", ""))
						animal["last_breeding_day"] = sim_day
						break
			animals.append_array(newborns)
			herd["last_simulated_day"] = previous_day + elapsed_days
		# Wildlife and food pressure now affect actual persistent individuals, not a random count.
		for animal in animals:
			if float(animal.get("health", 100.0)) <= 0.0:
				animal["dead"] = true
		for i in range(animals.size() - 1, -1, -1):
			if bool(animals[i].get("dead", false)):
				animals.remove_at(i)
		herd["animals"] = animals
		herd["count"] = animals.size()
		herd["revision"] = int(herd.get("revision", 0)) + 1
		_herds[settlement_id] = herd
		_simulate_settlement_farm(settlement_id, center, region_id, current_day)
	_persist_herds()
	_persist_farms()
	_rebuild_livestock_visuals()

func _ensure_settlement_farm(settlement_id: String, center: Vector2) -> void:
	if _farms.has(settlement_id):
		return
	var plots: Array[Dictionary] = []
	var farm_center := center + Vector2(-34.0, 17.0)
	for row in range(5):
		for plant_index in range(8):
			var world_x := farm_center.x - 5.0 + float(row) * 2.5
			var world_z := farm_center.y - 4.2 + float(plant_index) * 1.2
			plots.append({"plot_id":"%s_field_%02d" % [settlement_id, row * 8 + plant_index], "x":world_x, "z":world_z, "seed":"", "stage":0, "growth":0.0, "moisture":0.3, "last_day":LivingWorldSystem.get_world_day()})
	_farms[settlement_id] = {"seed_bank":24, "plots":plots, "revision":1}

func _simulate_settlement_farm(settlement_id: String, center: Vector2, region_id: String, current_day: int) -> void:
	var farm: Dictionary = _farms.get(settlement_id, {}).duplicate(true)
	if farm.is_empty():
		return
	var plots: Array = farm.get("plots", [])
	for plot in plots:
		var elapsed := mini(maxi(0, current_day - int(plot.get("last_day", current_day))), 30)
		if elapsed <= 0 or str(plot.get("seed", "")).is_empty() or int(plot.get("stage", 0)) >= 3:
			plot["last_day"] = current_day
			continue
		var position := Vector3(float(plot.get("x", 0.0)), _terrain.get_height(float(plot.get("x", 0.0)), float(plot.get("z", 0.0))), float(plot.get("z", 0.0)))
		var climate := ClimateSystem.sample_at(position)
		var water := HydrologySystem.update_cell(position, float(elapsed) * 60.0)
		var rainfall := float(climate.get("rainfall_mm_h", 0.0))
		var base_moisture := float(plot.get("moisture", 0.3))
		var moisture := clampf(maxf(float(water.get("soil_saturation", 0.0)), base_moisture) + rainfall * 0.001, 0.0, 1.0)
		var temperature := float(climate.get("temperature_c", 18.0))
		var thermal_fit := clampf(1.0 - absf(temperature - 19.0) / 32.0, 0.1, 1.0)
		var moisture_fit := clampf((moisture - 0.1) / 0.55, 0.0, 1.0)
		if moisture > 0.92: moisture_fit *= 0.5
		var season_factor := 0.25 if ClimateSystem.get_season_name() == "Winter" else 1.0
		moisture = clampf(moisture - maxf(temperature, 0.0) * 0.00035 * float(elapsed), 0.0, 1.0)
		plot["moisture"] = moisture
		plot["growth"] = float(plot.get("growth", 0.0)) + float(elapsed) * 0.18 * thermal_fit * moisture_fit * season_factor
		if float(plot["growth"]) >= 1.0:
			plot["growth"] = 0.0
			plot["stage"] = mini(3, int(plot.get("stage", 0)) + 1)
		plot["last_day"] = current_day
	farm["plots"] = plots
	farm["revision"] = int(farm.get("revision", 0)) + 1
	_farms[settlement_id] = farm
	_refresh_farm_visuals(settlement_id)

func work_farm(worker: Node3D) -> bool:
	if worker == null or not _herds_restored or not MMORPGNetwork.is_authority():
		return false
	var worker_name := str(worker.get("npc_name")) if worker.get("npc_name") != null else "A farmer"
	var settlement_id := ""
	var best_distance := 90.0
	var growth := _growth()
	if growth == null:
		return false
	for key in growth.settlements.keys():
		var center: Vector2 = growth.settlements[key].get("center", Vector2.ZERO)
		var distance := worker.global_position.distance_to(Vector3(center.x, worker.global_position.y, center.y))
		if distance < best_distance:
			best_distance = distance
			settlement_id = str(key)
	if settlement_id.is_empty():
		return false
	var farm: Dictionary = _farms.get(settlement_id, {}).duplicate(true)
	if farm.is_empty():
		return false
	var plots: Array = farm.get("plots", [])
	var chosen := -1
	for i in range(plots.size()):
		if int(plots[i].get("stage", 0)) >= 3:
			chosen = i
			break
	if chosen < 0 and int(farm.get("seed_bank", 0)) > 0:
		for i in range(plots.size()):
			if str(plots[i].get("seed", "")).is_empty():
				chosen = i
				break
	if chosen < 0:
		for i in range(plots.size()):
			if int(plots[i].get("stage", 0)) in [1, 2]:
				chosen = i
				break
	if chosen < 0:
		return false
	var plot: Dictionary = plots[chosen]
	if int(plot.get("stage", 0)) >= 3:
		var region_id := WorldLifeSimulation.region_id_at(float(plot.get("x", 0.0)), float(plot.get("z", 0.0)))
		if region_id.is_empty(): region_id = "elyndor"
		WorldLifeSimulation.record_local_production(region_id, "food", 2.0)
		farm["seed_bank"] = int(farm.get("seed_bank", 0)) + 1
		plot["seed"] = ""
		plot["stage"] = 0
		plot["growth"] = 0.0
		EventBus.activity.emit("%s harvests crops for %s" % [worker_name, str(growth.settlements[settlement_id].get("name", settlement_id))], "world")
	elif str(plot.get("seed", "")).is_empty():
		var season_name := ClimateSystem.get_season_name()
		plot["seed"] = "carrot" if season_name == "Winter" else ("berry" if season_name == "Summer" else "wheat")
		plot["stage"] = 1
		plot["growth"] = 0.0
		plot["last_day"] = LivingWorldSystem.get_world_day()
		farm["seed_bank"] = maxi(0, int(farm.get("seed_bank", 0)) - 1)
		EventBus.activity.emit("%s plants a new crop row" % worker_name, "world")
	else:
		plot["moisture"] = clampf(float(plot.get("moisture", 0.3)) + 0.15, 0.0, 1.0)
		plot["growth"] = minf(0.95, float(plot.get("growth", 0.0)) + 0.12)
		EventBus.activity.emit("%s tends the growing fields" % worker_name, "world")
	farm["plots"] = plots
	farm["revision"] = int(farm.get("revision", 0)) + 1
	_farms[settlement_id] = farm
	_persist_farms()
	_refresh_farm_visuals(settlement_id)
	return true

func apply_wildlife_pressure(position: Vector3, kind: String) -> bool:
	if not _herds_restored or not MMORPGNetwork.is_authority():
		return false
	var changed := false
	if kind in ["boar", "wild_boar", "deer", "red_deer", "elk", "rabbit"]:
		for settlement_id in _farms.keys():
			var farm: Dictionary = _farms[settlement_id]
			var plots: Array = farm.get("plots", [])
			for plot in plots:
				if int(plot.get("stage", 0)) <= 0:
					continue
				var distance := position.distance_to(Vector3(float(plot.get("x", 0.0)), position.y, float(plot.get("z", 0.0))))
				if distance <= 5.5:
					plot["growth"] = maxf(0.0, float(plot.get("growth", 0.0)) - 0.2)
					if float(plot.get("growth", 0.0)) <= 0.0 and int(plot.get("stage", 0)) > 1:
						plot["stage"] = int(plot["stage"]) - 1
					changed = true
				farm["plots"] = plots
				_farms[settlement_id] = farm
			if changed:
				_refresh_farm_visuals(str(settlement_id))
	elif kind in ["wolf", "grey_wolf", "brown_bear", "bear", "cougar", "dire_wolf", "snow_leopard", "jaguar", "marsh_crocodile", "hyena", "sand_cat", "savanna_lion", "lynx", "red_fox", "snow_fox"]:
		for settlement_id in _herds.keys():
			var herd: Dictionary = _herds[settlement_id]
			var animals: Array = herd.get("animals", [])
			for animal in animals:
				var center := _settlement_center(str(settlement_id))
				if position.distance_to(Vector3(center.x, position.y, center.y)) > 58.0:
					continue
				if randf() < 0.12:
					animal["health"] = maxf(0.0, float(animal.get("health", 100.0)) - 18.0)
					changed = true
			herd["animals"] = animals
			herd["count"] = animals.size()
			_herds[settlement_id] = herd
	if changed:
		_persist_farms()
		_persist_herds()
		_rebuild_livestock_visuals()
	return changed

func _settlement_center(settlement_id: String) -> Vector2:
	var growth := _growth()
	if growth and growth.settlements.has(settlement_id):
		return growth.settlements[settlement_id].get("center", Vector2.ZERO)
	return Vector2.ZERO

func _rebuild_livestock_visuals() -> void:
	for settlement_id_variant in _visuals.keys():
		var settlement_id := str(settlement_id_variant)
		var root: Node3D = _visuals[settlement_id]
		var pen := root.get_node_or_null("Livestock") as Node3D
		if pen == null:
			continue
		for child in pen.get_children():
			if child.has_meta("society_livestock") or child.name.begins_with("Livestock_"):
				child.queue_free()
		var animals: Array = _herds.get(settlement_id, {}).get("animals", [])
		for i in range(mini(animals.size(), 8)):
			var animal := _build_cow(i, animals[i])
			animal.position = Vector3(-2.7 + float(i % 3) * 2.5, 0.0, -2.2 + float(i / 3) * 2.6)
			pen.add_child(animal)

func _refresh_all_society_visuals() -> void:
	for settlement_id_variant in _farm_visuals.keys():
		_refresh_farm_visuals(str(settlement_id_variant))
	_rebuild_livestock_visuals()

func _persist_farms() -> void:
	if (MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority()) or not is_instance_valid(MMORPGWorldState):
		return
	MMORPGWorldState.set_world_value(HERD_SECTION, FARM_KEY, _farms)

func _persist_herds() -> void:
	if (MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority()) or not is_instance_valid(MMORPGWorldState):
		return
	MMORPGWorldState.set_world_value(HERD_SECTION, HERD_KEY, _herds)

func _box(size: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	node.mesh = mesh
	node.material_override = material
	return node

# Enclosure rails are solid: walking through a farm or pen fence breaks the
# illusion faster than any missing detail.
func _solid_rail(size: Vector3, material: Material, at: Vector3) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = at
	body.add_child(_box(size, material))
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	return body

func _sphere(size: Vector3, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	node.mesh = mesh
	node.scale = size
	node.material_override = material
	return node

func _capsule(radius: float, height: float, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	node.mesh = mesh
	node.material_override = material
	return node

func _mat(color: Color) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.9
	return material
