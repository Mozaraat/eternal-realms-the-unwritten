# Fishing + marine spawns (uses PlayerData / skills — no separate inventory UI)
extends Node
class_name FishingSystem

var _noise: TerrainNoise
var _cast_cd: float = 0.0
var _spawn_t: float = 0.0
var fishing_active := false
var fishing_phase := ""
var fishing_player: Node3D
var fishing_timer := 0.0
var _bite_wait_time: float = 5.0
var line_tension := 0.0
var reel_progress := 0.0
var bait_id := ""
var hooked_fish_id := "fish_trout"
# Mouse-driven reel: the rod follows the cursor across the track, the fish
# darts along it, and holding the left button reels while it pulls back.
var _rod_x: float = 0.5
var _fish_x: float = 0.5
var _fish_drift: float = 0.0
var _fish_run_t: float = 0.0
var _fish_ui: CanvasLayer
var _fish_status: Label
var _fish_meter: ProgressBar
var _track: Control
var _reel_label: Label

class ReelTrack extends Control:
	var fish_x: float = 0.5
	var rod_x: float = 0.5
	var tension: float = 0.0

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		draw_rect(Rect2(Vector2.ZERO, Vector2(w, h)), Color(0.05, 0.07, 0.10, 0.95), true)
		draw_rect(Rect2(Vector2(4, h * 0.26), Vector2(w - 8, h * 0.48)), Color(0.10, 0.22, 0.30, 0.9), true)
		var zone_center: float = fish_x * w
		var zone_w: float = w * 0.24
		var zone := Rect2(Vector2(zone_center - zone_w * 0.5, h * 0.20), Vector2(zone_w, h * 0.60))
		draw_rect(zone, Color(0.30, 0.85, 0.55, 0.20), true)
		draw_rect(zone, Color(0.35, 0.95, 0.62, 0.85), false, 1.5)
		var fv := Vector2(zone_center, h * 0.50)
		draw_circle(fv, 7.0, Color(0.86, 0.93, 1.0))
		draw_colored_polygon(PackedVector2Array([fv + Vector2(-5, 0), fv + Vector2(-14, -6), fv + Vector2(-14, 6)]), Color(0.78, 0.88, 1.0))
		var rx: float = rod_x * w
		draw_line(Vector2(rx, h * 0.10), Vector2(rx, h * 0.90), Color(1.0, 0.82, 0.4), 2.5)
		var tc: Color = Color(0.45, 0.85, 0.45)
		if tension >= 0.85:
			tc = Color(0.92, 0.25, 0.2)
		elif tension >= 0.55:
			tc = Color(0.95, 0.72, 0.3)
		draw_rect(Rect2(Vector2(6, h - 7), Vector2((w - 12) * clampf(tension, 0.0, 1.0), 3)), tc, true)

func _ready() -> void:
	add_to_group("fishing")
	EventBus.player_died.connect(_on_player_died)
	_noise = TerrainNoise.new(GameManager.world_seed)
	await get_tree().process_frame
	_spawn_batch(12)
	_spawn_marine_batch(3)

func _on_player_died(_cause: String) -> void:
	# Death must not leave the reel track or its UI lock behind.
	if fishing_active:
		_end_fishing(false, "Your line goes slack.")

func _process(delta: float) -> void:
	if fishing_active:
		_update_fishing_ui()
		fishing_timer += delta
		if fishing_phase == "waiting" and fishing_timer >= _bite_wait_time:
			fishing_phase = "bite"
			fishing_timer = 0.0
			EventBus.toast.emit("A bite! Click to set the hook.", "success")
		elif fishing_phase == "bite" and fishing_timer > 2.8:
			_end_fishing(false, "The fish stole your bait and escaped.")
		elif fishing_phase == "fight":
			_update_fight(delta, Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))
	_cast_cd = maxf(_cast_cd - delta, 0.0)
	_spawn_t += delta
	if _spawn_t > 22.0:
		_spawn_t = 0.0
		if get_tree().get_nodes_in_group("marine_life").size() < 26:
			_spawn_near_player(3)
		if get_tree().get_nodes_in_group("marine_creatures").size() < 7:
			_spawn_marine_near_player(1)

