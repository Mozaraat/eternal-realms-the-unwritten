# GameServices: the "normal game" basics - settings that persist, a pause menu,
# autosave, and safe saving on quit. Self-contained: builds its own UI in code.
# Open the pause menu with Esc (when the mouse is already free). F10 stays the graphics toggle.
extends Node

const SETTINGS_PATH := "user://settings.cfg"
const BINDS_PATH := "user://keybinds.cfg"
const AUTOSAVE_SECONDS := 300.0

var master_volume: float = 0.8        # 0..1
var mouse_sensitivity: float = 0.0025
var fullscreen: bool = false

var _layer: CanvasLayer
var _open := false
var _autosave_t := 0.0
var _apply_t := 0.0
var _esc_with_free_mouse := false
var _vol_slider: HSlider
var _sens_slider: HSlider
var _fs_check: CheckBox
var _quality_option: OptionButton
var _rebind_action: String = ""
var _rebind_status: Label
var _bind_rows: Dictionary = {}
var _logout_hint: Label

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().set_auto_accept_quit(false)
	_load_settings()
	_load_rebinds()
	_apply_settings()
	_build_menu()

# --- settings ---------------------------------------------------------------
func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	master_volume = clampf(float(cfg.get_value("audio", "master", master_volume)), 0.0, 1.0)
	mouse_sensitivity = clampf(float(cfg.get_value("input", "mouse_sensitivity", mouse_sensitivity)), 0.0005, 0.01)
	fullscreen = bool(cfg.get_value("display", "fullscreen", fullscreen))

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master", master_volume)
	cfg.set_value("input", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.save(SETTINGS_PATH)

func _apply_settings() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(master_volume, 0.0001)))
	AudioServer.set_bus_mute(0, master_volume <= 0.001)
	if DisplayServer.get_name() != "headless":
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_MAXIMIZED)
	var p: Object = GameManager.player
	if is_instance_valid(p) and p.get("mouse_sensitivity") != null:
		p.set("mouse_sensitivity", mouse_sensitivity)

func _load_rebinds() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(BINDS_PATH) != OK:
		return
	for action in cfg.get_section_keys("binds"):
		if not InputMap.has_action(action):
			continue
		var stored: Variant = cfg.get_value("binds", action, [])
		if not (stored is Array) or stored.is_empty():
			continue
		InputMap.action_erase_events(action)
		for entry in stored:
			if not entry is Dictionary:
				continue
			var ev := _event_from_dict(entry)
			if ev != null:
				InputMap.action_add_event(action, ev)

func _save_rebinds() -> void:
	var cfg := ConfigFile.new()
	for action in InputMap.get_actions():
		var action_name := str(action)
		if action_name.begins_with("ui_"):
			continue
		var events: Array = []
		for e in InputMap.action_get_events(action):
			var entry := _event_to_dict(e)
			if not entry.is_empty():
				events.append(entry)
		if not events.is_empty():
			cfg.set_value("binds", action_name, events)
	cfg.save(BINDS_PATH)

func _event_to_dict(e: InputEvent) -> Dictionary:
	if e is InputEventKey:
		var k := e as InputEventKey
		return {"k": int(k.physical_keycode), "c": int(k.keycode)}
	if e is InputEventMouseButton:
		return {"m": int((e as InputEventMouseButton).button_index)}
	if e is InputEventJoypadButton:
		return {"j": int((e as InputEventJoypadButton).button_index)}
	if e is InputEventJoypadMotion:
		var jm := e as InputEventJoypadMotion
		return {"a": int(jm.axis), "v": jm.axis_value}
	return {}

func _event_from_dict(d: Dictionary) -> InputEvent:
	if d.has("k"):
		var key := InputEventKey.new()
		key.physical_keycode = int(d["k"])
		key.keycode = int(d.get("c", 0))
		return key
	if d.has("m"):
		var mb := InputEventMouseButton.new()
		mb.button_index = int(d["m"])
		return mb
	if d.has("j"):
		var jb := InputEventJoypadButton.new()
		jb.button_index = int(d["j"])
		return jb
	if d.has("a"):
		var jm := InputEventJoypadMotion.new()
		jm.axis = int(d["a"])
		jm.axis_value = float(d.get("v", 1.0))
		return jm
	return null

# --- frame loop -------------------------------------------------------------
func _process(delta: float) -> void:
	# New player nodes (load, respawn, scene change) pick up the saved sensitivity.
	_apply_t += delta
	if _apply_t >= 1.0:
		_apply_t = 0.0
		var p: Object = GameManager.player
		if is_instance_valid(p) and p.get("mouse_sensitivity") != null and not is_equal_approx(float(p.get("mouse_sensitivity")), mouse_sensitivity):
			p.set("mouse_sensitivity", mouse_sensitivity)
	_autosave_t += delta
	if _autosave_t >= AUTOSAVE_SECONDS:
		_autosave_t = 0.0
		_autosave()

