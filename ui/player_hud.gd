# Player HUD - health, gold, title, quest tracker, activity feed, prompts, zone banner,
# gather progress, toasts, crosshair, death screen. Built in code so the look lives in one place.
extends CanvasLayer
class_name PlayerHUD

var player: Player = null

var health_bar: ProgressBar
var health_label: Label
var guard_bar: ProgressBar
var guard_label: Label
var spirit_bar: ProgressBar
var spirit_label: Label
var level_badge: PanelContainer
var level_label: Label
var xp_label: Label
var xp_bar: ProgressBar
var _last_level: int = 0
var active_status_label: Label
var prompt_panel: PanelContainer
var prompt_label: Label
var toast_box: VBoxContainer
var crosshair: Control
var crosshair_dot: ColorRect
var _crosshair_lines: Array[ColorRect] = []
var _hit_marker: float = 0.0
var _hurt_pulse: float = 0.0
var _hurt_overlay: TextureRect
var _hud_idle: float = 0.0
var _hud_chrome_alpha: float = 1.0
var _hud_status_alpha: float = 1.0
var weak_spot_ready: bool = false
var chain_panel: PanelContainer
var chain_label: Label
var chain_hint: Label
var chain_bar: ProgressBar
var _last_combo_seen: int = 0
var _combo_flash: float = 0.0
var hint_label: Label
var death_root: Control
var death_label: Label
var tracker_box: VBoxContainer
var log_box: VBoxContainer
var status_panel: PanelContainer
var zone_label: Label
var zone_sub_label: Label
var gather_panel: PanelContainer
var gather_bar: ProgressBar
var gather_label: Label
var boss_panel: PanelContainer
var boss_bar: ProgressBar
var boss_hp_label: Label
var boss_name: Label
var minimap: MinimapCanvas
var quest_guidance_label: Label
var _quest_guidance_timer: float = 0.0
var _quest_target_position: Vector2 = Vector2.ZERO
var _has_quest_target: bool = false
var _interaction_in_range: bool = false
var _boss_ui_raid_mode: bool = false

var _hint_time: float = 9.0
var _minimap_refresh_timer: float = 0.0
var _hud_root: Control
var _zone_tween: Tween
var _combo_tween: Tween
var _sprint_flash: float = 0.0
var _dodge_invuln: float = 0.0
var pvp_flag: bool = false

func _ready() -> void:
	add_to_group("player_hud")
	layer = 5
	_build_ui()
	if not PlayerData.level_changed.is_connected(_on_level_changed):
		PlayerData.level_changed.connect(_on_level_changed)
	_on_level_changed(PlayerData.level, PlayerData.xp, PlayerData.xp_to_next())
	get_viewport().size_changed.connect(_apply_responsive_layout)
	_apply_responsive_layout()
	var campaign_ui_script: Script = load("res://ui/dungeon_campaign_panel.gd")
	if campaign_ui_script:
		var campaign_ui: CanvasLayer = campaign_ui_script.new()
		campaign_ui.name = "DungeonCampaignPanel"
		add_child(campaign_ui)
	await get_tree().process_frame
	_connect_to_player()
	EventBus.interaction_available.connect(_on_interaction_available)
	EventBus.interaction_cleared.connect(_on_interaction_cleared)
	EventBus.toast.connect(_show_toast)
	EventBus.activity.connect(_log_line)
	EventBus.zone_entered.connect(_on_zone_entered)
	EventBus.entity_damaged.connect(_on_entity_damaged)
	PlayerData.quests_changed.connect(_update_tracker)
	_update_tracker()

func _label(text: String, size: int, color: Color = Color.WHITE, wrap: bool = false) -> Label:
	var result: Label = UIKit.label(text, size, color, true, wrap)
	_fit_label(result, wrap)
	return result

func _fit_label(label: Label, wrap: bool = false) -> void:
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.custom_minimum_size.x = 0.0
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	if wrap:
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		label.clip_text = false
	else:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true
	if outline:
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("outline_size", 4)
	return result

## Prefer physical_keycode so WASD/menu keys work on non-US layouts.
static func event_key(event: InputEvent) -> int:
	if not (event is InputEventKey):
		return KEY_NONE
	var e := event as InputEventKey
	if e.physical_keycode != KEY_NONE:
		return e.physical_keycode
	if e.keycode != KEY_NONE:
		return e.keycode
	return e.key_label