func _update_fight(delta: float, holding: bool) -> void:
	_fish_run_t -= delta
	if _fish_run_t <= 0.0:
		_fish_run_t = randf_range(0.7, 1.6)
		_fish_drift = randf_range(-1.0, 1.0) * (0.35 + 0.25 * (1.0 - line_tension))
	_fish_x = clampf(_fish_x + _fish_drift * delta, 0.05, 0.95)
	var distance: float = absf(_rod_x - _fish_x)
	var aligned: float = clampf(1.0 - distance / 0.42, 0.0, 1.0)
	var fishing_skill: float = 0.0
	if fishing_player and fishing_player.get("skills"):
		fishing_skill = float(fishing_player.skills.get_value("fishing"))
	if holding:
		var reel_rate: float = (0.22 + fishing_skill * 0.004) * lerpf(0.35, 1.0, aligned)
		reel_progress = minf(1.0, reel_progress + delta * reel_rate)
		line_tension = clampf(line_tension + delta * (0.12 + (1.0 - aligned) * 0.5), 0.0, 1.2)
	else:
		line_tension = maxf(0.04, line_tension - delta * 0.26)
	if line_tension >= 1.0:
		_end_fishing(false, "The line snapped — you reeled against the fish's run.")
	elif reel_progress >= 1.0:
		_finish_catch()

func _set_hook() -> void:
	fishing_phase = "fight"
	fishing_timer = 0.0
	line_tension = 0.28
	reel_progress = 0.0
	_fish_x = randf_range(0.35, 0.65)
	_rod_x = _fish_x
	_fish_drift = 0.0
	_fish_run_t = 0.8
	EventBus.toast.emit("Fish hooked! Keep the mouse on it and hold the left button to reel.", "success")

func _spawn_batch(n: int) -> void:
	var c: Vector2 = TerrainNoise.VILLAGE_CENTER
	var placed := 0
	# Random points in the ring are mostly dry land, so keep sampling until the
	# batch actually fills the river and pond water near the village.
	for attempt in range(n * 10):
		if placed >= n:
			break
		var a := randf() * TAU
		var r := randf_range(28.0, 95.0)
		if _try_spawn(c.x + cos(a) * r, c.y + sin(a) * r):
			placed += 1

func _spawn_near_player(n: int) -> void:
	var player: Node3D = GameManager.player
	if player == null:
		return
	var placed := 0
	for attempt in range(n * 6):
		if placed >= n:
			break
		var a := randf() * TAU
		var r := randf_range(10.0, 40.0)
		if _try_spawn(player.global_position.x + cos(a) * r, player.global_position.z + sin(a) * r):
			placed += 1

func _try_spawn(wx: float, wz: float) -> bool:
	var h: float = _noise.get_height(wx, wz)
	var water_level: float = TideSystem.level_at_bed(h)
	if h > water_level - 0.2:
		return false
	var fish := MarineFish.new()
	var dist: float = Vector2(wx, wz).distance_to(TerrainNoise.VILLAGE_CENTER)
	fish.is_ocean = h < -1.2 or dist > 95.0
	var spot := Vector3(wx, 0.0, wz)
	var temperature := float(ClimateSystem.sample_at(spot).get("temperature_c", 16.0))
	var depth := maxf(0.0, water_level - h)
	fish.fish_id = MarineFish.pick_species(fish.is_ocean, temperature, depth, LivingEcosystem.fish_stock_at(spot))
	fish.position = Vector3(wx, clampf(water_level - 0.35, h + 0.2, water_level - 0.12), wz)
	get_parent().add_child(fish)
	return true

