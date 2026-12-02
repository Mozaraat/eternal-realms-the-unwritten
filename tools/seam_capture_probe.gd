extends Node

# Development capture probe: paved-to-grass seams at the four settlement edges.
#
# Brief 1 needs one eye-level and one grazing-angle frame per site so the
# paved-to-grass transition can be graded from captures. The paved-edge channel
# does not exist yet, so the frame direction is derived from authored data
# instead of a hardcoded heading:
#   * TerrainNoise.PATHS (systems/terrain_noise.gd:44) holds the painted
#     surfaces. Plaza and courtyard discs are the rows whose half width is
#     >= 5 m (village 7.6, spire 15.6, Aurelian 22.0, Highvale 17.0); lanes and
#     spurs are <= 4 m and are skipped.
#   * TerrainNoise.get_path_amount is the painted mask the terrain shader reads
#     as v_col.a (shaders/terrain.gdshader:213 starts the dirt band at 0.38,
#     :219 starts cobble at 0.58). From each site point the probe sweeps 72
#     bearings and marches each one until the mask crosses 0.58, bisecting the
#     crossing, then takes the nearest grass edge that stays closest to the
#     site's plaza radial. That keeps the camera on the edge the shader actually
#     draws instead of a nominal radius, and it does not assume the site's
#     plaza radial itself reaches grass: the authored village anchor sits on the
#     plaza / western-road junction, so a radial march there only ever crosses
#     paving. The chosen bearing, its distance and its offset from the plaza
#     radial are printed for every site.
#
# Run this only through the sandboxed runner (save isolation, 1280x720 window):
#   GODOT_EXE="C:/Users/krish/OneDrive/Desktop/Godot_v4.7.2-stable_win64.exe/Godot_v4.7.2-stable_win64.exe" \
#   GAMEPLAY_TIMEOUT=600 py tools/run_gameplay_tests.py \
#     --scene=res://tools/seam_capture_probe.tscn --visual --expect=SEAM_CAPTURES_OK
#
# --visual writes captures/validation/seam_<site>_eye.png and _graze.png.
# A --headless run still computes and prints every frame and still emits the
# marker, but a dummy renderer has no viewport texture, so it reports images=0:
# that is a frame-geometry check, not capture evidence. No input is required or
# synthesized; the probe auto-advances like the other tools/*_probe scenes.

const MAIN_SCENE := preload("res://scenes/main.tscn")
const CAPTURE_DIRECTORY := "res://captures/validation"

const EYE_HEIGHT := 1.55        # entities/player.gd:158 camera base height
const GRAZE_HEIGHT := 0.60
const EYE_FOV := 58.0
const GRAZE_FOV := 48.0
const EYE_BACK := 5.0           # stand this far on the grass side of the seam
const EYE_LOOK := 7.0           # aim this far past the seam on the paved side
const EYE_FOCUS_HEIGHT := 0.60  # puts the seam in the lower third of the frame
const GRAZE_RUN := 16.0         # 14-18 m along the seam, per the brief
const GRAZE_OUT := 1.0          # stand just on the grass side of the seam
const GRAZE_LOOK := 10.0
const COBBLE_AMOUNT := 0.58     # shaders/terrain.gdshader:219
const SURFACE_HALF_MIN := 5.0   # plaza / courtyard discs are wide rows in PATHS
const EDGE_SWEEP_STEPS := 72    # bearings searched per site (5 deg apart)
const EDGE_STEP := 0.20
const EDGE_SEARCH_RANGE := 12.0
const RADIAL_BIAS := 8.0        # score metres per radian away from the plaza radial

const SITES: Array[Dictionary] = [
	{"id": "village", "label": "Elyndor village plaza edge", "point": Vector3(-28.80, 3.40, -23.42), "ground": 3.40, "settlement": "Settlements/ElyndorVillage"},
	{"id": "spire", "label": "Frostveil spire courtyard gate", "point": Vector3(-250.00, 26.08, -185.00), "ground": 26.00, "settlement": "Settlements/ArcaneSpire"},
	{"id": "aurelian", "label": "Aurelian Reach outer plaza", "point": Vector3(-2740.35, 24.60, 1319.78), "ground": 24.50, "settlement": "Settlements/AurelianReach"},
	{"id": "highvale", "label": "Highvale plaza rim", "point": Vector3(-2213.00, 22.10, 1240.00), "ground": 22.00, "settlement": "Settlements/Highvale"},
]