## Human-readable keyboard/mouse binding for hints, e.g. "LMB/K", "Shift+F",
## "RMB". Read live from InputMap so rebinds can never leave the UI lying.
static func binding_text(action: StringName) -> String:
	if not InputMap.has_action(action):
		return "—"
	var parts: Array[String] = []
	for event in InputMap.action_get_events(action):
		if event is InputEventKey:
			var key := event as InputEventKey
			var code: int = key.physical_keycode if key.physical_keycode != KEY_NONE else key.keycode
			if code == KEY_NONE:
				continue
			var label: String = OS.get_keycode_string(code)
			if key.shift_pressed:
				label = "Shift+" + label
			if key.ctrl_pressed:
				label = "Ctrl+" + label
			if key.alt_pressed:
				label = "Alt+" + label
			if not parts.has(label):
				parts.append(label)
		elif event is InputEventMouseButton:
			var mouse := event as InputEventMouseButton
			var mouse_name := ""
			match mouse.button_index:
				MOUSE_BUTTON_LEFT: mouse_name = "LMB"
				MOUSE_BUTTON_RIGHT: mouse_name = "RMB"
				MOUSE_BUTTON_MIDDLE: mouse_name = "MMB"
			if mouse_name != "" and not parts.has(mouse_name):
				parts.append(mouse_name)
	if parts.is_empty():
		return "—"
	var text := ""
	for part in parts:
		text += ("/" if text != "" else "") + part
	return text

## --- UI Styles ---

