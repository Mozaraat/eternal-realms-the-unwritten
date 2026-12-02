# World Map [M] — player-centred survey atlas drawn from the live heightfield.
extends CanvasLayer
class_name WorldMap

const METRES_PER_DAY := 2160.0

var is_open: bool = false
var _root: Control
var _canvas: MapCanvas
var _title: Label
var _subtitle: Label
var _legend: Label
var _list: VBoxContainer
var _atlas: TerrainNoise
var _refresh_timer := 0.0

func _ready() -> void:
	add_to_group("world_map")
	layer = 14
	visible = false
	_atlas = TerrainNoise.new(GameManager.world_seed)
	_build()
	var sg = get_tree().get_first_node_in_group("settlement_growth")
	if sg:
		if sg.has_signal("settlement_leveled"):
			sg.settlement_leveled.connect(func(_id, _lvl, _t): _refresh())
		if sg.has_signal("village_founded"):
			sg.village_founded.connect(func(_id, _n): _refresh())

func _process(delta: float) -> void:
	if not is_open:
		return
	_canvas.player_xz = _player_xz()
	_refresh_timer += delta
	if _refresh_timer >= 1.0:
		_refresh_timer = 0.0
		_refresh()

func _input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	var want := event.is_action_pressed("menu_map")
	if not want and event is InputEventKey:
		want = UIKit.event_key(event) == KEY_M
	if not want:
		return
	if GameManager.current_state == GameManager.GameState.DEAD:
		return
	if is_open:
		close_map()
	elif GameManager.can_open_ui():
		open_map()
	get_viewport().set_input_as_handled()

func open_map() -> void:
	if is_open:
		return
	if not UIStack.push("world_map", close_map):
		return
	is_open = true
	visible = true
	_refresh_timer = 0.0
	_refresh()

func close_map() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	UIStack.pop("world_map")

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var win: PanelContainer = UIKit.panel()
	win.set_anchors_preset(Control.PRESET_CENTER)
	win.offset_left = -470.0
	win.offset_right = 470.0
	win.offset_top = -310.0
	win.offset_bottom = 310.0
	_root.add_child(win)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	win.add_child(vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	vb.add_child(head)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	_title = UIKit.label("Survey Map  [%s]" % UIKit.binding_text("menu_map"), 22, UIKit.GOLD)
	titles.add_child(_title)
	_subtitle = UIKit.label("", 13, UIKit.DIM)
	_subtitle.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	titles.add_child(_subtitle)
	var zin := _head_button("+", 16)
	zin.pressed.connect(func(): _canvas.zoom_by(0.74))
	head.add_child(zin)
	var zout := _head_button("-", 16)
	zout.pressed.connect(func(): _canvas.zoom_by(1.35))
	head.add_child(zout)
	var close := _head_button("X", 18)
	close.pressed.connect(close_map)
	head.add_child(close)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	vb.add_child(body)

	var frame := Control.new()
	frame.custom_minimum_size = Vector2(600, 470)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	frame.clip_contents = true
	body.add_child(frame)
	_canvas = MapCanvas.new()
	_canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.mouse_filter = Control.MOUSE_FILTER_STOP
	frame.add_child(_canvas)

	var side := VBoxContainer.new()
	side.custom_minimum_size = Vector2(250, 0)
	side.add_theme_constant_override("separation", 6)
	body.add_child(side)
	side.add_child(UIKit.label("Nearby", 18, UIKit.GOLD))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(230, 300)
	side.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 2)
	scroll.add_child(_list)
	_legend = UIKit.label(
		"● You   ◆ Waystone   ★ Quest\n■ City  ● Village  ○ Landmark\n✖ Monster den — grows if ignored\nRegion colour marks danger, calm → deadly\nOnly discovered land is charted\n\nScroll or +/-: zoom\n1 day on foot ≈ 2.2 km\nEdge dots mark distant sites",
		12, UIKit.DIM)
	_legend.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_legend.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_legend.clip_text = false
	side.add_child(_legend)

func _head_button(txt: String, fsize: int) -> Button:
	var b: Button = UIKit.button(txt, fsize)
	# UIKit trims overrun, which tells Godot to ignore glyph width in the minimum
	# size; inside a narrow square that squeezes the label down to a speck.
	b.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	b.clip_text = false
	b.custom_minimum_size = Vector2(46, 32)
	return b

func _refresh() -> void:
	var p := _player_xz()
	var markers: Array = _collect_markers()
	_canvas.markers = markers
	_canvas.player_xz = p
	_canvas.queue_redraw()

	var region := _atlas.get_region_name(p.x, p.y)
	var danger: Dictionary = WorldGeography.difficulty_at(p.x, p.y)
	var level_text: String = str(danger.get("level_text", "Lv 1-6"))
	var den_count := 0
	for m in markers:
		if str(m.get("kind", "")) == "threat_den":
			den_count += 1
	_title.text = "Survey Map  [%s]" % UIKit.binding_text("menu_map")
	_subtitle.text = "%s  ·  %s danger (%s)  ·  %d m  ·  %d sites  ·  %d dens" % [
		region, str(danger.get("name", "Calm")), level_text,
		int(maxf(0.0, _atlas.get_height(p.x, p.y))), markers.size() - den_count, den_count]

	for c in _list.get_children():
		c.queue_free()
	var entries: Array = []
	for m in markers:
		var mp: Vector2 = m.get("pos", p)
		entries.append({"m": m, "d": p.distance_to(mp)})
	entries.sort_custom(func(a, b): return float(a["d"]) < float(b["d"]))
	var shown := 0
	for e in entries:
		if shown >= 18:
			break
		var m: Dictionary = e["m"]
		if str(m.get("name", "")) == "???":
			continue
		shown += 1
		var row := HBoxContainer.new()
		var dot := UIKit.label("●", 14, m.get("color", UIKit.TEXT))
		dot.clip_text = false
		dot.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		dot.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		row.add_child(dot)
		var lbl := UIKit.label(str(m.get("name", "?")), 13, UIKit.TEXT)
		lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.tooltip_text = str(m.get("title", ""))
		row.add_child(lbl)
		var d := UIKit.label(_travel_text(float(e["d"])), 12, UIKit.DIM)
		d.clip_text = false
		d.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		d.size_flags_horizontal = Control.SIZE_SHRINK_END
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		d.tooltip_text = "Straight-line distance"
		row.add_child(d)
		_list.add_child(row)
	if entries.is_empty():
		_list.add_child(UIKit.label("No known sites.", 13, UIKit.DIM))