var _main: Node3D
var _camera: Camera3D
var _previous_camera: Camera3D
var _noise: TerrainNoise
var _visual := false
var _frames := 0
var _images := 0
var _failures := 0
var _sites_captured := 0


func _ready() -> void:
	if not OS.get_user_data_dir().contains("Gameplay Validation"):
		push_error("Run through tools/run_gameplay_tests.py to isolate save files.")
		get_tree().quit(1)
		return
	_visual = DisplayServer.get_name() != "headless"
	if _visual:
		get_window().mode = Window.MODE_WINDOWED
		get_window().size = Vector2i(1280, 720)
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAPTURE_DIRECTORY))
	_main = MAIN_SCENE.instantiate() as Node3D
	get_tree().root.add_child(_main)
	get_tree().current_scene = _main
	await get_tree().process_frame
	await _run()


func _run() -> void:
	var ready := await _wait_until(30.0, func() -> bool:
		return is_instance_valid(GameManager.player) and GameManager.chunk_manager != null
	)
	if not ready:
		_failures += 1
		print("SEAM_RESULT sites=0 frames=0 images=0 failures=%d reason=world-not-ready" % _failures)
		get_tree().quit(1)
		return
	_camera = Camera3D.new()
	_camera.name = "SeamCamera"
	_camera.near = 0.05
	_camera.far = 1400.0
	add_child(_camera)
	_prepare_world()
	for site in SITES:
		await _capture_site(site)
	var token := _failures == 0 and _frames == SITES.size() * 2 and (_images == _frames or not _visual)
	print("SEAM_RESULT sites=%d frames=%d images=%d failures=%d headless=%s" % [
		_sites_captured, _frames, _images, _failures, str(not _visual)])
	if token:
		print("SEAM_CAPTURES_OK sites=%d frames=%d images=%d headless=%s%s" % [
			_sites_captured, _frames, _images, str(not _visual),
			"" if _visual else " (frame geometry only; rerun with --visual for PNGs)"])
	get_tree().quit(0 if token else 1)


func _prepare_world() -> void:
	var player := GameManager.player as Player
	if player != null:
		player.set("_invuln", 36000.0)
	# A fixed sun angle and clear weather keep the four seams comparable.
	var day := _main.get_node_or_null("DayNightCycle")
	if day != null:
		day.set("time_of_day", 0.42)
		if day.has_method("_update_visuals"):
			day.call("_update_visuals")
		day.set_process(false)
	var weather := get_tree().get_first_node_in_group("weather")
	if weather != null:
		# _apply_weather_state returns early when the kind is unchanged, so let it
		# set the kind itself instead of presetting it (systems/weather_system.gd:74).
		if weather.has_method("_apply_weather_state"):
			weather.call("_apply_weather_state", "clear")
		else:
			weather.set("kind", "clear")
		weather.set("_timer", 10000.0)
	_hide_world_ui()


func _hide_world_ui() -> void:
	for child in _main.get_children():
		if child is CanvasLayer:
			(child as CanvasLayer).visible = false
	var story := _main.get_node_or_null("StoryLayer")
	if story != null:
		story.set("_showing", false)
		var queue: Variant = story.get("_queue")
		if queue is Array:
			(queue as Array).clear()
		var card := story.get("_card") as CanvasItem
		if card != null:
			card.visible = false