func _spawn_marine_batch(count: int) -> void:
	var center: Vector2 = TerrainNoise.VILLAGE_CENTER
	for i in range(count * 5):
		if get_tree().get_nodes_in_group("marine_creatures").size() >= 7:
			break
		var angle := randf() * TAU
		var radius := randf_range(70.0, 145.0)
		_try_spawn_marine_creature(center.x + cos(angle) * radius, center.y + sin(angle) * radius)

func _spawn_marine_near_player(count: int) -> void:
	var player: Node3D = GameManager.player
	if player == null:
		return
	for i in range(count * 4):
		if get_tree().get_nodes_in_group("marine_creatures").size() >= 7:
			return
		var angle := randf() * TAU
		var radius := randf_range(14.0, 36.0)
		_try_spawn_marine_creature(player.global_position.x + cos(angle) * radius, player.global_position.z + sin(angle) * radius)

func _try_spawn_marine_creature(wx: float, wz: float) -> void:
	var h: float = _noise.get_height(wx, wz)
	var dist: float = Vector2(wx, wz).distance_to(TerrainNoise.VILLAGE_CENTER)
	if h > -1.55 or dist < 52.0 or randf() > 0.42:
		return
	# Deep open water holds large pelagics; warm shallows hold reef grazers.
	var spot := Vector3(wx, 0.0, wz)
	var depth := maxf(0.0, TideSystem.level_at_bed(h) - h)
	var temperature := float(ClimateSystem.sample_at(spot).get("temperature_c", 16.0))
	var choices: Array[Dictionary] = []
	choices.append({"id": "dolphin", "name": "Spinner Dolphin", "color": Color(0.38, 0.62, 0.78), "scale": 0.9})
	choices.append({"id": "jellyfish", "name": "Moon Jellyfish", "color": Color(0.52, 0.74, 0.96), "scale": 0.9})
	if depth < 5.0 and temperature > 16.0:
		choices.append({"id": "sea_turtle", "name": "Green Sea Turtle", "color": Color(0.22, 0.54, 0.36), "scale": 1.0})
	if depth < 6.0 and temperature > 18.0:
		choices.append({"id": "reef_ray", "name": "Blue Reef Ray", "color": Color(0.22, 0.48, 0.68), "scale": 1.0})
	if depth < 7.0 and temperature > 14.0:
		choices.append({"id": "reef_shark", "name": "Reef Shark", "color": Color(0.34, 0.48, 0.59), "scale": 1.05})
	if depth > 7.0 and temperature > 19.0:
		choices.append({"id": "whale_shark", "name": "Whale Shark", "color": Color(0.24, 0.46, 0.6), "scale": 1.4})
	var entry: Dictionary = choices[randi_range(0, choices.size() - 1)]
	var creature := MarineCreature.new()
	creature.creature_id = str(entry["id"])
	creature.display_name = str(entry["name"])
	creature.body_color = entry["color"]
	creature.body_scale = float(entry["scale"])
	creature.position = Vector3(wx, maxf(h + 0.95, -2.8), wz)
	get_parent().add_child(creature)

func try_fish(player: Node3D) -> void:
	if _noise == null: _noise = TerrainNoise.new(GameManager.world_seed)
	if fishing_active:
		EventBus.toast.emit("Your line is already in the water.", "info")
		return
	if _cast_cd > 0.0 or player == null:
		return
	var pos: Vector3 = player.global_position
	var near_water := false
	for ox in [-2.0, 0.0, 2.0, 4.0]:
		for oz in [-2.0, 0.0, 2.0, 4.0]:
			var bed_h: float = _noise.get_height(pos.x + ox, pos.z + oz)
			if bed_h < TideSystem.level_at_bed(bed_h) + 0.35:
				near_water = true
				break
	if not near_water:
		EventBus.toast.emit("Find a river, lake or shoreline before casting.", "warning")
		return
	if PlayerData.count_item("fishing_rod") <= 0:
		EventBus.toast.emit("You need a fishing rod.", "warning")
		return
	fishing_active = true
	GameManager.push_ui_lock()
	_create_fishing_ui()
	fishing_phase = "waiting"
	fishing_player = player
	fishing_timer = 0.0
	_bite_wait_time = clampf(randf_range(3.0, 7.0) * lerpf(1.12, 0.82, TideSystem.get_current_strength()), 2.2, 7.8)
	line_tension = 0.12
	reel_progress = 0.0
	_rod_x = 0.5
	_fish_x = 0.5
	_fish_drift = 0.0
	_cast_cd = 1.0
	bait_id = ""
	EventBus.toast.emit("You cast your line. 1: berry bait, 2: seaweed bait — click when it bites.", "info")