func _travel_text(m: float) -> String:
	if m < 95.0:
		return "%d m" % int(round(m))
	var km := m / 1000.0
	var days := m / METRES_PER_DAY
	if days < 0.1:
		return "%.2f km" % km
	if days < 10.0:
		return "%.1f km · %.1f d" % [km, days]
	return "%.0f km · %.0f d" % [km, days]

func _player_xz() -> Vector2:
	# The overworld atlas pins the player at the dungeon entrance while they are
	# underground; the dungeon's own N-map handles the internal floor position.
	var dungeon: Node = get_tree().get_first_node_in_group("dungeon")
	if dungeon and bool(dungeon.get("inside")) and dungeon.get("_entrance"):
		var entrance: Node3D = dungeon.get("_entrance")
		return Vector2(entrance.global_position.x, entrance.global_position.z)
	var p = GameManager.player
	if p and is_instance_valid(p):
		return Vector2(p.global_position.x, p.global_position.z)
	return TerrainNoise.VILLAGE_CENTER

func _collect_markers() -> Array:
	var out: Array = []
	var discovered: Dictionary = {}
	for zname in PlayerData.zones:
		discovered[str(zname)] = true
	discovered["Elyndor Village"] = true
	discovered["Elyndor"] = true
	# Caravans
	var car = get_tree().get_first_node_in_group("caravans")
	if car and car.has_method("get_map_markers"):
		for m in car.get_map_markers():
			out.append(m)
	# POIs — waystones are navigational beacons and stay charted.
	var poi = get_tree().get_first_node_in_group("poi")
	if poi and poi.has_method("get_map_markers"):
		for m in poi.get_map_markers():
			var nm: String = str(m.get("name", ""))
			if str(m.get("kind", "")) == "dungeon" or discovered.has(nm) or PlayerData.zones.size() > 2 or str(m.get("title", "")) == "Waystone":
				out.append(m)
			else:
				var hidden: Dictionary = m.duplicate()
				hidden["name"] = "???"
				hidden["title"] = "Unknown"
				out.append(hidden)
	# Active quest objectives / turn-in targets
	var village: Vector2 = TerrainNoise.VILLAGE_CENTER
	var npc_map := {
		"Elara": village + Vector2(-3.8, 4.6),
		"Old Man Thoren": village + Vector2(3.8, -4.2),
		"Borin": village + Vector2(0, -24),
		"Gorrim the Smith": village + Vector2(-5.3, -11.2),
		"Mira": village + Vector2(11.4, -3.2),
		"Tomas the Guard": village + Vector2(14.0, 2.0),
		"Sera the Herbalist": village + Vector2(-16.0, 6.0),
		"Junn the Fisher": village + Vector2(18.0, -12.0),
	}
	for qid in PlayerData.quests.keys():
		if PlayerData.quest_state(qid) != "active":
			continue
		if not QuestDB.QUESTS.has(qid):
			continue
		var qd: Dictionary = QuestDB.QUESTS[qid]
		var turn_in: String = str(qd.get("turn_in", ""))
		if PlayerData.is_ready(qid) and turn_in != "":
			var tpos: Vector2 = npc_map.get(turn_in, village)
			out.append({
				"name": "Turn in: %s" % turn_in,
				"pos": tpos,
				"kind": "quest_turnin",
				"title": str(qd.get("title", qid)),
				"color": Color(1.0, 0.85, 0.25),
			})
		var objs: Array = qd.get("objectives", [])
		for i in range(objs.size()):
			if PlayerData.objective_progress(qid, i) >= int(objs[i].get("count", 1)):
				continue
			var o: Dictionary = objs[i]
			var otype: String = str(o.get("type", ""))
			var target: String = str(o.get("target", ""))
			var opos := village
			var label := str(o.get("text", target))
			if otype == "talk" and npc_map.has(target):
				opos = npc_map[target]
			elif otype == "visit":
				for z in QuestDB.ZONES:
					if str(z.get("name", "")) == target:
						opos = z.get("pos", village)
						break
			elif otype == "kill":
				# Point toward the nearest wilderness fringe past the rookie ring
				opos = village + Vector2(0, -Constants.ROOKIE_SAFE_RADIUS * 0.55)
				label = "Hunt: %s" % target
			elif otype == "collect" or otype == "craft":
				opos = village + Vector2(8, -8)
				label = "%s %s" % [otype.capitalize(), target]
			out.append({
				"name": label,
				"pos": opos,
				"kind": "quest",
				"title": str(qd.get("title", qid)),
				"color": Color(0.45, 0.95, 1.0),
			})
	# Quest zones / landmarks
	for z in QuestDB.ZONES:
		var zn: String = str(z["name"])
		var known: bool = discovered.has(zn)
		out.append({
			"name": zn if known else "???",
			"pos": z["pos"],
			"kind": "zone",
			"title": "Landmark" if known else "Unexplored",
			"color": Color(0.55, 0.7, 0.85) if known else Color(0.35, 0.35, 0.4),
		})
	# Living settlements — always show founded ones
	var sg = get_tree().get_first_node_in_group("settlement_growth")
	if sg and "settlements" in sg:
		for id in sg.settlements.keys():
			var s: Dictionary = sg.settlements[id]
			if bool(s.get("hidden", false)) and not PlayerData.zones.has(str(s.get("region", ""))):
				continue
			var lvl: int = int(s.get("level", 1))
			var title: String = "Village"
			if sg.has_method("get_level_title"):
				title = sg.get_level_title(id)
			elif lvl >= 4:
				title = "City"
			elif lvl == 3:
				title = "Town"
			elif lvl <= 1:
				title = "Hamlet"
			var col := Color(0.45, 0.85, 0.55)
			if lvl >= 4:
				col = Color(1.0, 0.75, 0.25)
			elif lvl == 3:
				col = Color(0.75, 0.55, 1.0)
			elif id == "arcane_spire":
				col = Color(0.45, 0.65, 1.0)
			out.append({
				"name": str(s.get("name", id)),
				"pos": s.get("center", Vector2.ZERO),
				"kind": "settlement",
				"level": lvl,
				"title": title,
				"color": col,
				"pop": int(s.get("population", 0)),
			})
	else:
		out.append({"name": "Elyndor", "pos": TerrainNoise.VILLAGE_CENTER, "kind": "settlement", "level": 2, "title": "Village", "color": Color(0.45, 0.85, 0.55)})
		out.append({"name": "Arcane Spire", "pos": TerrainNoise.SPIRE_CENTER, "kind": "settlement", "level": 1, "title": "Hamlet", "color": Color(0.45, 0.65, 1.0)})
	# Sect war fronts, controlled borderlands, and travelling masters.
	var sect_state: Dictionary = PlayerData.stats.get("sect_state", {})
	var wars: Array = sect_state.get("war_history", [])
	for war in wars:
		if str(war.get("status", "")) != "active":
			continue
		var war_key := str(war.get("a", "")) + "::" + str(war.get("b", ""))
		var wh: int = absi(hash(war_key))
		var fallback_x := float((wh % 280) - 140)
		var fallback_z := float(((wh / 17) % 240) - 120)
		var front: Vector2 = war.get("front_xz", Vector2(fallback_x, fallback_z))
		var wx := front.x
		var wz := front.y
		out.append({"name":"Battlefront: %s / %s" % [str(war.get("a", "")).replace("_", " "), str(war.get("b", "")).replace("_", " ")], "pos":Vector2(wx, wz), "kind":"sect_war", "title":"Active war", "color":Color(0.95, 0.22, 0.16)})
	var expeditions: Dictionary = sect_state.get("master_expeditions", {})
	for sect_id in expeditions.keys():
		var journey: Dictionary = expeditions[sect_id]
		var seed_value: int = absi(hash(str(sect_id) + str(journey.get("destination", ""))))
		var ex := float((seed_value % 250) - 125)
		var ez := float(((seed_value / 19) % 220) - 110)
		var destination := str(journey.get("destination", "wilderness"))
		out.append({"name":"%s Master — %s" % [str(sect_id).replace("_", " ").capitalize(), destination], "pos":Vector2(ex, ez), "kind":"master_expedition", "title":str(journey.get("status", "travelling")).capitalize(), "color":Color(0.95, 0.78, 0.32)})
	# Ownership is shown as translucent regional control rings around each recorded borderland.
	var territories: Dictionary = sect_state.get("sect_territory", {})
	for territory_id in territories.keys():
		var th: int = absi(hash(str(territory_id)))
		var tx := float((th % 280) - 140)
		var tz := float(((th / 17) % 240) - 120)
		var owner_color := Color(0.35, 0.62, 0.96) if str(territories[territory_id]).contains("azure") else Color(0.92, 0.38, 0.28)
		out.append({"name":"%s (%s)" % [str(territory_id).replace("_", " "), str(territories[territory_id]).replace("_", " ")], "pos":Vector2(tx, tz), "kind":"sect_territory", "title":"Controlled territory", "color":owner_color})
	# Monster dens — the threat director colonises wilderness and these grow if ignored.
	var director = get_tree().get_first_node_in_group("threat_director")
	if director and director.has_method("territory_snapshot"):
		for den in director.territory_snapshot():
			var den_pos: Vector2 = den.get("center", Vector2.ZERO)
			var den_danger: Dictionary = WorldGeography.difficulty_at(den_pos.x, den_pos.y)
			var levels: Array = den_danger.get("levels", [1, 6])
			out.append({
				"name": str(den.get("name", "Monster den")),
				"pos": den_pos,
				"kind": "threat_den",
				"tier": int(den.get("tier", 1)),
				"level": int(levels[0]),
				"title": "%s  ·  Lv %d-%d  ·  strength %d  ·  %s" % [
					str(den_danger.get("name", "Wilderness")), int(levels[0]), int(levels[1]),
					int(den.get("strength", 1)), str(den.get("species", "hostiles")).replace("_", " ")],
				"color": den_danger.get("color", Color(0.9, 0.3, 0.25)),
			})
	# Dungeon entrance marker
	var dung = get_tree().get_first_node_in_group("dungeon")
	if dung and dung.get("_entrance"):
		var en = dung._entrance
		out.append({
			"name": "Depths of Elyndor",
			"pos": Vector2(en.global_position.x, en.global_position.z),
			"kind": "poi",
			"title": "Dungeon",
			"color": Color(0.7, 0.3, 0.85),
		})
	var charted: Array = []
	for m in out:
		if _is_charted(Vector2(m.get("pos", Vector2.ZERO))):
			charted.append(m)
	return charted

