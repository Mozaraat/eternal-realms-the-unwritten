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
	# Autowrap + clipping collapses the label's minimum height to 1 px in a
	# container. Wrapped labels therefore keep their natural height and only
	# single-line labels are allowed to ellipsize.
	if wrap:
		label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
		label.clip_text = false
	else:
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.clip_text = true

func _hint_text() -> String:
	return "WASD Move  •  %s Attack (hold = heavy)  •  %s Kick  •  %s Guard  •  %s Dodge  •  %s Interact  •  %s Skills  •  %s Map" % [
		UIKit.binding_text("attack"), UIKit.binding_text("kick"), UIKit.binding_text("guard"),
		UIKit.binding_text("dodge"), UIKit.binding_text("interact"),
		UIKit.binding_text("menu_skills"), UIKit.binding_text("menu_map")
	]

## Rebuilds the control strip after the pause menu rebinds a key.
func refresh_hints() -> void:
	if hint_label != null and is_instance_valid(hint_label):
		hint_label.text = _hint_text()
		_fit_label(hint_label)

func _apply_responsive_layout() -> void:
	if _hud_root == null:
		return
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	var compact: bool = viewport_size.x < 1100.0
	var left_width: float = clampf(viewport_size.x * 0.25, 248.0, 310.0)
	var right_width: float = clampf(viewport_size.x * 0.245, 220.0, 300.0)
	var map_size: float = clampf(viewport_size.x * 0.115, 112.0, 146.0)
	if status_panel:
		status_panel.position = Vector2(16.0, 16.0)
		status_panel.custom_minimum_size.x = left_width
		status_panel.size.x = left_width
		var bar_width: float = maxf(180.0, left_width - 48.0)
		if health_bar:
			health_bar.custom_minimum_size.x = bar_width
		if guard_bar:
			guard_bar.custom_minimum_size.x = bar_width
		if spirit_bar:
			spirit_bar.custom_minimum_size.x = bar_width
		if xp_bar:
			xp_bar.custom_minimum_size.x = bar_width
	if minimap:
		minimap.offset_left = -map_size - 16.0
		minimap.offset_right = -16.0
		minimap.offset_top = 16.0
		minimap.offset_bottom = 16.0 + map_size
		minimap.custom_minimum_size = Vector2(map_size, map_size)
	if quest_guidance_label:
		quest_guidance_label.offset_left = -map_size - 14.0
		quest_guidance_label.offset_right = -18.0
		quest_guidance_label.offset_top = map_size + 19.0
		quest_guidance_label.offset_bottom = map_size + 63.0
		quest_guidance_label.custom_minimum_size.x = map_size - 4.0
	if tracker_box:
		tracker_box.offset_left = -right_width
		tracker_box.offset_right = -16.0
		tracker_box.offset_top = map_size + 66.0
		tracker_box.offset_bottom = 0.0
		tracker_box.custom_minimum_size.x = right_width
	if log_box:
		var log_width: float = clampf(viewport_size.x * 0.24, 210.0, 300.0)
		log_box.offset_left = -log_width
		log_box.offset_right = -16.0
		log_box.offset_top = -124.0 if compact else -142.0
		log_box.offset_bottom = -14.0
	if hint_label:
		hint_label.position = Vector2(16.0, -34.0)
		hint_label.size = Vector2(maxf(180.0, viewport_size.x - (right_width + 52.0 if compact else 390.0)), 22.0)
	if prompt_panel and prompt_label:
		var prompt_width: float = maxf(180.0, minf(540.0, viewport_size.x - 80.0))
		prompt_label.custom_minimum_size.x = prompt_width
		prompt_panel.custom_minimum_size.x = prompt_width + 32.0
	if gather_panel and gather_bar:
		gather_bar.custom_minimum_size.x = maxf(180.0, minf(300.0, viewport_size.x - 80.0))
	if boss_panel and boss_bar:
		var desired_boss_width: float = 560.0 if _boss_ui_raid_mode else 400.0
		var boss_width: float = minf(desired_boss_width, viewport_size.x - 32.0)
		boss_panel.custom_minimum_size.x = boss_width
		boss_bar.custom_minimum_size.x = maxf(180.0, boss_width - 30.0)
	if zone_label:
		var zone_half_width: float = minf(500.0, (viewport_size.x - 32.0) * 0.5)
		zone_label.offset_left = -zone_half_width
		zone_label.offset_right = zone_half_width
	if zone_sub_label:
		var zone_sub_half: float = minf(500.0, (viewport_size.x - 32.0) * 0.5)
		zone_sub_label.offset_left = -zone_sub_half
		zone_sub_label.offset_right = zone_sub_half
		zone_sub_label.offset_top = 204.0
		zone_sub_label.offset_bottom = 228.0
	if toast_box:
		var toast_half_width: float = minf(270.0, (viewport_size.x - 32.0) * 0.5)
		toast_box.offset_left = -toast_half_width
		toast_box.offset_right = toast_half_width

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
	# PanelContainer sizes from the label's minimum width; ellipsis trimming
	# makes Godot treat it as zero and collapse the badge.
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
	# Spiritual energy stays hidden until cultivation is genuinely discovered;
	# before that the player has no concept of it and the bar would be noise.
	spirit_bar.visible = CultivationDiscovery.is_cultivation_unlocked()
	xp_bar = UIKit.bar(Color(0.92, 0.75, 0.32), 6)
	xp_bar.custom_minimum_size = Vector2(230, 6)
	xp_bar.max_value = 1.0
	xp_bar.value = 0.0
	vb.add_child(xp_bar)
	# Only what is currently happening. Everything else lives on the character
	# sheet so the corner stays readable during a fight.
	active_status_label = _label("", 10, Color(0.85, 0.88, 0.95), true)
	_fit_label(active_status_label, true)
	active_status_label.max_lines_visible = 2
	active_status_label.visible = false
	vb.add_child(active_status_label)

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

	# --- Persistent local minimap ---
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
	# The combo system drives flow techniques and ripostes; without a readout
	# players cannot tell when a chain is live or when a counter is armed.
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