static func style(bg: Color, border: Color = Color(0, 0, 0, 0), radius: int = 8, border_w: int = 0, margin_h: int = 12, margin_v: int = 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = margin_h
	s.content_margin_right = margin_h
	s.content_margin_top = margin_v
	s.content_margin_bottom = margin_v
	return s

static func panel(bg: Color = BG, border: Color = GOLD, radius: int = 12, border_w: int = 2) -> PanelContainer:
	var p := PanelContainer.new()
	var s: StyleBoxFlat = style(bg, border, radius, border_w, 18, 14)
	s.shadow_color = Color(0, 0, 0, 0.58)
	s.shadow_size = 14
	s.shadow_offset = Vector2(0, 5)
	s.anti_aliasing = true
	s.anti_aliasing_size = 1.0
	p.add_theme_stylebox_override("panel", s)
	return p

static func label(text: String, size: int = 16, color: Color = TEXT, outline: bool = false, wrap: bool = false) -> Label:
	var l := UIKit.label(text, size, color, true, wrap)
	_fit_label(l, wrap)
	return l

static func rich(text: String, size: int = 16, color: Color = TEXT) -> RichTextLabel:
	var r := UIKit.rich(text, size, color)
	return r

static func button(text: String, size: int = 16, accent: Color = GOLD) -> Button:
	var b := UIKit.button(text, size, accent)
	return b

static func bar(fill: Color, height: int = 10) -> ProgressBar:
	var p := UIKit.bar(fill, height)
	return p

## --- HUD Construction ---

func _build_ui() -> void:
	_hud_root = Control.new()
	_hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud_root)
	
	var vignette_gradient := Gradient.new()
	vignette_gradient.add_point(0.0, Color(0.28, 0.015, 0.01, 0.0))
	vignette_gradient.add_point(0.55, Color(0.28, 0.015, 0.01, 0.0))
	vignette_gradient.add_point(1.0, Color(0.48, 0.025, 0.015, 0.9))
	var vignette_texture := GradientTexture2D.new()
	vignette_texture.width = 256
	vignette_texture.height = 256
	vignette_texture.gradient = vignette_gradient
	vignette_texture.fill = GradientTexture2D.FILL_RADIAL
	vignette_texture.fill_from = Vector2(0.5, 0.5)
	vignette_texture.fill_to = Vector2(1.0, 0.5)
	_hurt_overlay = TextureRect.new()
	_hurt_overlay.texture = vignette_texture
	_hurt_overlay.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_hurt_overlay.stretch_mode = TextureRect.STRETCH_SCALE
	_hurt_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hurt_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hurt_overlay.modulate.a = 0.0
	_hud_root.add_child(_hurt_overlay)
	
	# --- Status panel (top-left) ---
	status_panel = UIKit.panel(Color(0.06, 0.07, 0.1, 0.74), Color(0.75, 0.6, 0.3, 0.8), 10, 1)
	status_panel.position = Vector2(16, 16)
	status_panel.custom_minimum_size = Vector2(285, 0)
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(status_panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	status_panel.add_child(vb)
	
	var level_row := HBoxContainer.new()
	level_row.add_theme_constant_override("separation", 8)
	vb.add_child(level_row)
	level_badge = PanelContainer.new()
	level_badge.add_theme_stylebox_override("panel", UIKit.style(Color(0.15, 0.12, 0.05, 0.96), Color(0.95, 0.78, 0.35), 5, 1, 9, 1))
	level_badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	level_row.add_child(level_badge)
	level_label = _label("LV 1", 13, UIKit.GOLD_BRIGHT)
	level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	level_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	level_label.clip_text = false
	level_label.custom_minimum_size = Vector2(38, 0)
	level_badge.add_child(level_label)
	xp_label = _label("0 / 100 XP", 11, UIKit.DIM)
	xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	xp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_row.add_child(xp_label)
	
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(230, 20)
	health_bar.show_percentage = false
	health_bar.max_value = 100.0
	health_bar.value = 100.0
	health_bar.add_theme_stylebox_override("background", UIKit.style(Color(0.15, 0.05, 0.05, 0.9), Color(0, 0, 0, 0.6), 6, 1, 0, 0))
	health_bar.add_theme_stylebox_override("fill", UIKit.style(Color(0.82, 0.16, 0.18), Color(1.0, 0.45, 0.4, 0.6), 6, 1, 0, 0))
	vb.add_child(health_bar)
	health_label = _label("100 / 100", 14)
	health_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	health_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	health_bar.add_child(health_label)
	guard_bar = ProgressBar.new()
	guard_bar.custom_minimum_size = Vector2(230, 12)
	guard_bar.max_value = 100.0
	guard_bar.value = 100.0
	guard_bar.show_percentage = false
	guard_bar.add_theme_stylebox_override("background", UIKit.style(Color(0.08, 0.12, 0.18, 0.95), Color(0, 0, 0, 0.5), 4, 1, 0, 0))
	guard_bar.add_theme_stylebox_override("fill", UIKit.style(Color(0.25, 0.68, 0.88), Color(0.55, 0.88, 1.0, 0.65), 4, 1, 0, 0))
	vb.add_child(guard_bar)
	guard_label = _label("100 / 100", 9, Color(0.8, 0.92, 1.0))
	guard_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	guard_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	guard_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	guard_bar.add_child(guard_label)
	spirit_bar = ProgressBar.new()
	spirit_bar.custom_minimum_size = Vector2(230, 12)
	spirit_bar.max_value = 30.0
	spirit_bar.value = 30.0
	spirit_bar.show_percentage = false
	spirit_bar.add_theme_stylebox_override("background", UIKit.style(Color(0.08, 0.07, 0.16, 0.95), Color(0, 0, 0, 0.5), 4, 1, 0, 0))
	spirit_bar.add_theme_stylebox_override("fill", UIKit.style(Color(0.48, 0.35, 0.88), Color(0.72, 0.62, 1.0, 0.7), 4, 1, 0, 0))
	vb.add_child(spirit_bar)
	spirit_label = _label("30 / 30", 9, Color(0.86, 0.82, 1.0))
	spirit_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	spirit_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spirit_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	spirit_bar.add_child(spirit_label)
	spirit_bar.visible = CultivationDiscovery.is_cultivation_unlocked()
	xp_bar = UIKit.bar(Color(0.92, 0.75, 0.32), 6)
	xp_bar.custom_minimum_size = Vector2(230, 6)
	xp_bar.max_value = 1.0
	xp_bar.value = 0.0
	vb.add_child(xp_bar)
	
	# Active status label (above combo, under crosshair)
	active_status_label = _label("", 10, Color(0.85, 0.88, 0.95), true)
	_fit_label(active_status_label, true)
	active_status_label.max_lines_visible = 2
	active_status_label.visible = false
	vb.add_child(active_status_label)
	
	# --- PvP Flag Toggle (top-right corner of status panel) ---
	pvp_toggle_btn = UIKit.button("PvP: OFF", 10, Color(0.6, 0.6, 0.6))
	pvp_toggle_btn.position = Vector2(status_panel.size.x - 90, 4)
	pvp_toggle_btn.set_as_top_anchor(Control.ANCHOR_TOP, Control.ANCHOR_RIGHT)
	pvp_toggle_btn.mouse_filter = Control.MOUSE_FILTER_PASS
	# Hover animation
	var h_tween = create_tween()
	h_tween.tween_property(pvp_toggle_btn, "custom_minimum_size", Vector2(80, 24), 0.2)
	status_panel.add_child(pvp_toggle_btn)
	pvp_toggle_btn.pressed.connect(() -> pvp_flag = !pvp_flag)
	pvp_toggle_btn.text = pvp_flag ? "PvP: ON" : "PvP: OFF"
	
	# --- Quest tracker (top-right) ---
	tracker_box = VBoxContainer.new()
	tracker_box.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	tracker_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	tracker_box.offset_left = -290.0
	tracker_box.offset_right = -16.0
	tracker_box.offset_top = 190.0
	tracker_box.add_theme_constant_override("separation", 8)
	tracker_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(tracker_box)
	
	# --- Persistent minimap ---
	minimap = MinimapCanvas.new()
	minimap.name = "PersistentMinimap"
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.offset_left = -150.0
	minimap.offset_right = -16.0
	minimap.offset_top = 16.0
	minimap.offset_bottom = 150.0
	minimap.custom_minimum_size = Vector2(134.0, 134.0)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(minimap)
	
	quest_guidance_label = _label("No active quest\nOpen the quest log (%s)" % UIKit.binding_text("menu_quests"), 12, Color(1.0, 0.88, 0.48), true)
	quest_guidance_label.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	quest_guidance_label.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	quest_guidance_label.offset_left = -150.0
	quest_guidance_label.offset_right = -18.0
	quest_guidance_label.offset_top = 152.0
	quest_guidance_label.offset_bottom = 196.0
	quest_guidance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	quest_guidance_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	quest_guidance_label.max_lines_visible = 2
	quest_guidance_label.add_theme_constant_override("outline_size", 5)
	quest_guidance_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(quest_guidance_label)
	
	# --- Boss encounter header ---
	boss_panel = UIKit.panel(Color(0.055, 0.035, 0.045, 0.9), Color(0.72, 0.25, 0.2, 0.95), 12, 2)
	boss_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	boss_panel.position = Vector2(0, 16)
	boss_panel.custom_minimum_size = Vector2(400, 0)
	boss_panel.visible = false
	boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(boss_panel)
	var boss_vb := VBoxContainer.new()
	boss_vb.add_theme_constant_override("separation", 3)
	boss_panel.add_child(boss_vb)
	boss_name = _label("BOSS", 16, Color(1.0, 0.78, 0.62))
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	boss_name.custom_minimum_size.x = 0.0
	_fit_label(boss_name, true)
	boss_vb.add_child(boss_name)
	boss_bar = UIKit.bar(Color(0.72, 0.12, 0.16), 13)
	boss_bar.custom_minimum_size = Vector2(370, 12)
	boss_bar.max_value = 100.0
	boss_bar.value = 100.0
	boss_vb.add_child(boss_bar)
	boss_hp_label = _label("100 / 100", 9, Color(1.0, 0.86, 0.84))
	boss_hp_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	boss_hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_hp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	boss_bar.add_child(boss_hp_label)
	
	# --- Crosshair ---
	crosshair = Control.new()
	crosshair.set_anchors_preset(Control.PRESET_CENTER)
	crosshair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(crosshair)
	var dot := ColorRect.new()
	dot.color = Color(1, 1, 1, 0.55)
	dot.size = Vector2(4, 4)
	dot.position = Vector2(-2, -2)
	crosshair.add_child(dot)
	crosshair_dot = dot
	for index in range(4):
		var tick := ColorRect.new()
		tick.color = Color(1.0, 0.94, 0.82, 0.62)
		tick.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tick.size = Vector2(1, 6) if index < 2 else Vector2(6, 1)
		crosshair.add_child(tick)
		_crosshair_lines.append(tick)
	
	# --- Combat chain readout (under the crosshair) ---
	chain_panel = UIKit.panel(Color(0.055, 0.06, 0.09, 0.72), Color(0.85, 0.62, 0.28, 0.9), 10, 1)
	chain_panel.set_anchors_preset(Control.PRESET_CENTER)
	chain_panel.offset_left = -104.0
	chain_panel.offset_right = 104.0
	chain_panel.offset_top = 30.0
	chain_panel.offset_bottom = 96.0
	chain_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chain_panel.visible = false
	_hud_root.add_child(chain_panel)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 2)
	chain_panel.add_child(cv)
	chain_label = _label("CHAIN ×2", 18, Color(1.0, 0.8, 0.4))
	chain_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chain_label.add_theme_constant_override("outline_size", 6)
	cv.add_child(chain_label)
	chain_hint = _label("keep the rhythm", 10, Color(0.85, 0.78, 0.6))
	chain_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(chain_hint)
	chain_bar = UIKit.bar(Color(0.9, 0.6, 0.24), 8)
	chain_bar.custom_minimum_size = Vector2(180, 5)
	chain_bar.show_percentage = false
	chain_bar.max_value = 100.0
	cv.add_child(chain_bar)
	
	# --- Interaction prompt ---
	prompt_panel = UIKit.panel(Color(0.06, 0.07, 0.1, 0.82), Color(0.75, 0.6, 0.3, 0.9), 20, 2)
	prompt_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	prompt_panel.position = Vector2(0, -150)
	prompt_panel.visible = false
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(prompt_panel)
	prompt_label = _label("[%s]  Interact" % UIKit.binding_text("interact"), 17, Color(1.0, 0.95, 0.8))
	prompt_label.custom_minimum_size = Vector2(250, 0)
	_fit_label(prompt_label, true)
	prompt_panel.add_child(prompt_label)
	
	# --- Gather progress ---
	gather_panel = UIKit.panel(Color(0.06, 0.07, 0.1, 0.85), Color(0.5, 0.8, 0.5, 0.9), 12, 2)
	gather_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	gather_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	gather_panel.position = Vector2(0, -210)
	gather_panel.visible = false
	gather_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(gather_panel)
	var gv := VBoxContainer.new()
	gather_panel.add_child(gv)
	gather_label = _label("Gathering...", 15)
	_fit_label(gather_label, true)
	gather_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gv.add_child(gather_label)
	gather_bar = UIKit.bar(Color(0.45, 0.85, 0.45), 14)
	gather_bar.custom_minimum_size = Vector2(240, 12)
	gv.add_child(gather_bar)
	
	# --- Zone banner ---
	zone_label = _label("", 34, Color(1.0, 0.93, 0.75))
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	zone_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	zone_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	zone_label.position = Vector2(0, 152)
	zone_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_label.modulate.a = 0.0
	zone_label.add_theme_constant_override("outline_size", 10)
	zone_label.custom_minimum_size.y = 52.0
	_hud_root.add_child(zone_label)
	
	zone_sub_label = _label("", 15, UIKit.GOLD)
	zone_sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	zone_sub_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	zone_sub_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	zone_sub_label.position = Vector2(0, 202)
	zone_sub_label.modulate.a = 0.0
	zone_sub_label.add_theme_constant_override("outline_size", 7)
	zone_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(zone_sub_label)
	
	# --- Toasts (top-centre) ---
	toast_box = VBoxContainer.new()
	toast_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	toast_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_box.position = Vector2(0, 66)
	toast_box.offset_left = -270.0
	toast_box.offset_right = 270.0
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(toast_box)
	
	# --- Activity feed (bottom-right) ---
	log_box = VBoxContainer.new()
	log_box.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	log_box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	log_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	log_box.offset_right = -18.0
	log_box.offset_bottom = -18.0
	log_box.offset_left = -300.0
	log_box.offset_top = -142.0
	log_box.alignment = BoxContainer.ALIGNMENT_END
	log_box.add_theme_constant_override("separation", 1)
	log_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud_root.add_child(log_box)
	
	# --- Controls hint (bottom-left) ---
	hint_label = _label(_hint_text(), 10, Color(1, 1, 1, 0.72))
	hint_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	hint_label.position = Vector2(16, -34)
	_fit_label(hint_label)
	_hud_root.add_child(hint_label)
	
	# --- Death screen ---
	death_root = Control.new()
	death_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	death_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_root.visible = false
	_hud_root.add_child(death_root)
	var shade := ColorRect.new()
	shade.color = Color(0.25, 0.0, 0.02, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	death_root.add_child(shade)
	death_label = _label("You have fallen...", 34, Color(1.0, 0.85, 0.8), true)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	death_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	death_label.offset_left = 70.0
	death_label.offset_right = -70.0
	death_label.offset_top = 60.0
	death_label.offset_bottom = -60.0
	death_root.add_child(death_label)

func _process(delta: float) -> void:
	# --- Sprint flash when sprinting ---
	if is_sprinting:
		_sprint_flash = approaches(_sprint_flash, 1.0, delta * 4.0)
	else:
		_sprint_flash = approaches(_sprint_flash, 0.0, delta * 4.0)
	# Apply sprint flash to status panel modulate
	if status_panel:
		status_panel.modulate = Color(1.0, 1.0, 1.0, _sprint_flash)
	
	# --- Dodge invulnerability flash ---
	if is_dodging and _dodge_invuln > 0.0:
		_dodge_invuln = maxf(_dodge_invuln - delta * 2.0, 0.0)
		# Pulse the hurt overlay based on dodge invuln
		if _hurt_overlay:
			_hurt_overlay.modulate = Color(1.0, 1.0, 1.0, _dodge_invuln * 0.5)
	#else:
		#	_hurt_overlay.modulate = Color(1.0, 1.0, 1.0, 0.0)
	
	# --- Combo chain flash animation ---
	if _combo_flash > 0.0:
		_combo_flash = maxf(_combo_flash - delta * 3.0, 0.0)
		chain_panel.modulate = Color(1.0, 1.0, 1.0, _combo_flash)
		chain_label.modulate = Color(1.0, 0.95, 0.3, _combo_flash * 1.2)
		chain_bar.modulate = Color(0.9, 0.6, 0.24, _combo_flash)
	else:
		chain_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
		chain_label.modulate = Color(1.0, 0.8, 0.4, 1.0)
		chain_bar.modulate = Color(0.9, 0.6, 0.24, 1.0)
	
	# --- Hurt pulse on taking damage ---
	if _hurt_pulse > 0.0:
		_hurt_pulse = maxf(_hurt_pulse - delta * 3.0, 0.0)
		_hurt_overlay.modulate = Color(1.0, 0.0, 0.0, _hurt_pulse * 0.3)
	else:
		_hurt_overlay.modulate = Color(1.0, 1.0, 1.0, 0.0)
	
	_ZoneTweenTick(delta)
	_ComboTweenTick(delta)
	_SprintFlashTick(delta)
	_DodgeInvulnTick(delta)

func _ZoneTweenTick(delta: float) -> void:
	if _zone_tween and _zone_tween.is_valid():
		_zone_tween.progress = minf(_zone_tween.progress + delta / _zone_tween.duration, 1.0)
		if _zone_tween.progress >= 1.0:
			_zone_tween.kill()
			_zone_tween = null
			_zone_label_modulate_default()

func _ComboTweenTick(delta: float) -> void:
	if _combo_tween and _combo_tween.is_valid():
		_combo_tween.progress = minf(_combo_tween.progress + delta / _combo_tween.duration, 1.0)
		if _combo_tween.progress >= 1.0:
			_combo_tween.kill()
			_combo_tween = null
			_ComboReset()

func _SprintFlashTick(delta: float) -> void:
	pass  # Handled in _process above

func _DodgeInvulnTick(delta: float) -> void:
	pass  # Handled in _process above

## --- Health/Stats Updates ---

func _on_health_changed(current: float, maximum: float) -> void:
	if current > 0.0 and death_root:
		death_root.visible = false
	health_bar.max_value = maximum
	health_bar.value = current
	health_label.text = "%d / %d" % [ceili(current), ceili(maximum)]
	# Hurt pulse on damage
	if current < health_bar.max_value:
		_hurt_pulse = 1.0

func _on_level_changed(level: int, xp: float, xp_needed: float) -> void:
	if level_label != null:
		level_label.text = "LV %d" % level
	if xp_label != null:
		if level >= PlayerData.MAX_LEVEL:
			xp_label.text = "MAX LEVEL"
		else:
			xp_label.text = "%d / %d XP" % [int(xp), int(xp_needed)]
	if xp_bar != null:
		xp_bar.value = 1.0 if level >= PlayerData.MAX_LEVEL else clampf(xp / maxf(xp_needed, 1.0), 0.0, 1.0)
	if _last_level > 0 and level > _last_level and level_badge != null:
		level_badge.modulate = Color(2.2, 1.9, 1.05)
		var tw: Tween = create_tween()
		tw.tween_property(level_badge, "modulate", Color.WHITE, 0.9)
		_last_level = level

## --- Quest & Interaction ---

func _on_interaction_available(target: Node) -> void:
	if prompt_label == null or prompt_panel == null:
		return
	var txt: String = ""
	if is_instance_valid(target) and target.has_method("get_prompt"):
		var prompt_value: Variant = target.call("get_prompt")
		if prompt_value != null:
			txt = str(prompt_value).strip_edges()
	if txt.is_empty():
		txt = _fallback_interaction_prompt(target)
	if txt.is_empty():
		txt = "Interact"
	prompt_label.text = "[%s]  %s" % [UIKit.binding_text("interact"), txt]
	prompt_label.visible = true
	_interaction_in_range = true
	_refresh_prompt_visibility()

func _on_interaction_cleared() -> void:
	_interaction_in_range = false
	if prompt_panel != null:
		prompt_panel.visible = false

func _refresh_prompt_visibility() -> void:
	if prompt_panel == null or prompt_label == null:
		return
	var has_text: bool = not prompt_label.text.strip_edges().is_empty()
	prompt_panel.visible = _interaction_in_range and has_text and UIStack.depth() == 0 and not GameManager.input_locked

func _fallback_interaction_prompt(target: Node) -> String:
	if not is_instance_valid(target):
		return "Interact"
	if target is CraftingStation:
		var station: CraftingStation = target as CraftingStation
		match station.station_type:
			"forge": return "Use the Forge"
			"alchemy": return "Use the Alchemy Table"
			"campfire": return "Cook at the Campfire"
			_: return "Use %s Station" % station.station_type.replace("_", " ").capitalize()
	if target is NPC:
		var npc: NPC = target as NPC
		return "Talk to %s" % (npc.npc_name if not npc.npc_name.strip_edges().is_empty() else "Villager")
	var readable_name: String = target.name.strip_edges().replace("_", " ")
	if not readable_name.is_empty():
		return "Interact with %s" % readable_name
	return "Interact"

func _update_tracker() -> void:
	if tracker_box == null:
		return
	UIKit.clear(tracker_box)
	var ids: Array = PlayerData.active_quest_ids()
	var shown: int = 0
	for id in ids:
		if shown >= 2:
			break
		if not QuestDB.QUESTS.has(id):
			continue
		shown += 1
		var q: Dictionary = QuestDB.QUESTS[id]
		var ready: bool = PlayerData.is_ready(id)
		var p: PanelContainer = UIKit.panel(Color(0.06, 0.07, 0.1, 0.68), UIKit.GOOD if ready else Color(0.75, 0.6, 0.3, 0.7), 8, 1)
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 1)
		p.add_child(vb)
		var quest_title: Label = _label(q["title"], 13, UIKit.GOOD if ready else UIKit.GOLD, true)
		_fit_label(quest_title, true)
		vb.add_child(quest_title)
		if ready:
			var turn_in_label: Label = _label("Return to %s" % q["turn_in"], 11, UIKit.GOOD, true)
			_fit_label(turn_in_label, true)
			vb.add_child(turn_in_label)
		else:
			var objs: Array = q["objectives"]
			for i in range(mini(objs.size(), 2)):
				var prog: int = PlayerData.objective_progress(id, i)
				var need: int = int(objs[i]["count"])
				var objective_label: Label = _label("%s  %d/%d" % [objs[i]["text"], prog, need], 11, UIKit.GOOD if prog >= need else UIKit.TEXT, true)
				_fit_label(objective_label, true)
				vb.add_child(objective_label)
		tracker_box.add_child(p)

