extends Node

const FARM_PLOT = preload("res://entities/farm_plot.gd")

const CROPS := {
	"wheat_seed": {"crop":"wheat", "yield":"wheat", "days": 2, "color": Color(0.72, 0.62, 0.24)},
	"carrot_seed": {"crop":"carrot", "yield":"carrot", "days": 2, "color": Color(0.88, 0.42, 0.18)},
	"berry_seed": {"crop":"berry", "yield":"farm_berries", "days": 3, "color": Color(0.56, 0.22, 0.48)}
}
var plots: Array[Dictionary] = []
var visuals: Array[Node3D] = []
var selected_seed := "wheat_seed"
var _clock := 0.0

func _ready() -> void:
	add_to_group("farming_system")
	_load_state()
	call_deferred("_rebuild_visuals")

func _input(event: InputEvent) -> void:
	if GameManager.input_locked or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	# Farming keys avoid the global bindings: F2 (network panel), F3 (build settings),
	# N (dungeon map), H (hide hints), E/Q/Z/Y/U (interaction, potion, dodge, etc.).
	if event.keycode == KEY_F4: selected_seed = "wheat_seed"; EventBus.toast.emit("Selected wheat seeds", "info")
	elif event.keycode == KEY_F11: selected_seed = "carrot_seed"; EventBus.toast.emit("Selected carrot seeds", "info")
	elif event.keycode == KEY_F12: selected_seed = "berry_seed"; EventBus.toast.emit("Selected berry seeds", "info")
	elif event.keycode == KEY_6: _create_plot()
	elif event.keycode == KEY_7: plant_nearest()
	elif event.keycode == KEY_8: _tend_nearest("water")
	elif event.keycode == KEY_KP_4: _tend_nearest("prune")
	elif event.keycode == KEY_KP_5: _tend_nearest("harvest")
	if event.keycode in [KEY_F4, KEY_F11, KEY_F12, KEY_6, KEY_7, KEY_8, KEY_KP_4, KEY_KP_5]: get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_clock += delta
	if _clock < 45.0:
		return
	var elapsed := _clock
	_clock = 0.0
	var changed := false
	for plot in plots:
		if str(plot.get("seed", "")) == "" or int(plot.get("stage", 0)) >= 3:
			continue
		var position := Vector3(float(plot.get("x", 0.0)), float(plot.get("y", 0.0)), float(plot.get("z", 0.0)))
		var water_state := HydrologySystem.update_cell(position, elapsed)
		var moisture := float(water_state.get("soil_saturation", 0.0))
		var flood_risk := float(water_state.get("flood_risk", 0.0))
		plot["soil_moisture"] = moisture
		plot["water"] = clampi(roundi(moisture * 4.0), 0, 4)
		plot["flood_stress"] = flood_risk
		var climate := ClimateSystem.sample_at(position)
		var temperature := float(climate.get("temperature_c", 18.0))
		var seasonal_factor := 1.0
		var season_name := ClimateSystem.get_season_name()
		var seed_id := str(plot.get("seed", ""))
		if season_name == "Winter":
			seasonal_factor = 0.25 if seed_id == "carrot_seed" else 0.12
		elif season_name == "Autumn":
			seasonal_factor = 0.9 if seed_id == "wheat_seed" else 0.7
		elif season_name == "Summer":
			seasonal_factor = 1.0 if seed_id != "berry_seed" else 0.85
		else:
			seasonal_factor = 1.0
		if temperature < 3.0:
			seasonal_factor *= 0.45
		elif temperature < 8.0 or temperature > 34.0:
			seasonal_factor *= 0.7
		var moisture_factor := clampf((moisture - 0.12) / 0.48, 0.0, 1.0)
		if moisture > 0.92:
			moisture_factor *= 0.55 # waterlogged roots lose oxygen
		var flood_factor := (1.0 if PlayerBusinessSystem.has_public_project_at(position, "flood_barrier") else 1.0 - clampf(flood_risk * 0.9, 0.0, 0.9))
		var growth_delta := 0.22 * seasonal_factor * moisture_factor * flood_factor * (elapsed / 45.0)
		if moisture < 0.08:
			growth_delta = 0.0
		plot["growth"] = float(plot.get("growth", 0.0)) + growth_delta
		if float(plot["growth"]) >= 1.0:
			plot["stage"] = mini(3, int(plot.get("stage", 0)) + 1)
			plot["growth"] = 0.0
		changed = true
	if changed:
		_save_state()
		_rebuild_visuals()