func _capture_site(site: Dictionary) -> void:
	var site_id := str(site["id"])
	var anchor3: Vector3 = site["point"]
	var anchor := Vector2(anchor3.x, anchor3.z)
	var arrived := await _teleport(anchor, true)
	if not arrived:
		_failures += 1
		print("SEAM_CHECK site=%s FAIL reason=ground-not-ready detail=%s" % [site_id, str(anchor)])
		return
	var player := GameManager.player as Node3D
	if player != null:
		player.set_physics_process(false)
		player.visible = false
	var settlement_path := str(site.get("settlement", ""))
	var settlement: Node = null
	if not settlement_path.is_empty():
		await _wait_until(20.0, func() -> bool: return _main.get_node_or_null(settlement_path) != null)
		settlement = _main.get_node_or_null(settlement_path)
	await _await_stream_ready(Vector3(anchor.x, 0.0, anchor.y))
	_hide_world_ui()
	# Let the freshly built settlement colliders reach the physics space before
	# the tangent probe ray uses them.
	await _wait_frames(6, true)
	var frame := _frame_for(anchor)
	var boundary: Vector2 = frame["boundary"]
	var outward: Vector2 = frame["outward"]
	var tangent: Vector2 = frame["tangent"]
	var ground := _ground(boundary)
	var expected := float(site["ground"])
	var disc_index := int(frame["disc_index"])
	var half := float(frame["half"])
	var inside := float(frame["inside"])
	var outside := float(frame["outside"])
	var off_radial := float(frame["off_radial"])
	var radius_from_centre := float(frame["radius_from_centre"])
	var anchor_amount := float(frame["anchor_amount"])
	# Print-only: the same probes the zone banner and world map read, so a run
	# also reports the region the seam sits in and the danger tier spread there.
	var region_id := WorldGeography.region_id_at(anchor.x, anchor.y)
	var danger := WorldGeography.difficulty_at(anchor.x, anchor.y)
	print("SEAM_SITE site=%s label=\"%s\" disc=%d half=%.2f edge=%.2f rim_dist=%.2f off_radial=%.1f deg outward=(%.2f, %.2f) tangent=(%.2f, %.2f) anchor_mask=%.2f ground=%.2f expected=%.2f inside=%.2f outside=%.2f settlement=%s region=%s danger=%s lv=%s" % [
		site_id, str(site["label"]), disc_index, half, float(frame["edge_distance"]),
		radius_from_centre, rad_to_deg(off_radial),
		outward.x, outward.y, tangent.x, tangent.y, anchor_amount, ground, expected, inside, outside,
		"present" if settlement != null else "missing", region_id,
		str(danger.get("name", "?")), str(danger.get("level_text", "?"))])
	_check(site_id, "anchor-is-paved", anchor_amount >= COBBLE_AMOUNT, "site point mask = %.2f" % anchor_amount)
	_check(site_id, "mask-crossing", bool(frame["crossed"]), "grass edge found within %.0f m" % EDGE_SEARCH_RANGE)
	_check(site_id, "edge-at-or-past-rim", radius_from_centre >= half - 0.5,
		"edge %.2f m from plaza centre vs painted rim %.2f m" % [radius_from_centre, half])
	_check(site_id, "inside-is-paved", inside >= 0.60, "mask 1.2 m inside = %.2f" % inside)
	_check(site_id, "outside-is-grass", outside <= 0.50, "mask 2.5 m outside = %.2f" % outside)
	_check(site_id, "ground-matches-plateau", absf(ground - expected) <= 0.60,
		"terrain %.2f m vs authored %.2f m" % [ground, expected])
	_check(site_id, "settlement-built", settlement != null, "occupied settlement root for paving")
	# Eye level: stand on the grass side and look a little down so the seam
	# crosses the lower third of a 58 deg frame.
	var eye_stand := boundary + outward * EYE_BACK
	var eye_cam := Vector3(eye_stand.x, _ground(eye_stand) + EYE_HEIGHT, eye_stand.y)
	var eye_focus := boundary - outward * EYE_LOOK
	var eye_target := Vector3(eye_focus.x, _ground(eye_focus) + EYE_FOCUS_HEIGHT, eye_focus.y)
	await _shoot(site_id, "eye", eye_cam, eye_target, EYE_FOV)
	# Grazing: knee height, 16 m along the seam, so the edge runs away across the
	# frame at a shallow angle.
	var graze_stand := boundary + tangent * GRAZE_RUN + outward * GRAZE_OUT
	var graze_cam := Vector3(graze_stand.x, _ground(graze_stand) + GRAZE_HEIGHT, graze_stand.y)
	var graze_focus := boundary - tangent * GRAZE_LOOK
	var graze_target := Vector3(graze_focus.x, _ground(graze_focus) + 0.55, graze_focus.y)
	await _shoot(site_id, "graze", graze_cam, graze_target, GRAZE_FOV)
	_sites_captured += 1


func _frame_for(anchor: Vector2) -> Dictionary:
	var disc := _surface_disc_for(anchor)
	var centre: Vector2 = disc["centre"]
	var half := float(disc["half"])
	var radial := anchor - centre
	if radial.length() < 0.1:
		radial = Vector2(0.0, 1.0)
	var edge := _edge_search(anchor, radial.normalized())
	var boundary: Vector2 = edge["point"]
	var outward: Vector2 = edge["outward"]
	var tangent := _pick_tangent(boundary, outward)
	return {
		"disc_index": int(disc["index"]),
		"half": half,
		"centre": centre,
		"outward": outward,
		"tangent": tangent,
		"boundary": boundary,
		"edge_distance": float(edge["distance"]),
		"crossed": bool(edge["crossed"]),
		"off_radial": float(edge["off_radial"]),
		"radius_from_centre": boundary.distance_to(centre),
		"anchor_amount": _mask(anchor),
		"inside": _mask(boundary - outward * 1.2),
		"outside": _mask(boundary + outward * 2.5),
	}