func _connect_to_player() -> void:
	player = GameManager.player as Player
	if player and player.has_node("HealthComponent"):
		var hc: HealthComponent = player.get_node("HealthComponent")
		hc.health_changed.connect(_on_health_changed)
		hc.died.connect(_on_player_died)
		_on_health_changed(hc.current_health, hc.max_health)

func _on_health_changed(current: float, maximum: float) -> void:
	if current > 0.0 and death_root:
		death_root.visible = false
	health_bar.max_value = maximum
	health_bar.value = current
	health_label.text = "%d / %d" % [ceili(current), ceili(maximum)]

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

## The prompt belongs to the world, not to a modal. Hide it whenever the UI
## stack owns the screen and restore it only while a target is still in range.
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

# ---------------------------------------------------------------------------
# Quest tracker
# ---------------------------------------------------------------------------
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

# ---------------------------------------------------------------------------
# Activity feed (loot, skills, quests...)
# ---------------------------------------------------------------------------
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
	_zone_tween = create_tween()
	_zone_tween.tween_property(zone_label, "modulate:a", 1.0, 0.6)
	if zone_sub_label != null:
		_zone_tween.parallel().tween_property(zone_sub_label, "modulate:a", 1.0, 0.6)
	_zone_tween.tween_interval(2.6 if first else 1.6)
	_zone_tween.tween_property(zone_label, "modulate:a", 0.0, 1.0)
	if zone_sub_label != null:
		_zone_tween.parallel().tween_property(zone_sub_label, "modulate:a", 0.0, 1.0)

func _show_toast(text: String, kind: String = "info") -> void:
	var p: PanelContainer = UIKit.panel(Color(0.06, 0.07, 0.1, 0.84), Color(0.75, 0.6, 0.3, 0.9), 14, 2)
	var fg: Color = Color.WHITE
	match kind:
		"levelup":
			p.add_theme_stylebox_override("panel", UIKit.style(Color(0.08, 0.07, 0.04, 0.88), Color(1.0, 0.85, 0.3), 14, 2, 16, 8))
			fg = Color(1.0, 0.92, 0.55)
		"xp":
			fg = Color(0.75, 0.9, 1.0)
		"story":
			p.add_theme_stylebox_override("panel", UIKit.style(Color(0.10, 0.08, 0.16, 0.9), Color(0.78, 0.62, 0.95), 14, 2, 16, 8))
			fg = Color(0.90, 0.84, 1.0)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size.x = minf(520.0, get_viewport().get_visible_rect().size.x - 40.0)
	var toast_label: Label = _label(text, 18 if kind == "levelup" or kind == "story" else 15, fg)
	toast_label.custom_minimum_size.x = 240.0
	toast_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	toast_label.clip_text = false
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(toast_label)
	toast_box.add_child(p)
	p.modulate.a = 0.0
	var tw: Tween = create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.6 if kind == "story" else (2.8 if kind == "levelup" else 1.8))
	tw.tween_property(p, "modulate:a", 0.0, 0.5)
	tw.tween_callback(p.queue_free)
	while toast_box.get_child_count() > 2:
		var old: Node = toast_box.get_child(0)
		toast_box.remove_child(old)
		old.queue_free()