func _autosave() -> void:
	if _open or not is_instance_valid(GameManager.player):
		return
	if MMORPGNetwork.is_online() or GameManager.current_state != GameManager.GameState.PLAYING:
		return
	if _player_dead():
		return
	SaveSystem.save_game()
	EventBus.toast.emit("Autosaved.", "info")

func _player_dead() -> bool:
	var p = GameManager.player  # untyped on purpose: "health" lives on the Player script
	if p == null or not is_instance_valid(p):
		return false
	var h = p.get("health")
	return h != null and bool(h.is_dead)

# --- input ------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if _rebind_action != "" and event.is_pressed() and not event.is_echo():
		if event is InputEventKey:
			var key_ev := event as InputEventKey
			if UIKit.event_key(key_ev) == KEY_ESCAPE:
				_rebind_action = ""
				if _rebind_status:
					_rebind_status.text = "Rebind cancelled"
				get_viewport().set_input_as_handled()
				return
			InputMap.action_erase_events(_rebind_action)
			var nk := InputEventKey.new()
			nk.physical_keycode = key_ev.physical_keycode if key_ev.physical_keycode != KEY_NONE else key_ev.keycode
			InputMap.action_add_event(_rebind_action, nk)
			_save_rebinds()
			if _rebind_status:
				_rebind_status.text = "Bound %s" % _action_key_text(_rebind_action)
			_rebind_action = ""
			_refresh_bind_labels()
			get_tree().call_group("player_hud", "refresh_hints")
			get_viewport().set_input_as_handled()
			return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if UIKit.event_key(event) == KEY_ESCAPE:
		if _open:
			_toggle()
			get_viewport().set_input_as_handled()
		else:
			# Remember whether the mouse was already free before the player's own
			# Esc handler toggles capture; only then does Esc mean "pause".
			_esc_with_free_mouse = Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not GameManager.input_locked
			if _esc_with_free_mouse and is_instance_valid(GameManager.player):
				call_deferred("_toggle")

func _toggle() -> void:
	if not _open and not is_instance_valid(GameManager.player):
		return
	if not _open and GameManager.input_locked:
		return
	_open = not _open
	_layer.visible = _open
	if _open:
		GameManager.push_ui_lock()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_vol_slider.set_value_no_signal(master_volume)
		_sens_slider.set_value_no_signal(mouse_sensitivity)
		_fs_check.set_pressed_no_signal(fullscreen)
		_refresh_logout_hint()
		var cycle := get_tree().get_first_node_in_group("day_night")
		if cycle != null and _quality_option != null:
			_quality_option.select(int(cycle.quality))
		if not MMORPGNetwork.is_online():
			get_tree().paused = true
	else:
		GameManager.pop_ui_lock()
		get_tree().paused = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		_save_settings()

func _refresh_logout_hint() -> void:
	if _logout_hint == null:
		return
	var p: Node3D = GameManager.player as Node3D
	if p == null or not is_instance_valid(p):
		_logout_hint.visible = false
		return
	_logout_hint.visible = true
	if WorldLifeSimulation.is_safe_logout(p.global_position):
		_logout_hint.text = "Safe ground. The realms will hold their shape here while you are gone."
		_logout_hint.add_theme_color_override("font_color", UIKit.GOOD)
	else:
		_logout_hint.text = "Wilderness. The world keeps moving while you are gone, and you will return where you stand."
		_logout_hint.add_theme_color_override("font_color", Color(0.95, 0.66, 0.38))

# --- quitting ---------------------------------------------------------------
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_game()

func quit_game() -> void:
	_save_settings()
	if is_instance_valid(GameManager.player) and not MMORPGNetwork.is_online():
		if not _player_dead():
			SaveSystem.save_game()
	get_tree().quit()

func quit_to_title() -> void:
	if is_instance_valid(GameManager.player) and not MMORPGNetwork.is_online():
		SaveSystem.save_game()
	if _open:
		_toggle()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	get_tree().change_scene_to_file("res://scenes/boot.tscn")

