extends Node

# Development probe: Dreadwood apex forest. Verifies the authored region, the
# closed canopy, tier-6 danger scaling, live apex spawns, the trailhead waystone
# and the gated rare seams, then captures the canopy and the threshold.

const CENTER := Vector2(650.0, -55.0)
const THRESHOLD := Vector2(540.0, -55.0)

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D
var _camera: Camera3D
var _noise: TerrainNoise
var _director: Node
var _spawned: Monster
var _perf_on := false
var _perf_frames := 0
var _perf_total := 0.0
var _perf_max := 0.0
var _perf_deltas: Array[float] = []
var _base_on := false
var _base_done := false
var _base_frames := 0
var _base_total := 0.0

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_noise = TerrainNoise.new(GameManager.world_seed)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_APEX %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if not _base_done and _t >= 2.0:
		_base_on = true
	if _base_on:
		_base_frames += 1
		_base_total += delta
	if not _base_done and _t >= 4.0:
		_base_done = true
		_base_on = false
		print("PROBE_APEX baseline frames=%d avg_ms=%.2f fps=%.1f" % [
			_base_frames, _base_total / maxf(float(_base_frames), 1.0) * 1000.0,
			float(_base_frames) / maxf(_base_total, 0.001)])
	if _perf_on:
		_perf_frames += 1
		_perf_total += delta
		_perf_max = maxf(_perf_max, delta)
		_perf_deltas.append(delta)
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_enter_forest()
	elif _stage == 1 and _t >= 12.0:
		_stage = 2
		_run_checks()
		_frame_canopy()
		_perf_on = true
	elif _stage == 2 and _t >= 14.0:
		_stage = 3
		_print_perf()
		_capture("dreadwood_canopy.png")
		_frame_threshold()
	elif _stage == 3 and _t >= 15.8:
		_stage = 4
		_capture("dreadwood_threshold.png")
		_finish()

func _enter_forest() -> void:
	var player: Player = GameManager.player
	if player == null:
		_check(false, "player present")
		_finish()
		return
	if GameManager.current_state != GameManager.GameState.PLAYING:
		GameManager.current_state = GameManager.GameState.PLAYING
	# The interior is a level 51-70 country; keep the probe's traveller physically
	# out of reach while the director seeds real pressure at ground level.
	player.set_physics_process(false)
	player.health.max_health = 1000000.0
	player.health.current_health = 1000000.0
	player.global_position = Vector3(CENTER.x, _noise.get_height(CENTER.x, CENTER.y) + 150.0, CENTER.y)
	_prepare_capture()
	_sample_heart()
	var menu: GameMenu = get_tree().get_first_node_in_group("game_menu") as GameMenu
	if menu != null:
		menu.close_menu()
	_director = get_tree().get_first_node_in_group("threat_director")
	if _director != null:
		_spawned = _director.call("_spawn_species", "rootbound_guardian", CENTER + Vector2(9.0, 4.0), 6, "dreadwood", -1)
		_director.set("_encounter_timer", 0.0)
	else:
		_check(false, "threat director present")