func set_weak_spot_ready(active: bool) -> void:
	weak_spot_ready = active

func _on_entity_damaged(target: Node, amount: float, source: Node) -> void:
	if target == player and amount > 0.0:
		_hurt_pulse = minf(1.0, _hurt_pulse + 0.35 + amount / 90.0)
	if source == player and amount > 0.0:
		_hit_marker = 0.24

func _update_hud_chrome(delta: float, active: bool) -> void:
	if active:
		_hud_idle += delta
	else:
		_hud_idle = 0.0
	var modal_open: bool = UIStack.depth() > 0
	var dimmed: bool = _hud_idle > 10.0 or modal_open
	var target_alpha: float = 0.3 if dimmed else 1.0
	# The status cluster sits one step brighter so health and level stay
	# glanceable behind a modal; while merely idle it stays fully readable
	# (the validation HUD check asserts status_panel alpha > 0.9 in that state).
	var status_target: float = 0.55 if modal_open else 1.0
	var blend: float = clampf(delta * 3.5, 0.0, 1.0)
	_hud_chrome_alpha = lerpf(_hud_chrome_alpha, target_alpha, blend)
	_hud_status_alpha = lerpf(_hud_status_alpha, status_target, blend)
	for chrome in [minimap, tracker_box, log_box, quest_guidance_label]:
		if chrome != null and is_instance_valid(chrome):
			chrome.modulate.a = _hud_chrome_alpha
	if status_panel != null and is_instance_valid(status_panel):
		status_panel.modulate.a = _hud_status_alpha
	# The zone banner owns its modulate.a through the entry tween, so dim it
	# through self_modulate to keep that animation intact.
	if zone_label != null and is_instance_valid(zone_label):
		zone_label.self_modulate.a = _hud_status_alpha
	if zone_sub_label != null and is_instance_valid(zone_sub_label):
		zone_sub_label.self_modulate.a = _hud_status_alpha