# --- menu UI ----------------------------------------------------------------
func _build_menu() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 100
	_layer.visible = false
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)

	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.55)
	_layer.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(center)

	var panel: PanelContainer = UIKit.panel()
	panel.custom_minimum_size = Vector2(620, 0)
	center.add_child(panel)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	panel.add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(580, 540)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 8)
	scroll.add_child(box)

	var title: Label = UIKit.label("PAUSED", 26, UIKit.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)

	# Logging out is not a pause: the realms keep running wherever you stand.
	_logout_hint = Label.new()
	_logout_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_logout_hint.custom_minimum_size = Vector2(560, 0)
	_logout_hint.visible = false
	box.add_child(_logout_hint)

	box.add_child(_button("Resume", _toggle))

	box.add_child(_caption("Master volume"))
	_vol_slider = _slider(0.0, 1.0, 0.01)
	_vol_slider.value_changed.connect(func(v: float) -> void:
		master_volume = v
		_apply_settings())
	box.add_child(_vol_slider)

	box.add_child(_caption("Mouse sensitivity"))
	_sens_slider = _slider(0.0005, 0.008, 0.0001)
	_sens_slider.value_changed.connect(func(v: float) -> void:
		mouse_sensitivity = v
		_apply_settings())
	box.add_child(_sens_slider)

	_fs_check = CheckBox.new()
	_fs_check.text = "Fullscreen"
	_fs_check.toggled.connect(func(on: bool) -> void:
		fullscreen = on
		_apply_settings())
	box.add_child(_fs_check)

	box.add_child(_caption("Graphics quality (every launch starts Low)"))
	_quality_option = OptionButton.new()
	_quality_option.custom_minimum_size = Vector2(0, 32)
	_quality_option.add_theme_color_override("font_color", UIKit.TEXT)
	_quality_option.add_theme_color_override("font_hover_color", UIKit.GOLD_BRIGHT)
	for preset in ["Low", "Medium", "High", "Cinematic"]:
		_quality_option.add_item(preset)
	_quality_option.item_selected.connect(_set_quality)
	box.add_child(_quality_option)

	box.add_child(_caption("Controls (click, then press a key)"))
	_rebind_status = _caption(" ")
	box.add_child(_rebind_status)
	var bind_grid := GridContainer.new()
	bind_grid.columns = 2
	bind_grid.add_theme_constant_override("h_separation", 18)
	bind_grid.add_theme_constant_override("v_separation", 6)
	box.add_child(bind_grid)
	for action_label in [
		["Attack", "attack"],
		["Kick", "kick"],
		["Guard", "guard"],
		["Dodge", "dodge"],
		["Interact", "interact"],
		["Inventory", "menu_inventory"],
		["Skills", "menu_skills"],
		["Map", "menu_map"],
		["Chat", "menu_chat"],
		["Appraise", "appraise"],
	]:
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 8)
		var name_l := Label.new()
		name_l.text = action_label[0]
		name_l.custom_minimum_size.x = 84
		row.add_child(name_l)
		var key_l := Label.new()
		key_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		key_l.text = _action_key_text(action_label[1])
		_bind_rows[action_label[1]] = key_l
		row.add_child(key_l)
		var b: Button = UIKit.button("Bind", 14)
		b.custom_minimum_size = Vector2(76, 28)
		var act := str(action_label[1])
		b.pressed.connect(func() -> void: _start_rebind(act))
		row.add_child(b)
		bind_grid.add_child(row)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)
	var save_btn := _button("Save game", func() -> void:
		if is_instance_valid(GameManager.player) and not MMORPGNetwork.is_online():
			SaveSystem.save_game()
			EventBus.toast.emit("Game saved.", "info"))
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(save_btn)
	var title_btn := _button("Quit to title", quit_to_title)
	title_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(title_btn)
	var quit_btn := _button("Quit game", quit_game)
	quit_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(quit_btn)

	var hint := _caption("Esc to resume")
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)


func _action_key_text(action: String) -> String:
	# Prefer the keyboard binding; gamepad events are often listed first.
	var events := InputMap.action_get_events(action)
	for e in events:
		if e is InputEventKey:
			var k := e as InputEventKey
			var code: int = k.physical_keycode if k.physical_keycode != KEY_NONE else k.keycode
			return OS.get_keycode_string(code)
	for e in events:
		if e is InputEventMouseButton:
			return "Mouse %d" % (e as InputEventMouseButton).button_index
	for e in events:
		if e is InputEventJoypadButton:
			return "Pad btn %d" % (e as InputEventJoypadButton).button_index
	return "(none)"

func _start_rebind(action: String) -> void:
	_rebind_action = action
	if _rebind_status:
		_rebind_status.text = "Press a key for %s..." % action

func _refresh_bind_labels() -> void:
	for action in _bind_rows.keys():
		var lab: Label = _bind_rows[action]
		if lab:
			lab.text = _action_key_text(str(action))

func _set_quality(index: int) -> void:
	var cycle := get_tree().get_first_node_in_group("day_night")
	if cycle != null and cycle.has_method("apply_quality"):
		cycle.apply_quality(index)

func _button(text: String, cb: Callable) -> Button:
	var b: Button = UIKit.button(text, 16)
	b.custom_minimum_size.y = 38
	b.pressed.connect(cb)
	return b

func _caption(text: String) -> Label:
	var l := Label.new()
	l.text = text
	l.modulate = Color(1, 1, 1, 0.75)
	return l

func _slider(lo: float, hi: float, step: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.custom_minimum_size = Vector2(0, 22)
	return s