func _is_charted(point: Vector2) -> bool:
	# The home country is known from the first day; everything else must be
	# walked into (region discovery) or surveyed along the player's trail.
	if point.distance_to(TerrainNoise.VILLAGE_CENTER) < 240.0:
		return true
	var region := WorldGeography.region_at(point.x, point.y)
	if not region.is_empty():
		return PlayerData.zones.has(str(region.get("name", "")))
	return PlayerData.is_area_explored(point.x, point.y)


# Player-centred survey canvas. The terrain texture is baked on a worker thread
# from the same heightfield the world streams, so the atlas is exact.
class MapCanvas extends Control:
	const BAKE_RES := 320
	const PREVIEW_RES := 128
	const BAKE_BANDS := 4
	const FOG_RES := 192
	const MIN_SPAN := 220.0
	const MAX_SPAN := 13000.0
	const BAKE_MARGIN := 1.35
	const OCEAN_DEEP := Color(0.035, 0.10, 0.17)
	const OCEAN_SHALLOW := Color(0.13, 0.33, 0.40)
	const UNCHARTED_INK := Color(0.035, 0.052, 0.075)

	var markers: Array = []
	var player_xz: Vector2 = TerrainNoise.VILLAGE_CENTER
	var view_span: float = 1200.0

	var _noise: TerrainNoise
	var _tex: ImageTexture
	var _tex_rect := Rect2()
	var _bake_tasks: Array[int] = []
	var _bake_generation := 0
	var _bake_bands: Array = []
	var _bake_started_usec := 0
	var _bake_mutex := Mutex.new()
	var _region_data: Array = []
	var _continent_data: Array = []
	var _redraw_accum := 0.0
	var _last_chart_revision := -1

	func _ready() -> void:
		_noise = TerrainNoise.new(GameManager.world_seed)
		_region_data = _noise.get_region_anchor_data()
		_continent_data = _noise.get_continent_data()
		set_process(true)

	func _exit_tree() -> void:
		for task in _bake_tasks:
			WorkerThreadPool.wait_for_task_completion(task)
		_bake_tasks.clear()
		_bake_bands.clear()
		_tex = null

	func _process(delta: float) -> void:
		if not is_visible_in_tree():
			return
		_poll_bake()
		_maybe_bake()
		_redraw_accum += delta
		if _redraw_accum >= 0.033:
			_redraw_accum = 0.0
			queue_redraw()

	func zoom_by(factor: float) -> void:
		view_span = clampf(view_span * factor, MIN_SPAN, MAX_SPAN)
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				zoom_by(1.0 / 1.25)
				accept_event()
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				zoom_by(1.25)
				accept_event()

	# -- terrain survey -------------------------------------------------------

	func _view_rect() -> Rect2:
		var asp := size.x / maxf(1.0, size.y)
		asp = clampf(asp, 0.25, 4.0)
		var w := view_span
		var h := w / asp
		return Rect2(player_xz - Vector2(w, h) * 0.5, Vector2(w, h))

	func _maybe_bake() -> void:
		if not _bake_tasks.is_empty() or size.x < 32.0 or size.y < 32.0:
			return
		var vr := _view_rect()
		var side := maxf(vr.size.x, vr.size.y) * BAKE_MARGIN
		var need := _tex == null
		if not need:
			if player_xz.distance_to(_tex_rect.get_center()) > _tex_rect.size.x * 0.16:
				need = true
			elif absf(_tex_rect.size.x - side) > side * 0.22:
				need = true
			elif _last_chart_revision != PlayerData.exploration_revision:
				need = true
		if need:
			# The first survey is deliberately coarse so the atlas appears at once;
			# _poll_bake refines it to full resolution in the background.
			_start_bake(side, BAKE_RES if _tex != null else PREVIEW_RES)

	func _start_bake(side: float, res: int) -> void:
		var snap := maxf(1.0, side * 0.04)
		var c := Vector2(snappedf(player_xz.x, snap), snappedf(player_xz.y, snap))
		var rect := Rect2(c - Vector2(side, side) * 0.5, Vector2(side, side))
		_bake_generation += 1
		var generation := _bake_generation
		_bake_started_usec = Time.get_ticks_usec()
		var region_set := {}
		for r in PlayerData.zones:
			region_set[str(r)] = true
		var cell_set := {}
		for key in PlayerData.explored_cells.keys():
			var parts := str(key).split(":")
			if parts.size() != 2:
				continue
			cell_set[(int(parts[0]) + 4096) * 8192 + (int(parts[1]) + 4096)] = true
		_last_chart_revision = PlayerData.exploration_revision
		_bake_mutex.lock()
		_bake_bands.clear()
		_bake_mutex.unlock()
		_bake_tasks.clear()
		var rows := int(ceil(float(res) / float(BAKE_BANDS)))
		for band in range(BAKE_BANDS):
			var y0 := band * rows
			if y0 >= res:
				break
			var y1 := mini(res, y0 + rows)
			_bake_tasks.append(WorkerThreadPool.add_task(
				_bake_band_job.bind(generation, rect, res, y0, y1, _noise, region_set, cell_set), false, "world map survey"))

	func _poll_bake() -> void:
		if _bake_tasks.is_empty():
			return
		for task in _bake_tasks:
			if not WorkerThreadPool.is_task_completed(task):
				return
		for task in _bake_tasks:
			WorkerThreadPool.wait_for_task_completion(task)
		_bake_tasks.clear()
		_bake_mutex.lock()
		var bands: Array = _bake_bands
		_bake_bands = []
		_bake_mutex.unlock()
		if bands.is_empty():
			return
		var first: Dictionary = bands[0]
		if int(first.get("gen", -1)) != _bake_generation:
			return
		var rect: Rect2 = first["rect"]
		var res: int = int(first["res"])
		var img := Image.create(res, res, false, Image.FORMAT_RGBA8)
		for band in bands:
			var part: Image = band["img"]
			img.blit_rect(part, Rect2i(0, 0, res, part.get_height()), Vector2i(0, int(band["y0"])))
		_tex = ImageTexture.create_from_image(img)
		_tex_rect = rect
		var wall_ms := (Time.get_ticks_usec() - _bake_started_usec) / 1000.0
		if wall_ms > 250.0:
			print("MAP_BAKE res=%d bands=%d wall_ms=%.0f" % [res, bands.size(), wall_ms])
		queue_redraw()
		if res < BAKE_RES:
			# Refine using the span the canvas has settled on, not the span the
			# preview started with, so opening the atlas does not re-bake twice.
			var side := rect.size.x / BAKE_MARGIN
			if is_visible_in_tree():
				var vr := _view_rect()
				side = maxf(vr.size.x, vr.size.y) * BAKE_MARGIN
			_start_bake(side, BAKE_RES)

	# One vertical band of the survey. Neighbour rows are sampled just outside the
	# band so hillshade and smoothing match across band seams.
	func _bake_band_job(gen: int, rect: Rect2, res: int, y0: int, y1: int, noise_ref: TerrainNoise,
			region_set: Dictionary, cell_set: Dictionary) -> void:
		var step := rect.size.x / float(res)
		var h_lo := maxi(0, y0 - 1)
		var h_hi := mini(res, y1 + 1)
		var rows := h_hi - h_lo
		var heights := PackedFloat32Array()
		heights.resize(res * rows)
		for py in range(h_lo, h_hi):
			var wz := rect.position.y + (float(py) + 0.5) * step
			var base := (py - h_lo) * res
			for px in range(res):
				var wx := rect.position.x + (float(px) + 0.5) * step
				heights[base + px] = noise_ref.get_height(wx, wz)
		var water := Constants.WATER_LEVEL
		var cols := PackedColorArray()
		cols.resize(res * rows)
		var wet := PackedByteArray()
		wet.resize(res * rows)
		for py in range(h_lo, h_hi):
			var wz := rect.position.y + (float(py) + 0.5) * step
			var base := (py - h_lo) * res
			for px in range(res):
				var idx := base + px
				var h: float = heights[idx]
				var wx := rect.position.x + (float(px) + 0.5) * step
				if h < water:
					var depth := clampf((water - h) / 34.0, 0.0, 1.0)
					var c := OCEAN_SHALLOW.lerp(OCEAN_DEEP, depth)
					if h > water - 1.2:
						c = c.lerp(Color(0.30, 0.56, 0.58), (1.0 - (water - h) / 1.2) * 0.45)
					cols[idx] = c
					wet[idx] = 1
					continue
				var c := noise_ref.get_ground_color(wx, wz, h)
				if h < water + 1.8:
					c = c.lerp(Color(0.74, 0.66, 0.47), 1.0 - smoothstep(water + 0.3, water + 1.8, h))
				cols[idx] = c
		# Survey tint should read as broad gradients, not per-pixel biome noise;
		# relief detail comes from the hillshade below.
		if step > 1.5:
			var sm := PackedColorArray()
			sm.resize(res * rows)
			for py in range(h_lo, h_hi):
				var base := (py - h_lo) * res
				for px in range(res):
					var idx := base + px
					var c: Color = cols[idx]
					var blend := wet[idx] == 0 and px > 0 and px < res - 1 and py > h_lo and py < h_hi - 1
					if blend:
						for dy: int in [-1, 0, 1]:
							for dx: int in [-1, 0, 1]:
								if dx == 0 and dy == 0:
									continue
								if wet[(base + dy * res) + px + dx] == 1:
									blend = false
									break
							if not blend:
								break
					if blend:
						var acc := c
						for dy: int in [-1, 0, 1]:
							for dx: int in [-1, 0, 1]:
								if dx == 0 and dy == 0:
									continue
								acc += cols[(base + dy * res) + px + dx]
						var m := acc / 9.0
						m.a = c.a
						c = m
					sm[idx] = c
			cols = sm
		var fy0 := maxi(0, int(floor(float(y0) * float(FOG_RES) / float(res))))
		var fy1 := mini(FOG_RES, int(ceil(float(y1) * float(FOG_RES) / float(res))))
		var fog_rows := fy1 - fy0
		var fog := PackedFloat32Array()
		fog.resize(FOG_RES * fog_rows)
		var fog_step := rect.size.x / float(FOG_RES)
		var fog_height_step := rect.size.y / float(FOG_RES)
		for fy in range(fy0, fy1):
			var wz := rect.position.y + (float(fy) + 0.5) * fog_height_step
			var base := (fy - fy0) * FOG_RES
			for fx in range(FOG_RES):
				var wx := rect.position.x + (float(fx) + 0.5) * fog_step
				fog[base + fx] = _fog_strength(wx, wz, region_set, cell_set)
		var img := Image.create(res, y1 - y0, false, Image.FORMAT_RGBA8)
		for py in range(y0, y1):
			var base := (py - h_lo) * res
			for px in range(res):
				var idx := base + px
				var c: Color = cols[idx]
				var fog_amount := _sample_fog(fog, fy0, fog_rows, px, py, res)
				if wet[idx] == 1:
					if fog_amount > 0.001:
						c = c.lerp(UNCHARTED_INK, fog_amount)
					img.set_pixel(px, py - y0, c)
					continue
				var h: float = heights[idx]
				if h > 58.0:
					c = c.lerp(Color(0.82, 0.86, 0.89), smoothstep(58.0, 78.0, h) * 0.9)
				var path := clampf(c.a, 0.0, 1.0)
				if path > 0.05:
					c = c.lerp(Color(0.63, 0.54, 0.37), path * 0.8)
				var lum := (c.r + c.g + c.b) / 3.0
				c = Color(lum + (c.r - lum) * 1.22, lum + (c.g - lum) * 1.22, lum + (c.b - lum) * 1.22)
				var hl: float = heights[idx - 1] if px > 0 else h
				var hr: float = heights[idx + 1] if px < res - 1 else h
				var ht: float = heights[idx - res] if py > 0 else h
				var hb: float = heights[idx + res] if py < res - 1 else h
				var dhx := (hr - hl) / (2.0 * step)
				var dhz := (hb - ht) / (2.0 * step)
				var inv := 1.0 / sqrt(dhx * dhx + dhz * dhz + 1.0)
				var lambert := (0.55 * dhx + 0.55 * dhz + 0.63) * inv
				var light := clampf(0.50 + 0.62 * lambert, 0.36, 1.28)
				var lit := Color(c.r * light, c.g * light, c.b * light, 1.0)
				if fog_amount > 0.001:
					lit = lit.lerp(UNCHARTED_INK, fog_amount)
				img.set_pixel(px, py - y0, lit)
		_bake_mutex.lock()
		_bake_bands.append({"gen": gen, "rect": rect, "res": res, "y0": y0, "img": img})
		_bake_mutex.unlock()

	func _sample_fog(fog: PackedFloat32Array, fog_y0: int, fog_rows: int, px: int, py: int, res: int) -> float:
		var gx := (float(px) + 0.5) * float(FOG_RES) / float(res) - 0.5
		var gy := (float(py) + 0.5) * float(FOG_RES) / float(res) - 0.5
		var x0 := clampi(int(floor(gx)), 0, FOG_RES - 1)
		var y0 := clampi(int(floor(gy)) - fog_y0, 0, fog_rows - 1)
		var x1 := mini(x0 + 1, FOG_RES - 1)
		var y1 := mini(y0 + 1, fog_rows - 1)
		var tx := clampf(gx - floorf(gx), 0.0, 1.0)
		var ty := clampf(gy - floorf(gy), 0.0, 1.0)
		var top := lerpf(fog[y0 * FOG_RES + x0], fog[y0 * FOG_RES + x1], tx)
		var bottom := lerpf(fog[y1 * FOG_RES + x0], fog[y1 * FOG_RES + x1], tx)
		return lerpf(top, bottom, ty)

	func _fog_strength(wx: float, wz: float, region_set: Dictionary, cell_set: Dictionary) -> float:
		var region := WorldGeography.region_at(wx, wz)
		if not region.is_empty():
			if not region_set.has(str(region.get("name", ""))):
				return 1.0
			var center: Vector2 = region.get("center", Vector2.ZERO)
			var nx := (wx - center.x) / maxf(float(region.get("rx", 1.0)), 1.0)
			var nz := (wz - center.y) / maxf(float(region.get("rz", 1.0)), 1.0)
			# Feather the chart's edge just inside the discovered territory.
			return 1.0 - smoothstep(0.90, 1.0, sqrt(nx * nx + nz * nz))
		# Regionless frontier is charted only along ground the player walked.
		# A lone spawn cell must not halo the map, so trail charting waits for travel.
		if cell_set.size() < 3:
			return 1.0
		var cell := WorldGeography.SURVEY_CELL
		var cx := int(floor(wx / cell))
		var cz := int(floor(wz / cell))
		var best := INF
		for oz in range(-3, 4):
			for ox in range(-3, 4):
				var code := (cx + ox + 4096) * 8192 + (cz + oz + 4096)
				if not cell_set.has(code):
					continue
				var center := Vector2((float(cx + ox) + 0.5) * cell, (float(cz + oz) + 0.5) * cell)
				best = minf(best, center.distance_to(Vector2(wx, wz)))
		if best == INF:
			return 1.0
		return smoothstep(150.0, 380.0, best)

	# -- drawing --------------------------------------------------------------

	func _scale() -> float:
		return maxf(1.0, size.x) / maxf(view_span, 1.0)

	func _world_to_screen(w: Vector2) -> Vector2:
		return size * 0.5 + (w - player_xz) * _scale()

	func _text(pos: Vector2, s: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
		var f: Font = ThemeDB.fallback_font
		if f:
			draw_string(f, pos, s, align, w, px, col)

	func _text_shadow(pos: Vector2, s: String, px: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, w := -1.0) -> void:
		_text(pos + Vector2(1, 1), s, px, Color(0, 0, 0, 0.65), align, w)
		_text(pos, s, px, col, align, w)

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), OCEAN_DEEP)
		if _tex == null:
			_text_shadow(size * 0.5 + Vector2(-46, 4), "Surveying…", 16, Color(0.85, 0.9, 0.95))
			_draw_frame_chrome()
			return
		var tl := _world_to_screen(_tex_rect.position)
		var sc := _scale()
		draw_texture_rect(_tex, Rect2(tl, _tex_rect.size * sc), false)
		_draw_grid()
		_draw_regions()
		_draw_markers()
		_draw_player()
		_draw_frame_chrome()
		if not _bake_tasks.is_empty():
			_text_shadow(Vector2(size.x - 86, size.y - 12), "Surveying…", 11, Color(0.8, 0.86, 0.9))

	func _draw_grid() -> void:
		var sc := _scale()
		var steps := [50.0, 100.0, 250.0, 500.0, 1000.0, 2500.0, 5000.0, 10000.0]
		var step: float = float(steps[0])
		for s in steps:
			if float(s) * sc >= 70.0:
				step = float(s)
				break
		var vr := _view_rect()
		var x0 := floorf(vr.position.x / step) * step
		var x := x0
		while x <= vr.end.x:
			var sx := _world_to_screen(Vector2(x, 0)).x
			draw_line(Vector2(sx, 0), Vector2(sx, size.y), Color(1, 1, 1, 0.05), 1.0)
			x += step
		var z0 := floorf(vr.position.y / step) * step
		var z := z0
		while z <= vr.end.y:
			var sy := _world_to_screen(Vector2(0, z)).y
			draw_line(Vector2(0, sy), Vector2(size.x, sy), Color(1, 1, 1, 0.05), 1.0)
			z += step

	func _draw_regions() -> void:
		var sc := _scale()
		var vr := _view_rect()
		var font: Font = ThemeDB.fallback_font
		if not font:
			return
		var charted := {}
		for z in PlayerData.zones:
			charted[str(z)] = true
		for continent in _continent_data:
			var cpos: Vector2 = continent.get("center", Vector2.ZERO)
			if view_span >= 9000.0 and vr.has_point(cpos) and _continent_charted(continent, charted):
				var sp := _world_to_screen(cpos)
				_text_shadow(sp + Vector2(-70, -4), str(continent.get("name", "")).to_upper(), 13,
					Color(0.96, 0.90, 0.74, 0.72), HORIZONTAL_ALIGNMENT_CENTER, 140.0)
		for region in _region_data:
			var rname := str(region.get("name", ""))
			if not charted.has(rname):
				continue
			var center: Vector2 = region.get("center", Vector2.ZERO)
			var rx: float = float(region.get("rx", 0.0))
			var rz: float = float(region.get("rz", 0.0))
			var rx_px: float = rx * sc
			var rz_px: float = rz * sc
			if rx_px < 26.0 and rz_px < 26.0:
				continue
			var sp := _world_to_screen(center)
			if sp.x < -rx_px - 40.0 or sp.x > size.x + rx_px + 40.0:
				continue
			if sp.y < -rz_px - 40.0 or sp.y > size.y + rz_px + 40.0:
				continue
			var danger: Dictionary = WorldGeography.difficulty_for_region(WorldGeography.region_id_from_name(rname))
			var col: Color = danger.get("color", Color(0.95, 0.92, 0.80))
			var outline := PackedVector2Array()
			for i in range(65):
				var a := TAU * float(i) / 64.0
				outline.append(_world_to_screen(center + Vector2(cos(a) * rx, sin(a) * rz)))
			draw_polyline(outline, Color(col.r, col.g, col.b, 0.28), 1.4, true)
			if maxf(rx_px, rz_px) >= 110.0:
				_text_shadow(sp + Vector2(-70, -8), rname, 12, Color(col.r, col.g, col.b, 0.95),
					HORIZONTAL_ALIGNMENT_CENTER, 140.0)

	func _continent_charted(continent: Dictionary, charted: Dictionary) -> bool:
		var cid := str(continent.get("id", ""))
		for region in WorldGeography.REGIONS:
			if str(region.get("continent", "")) == cid and charted.has(str(region.get("name", ""))):
				return true
		return false

	func _draw_markers() -> void:
		var padding := 16.0
		var label_ok := view_span <= 5200.0
		var pins := 0
		for m in markers:
			var wpos: Vector2 = m.get("pos", Vector2.ZERO)
			var col: Color = m.get("color", Color.WHITE)
			var kind: String = str(m.get("kind", ""))
			var lvl: int = int(m.get("level", 1))
			var pos := _world_to_screen(wpos)
			var inside := pos.x >= padding and pos.x <= size.x - padding and pos.y >= padding and pos.y <= size.y - padding
			if not inside:
				if pins < 10 and kind in ["settlement", "quest", "quest_turnin", "waystone", "threat_den", "dungeon"]:
					pins += 1
					_draw_edge_pin(pos, col)
				continue
			if kind == "quest" or kind == "quest_turnin":
				var qrad: float = 7.0 if kind == "quest_turnin" else 5.5
				draw_circle(pos, qrad + 3.0, Color(col.r, col.g, col.b, 0.2))
				draw_colored_polygon(PackedVector2Array([
					pos + Vector2(0, -qrad),
					pos + Vector2(qrad * 0.7, 0),
					pos + Vector2(0, qrad),
					pos + Vector2(-qrad * 0.7, 0)
				]), col)
				draw_arc(pos, qrad + 2.0, 0, TAU, 16, Color(1, 1, 1, 0.55), 1.2)
			elif kind == "dungeon":
				# The System's ranked dungeons: a hexagonal sigil carrying the rank.
				var drad := 8.0
				var hex := PackedVector2Array()
				for hi in range(6):
					var ha := TAU * float(hi) / 6.0 - PI * 0.5
					hex.append(pos + Vector2(cos(ha), sin(ha)) * drad)
				draw_circle(pos, drad + 5.0, Color(col.r, col.g, col.b, 0.16))
				draw_colored_polygon(hex, Color(col.r * 0.55, col.g * 0.55, col.b * 0.55, 0.95))
				draw_polyline(hex + PackedVector2Array([hex[0]]), col, 1.8, true)
				_text_shadow(pos + Vector2(-drad, 4.0), str(m.get("rank", "?")), 11, Color(0.98, 0.96, 0.90), HORIZONTAL_ALIGNMENT_CENTER, drad * 2.0)
				if bool(m.get("cleared", false)):
					draw_arc(pos, drad + 4.0, 0, TAU, 20, Color(0.85, 0.95, 0.80, 0.9), 1.6)
			elif kind == "waystone":
				var d := 6.0
				draw_circle(pos, d + 3.5, Color(col.r, col.g, col.b, 0.16))
				draw_colored_polygon(PackedVector2Array([
					pos + Vector2(0, -d), pos + Vector2(d, 0),
					pos + Vector2(0, d), pos + Vector2(-d, 0)
				]), col)
				draw_arc(pos, d + 3.0, 0, TAU, 16, Color(col.r, col.g, col.b, 0.75), 1.4)
			elif kind == "zone":
				draw_circle(pos, 4.0, Color(col.r, col.g, col.b, 0.35))
				draw_arc(pos, 5.0, 0, TAU, 12, col, 1.5)
			elif kind == "sect_war":
				draw_circle(pos, 13.0, Color(col.r, col.g, col.b, 0.16))
				draw_arc(pos, 13.0, 0, TAU, 24, col, 2.5)
				draw_line(pos + Vector2(-7, -7), pos + Vector2(7, 7), col, 2.5)
				draw_line(pos + Vector2(-7, 7), pos + Vector2(7, -7), col, 2.5)
			elif kind == "master_expedition":
				draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -8), pos + Vector2(7, 0), pos + Vector2(0, 8), pos + Vector2(-7, 0)]), col)
			elif kind == "sect_territory":
				draw_circle(pos, 15.0, Color(col.r, col.g, col.b, 0.08))
				draw_arc(pos, 15.0, 0, TAU, 32, Color(col.r, col.g, col.b, 0.8), 2.0)
			elif kind == "threat_den":
				draw_circle(pos, 10.0, Color(0, 0, 0, 0.5))
				draw_arc(pos, 9.0, 0, TAU, 20, Color(col.r, col.g, col.b, 0.9), 1.8)
				draw_circle(pos, 4.5, Color(0.08, 0.05, 0.06))
				for i in range(4):
					var a := TAU * float(i) / 4.0 + PI * 0.25
					var dir := Vector2(cos(a), sin(a))
					draw_line(pos + dir * 4.0, pos + dir * 11.0, col, 2.0, true)
				draw_circle(pos, 1.8, col)
			else:
				var rad: float = 6.0 + float(lvl) * 1.5
				draw_circle(pos, rad + 2.0, Color(0, 0, 0, 0.45))
				draw_circle(pos, rad, col)
				if lvl >= 4:
					draw_arc(pos, rad + 4.0, 0, TAU, 16, Color(1, 0.9, 0.5), 2.0)
				elif lvl == 3:
					draw_arc(pos, rad + 3.0, 0, TAU, 14, Color(0.8, 0.6, 1.0), 1.5)
			var show_label := kind in ["settlement", "quest", "quest_turnin"] or (label_ok and kind in ["waystone", "threat_den", "dungeon"])
			if show_label:
				_text_shadow(pos + Vector2(8, 4), str(m.get("name", "")), 12, Color(0.96, 0.96, 0.92), HORIZONTAL_ALIGNMENT_LEFT, clampf(size.x - pos.x - 20.0, 60.0, 220.0))

	func _draw_edge_pin(pos: Vector2, col: Color) -> void:
		var c := size * 0.5
		var d := pos - c
		if d.length_squared() < 0.001:
			return
		var inset_pos := Vector2(16, 16)
		var inset_size := size - Vector2(32, 32)
		var tx := INF
		var ty := INF
		if absf(d.x) > 0.001:
			tx = ((inset_pos.x + inset_size.x - c.x) / d.x) if d.x > 0.0 else ((inset_pos.x - c.x) / d.x)
		if absf(d.y) > 0.001:
			ty = ((inset_pos.y + inset_size.y - c.y) / d.y) if d.y > 0.0 else ((inset_pos.y - c.y) / d.y)
		var t := minf(tx, ty)
		if t >= 1.0:
			return
		var p := c + d * t
		var dir := d.normalized()
		draw_circle(p, 3.5, Color(0, 0, 0, 0.5))
		draw_circle(p, 2.6, col)
		draw_line(p, p + dir * 7.0, Color(col.r, col.g, col.b, 0.7), 1.4, true)

	func _draw_player() -> void:
		var c := size * 0.5
		draw_circle(c, 8.0, Color(0, 0, 0, 0.5))
		var yaw := 0.0
		var p = GameManager.player
		if p and is_instance_valid(p):
			yaw = float(p.rotation.y)
		var fwd := Vector2(-sin(yaw), -cos(yaw))
		var side := Vector2(-fwd.y, fwd.x)
		draw_colored_polygon(PackedVector2Array([
			c + fwd * 11.0,
			c - fwd * 6.0 + side * 6.5,
			c - fwd * 2.5,
			c - fwd * 6.0 - side * 6.5,
		]), Color(1.0, 0.38, 0.32))
		draw_circle(c, 3.0, Color(1, 1, 1))
		_text_shadow(c + Vector2(9, 18), "You", 12, Color(1.0, 0.58, 0.48))

	func _draw_frame_chrome() -> void:
		# Scale bar
		var sc := _scale()
		var steps := [25.0, 50.0, 100.0, 250.0, 500.0, 1000.0, 2000.0, 5000.0, 10000.0]
		var bar: float = float(steps[0])
		for s in steps:
			if float(s) * sc <= 150.0:
				bar = float(s)
		var px: float = bar * sc
		var p0 := Vector2(18.0, size.y - 22.0)
		var p1 := p0 + Vector2(px, 0)
		draw_line(p0, p1, Color(0.95, 0.95, 0.9, 0.9), 2.0)
		draw_line(p0 + Vector2(0, -4), p0 + Vector2(0, 4), Color(0.95, 0.95, 0.9, 0.9), 2.0)
		draw_line(p1 + Vector2(0, -4), p1 + Vector2(0, 4), Color(0.95, 0.95, 0.9, 0.9), 2.0)
		var label := "%d m" % int(bar) if bar < 1000.0 else "%.0f km" % (bar / 1000.0)
		_text_shadow(p0 + Vector2(px * 0.5 - 18.0, -8.0), label, 12, Color(0.95, 0.95, 0.9))
		# Compass
		var n := Vector2(size.x - 26.0, 30.0)
		draw_circle(n, 13.0, Color(0.02, 0.06, 0.10, 0.55))
		draw_arc(n, 13.0, 0.0, TAU, 24, Color(0.9, 0.88, 0.8, 0.6), 1.2)
		draw_colored_polygon(PackedVector2Array([
			n + Vector2(0, -8), n + Vector2(4, 5), n + Vector2(0, 2), n + Vector2(-4, 5)
		]), Color(0.95, 0.9, 0.8))
		_text_shadow(n + Vector2(-4, -16), "N", 10, Color(0.95, 0.9, 0.8))