func _process(delta: float) -> void:
	_hurt_pulse = maxf(0.0, _hurt_pulse - delta * 1.9)
	_hit_marker = maxf(0.0, _hit_marker - delta)
	if _hurt_overlay:
		_hurt_overlay.modulate.a = _hurt_pulse * 0.48
	var modal_open: bool = UIStack.depth() > 0
	var input_active: bool = Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not GameManager.input_locked and not modal_open
	_update_hud_chrome(delta, input_active)
	crosshair.visible = input_active
	_combo_flash = maxf(_combo_flash - delta, 0.0)
	var move_spread: float = 0.0
	var charge_spread: float = 0.0
	if player != null and is_instance_valid(player):
		move_spread = clampf(Vector2(player.velocity.x, player.velocity.z).length() / 6.0, 0.0, 1.0)
		charge_spread = clampf(player._attack_hold_t / 0.8, 0.0, 1.0)
	var crosshair_gap: float = 5.0 + move_spread * 3.0 + charge_spread * 4.0 + _combo_flash * 14.0
	if _crosshair_lines.size() == 4:
		_crosshair_lines[0].position = Vector2(-0.5, -crosshair_gap - 6.0)
		_crosshair_lines[1].position = Vector2(-0.5, crosshair_gap)
		_crosshair_lines[2].position = Vector2(-crosshair_gap - 6.0, -0.5)
		_crosshair_lines[3].position = Vector2(crosshair_gap, -0.5)
		for tick in _crosshair_lines:
			tick.color = Color(1.0, 0.96, 0.86, 0.92 if _hit_marker > 0.0 else 0.58)
	if crosshair_dot:
		var pulse: float = 1.0 + _combo_flash * 6.0 + (0.18 if weak_spot_ready else 0.0)
		crosshair_dot.scale = Vector2(pulse, pulse)
		if weak_spot_ready:
			crosshair_dot.color = Color(1.0, 0.34, 0.2, clampf(0.9 + _combo_flash * 2.0, 0.0, 1.0))
		else:
			crosshair_dot.color = Color(1.0, 0.82, 0.5, clampf(0.55 + _combo_flash * 2.0, 0.0, 1.0))
	var active_boss: Monster = null
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	for candidate in get_tree().get_nodes_in_group("boss"):
		if not candidate is Monster or candidate.state == Monster.State.DEAD or not candidate.is_visible_in_tree():
			continue
		if not is_instance_valid(player) or candidate.global_position.distance_to(player.global_position) > 60.0:
			continue
		if candidate.has_meta("dungeon_floor") and (dungeon == null or not dungeon.inside or dungeon.current_floor != int(candidate.get_meta("dungeon_floor")) or not dungeon.has_discovery(dungeon.current_floor, "boss_chamber")):
			continue
		active_boss = candidate
		break
	boss_panel.visible = active_boss != null
	if toast_box:
		toast_box.position.y = 92.0 if boss_panel.visible else 48.0
	if active_boss != null and active_boss.health != null:
		var is_raid_boss: bool = bool(active_boss.get_meta("raid_boss", false))
		if is_raid_boss != _boss_ui_raid_mode:
			_boss_ui_raid_mode = is_raid_boss
			var available_boss_width: float = get_viewport().get_visible_rect().size.x - 32.0
			var raid_width: float = minf(560.0, available_boss_width)
			var normal_width: float = minf(400.0, available_boss_width)
			boss_panel.custom_minimum_size = Vector2(raid_width if is_raid_boss else normal_width, 0)
			boss_bar.custom_minimum_size = Vector2(maxf(180.0, (raid_width if is_raid_boss else normal_width) - 30.0), 14)
		if is_raid_boss:
			var phase_labels: Array[String] = ["I", "II", "III", "IV"]
			var phase_index: int = clampi(active_boss.get_boss_phase(), 0, phase_labels.size() - 1)
			var floor_number: int = int(active_boss.get_meta("raid_floor", 1))
			var guardian_name: String = active_boss.display_name.trim_prefix("Floor %d: " % floor_number)
			boss_name.text = "RAID GUARDIAN  •  FLOOR %02d / 100  •  PHASE %s\n✦  %s  ✦" % [floor_number, phase_labels[phase_index], guardian_name]
		else:
			boss_name.text = "✦  %s  ✦" % active_boss.display_name
		boss_bar.max_value = active_boss.health.max_health
		boss_bar.value = active_boss.health.current_health
		boss_hp_label.text = "%d / %d" % [ceili(active_boss.health.current_health), ceili(active_boss.health.max_health)]
	if player and is_instance_valid(player):
		guard_bar.max_value = player.guard_stamina_max()
		guard_bar.value = player.guard_stamina
		guard_label.text = "%d / %d" % [roundi(player.guard_stamina), roundi(player.guard_stamina_max())]
		spirit_bar.max_value = maxf(player.max_spiritual_energy, 1.0)
		spirit_bar.value = player.spiritual_energy
		spirit_label.text = "%d / %d" % [roundi(player.spiritual_energy), roundi(player.max_spiritual_energy)]
		var cultivation_known: bool = CultivationDiscovery.is_cultivation_unlocked()
		if spirit_bar.visible != cultivation_known:
			spirit_bar.visible = cultivation_known
		var active: PackedStringArray = PackedStringArray()
		if player.guarding:
			active.append("PERFECT WINDOW" if player._guard_time <= 0.24 else "GUARDING")
		if player.is_stealthed:
			active.append("STEALTH")
		if player._attack_hold_t >= 0.3:
			active.append("HEAVY CHARGED")
		if player._cultivating:
			active.append("CULTIVATING")
		if player._weapon_ready_t > 0.0:
			active.append("WEAPON READY")
		if player.maturity_stage_name() != "Adult":
			active.append("%s · AGE %d" % [player.maturity_stage_name().to_upper(), int(player.current_age)])
		active_status_label.text = "  •  ".join(active)
		active_status_label.visible = not active.is_empty()
		_minimap_refresh_timer -= delta
		if minimap and _minimap_refresh_timer <= 0.0:
			_minimap_refresh_timer = 0.16
			_quest_guidance_timer -= delta
			if _quest_guidance_timer <= 0.0:
				_quest_guidance_timer = 0.5
				_update_quest_guidance()
			minimap.world_range = 72.0 if player.skills.is_cultivation_technique_active("spirit_sight") else 48.0
			var local_enemies: Array[Vector2] = []
			var local_npcs: Array[Vector2] = []
			var local_points: Array[Vector2] = []
			for enemy in get_tree().get_nodes_in_group("enemy"):
				if bool(enemy.get_meta("floor_boss", false)) and (dungeon == null or not dungeon.inside or not dungeon.has_discovery(dungeon.current_floor, "boss_chamber")):
					continue
				if enemy is Node3D and is_instance_valid(enemy) and enemy.is_visible_in_tree() and absf(enemy.global_position.y - player.global_position.y) < 8.0:
					var enemy_pos: Vector2 = Vector2(enemy.global_position.x, enemy.global_position.z)
					if enemy_pos.distance_to(Vector2(player.global_position.x, player.global_position.z)) <= minimap.world_range:
						local_enemies.append(enemy_pos)
			for npc in get_tree().get_nodes_in_group("npc"):
				if npc is Node3D and is_instance_valid(npc):
					var npc_pos: Vector2 = Vector2(npc.global_position.x, npc.global_position.z)
					if npc_pos.distance_to(Vector2(player.global_position.x, player.global_position.z)) <= minimap.world_range:
						local_npcs.append(npc_pos)
			for marker_group in ["poi_shrine", "poi_ruin"]:
				for marker in get_tree().get_nodes_in_group(marker_group):
					if marker is Node3D and is_instance_valid(marker):
						var marker_pos: Vector2 = Vector2(marker.global_position.x, marker.global_position.z)
						if marker_pos.distance_to(Vector2(player.global_position.x, player.global_position.z)) <= minimap.world_range:
							local_points.append(marker_pos)
			var local_threats: Array[Vector2] = []
			var threat_director: Node = get_tree().get_first_node_in_group("threat_director")
			if threat_director and threat_director.has_method("territory_snapshot"):
				for territory in threat_director.call("territory_snapshot"):
					var center: Vector2 = territory.get("center", Vector2.ZERO)
					if center.distance_to(Vector2(player.global_position.x, player.global_position.z)) <= minimap.world_range:
						local_threats.append(center)
			var player_forward: Vector3 = -player.global_transform.basis.z
			minimap.update_radar(Vector2(player.global_position.x, player.global_position.z), Vector2(player_forward.x, player_forward.z), local_enemies, local_npcs, local_points, _quest_target_position, _has_quest_target, local_threats)
		var gr: float = player.gather_ratio
		gather_panel.visible = gr >= 0.0
		if gr >= 0.0:
			gather_bar.value = gr
			gather_label.text = "%s  %d%%" % [player.gather_text, clampi(roundi(gr * 100.0), 0, 100)]
		var chain: int = int(player._combat_combo_count)
		var riposte: bool = bool(player._riposte_ready)
		chain_panel.visible = chain >= 2 or riposte
		if chain_panel.visible:
			if chain > _last_combo_seen:
				_combo_flash = 0.22
			_last_combo_seen = chain
			chain_label.visible = chain >= 2
			chain_bar.visible = chain >= 2
			chain_label.text = "CHAIN ×%d" % chain
			chain_label.modulate = Color(1.0, 0.82, 0.42) if chain < 5 else Color(1.0, 0.55, 0.28)
			chain_bar.value = clampf(player._combat_combo_timer / 2.4, 0.0, 1.0) * 100.0
			if riposte:
				chain_hint.text = "RIPOSTE READY — strike now"
				chain_hint.modulate = Color(0.55, 0.9, 1.0)
			elif chain >= 3:
				chain_hint.text = "FLOW TECHNIQUE READY"
				chain_hint.modulate = Color(0.72, 0.88, 1.0)
			else:
				chain_hint.text = "keep the rhythm"
				chain_hint.modulate = Color(0.85, 0.78, 0.6)
		else:
			_last_combo_seen = 0
	# Modal panels own the screen: keep the world prompt hidden under them and
	# restore it only while a target is still in range.
	_refresh_prompt_visibility()
	if _hint_time > 0.0:
		_hint_time -= delta
		hint_label.modulate.a = clampf(_hint_time / 2.0, 0.0, 1.0)
		if _hint_time <= 0.0:
			hint_label.visible = false