func _input(event: InputEvent) -> void:
	if not fishing_active:
		return
	if event is InputEventMouseMotion and fishing_phase == "fight" and _track != null:
		var rect: Rect2 = _track.get_global_rect()
		if rect.size.x > 1.0:
			_rod_x = clampf((event.position.x - rect.position.x) / rect.size.x, 0.02, 0.98)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if fishing_phase == "bite":
			_set_hook()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		_end_fishing(false, "You reel in and stop fishing.")
		get_viewport().set_input_as_handled()
		return
	if fishing_phase == "waiting":
		if event.keycode == KEY_1 and PlayerData.remove_item("wild_berries", 1):
			bait_id = "wild_berries"; EventBus.toast.emit("Berry bait attached.", "info")
		elif event.keycode == KEY_2 and PlayerData.remove_item("seaweed", 1):
			bait_id = "seaweed"; EventBus.toast.emit("Seaweed bait attached.", "info")
	elif fishing_phase == "bite" and event.keycode == KEY_SPACE:
		_set_hook()
	elif fishing_phase == "fight" and event.keycode == KEY_S:
		line_tension = maxf(0.05, line_tension - 0.22)
		EventBus.toast.emit("You let the line breathe. Tension reduced.", "info")

func _create_fishing_ui() -> void:
	_fish_ui = CanvasLayer.new(); _fish_ui.layer = 28; add_child(_fish_ui)
	var panel := UIKit.panel(Color(0.035, 0.045, 0.065, 0.94), UIKit.GOLD, 12, 2)
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM); panel.position = Vector2(-250, -210); panel.custom_minimum_size = Vector2(500, 0); _fish_ui.add_child(panel)
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 6); panel.add_child(box)
	_fish_status = Label.new(); _fish_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _fish_status.autowrap_mode = TextServer.AUTOWRAP_WORD; _fish_status.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING; _fish_status.add_theme_font_size_override("font_size", 15); _fish_status.add_theme_color_override("font_color", Color(0.94, 0.92, 0.86)); box.add_child(_fish_status)
	_track = ReelTrack.new(); _track.custom_minimum_size = Vector2(440, 56); _track.mouse_filter = Control.MOUSE_FILTER_IGNORE; _track.visible = false; box.add_child(_track)
	_reel_label = Label.new(); _reel_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; _reel_label.add_theme_font_size_override("font_size", 12); _reel_label.add_theme_color_override("font_color", UIKit.DIM); box.add_child(_reel_label)
	_fish_meter = ProgressBar.new(); _fish_meter.min_value = 0.0; _fish_meter.max_value = 100.0; box.add_child(_fish_meter)
	_update_fishing_ui()