## The paved surface a site sits on: the nearest wide PATHS row. Degenerate rows
## are plaza / courtyard discs; lanes and spurs are narrower than 5 m.
func _surface_disc_for(anchor: Vector2) -> Dictionary:
	var best := {"centre": TerrainNoise.VILLAGE_CENTER, "half": 7.6, "index": -1}
	var best_distance := INF
	for index in range(TerrainNoise.PATHS.size()):
		var segment: Array = TerrainNoise.PATHS[index]
		var half := float(segment[2])
		if half < SURFACE_HALF_MIN:
			continue
		var nearest := _closest_on_segment(anchor, segment[0], segment[1])
		var distance := anchor.distance_to(nearest)
		if distance < best_distance:
			best_distance = distance
			best = {"centre": nearest, "half": half, "index": index}
	return best


## Nearest real paved-to-grass edge around the site, biased toward the site's
## plaza radial so the frame stays on the rim the brief names.
func _edge_search(anchor: Vector2, plaza_radial: Vector2) -> Dictionary:
	var best := {"point": anchor + plaza_radial, "outward": plaza_radial, "distance": 1.0,
		"crossed": false, "off_radial": 0.0}
	var best_score := INF
	for step in range(EDGE_SWEEP_STEPS):
		var angle := TAU * float(step) / float(EDGE_SWEEP_STEPS)
		var direction := Vector2(cos(angle), sin(angle))
		var crossing := _ray_crossing(anchor, direction)
		if crossing < 0.0:
			continue
		var off_radial := absf(direction.angle_to(plaza_radial))
		var score := crossing + RADIAL_BIAS * off_radial
		if score < best_score:
			best_score = score
			best = {"point": anchor + direction * crossing, "outward": direction,
				"distance": crossing, "crossed": true, "off_radial": off_radial}
	return best


## Walk a bearing until the painted mask drops below the cobble threshold, then
## bisect the crossing. Returns -1 when the bearing never leaves paving.
func _ray_crossing(anchor: Vector2, direction: Vector2) -> float:
	var distance := 0.0
	while distance < EDGE_SEARCH_RANGE:
		distance += EDGE_STEP
		if _mask(anchor + direction * distance) < COBBLE_AMOUNT:
			var inner := distance - EDGE_STEP
			var outer := distance
			for _step in range(7):
				var mid := (inner + outer) * 0.5
				if _mask(anchor + direction * mid) >= COBBLE_AMOUNT:
					inner = mid
				else:
					outer = mid
			return (inner + outer) * 0.5
	return -1.0


## Both tangents leave the seam running across the frame; pick the side with
## flatter ground, no paving and fewer trees so the grazing view stays readable.
func _pick_tangent(boundary: Vector2, outward: Vector2) -> Vector2:
	var base := Vector2(-outward.y, outward.x)
	var boundary_ground := _ground(boundary)
	var best := base
	var best_score := INF
	for sign_value in [1.0, -1.0]:
		var direction := base * float(sign_value)
		var score := 0.0
		for step in [5.0, 10.0, GRAZE_RUN]:
			var sample := boundary + direction * float(step)
			var sample_ground := _ground(sample)
			score += absf(sample_ground - boundary_ground) * 2.0
			score += _mask(sample) * 4.0
			score += _live_noise().get_forest_density(sample.x, sample.y, sample_ground) * 2.0
		# A wall, stall or gate across the grazing sight line would hide the seam.
		var stand := boundary + direction * GRAZE_RUN + outward * GRAZE_OUT
		var from := Vector3(stand.x, _ground(stand) + GRAZE_HEIGHT, stand.y)
		var focus := boundary - direction * GRAZE_LOOK
		var to := Vector3(focus.x, _ground(focus) + 0.55, focus.y)
		if not _obstruction(from, to).is_empty():
			score += 20.0
		if score < best_score:
			best_score = score
			best = direction
	return best