func _create_plot() -> void:
	var player: Node3D = GameManager.player
	if player == null:
		return
	var point := player.global_position + -player.global_transform.basis.z * 3.0
	point.y = _ground_height(point)
	var permission := PlayerBusinessSystem.build_permission_at(point)
	if not bool(permission.get("allowed", false)):
		EventBus.toast.emit(str(permission.get("reason", "Gardening is not permitted here.")), "warning")
		return
	for plot in plots:
		if Vector2(float(plot.x), float(plot.z)).distance_to(Vector2(point.x, point.z)) < 2.4:
			EventBus.toast.emit("There is already a garden bed here.", "info")
			return
	if not PlayerData.remove_item("wood_log", 2):
		EventBus.toast.emit("Need 2 wood logs to edge a garden bed.", "warning")
		return
	plots.append({"x":point.x,"y":point.y,"z":point.z,"seed":"","stage":0,"water":0,"soil_moisture":0.25,"flood_stress":0.0,"growth":0.0,"pruned":false,"settlement_id":str(permission.get("settlement_id", ""))})
	_save_state(); _rebuild_visuals(); EventBus.toast.emit("Garden bed prepared. Press %s at the bed to plant; F4/F11/F12 choose the seed." % UIKit.binding_text("interact"), "success")

func create_plot_at(point: Vector3, settlement_id: String = "", building_id: String = "") -> bool:
	for plot in plots:
		if Vector2(float(plot.x), float(plot.z)).distance_to(Vector2(point.x, point.z)) < 2.4:
			return false
	plots.append({"x":point.x,"y":point.y,"z":point.z,"seed":"","stage":0,"water":0,"soil_moisture":0.25,"flood_stress":0.0,"growth":0.0,"pruned":false,"settlement_id":settlement_id,"building_id":building_id})
	_save_state(); _rebuild_visuals()
	return true

func _tend_nearest(action: String) -> void:
	var player: Node3D = GameManager.player
	if player == null: return
	var idx := _nearest_plot(player.global_position)
	if idx < 0: EventBus.toast.emit("No garden bed nearby.", "warning"); return
	if action == "water":
		_water_plot(idx)
	elif action == "prune":
		_prune_plot(idx)
	elif action == "harvest":
		_harvest_plot(idx, player)

func _water_plot(idx: int) -> void:
	var plot: Dictionary = plots[idx]
	if int(plot.stage) >= 3 or str(plot.seed) == "": EventBus.toast.emit("Nothing here needs watering.", "info"); return
	plot.water = mini(4, int(plot.water) + 3)
	plot.soil_moisture = clampf(float(plot.get("soil_moisture", 0.25)) + 0.35, 0.0, 1.0)
	HydrologySystem.add_soil_moisture(Vector3(float(plot.x), float(plot.y), float(plot.z)), 0.35)
	EventBus.toast.emit("You water the crop. Moisture: %d/4" % int(plot.water), "success")
	_save_state(); _rebuild_visuals()

func _prune_plot(idx: int) -> void:
	var plot: Dictionary = plots[idx]
	if str(plot.seed) != "berry_seed" or int(plot.stage) < 1: EventBus.toast.emit("Only a growing berry bush needs pruning.", "info"); return
	plot.pruned = true; EventBus.toast.emit("You prune the berry bush for healthier growth.", "success")
	_save_state(); _rebuild_visuals()

func _harvest_plot(idx: int, player: Node3D) -> void:
	var plot: Dictionary = plots[idx]
	if int(plot.stage) < 3: EventBus.toast.emit("The crop is not ripe yet.", "warning"); return
	var seed_id := str(plot.seed)
	var yield_id := str(CROPS[seed_id]["yield"])
	var amount := 3 if seed_id == "berry_seed" and bool(plot.pruned) else 2
	PlayerData.add_item(yield_id, amount)
	PlayerData.add_item(seed_id, 1)
	plot.seed = ""; plot.stage = 0; plot.water = 0; plot.growth = 0.0; plot.pruned = false
	if player != null and player.get("skills"): player.skills.train("farming", 0.5)
	EventBus.toast.emit("Harvest gathered. You saved a seed for the next planting.", "success")
	_save_state(); _rebuild_visuals()