func _update_fishing_ui() -> void:
	if _fish_status == null or _fish_meter == null: return
	if fishing_phase == "waiting":
		_fish_status.text = "FISHING | 1: berry bait · 2: seaweed bait | Waiting for a bite..."
		_fish_meter.visible = true
		_fish_meter.value = minf(100.0, fishing_timer / 7.0 * 100.0)
		if _reel_label: _reel_label.text = ""
	elif fishing_phase == "bite":
		_fish_status.text = "BITE! Click to set the hook before it escapes."
		_fish_meter.visible = true
		_fish_meter.value = 100.0 - minf(100.0, fishing_timer / 2.8 * 100.0)
		if _reel_label: _reel_label.text = ""
	elif fishing_phase == "fight":
		_fish_status.text = "REEL | Keep the mouse on the fish, hold LMB to reel."
		_fish_meter.visible = false
		if _track:
			_track.visible = true
			_track.fish_x = _fish_x
			_track.rod_x = _rod_x
			_track.tension = line_tension
			_track.queue_redraw()
		if _reel_label:
			_reel_label.text = "Line %d%%  ·  Reeled %d%%" % [clampi(roundi(line_tension * 100.0), 0, 120), clampi(roundi(reel_progress * 100.0), 0, 100)]

func _finish_catch() -> void:
	var luck := 0.0
	var season := get_tree().get_first_node_in_group("seasons")
	if season: luck += (season.fish_mult() - 1.0) * 0.5
	if fishing_player and fishing_player.get("skills"):
		luck += 0.02 * float(fishing_player.skills.get_value("fishing"))
	luck += PlayerData.title_bonus("fishing")
	luck += TideSystem.get_current_strength() * 0.04
	var best: MarineFish = null
	var best_d := 14.0
	for n in get_tree().get_nodes_in_group("marine_life"):
		if n is MarineFish and fishing_player:
			var d: float = fishing_player.global_position.distance_to(n.global_position)
			if d < best_d: best_d = d; best = n
	var stock := 0.6
	var fishing_spot := Vector3.ZERO
	if fishing_player:
		fishing_spot = fishing_player.global_position
		stock = LivingEcosystem.fish_stock_at(fishing_spot)
	var item_id := "fish_trout" if randf() < 0.55 else "fish_minnow"
	if best: item_id = best.try_catch(luck, stock)
	elif randf() < 0.22 + luck: item_id = "fish_bass"
	if WorldDeploymentGuard.is_production_session() and MMORPGNetwork.is_online():
		MMORPGNetwork.request_authoritative_fishing_catch()
	else:
		if bait_id != "" and randf() < 0.35: PlayerData.add_item(bait_id, 1)
		if ItemDB.has_item(item_id): PlayerData.add_item(item_id, 1)
	if item_id in ["fish_trout", "fish_minnow", "fish_bass", "fish_koi"] and (not MMORPGNetwork.is_online() or MMORPGNetwork.is_authority()):
		# A landed fish is one less in the regional shoal; thin water recovers slowly.
		LivingEcosystem.record_fishing_at(fishing_spot, "trout", 0.45)
		if stock < 0.22:
			EventBus.toast.emit("These shallows are fished thin. Give the shoal time to recover.", "warning")
	if ElyndorRegionLife and ElyndorRegionLife.has_method("record_fishing"):
		ElyndorRegionLife.record_fishing(item_id)
	if fishing_player and fishing_player.get("skills"):
		fishing_player.skills.train("fishing", 0.55)
		fishing_player.skills.train("exploration", 0.05)
	var catch_message := "The catch is being confirmed by Elyndor's shared server." if WorldDeploymentGuard.is_production_session() and MMORPGNetwork.is_online() else "You land a %s. Good control of the line!" % ItemDB.display_name(ItemDB.make(item_id))
	_end_fishing(true, catch_message)

func _end_fishing(_success: bool, message: String) -> void:
	fishing_active = false
	GameManager.pop_ui_lock()
	fishing_phase = ""
	if is_instance_valid(_fish_ui): _fish_ui.queue_free()
	_fish_ui = null
	_fish_status = null
	_fish_meter = null
	_track = null
	_reel_label = null
	fishing_player = null
	fishing_timer = 0.0
	line_tension = 0.0
	reel_progress = 0.0
	EventBus.toast.emit(message, "success" if _success else "warning")