func _shoot(site_id: String, framing: String, camera_position: Vector3, look_at: Vector3, fov: float) -> void:
	_frames += 1
	_camera.fov = fov
	_previous_camera = get_viewport().get_camera_3d()
	_camera.global_position = camera_position
	_camera.look_at(look_at, Vector3.UP)
	_camera.current = true
	var saved := "skipped"
	var obstruction := _obstruction(camera_position, look_at)
	if _visual:
		await _wait_frames(4)
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		if image == null:
			saved = "null-image"
			_failures += 1
		else:
			var path := CAPTURE_DIRECTORY.path_join("seam_%s_%s.png" % [site_id, framing])
			var save_error := image.save_png(path)
			if save_error == OK:
				saved = "OK"
				_images += 1
			else:
				saved = "save-error-%d" % save_error
				_failures += 1
	_camera.current = false
	if is_instance_valid(_previous_camera):
		_previous_camera.current = true
	print("SEAM_CAP site=%s framing=%s fov=%.1f cam=(%.2f, %.2f, %.2f) look=(%.2f, %.2f, %.2f) saved=%s obstructed=%s" % [
		site_id, framing, fov, camera_position.x, camera_position.y, camera_position.z,
		look_at.x, look_at.y, look_at.z, saved, "none" if obstruction.is_empty() else obstruction])


## Diagnostic only: a settlement wall across the sight line would make the frame
## evidence of architecture rather than of the seam. Ground hits near either end
## of the ray are the terrain underfoot, not obstructions.
func _obstruction(from: Vector3, to: Vector3) -> String:
	var world := get_viewport().world_3d
	if world == null:
		return ""
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	if GameManager.player is CollisionObject3D:
		query.exclude = [(GameManager.player as CollisionObject3D).get_rid()]
	var hit := world.direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return ""
	var point: Vector3 = hit["position"]
	if point.distance_to(from) < 1.5 or point.distance_to(to) < 1.5:
		return ""
	var collider: Variant = hit.get("collider")
	if collider is Node:
		var path := str((collider as Node).get_path())
		if path.contains("Chunk_"):
			# Streamed terrain collision (systems/chunk.gd:82) underfoot is the
			# ground the seam sits on, not a settlement obstruction.
			return ""
		return path
	return str(collider)


func _check(site_id: String, reason: String, ok: bool, detail: String) -> void:
	if not ok:
		_failures += 1
	print("SEAM_CHECK site=%s %s reason=%s detail=%s" % [
		site_id, "PASS" if ok else "FAIL", reason, detail])


func _mask(point: Vector2) -> float:
	return _live_noise().get_path_amount(point.x, point.y)


func _live_noise() -> TerrainNoise:
	var chunks := GameManager.chunk_manager as ChunkManager
	if chunks != null and chunks.noise != null:
		return chunks.noise
	if _noise == null:
		_noise = TerrainNoise.new(GameManager.world_seed)
	return _noise


func _ground(point: Vector2) -> float:
	return GameManager.ground_height(point.x, point.y)


func _closest_on_segment(point: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var ab := b - a
	var length_squared := ab.length_squared()
	if length_squared < 0.0001:
		return a
	var t := clampf((point - a).dot(ab) / length_squared, 0.0, 1.0)
	return a + ab * t


func _teleport(point: Vector2, settle_player: bool = true) -> bool:
	var player := GameManager.player as CharacterBody3D
	var chunks := GameManager.chunk_manager as ChunkManager
	if player == null or chunks == null:
		return false
	player.set_physics_process(false)
	player.global_position = Vector3(point.x, 4096.0, point.y)
	player.velocity = Vector3.ZERO
	var ready := await _wait_until(20.0, func() -> bool: return chunks.is_ground_ready(Vector3(point.x, 0.0, point.y)))
	if ready:
		player.global_position = Vector3(point.x, GameManager.ground_height(point.x, point.y) + 0.25, point.y)
		player.velocity = Vector3.ZERO
		if settle_player:
			await _wait_frames(12, true)
		else:
			await _wait_frames(6)
	if settle_player:
		player.set_physics_process(true)
	return ready and is_instance_valid(player)


func _await_stream_ready(point: Vector3) -> void:
	var chunks := GameManager.chunk_manager as ChunkManager
	if chunks == null:
		return
	var center := WorldCoordinates.world_to_chunk(point)
	var radius: int = mini(chunks.render_distance, 4)
	await _wait_until(25.0, func() -> bool:
		for x in range(center.x - radius, center.x + radius + 1):
			for z in range(center.y - radius, center.y + radius + 1):
				var chunk: Chunk = chunks.loaded_chunks.get(Vector2i(x, z))
				if chunk == null or chunk.stage < 1:
					return false
		return true)


func _wait_frames(count: int, physics: bool = false) -> void:
	for _frame in range(count):
		if physics:
			await get_tree().physics_frame
		else:
			await get_tree().process_frame


func _wait_until(timeout_seconds: float, condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	while not bool(condition.call()):
		if Time.get_ticks_msec() >= deadline:
			return false
		await get_tree().process_frame
	return true