func _plant_plot(idx: int) -> void:
	var plot: Dictionary = plots[idx]
	if str(plot.seed) != "": EventBus.toast.emit("This bed is already planted.", "warning"); return
	if not PlayerData.remove_item(selected_seed, 1):
		EventBus.toast.emit("You need %s. F4/F11/F12 choose a seed." % ItemDB.display_name(ItemDB.make(selected_seed)), "warning")
		return
	plot.seed = selected_seed; plot.stage = 0; plot.water = 0; plot.soil_moisture = HydrologySystem.get_soil_moisture(Vector3(float(plot.x), float(plot.y), float(plot.z))); plot.growth = 0.0
	_save_state(); _rebuild_visuals(); EventBus.toast.emit("Seed planted. Press %s again to water it." % UIKit.binding_text("interact"), "success")

## E-interaction entry point used by FarmPlot.
func plot_prompt(idx: int) -> String:
	if idx < 0 or idx >= plots.size(): return ""
	var plot: Dictionary = plots[idx]
	if str(plot.get("seed", "")).is_empty():
		return "Plant %s (F4/F11/F12 selects seed)" % ItemDB.display_name(ItemDB.make(selected_seed))
	var yield_id := str(CROPS.get(str(plot.seed), {}).get("yield", "wheat"))
	var label := ItemDB.display_name(ItemDB.make(yield_id))
	if int(plot.get("stage", 0)) >= 3:
		return "Harvest %s" % label
	return "Water the %s (stage %d/3)" % [label, int(plot.get("stage", 0))]

func interact_plot(idx: int, player: Node3D = null) -> void:
	if idx < 0 or idx >= plots.size(): return
	var plot: Dictionary = plots[idx]
	if str(plot.get("seed", "")).is_empty():
		_plant_plot(idx)
	elif int(plot.get("stage", 0)) >= 3:
		_harvest_plot(idx, player)
	else:
		_water_plot(idx)

func plant_nearest() -> void:
	var player: Node3D = GameManager.player
	if player == null: return
	var idx := _nearest_plot(player.global_position)
	if idx < 0: EventBus.toast.emit("Prepare a garden bed first with 6.", "warning"); return
	_plant_plot(idx)