## --- Activity Feed ---

func _log_line(text: String, kind: String) -> void:
	if log_box == null:
		return
	var color: Color = UIKit.DIM
	match kind:
		"loot": color = Color(1.0, 0.85, 0.45)
		"skill": color = Color(0.55, 0.8, 1.0)
		"quest": color = Color(1.0, 0.93, 0.5)
		"xp": color = Color(0.75, 0.90, 1.0)
		"levelup": color = Color(1.0, 0.86, 0.38)
		"combat": color = Color(1.0, 0.5, 0.45)
		_: color = Color(0.85, 0.85, 0.9)
	var l: Label = _label(text, 12, color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_fit_label(l, true)
	l.custom_minimum_size.x = 200.0
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	log_box.add_child(l)
	var tw: Tween = create_tween()
	tw.tween_interval(6.0)
	tw.tween_property(l, "modulate:a", 0.0, 1.0)
	tw.tween_callback(l.queue_free)
	while log_box.get_child_count() > 4:
		var old: Node = log_box.get_child(0)
		log_box.remove_child(old)
		old.queue_free()

func _on_zone_entered(zone_name: String, first: bool) -> void:
	zone_label.text = zone_name
	if zone_sub_label != null:
		zone_sub_label.text = ""
		if player and is_instance_valid(player):
			var p: Vector3 = player.global_position
			var danger: Dictionary = WorldGeography.difficulty_at(p.x, p.z)
			var levels: Array = danger.get("levels", [1, 6])
			var low: int = int(levels[0])
			var hint: String = "%s danger  ·  Lv %d-%d" % [str(danger.get("name", "Calm")), low, int(levels[1])]
			if low >= PlayerData.level + 5:
				hint += "  ·  ABOVE YOUR LEVEL"
			zone_sub_label.text = hint
			zone_sub_label.add_theme_color_override("font_color", danger.get("color", UIKit.GOLD))
	if _zone_tween and _zone_tween.is_valid():
		_zone_tween.kill()
	_zone_tween = null
	_zone_label_modulate_default()
	_zone_tween = create_tween()
	_zone_tween.tween_property(zone_label, "modulate:a", 1.0, 0.6)
	if zone_sub_label != null:
		_zone_tween.parallel().tween_property(zone_sub_label, "modulate:a", 1.0, 0.6)
	_zone_tween.tween_interval(2.6 if first else 1.6)
	_zone_tween.tween_property(zone_label, "modulate:a", 0.0, 1.0)
	if zone_sub_label != null:
		_zone_tween.parallel().tween_property(zone_sub_label, "modulate:a", 0.0, 1.0)
	_zone_tween.tween_interval(2.6 if first else 1.6)

func _zone_label_modulate_default() -> void:
	if zone_label:
		zone_label.modulate = Color(1.0, 1.0, 1.0, 1.0)
	if zone_sub_label:
		zone_sub_label.modulate = Color(1.0, 1.0, 1.0, 1.0)

func _on_entity_damaged(target: Node3D, damage: float, source: Node3D) -> void:
	# Visual feedback on taking damage
	_hurt_pulse = 1.0
	_hurt_overlay.modulate = Color(1.0, 0.0, 0.0, 0.3)
	# Flash sprint bar briefly on combat
	if sprint_bar:
		sprint_bar.modulate = Color(1.0, 0.3, 0.3, 0.5)
		var tw = create_tween()
		tw.tween_property(sprint_bar.modulate, Color(1.0, 0.16, 0.18, 1.0), 0.4)

func _on_player_died() -> void:
	death_root.visible = true
	health_bar.value = 0.0
	health_label.text = "0 / %d" % health_bar.max_value
	crosshair.visible = false
	chain_panel.visible = false

func _on_sprint_changed(is_sprinting: bool) -> void:
	pass  # Connected via input event in player.gd

func _on_dodge_started() -> void:
	_dodge_invuln = 1.0
	# Start dodge invuln flash timer
	var tw = create_tween()
	tw.tween_property(_dodge_invuln, 0.0, DODGE_COOLDOWN)

func _on_combo_updated(count: int, max_count: int) -> void:
	chain_panel.visible = count > 1
	chain_label.text = "CHAIN ×%d" % count
	chain_bar.max_value = max_count
	chain_bar.value = count
	if count >= 3:
		# Enter Flow state - visualize with combo flash
		_combo_flash = 1.0
		var tw = create_tween()
		tw.tween_property(_combo_flash, 0.0, 3.0)
	elif count == 2:
		_combo_flash = 0.6
		var tw = create_tween()
		tw.tween_property(_combo_flash, 0.0, 2.0)
	else:
		_combo_flash = 0.0

# --- PvP Flag Handler ---

func _on_pvp_toggled(enabled: bool) -> void:
	pvp_flag = enabled
	if pvp_toggle_btn:
		pvp_toggle_btn.text = pvp_flag ? "PvP: ON" : "PvP: OFF"
		# Visual feedback - green when on, red when off
		if pvp_flag:
			pvp_toggle_btn.modulate = Color(0.2, 0.9, 0.2, 1.0)
		else:
			pvp_toggle_btn.modulate = Color(0.6, 0.6, 0.6, 1.0)
	# When PvP is on, update zone banner color
	if zone_label:
		zone_label.modulate = pvp_flag Color(1.0, 0.4, 0.4) : Color(1.0, 0.93, 0.75)

# --- Animation Helpers ---

func _ComboReset() -> void:
	chain_label.text = "CHAIN ×2"
	chain_bar.value = 2
	chain_panel.visible = false
	_combo_flash = 0.0
	chain_panel.modulate = Color(1.0, 1.0, 1.0, 1.0)
	chain_label.modulate = Color(1.0, 0.8, 0.4, 1.0)
	chain_bar.modulate = Color(0.9, 0.6, 0.24, 1.0)