func _on_player_died(_source: Node) -> void:
	death_root.visible = true
	prompt_panel.visible = false
	var age: float = player.current_age if player else 5.0
	if str(PlayerData.stats.get("death_cause", "")) == "old_age":
		death_label.text = "Your mortal life has ended at age %.0f.\nCultivation can extend lifespan before it expires.\nThis character cannot be revived.\n\nPress %s to return to the title screen" % [age, UIKit.binding_text("ui_cancel")]
	else:
		death_label.text = "You have fallen...\nAge %.0f — your progress is retained\nDeath cost: 5%% carried gold and 10%% gear durability\n\nPress %s to recover at Elyndor sanctuary" % [age, UIKit.binding_text("respawn")]
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _update_quest_guidance() -> void:
	if not is_instance_valid(player) or quest_guidance_label == null:
		return
	var guide: Dictionary = _quest_guidance_target()
	_has_quest_target = bool(guide.get("has_target", false))
	if _has_quest_target:
		_quest_target_position = guide["position"]
		var offset: Vector2 = _quest_target_position - Vector2(player.global_position.x, player.global_position.z)
		quest_guidance_label.text = "%s\n%d m %s" % [_compact_objective(str(guide.get("objective", "Quest objective"))), int(round(offset.length())), _compass_direction(offset)]
	else:
		_quest_target_position = Vector2.ZERO
		var head: String = _compact_objective(str(guide.get("objective", "No active quest")))
		var offers: int = _available_offer_count()
		if offers > 0:
			quest_guidance_label.text = "%s · %d offer%s\nOpen quest log (%s)" % [head, offers, "" if offers == 1 else "s", UIKit.binding_text("menu_quests")]
		else:
			quest_guidance_label.text = "%s\nOpen quest log (%s)" % [head, UIKit.binding_text("menu_quests")]