func npc_work_nearest_plot(worker: Node3D) -> bool:
	if worker == null or (MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority()):
		return false
	var worker_name := str(worker.get("npc_name")) if worker.get("npc_name") != null else "farmer"
	var idx := -1
	var best_distance := 22.0
	var visual_changed := false
	for i in range(plots.size()):
		var plot_position := Vector3(float(plots[i].get("x", 0.0)), float(plots[i].get("y", 0.0)), float(plots[i].get("z", 0.0)))
		var distance := worker.global_position.distance_to(plot_position)
		var plot_owner := str(plots[i].get("owner_npc", ""))
		if distance < best_distance and (plot_owner == str(worker.get("npc_name")) or (plot_owner.is_empty() and bool(plots[i].get("npc_managed", false)))):
			best_distance = distance
			idx = i
	if idx < 0:
		var point := worker.global_position + Vector3(3.0, 0.0, 2.0)
		point.y = _ground_height(point)
		create_plot_at(point)
		idx = plots.size() - 1
		plots[idx]["owner_npc"] = worker_name
		plots[idx]["npc_managed"] = true
		visual_changed = true
	var plot: Dictionary = plots[idx]
	if str(plot.get("seed", "")).is_empty():
		var season_name := ClimateSystem.get_season_name()
		var selected := "wheat_seed"
		if season_name == "Winter":
			selected = "carrot_seed"
		elif season_name == "Summer":
			selected = "berry_seed"
		plot["seed"] = selected
		plot["stage"] = 0
		plot["growth"] = 0.0
		plot["soil_moisture"] = HydrologySystem.get_soil_moisture(Vector3(float(plot.x), float(plot.y), float(plot.z)))
		plot["npc_planted_day"] = LivingWorldSystem.get_world_day()
		visual_changed = true
		if worker.has_method("set_work_pose"):
			worker.set_work_pose("tend")
	elif int(plot.get("stage", 0)) >= 3:
		var crop_id := str(plot.get("seed", "wheat_seed"))
		var yield_id := str(CROPS.get(crop_id, CROPS["wheat_seed"]).get("yield", "wheat"))
		var region_id := WorldLifeSimulation.region_id_at(worker.global_position.x, worker.global_position.z)
		if region_id.is_empty(): region_id = "elyndor"
		var yield_amount := 2.0 if crop_id != "berry_seed" else 3.0
		WorldLifeSimulation.record_local_production(region_id, "food", yield_amount)
		WorldLifeSimulation.record_local_resource_production(region_id, yield_id, yield_amount)
		plot["seed"] = ""
		plot["stage"] = 0
		plot["growth"] = 0.0
		visual_changed = true
		if worker.has_method("set_work_pose"):
			worker.set_work_pose("gather")
		EventBus.activity.emit("%s harvests %s from the settlement fields" % [worker_name, yield_id.replace("_", " ")], "world")
	else:
		var plot_position := Vector3(float(plot.x), float(plot.y), float(plot.z))
		HydrologySystem.add_soil_moisture(plot_position, 0.08)
		plot["soil_moisture"] = clampf(float(plot.get("soil_moisture", 0.2)) + 0.08, 0.0, 1.0)
		plot["growth"] = minf(1.0, float(plot.get("growth", 0.0)) + 0.08)
		if float(plot["growth"]) >= 1.0:
			plot["growth"] = 0.0
			plot["stage"] = mini(3, int(plot.get("stage", 0)) + 1)
			visual_changed = true
		if worker.has_method("set_work_pose"):
			worker.set_work_pose("tend")
	_save_state()
	if visual_changed:
		_rebuild_visuals()
	return true

func apply_wildlife_damage_at(position: Vector3, damage: float = 0.25) -> bool:
	if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
		return false
	var idx := -1
	var best_distance := 4.5
	for i in range(plots.size()):
		if str(plots[i].get("seed", "")).is_empty():
			continue
		var plot_position := Vector3(float(plots[i].get("x", 0.0)), float(plots[i].get("y", 0.0)), float(plots[i].get("z", 0.0)))
		var distance := plot_position.distance_to(position)
		if distance < best_distance:
			best_distance = distance
			idx = i
	if idx < 0:
		return false
	var plot: Dictionary = plots[idx]
	plot["growth"] = maxf(0.0, float(plot.get("growth", 0.0)) - damage)
	if float(plot.get("growth", 0.0)) <= 0.0 and int(plot.get("stage", 0)) > 0:
		plot["stage"] = maxi(0, int(plot.get("stage", 0)) - 1)
	plot["wildlife_damage_day"] = LivingWorldSystem.get_world_day()
	_save_state()
	_rebuild_visuals()
	return true

func _nearest_plot(pos: Vector3) -> int:
	var best := -1; var best_d := 4.0
	for i in range(plots.size()):
		var d := pos.distance_to(Vector3(float(plots[i].x), float(plots[i].y), float(plots[i].z)))
		if d < best_d: best_d = d; best = i
	return best

func _ground_height(p: Vector3) -> float:
	var chunk_manager := get_tree().get_first_node_in_group("chunk_manager")
	if chunk_manager != null and chunk_manager.has_method("get_height"):
		return float(chunk_manager.get_height(p.x, p.z)) + 0.08
	return GameManager.ground_height(p.x, p.z) + 0.08

func _save_state() -> void:
	PlayerData.stats["farm_plots"] = plots.duplicate(true)

func restore_from_player_data() -> void:
	_load_state()
	_rebuild_visuals()

func _load_state() -> void:
	var saved: Variant = PlayerData.stats.get("farm_plots", [])
	if saved is Array: plots.assign(saved)