func _run_checks() -> void:
	var errors := WorldGeography.validate_definitions()
	_check(errors.is_empty(), "geography definitions validate", str(errors))

	var region := WorldGeography.region_at(CENTER.x, CENTER.y)
	_check(str(region.get("id", "")) == "dreadwood", "Dreadwood owns its interior", str(region.get("id", "none")))
	_check(str(region.get("name", "")) == "Dreadwood", "region name is Dreadwood", str(region.get("name", "none")))
	_check(int(region.get("tier", 0)) == 6, "Dreadwood is a tier 6 territory", "tier %d" % int(region.get("tier", 0)))
	_check(str(WorldGeography.region_at(THRESHOLD.x, THRESHOLD.y).get("id", "")) != "dreadwood", "trailhead sits outside the canopy")

	var height := _noise.get_height(CENTER.x, CENTER.y)
	var biome := int(_noise.get_biome(CENTER.x, CENTER.y, height))
	_check(biome == int(TerrainNoise.Biome.JUNGLE), "interior resolves to jungle biome", "biome %d" % biome)
	var canopy := _noise.get_forest_density(CENTER.x, CENTER.y, height)
	_check(canopy >= 0.98, "canopy is closed at the heart", "density %.2f" % canopy)
	var outer_canopy := _noise.get_forest_density(THRESHOLD.x, THRESHOLD.y, _noise.get_height(THRESHOLD.x, THRESHOLD.y))
	_check(outer_canopy < 0.5, "canopy opens at the threshold", "density %.2f" % outer_canopy)
	var ground := _noise.get_ground_color(CENTER.x, CENTER.y, height)
	_check(ground.g < 0.30 and ground.r < 0.20, "forest floor is dark humus", "rgb %.2f/%.2f/%.2f" % [ground.r, ground.g, ground.b])

	var danger := WorldGeography.difficulty_at(CENTER.x, CENTER.y)
	_check(int(danger.get("tier", 0)) == 6, "danger resolves to Deadly", str(danger.get("name", "")))
	_check(str(danger.get("level_text", "")) == "Lv 51-70", "apex levels are 51-70", str(danger.get("level_text", "")))
	_check(absf(float(danger.get("reward_scale", 0.0)) - 3.8) < 0.01, "apex rewards are scaled 3.8x")

	var waystone_found := false
	for node in get_tree().get_nodes_in_group("poi_waystone"):
		if node is Node3D and str(node.get_meta("poi_name", "")) == "Dreadwood Threshold":
			waystone_found = true
			var spot := Vector2((node as Node3D).global_position.x, (node as Node3D).global_position.z)
			_check(spot.distance_to(THRESHOLD) < 1.5, "threshold waystone stands at the trailhead", "%.0f m" % spot.distance_to(THRESHOLD))
	_check(waystone_found, "Dreadwood Threshold waystone exists")

	var rare_kinds := {}
	for node in get_tree().get_nodes_in_group("poi_rare"):
		if node is ResourceNode:
			rare_kinds[str(node.name)] = str((node as ResourceNode).kind)
	_check(str(rare_kinds.get("Dreadheart Bloom", "")) == "orchid", "Dreadheart Bloom is a tier-5 pick", str(rare_kinds.get("Dreadheart Bloom", "missing")))
	_check(str(rare_kinds.get("Dreadstone Vein", "")) == "crystal", "Dreadstone Vein is a tier-5 seam", str(rare_kinds.get("Dreadstone Vein", "missing")))

	if _director != null:
		var pool: Array = _director.call("_species_for_region", "dreadwood", 6)
		var apex := ["rootbound_guardian", "abyss_mantis", "prism_stalker", "grave_hound"]
		var all_present := true
		for species_id in apex:
			if not (species_id in pool):
				all_present = false
		_check(all_present, "spawn pool is the apex roster", str(pool))

	if _spawned != null and is_instance_valid(_spawned):
		_check(_spawned.level >= 51 and _spawned.level <= 70, "spawned guardian rolls apex level", "level %d" % _spawned.level)
		_check(_spawned.max_hp > 700.0, "spawned guardian takes apex HP scaling", "%.0f hp" % _spawned.max_hp)
		_check(_spawned.damage > 45.0, "spawned guardian hits with apex damage", "%.1f" % _spawned.damage)
		_check(_spawned.gold_max >= 120, "spawned guardian carries apex gold", "%d-%d" % [_spawned.gold_min, _spawned.gold_max])
	else:
		_check(false, "director spawned an apex guardian")

	var wild_count := 0
	var wild_bad := 0
	for node in get_tree().get_nodes_in_group("enemy"):
		var monster := node as Monster
		if monster == null or not is_instance_valid(monster) or monster.health.is_dead:
			continue
		var spot := Vector2(monster.global_position.x, monster.global_position.z)
		if spot.distance_to(CENTER) > 130.0:
			continue
		if WorldGeography.region_id_at(spot.x, spot.y) != "dreadwood":
			continue
		wild_count += 1
		if monster.level < 51 or monster.level > 70:
			wild_bad += 1
	_check(wild_count >= 1, "ambient pressure seeds inside Dreadwood", "%d hostiles" % wild_count)
	_check(wild_bad == 0, "hostiles under the canopy stay in the apex band", "%d out of band" % wild_bad)