## Counts the idle-time offers so the HUD can tell the player work is waiting
## instead of sending them hunting for a marker.
func _available_offer_count() -> int:
	var count: int = 0
	for quest_value in QuestDB.QUESTS.keys():
		var quest_id: String = str(quest_value)
		if PlayerData.quest_state(quest_id) == "none" and PlayerData.can_accept(quest_id):
			count += 1
	return count

func _compact_objective(text: String, limit: int = 44) -> String:
	var cleaned: String = text.strip_edges()
	if cleaned.length() <= limit:
		return cleaned
	return cleaned.substr(0, limit - 3).strip_edges() + "..."

func _quest_guidance_target() -> Dictionary:
	for quest_value in PlayerData.active_quest_ids():
		var quest_id: String = str(quest_value)
		var quest: Dictionary = QuestDB.QUESTS.get(quest_id, {})
		if quest.is_empty():
			continue
		if PlayerData.is_ready(quest_id):
			var return_to: String = str(quest.get("turn_in", ""))
			var return_node: Node3D = _nearest_named_node("npc", "npc_name", return_to)
			return _quest_target_result("Return to %s" % return_to, return_node)
		var objectives: Array = quest.get("objectives", [])
		for index in range(objectives.size()):
			var objective: Dictionary = objectives[index]
			if PlayerData.objective_progress(quest_id, index) >= int(objective.get("count", 1)):
				continue
			var kind: String = str(objective.get("type", ""))
			var target: String = str(objective.get("target", ""))
			var label: String = str(objective.get("text", target))
			var target_position: Vector2 = _quest_objective_position(kind, target)
			var found: bool = target_position != Vector2.INF
			return {
				"objective": label,
				"position": target_position if found else Vector2.ZERO,
				"has_target": found,
			}
	return {"objective": "No active quest", "position": Vector2.ZERO, "has_target": false}