func _rebuild_visuals() -> void:
	for v in visuals:
		if is_instance_valid(v): v.queue_free()
	visuals.clear()
	for plot_i in range(plots.size()):
		var plot: Dictionary = plots[plot_i]
		var root: Node3D = FARM_PLOT.new()
		root.set("plot_index", plot_i)
		root.position = Vector3(float(plot.x), float(plot.y), float(plot.z))
		root.set_meta("building_id", str(plot.get("building_id", "")))
		root.set_meta("settlement_id", str(plot.get("settlement_id", "")))
		root.add_to_group("player_built")
		get_tree().current_scene.add_child(root)
		visuals.append(root)
		var soil := MeshInstance3D.new()
		soil.name = "FarmSoil"
		var soil_mesh := BoxMesh.new(); soil_mesh.size = Vector3(1.8, 0.12, 1.8); soil.mesh = soil_mesh
		soil.material_override = BuildingKit.soil_material(int(plot.get("water", 0)) > 0)
		root.add_child(soil)
		# Raised timber edging makes the bed readable against uneven terrain.
		for edge in range(4):
			var border := MeshInstance3D.new(); var border_mesh := BoxMesh.new(); border_mesh.size = Vector3(1.92,0.16,0.12) if edge < 2 else Vector3(0.12,0.16,1.8); border.mesh = border_mesh
			border.position = Vector3(0,0.08,(-0.88 if edge == 0 else (0.88 if edge == 1 else 0.0))) if edge < 2 else Vector3((-0.88 if edge == 2 else 0.88),0.08,0)
			var wood_mat := StandardMaterial3D.new(); wood_mat.albedo_color = Color(0.30,0.19,0.10); wood_mat.roughness = 0.95; border.material_override = wood_mat; root.add_child(border)
		var seed_id := str(plot.get("seed", ""))
		if seed_id == "": continue
		var stage := int(plot.get("stage",0))
		var plant_count := 3 if stage == 0 else 5
		for i in range(plant_count):
			var px := -0.48 + float(i % 3) * 0.48
			var pz := -0.42 + float(i / 3) * 0.55
			var stem := MeshInstance3D.new(); var stem_mesh := CylinderMesh.new(); stem_mesh.top_radius = 0.025; stem_mesh.bottom_radius = 0.04; stem_mesh.height = 0.28 + float(stage) * 0.22; stem.mesh = stem_mesh
			var stem_mat := StandardMaterial3D.new(); stem_mat.albedo_color = Color(0.20,0.38,0.12); stem.material_override = stem_mat; stem.position = Vector3(px,stem_mesh.height * 0.5 + 0.08,pz); root.add_child(stem)
			for leaf_side in [-1.0,1.0]:
				var leaf := MeshInstance3D.new(); var leaf_mesh := SphereMesh.new(); leaf_mesh.radius = 0.13 + float(stage) * 0.035; leaf_mesh.height = 0.09 + float(stage) * 0.02; leaf.mesh = leaf_mesh
				var leaf_mat := StandardMaterial3D.new(); leaf_mat.albedo_color = Color(0.24,0.48,0.16) if seed_id != "berry_seed" else Color(0.18,0.40,0.20); leaf_mat.roughness = 0.8; leaf.material_override = leaf_mat
				leaf.position = Vector3(px + leaf_side * 0.12,stem_mesh.height * 0.58 + 0.08,pz); leaf.scale = Vector3(1.0,0.55,1.6); root.add_child(leaf)
			if stage >= 2:
				var fruit := MeshInstance3D.new(); var fruit_mesh := SphereMesh.new(); fruit_mesh.radius = 0.095 if seed_id != "carrot_seed" else 0.12; fruit_mesh.height = fruit_mesh.radius * 2.0; fruit.mesh = fruit_mesh
				var fruit_mat := StandardMaterial3D.new(); fruit_mat.albedo_color = Color(0.68,0.18,0.12) if seed_id == "berry_seed" else (Color(0.90,0.42,0.12) if seed_id == "carrot_seed" else Color(0.78,0.68,0.24)); fruit_mat.roughness = 0.55; fruit.material_override = fruit_mat
				fruit.position = Vector3(px,stem_mesh.height + 0.08,pz); root.add_child(fruit)