func _sample_heart() -> void:
	for center in [CENTER, Vector2(640.0, -25.0), Vector2(670.0, -85.0), Vector2(690.0, -40.0), Vector2(610.0, -60.0)]:
		var lowest := 99.0
		var highest := -99.0
		var below := 0
		var max_path := 0.0
		for iz in range(-3, 4):
			for ix in range(-3, 4):
				var p: Vector2 = center + Vector2(float(ix) * 18.0, float(iz) * 18.0)
				var h := _noise.get_height(p.x, p.y)
				lowest = minf(lowest, h)
				highest = maxf(highest, h)
				if h < 1.5:
					below += 1
				max_path = maxf(max_path, _noise.get_path_amount(p.x, p.y))
		print("APEX_HEART %s h=%.2f..%.2f below1.5=%d path=%.2f" % [
			str(center), lowest, highest, below, max_path])

func _prepare_capture() -> void:
	for path in ["PlayerHUD", "WorldMap", "DialogueBox", "StationPanel"]:
		var ui := _main.get_node_or_null(path)
		if ui is CanvasLayer:
			(ui as CanvasLayer).visible = false
		elif ui is CanvasItem:
			(ui as CanvasItem).visible = false
	var story := _main.get_node_or_null("StoryLayer")
	if story != null:
		story.set("_showing", false)
		var queue = story.get("_queue")
		if queue is Array:
			queue.clear()
		var card := story.get("_card") as CanvasItem
		if card != null:
			card.visible = false
	var player: Player = GameManager.player
	if player != null:
		player.visible = false
	_camera = Camera3D.new()
	_camera.fov = 70.0
	_camera.near = 0.1
	_camera.far = 2200.0
	add_child(_camera)
	_camera.current = true
	for child in _main.get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = false

func _print_perf() -> void:
	_perf_on = false
	if _perf_frames == 0:
		return
	var sorted := _perf_deltas.duplicate()
	sorted.sort()
	var p95: float = sorted[mini(sorted.size() - 1, int(sorted.size() * 0.95))]
	print("PROBE_APEX perf frames=%d avg_ms=%.2f p95_ms=%.2f max_ms=%.2f fps=%.1f" % [
		_perf_frames,
		_perf_total / float(_perf_frames) * 1000.0,
		p95 * 1000.0,
		_perf_max * 1000.0,
		float(_perf_frames) / maxf(_perf_total, 0.001)])

func _frame_canopy() -> void:
	if _camera == null:
		return
	var cam := CENTER + Vector2(-14.0, -62.0)
	_camera.fov = 74.0
	_camera.global_position = Vector3(cam.x, _noise.get_height(cam.x, cam.y) + 17.0, cam.y)
	_camera.look_at(Vector3(CENTER.x, _noise.get_height(CENTER.x, CENTER.y) + 7.0, CENTER.y), Vector3.UP)

func _frame_threshold() -> void:
	if _camera == null:
		return
	var ground := _noise.get_height(THRESHOLD.x, THRESHOLD.y)
	var cam := THRESHOLD + Vector2(-9.0, 0.0)
	_camera.fov = 74.0
	_camera.global_position = Vector3(cam.x, ground + 2.4, cam.y)
	_camera.look_at(Vector3(CENTER.x, ground + 4.0, CENTER.y), Vector3.UP)

func _capture(capture_name: String) -> void:
	var image := get_viewport().get_texture().get_image()
	if image == null:
		return
	var err := image.save_png("res://captures/" + capture_name)
	print("CAPTURE res://captures/%s err=%d" % [capture_name, err])

func _finish() -> void:
	print("PROBE_APEX RESULT checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