func _quest_objective_position(kind: String, target: String) -> Vector2:
	if kind == "talk":
		var npc: Node3D = _nearest_named_node("npc", "npc_name", target)
		return _world_xz(npc) if npc != null else Vector2.INF
	if kind == "visit":
		for zone in QuestDB.ZONES:
			if str(zone.get("name", "")) == target:
				var zone_position: Vector2 = zone.get("pos", Vector2.INF)
				return zone_position
		return Vector2.INF
	if kind == "dungeon":
		var dungeon: Node = get_tree().get_first_node_in_group("dungeon")
		var entrance: Node3D = dungeon.get_node_or_null("DungeonEntrance") as Node3D if dungeon != null else null
		return _world_xz(entrance) if entrance != null else Vector2.INF
	if kind == "collect":
		var nearest_resource: Node3D = null
		var nearest_distance: float = INF
		for node in get_tree().get_nodes_in_group("interactable"):
			if not node is ResourceNode or not is_instance_valid(node) or not node.can_interact():
				continue
			var node_kind: String = str(node.get("kind"))
			var config: Dictionary = ResourceNode.CONFIGS.get(node_kind, {})
			if str(config.get("item", "")) != target:
				continue
			var distance: float = player.global_position.distance_squared_to(node.global_position)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_resource = node
		return _world_xz(nearest_resource) if nearest_resource != null else Vector2.INF
	if kind == "craft":
		var required_stations: Dictionary = {}
		for recipe_value in RecipeDB.RECIPES.values():
			var recipe: Dictionary = recipe_value
			if str(recipe.get("output", "")) == target:
				required_stations[str(recipe.get("station", ""))] = true
		var nearest_station: Node3D = null
		var nearest_distance: float = INF
		for node in get_tree().get_nodes_in_group("interactable"):
			if not node is CraftingStation or not is_instance_valid(node):
				continue
			if not required_stations.has(str(node.get("station_type"))):
				continue
			var distance: float = player.global_position.distance_squared_to(node.global_position)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_station = node
		return _world_xz(nearest_station) if nearest_station != null else Vector2.INF
	if kind == "kill":
		var nearest_enemy: Node3D = null
		var nearest_distance: float = INF
		for node in get_tree().get_nodes_in_group("enemy"):
			if not node is Node3D or not is_instance_valid(node):
				continue
			if str(node.get("monster_id")) != target:
				continue
			var distance: float = player.global_position.distance_squared_to(node.global_position)
			if distance < nearest_distance:
				nearest_distance = distance
				nearest_enemy = node
		return _world_xz(nearest_enemy) if nearest_enemy != null else Vector2.INF
	return Vector2.INF

func _nearest_named_node(group_name: String, property_name: String, expected_name: String) -> Node3D:
	var nearest: Node3D = null
	var nearest_distance: float = INF
	for node in get_tree().get_nodes_in_group(group_name):
		if not node is Node3D or not is_instance_valid(node):
			continue
		if str(node.get(property_name)) != expected_name:
			continue
		var distance: float = player.global_position.distance_squared_to(node.global_position)
		if distance < nearest_distance:
			nearest_distance = distance
			nearest = node
	return nearest

func _quest_target_result(label: String, target_node: Node3D) -> Dictionary:
	return {
		"objective": label,
		"position": _world_xz(target_node) if target_node != null else Vector2.ZERO,
		"has_target": target_node != null,
	}

static func _world_xz(target_node: Node3D) -> Vector2:
	return Vector2(target_node.global_position.x, target_node.global_position.z)

static func _compass_direction(offset: Vector2) -> String:
	if offset.length_squared() < 1.0:
		return "HERE"
	var directions: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var angle: float = atan2(offset.x, -offset.y)
	var index: int = posmod(roundi(angle / TAU * directions.size()), directions.size())
	return directions[index]

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion or (event is InputEventKey and event.pressed and not event.echo) or (event is InputEventMouseButton and event.pressed) or (event is InputEventJoypadButton and event.pressed):
		_hud_idle = 0.0
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F7:
			_hint_time = 0.0
			hint_label.visible = not hint_label.visible
			hint_label.modulate.a = 1.0
		elif event.keycode == KEY_R and death_root.visible and player:
			player.respawn_at_sanctuary()
		elif event.keycode == KEY_ESCAPE and death_root.visible and str(PlayerData.stats.get("death_cause", "")) == "old_age":
			GameServices.quit_to_title()
