class_name SettlementCharterPanel
extends CanvasLayer

const PRIORITIES: Array[String] = ["balanced", "food", "industry", "trade"]
const PROJECT_IDS: Array[String] = ["granary", "watch_post", "workshop", "flood_barrier"]
const WIDE_LAYOUT_WIDTH: float = 960.0

var _root: Control
var _window: PanelContainer
var _scroll: ScrollContainer
var _content: VBoxContainer
var _role_badge: Label
var _gold_label: Label
var _settlement_id := ""
var _settlement: Dictionary = {}
var _report: Dictionary = {}
var _role := "visitor"
var _can_manage := false
var _wide_layout := true
var _draft_name := ""
var _draft_member := ""
var _treasury_amount := 100
var _contribution_amount := 100
var _pending_tax_percent := 10.0

func _ready() -> void:
	layer = 70
	visible = false
	_wide_layout = get_viewport().get_visible_rect().size.x >= WIDE_LAYOUT_WIDTH
	_build_frame()
	PlayerData.gold_changed.connect(_on_gold_changed)
	get_viewport().size_changed.connect(_on_viewport_resized)

func _exit_tree() -> void:
	if UIStack.is_open("settlement_charter"):
		UIStack.pop("settlement_charter")

func open(settlement_id: String) -> void:
	var clean_id := settlement_id.strip_edges()
	if clean_id.is_empty():
		EventBus.toast.emit("No settlement charter was selected.", "warning")
		return
	if UIStack.is_open("settlement_charter") and _settlement_id == clean_id:
		refresh()
		return
	# The charter is a modal like any other; claim the UI stack so the world
	# prompt and the idle HUD treat it as one.
	if not UIStack.push("settlement_charter", close):
		EventBus.toast.emit("Close the open panel before reading the charter.", "warning")
		return
	_settlement_id = clean_id
	_draft_name = ""
	_draft_member = ""
	_treasury_amount = 100
	_contribution_amount = 100
	layer = 70
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	visible = true
	refresh()

func close() -> void:
	if not visible and not UIStack.is_open("settlement_charter"):
		return
	visible = false
	UIStack.pop("settlement_charter")
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if PlayerBuildingSystem.build_mode else Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key_event := event as InputEventKey
	var key := key_event.physical_keycode if key_event.physical_keycode != KEY_NONE else key_event.keycode
	if key == KEY_ESCAPE or key == KEY_F8:
		close()
		get_viewport().set_input_as_handled()

func refresh() -> void:
	var settlement_value: Variant = _business_call("get_settlement", [_settlement_id])
	_settlement = settlement_value if settlement_value is Dictionary else {}
	var report_value: Variant = _business_call("get_settlement_report", [_settlement_id])
	_report = report_value if report_value is Dictionary else {}
	var role_value: Variant = _business_call("civic_role", [_settlement])
	_role = str(role_value) if role_value is String else "visitor"
	var manage_value: Variant = _business_call("can_manage_settlement", [_settlement])
	_can_manage = bool(manage_value) if manage_value is bool else false
	_pending_tax_percent = snappedf(float(_report.get("tax_rate", 0.10)) * 100.0, 1.0)
	_update_header()
	_render()

func _business_call(method: String, args: Array = []) -> Variant:
	if PlayerBusinessSystem == null or not PlayerBusinessSystem.has_method(method):
		return null
	return PlayerBusinessSystem.callv(method, args)

func _public_projects() -> Dictionary:
	if PlayerBusinessSystem == null:
		return {}
	var value: Variant = PlayerBusinessSystem.get("PUBLIC_PROJECTS")
	return value if value is Dictionary else {}

func _build_frame() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.008, 0.012, 0.022, 0.88)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(margin)
	_window = UIKit.panel(Color(0.028, 0.038, 0.058, 0.985), Color(0.62, 0.49, 0.27), 14, 2)
	_window.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_window.size_flags_vertical = Control.SIZE_EXPAND_FILL
	margin.add_child(_window)
	var column := _vbox(9)
	_window.add_child(column)
	var title_row := _hbox(12)
	column.add_child(title_row)
	var titles := _vbox(1)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(titles)
	titles.add_child(_wrapped("SETTLEMENT CHARTER", 25, UIKit.GOLD_BRIGHT))
	titles.add_child(_wrapped("Territory, treasury and civic authority", 12, UIKit.DIM))
	var close_button := UIKit.button("X", 18)
	close_button.tooltip_text = "Close charter (Esc / F8)"
	close_button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	close_button.pressed.connect(close)
	title_row.add_child(close_button)
	var status_row := _hbox(12)
	column.add_child(status_row)
	_role_badge = UIKit.label("VISITOR", 13, UIKit.DIM)
	_role_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_role_badge.custom_minimum_size = Vector2(94, 28)
	_role_badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_role_badge.add_theme_stylebox_override("normal", UIKit.style(Color(0.055, 0.07, 0.10), Color(0.25, 0.28, 0.33), 6, 1, 8, 4))
	status_row.add_child(_role_badge)
	_gold_label = UIKit.label("Personal gold  ·  0", 15, UIKit.GOLD)
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_row.add_child(_gold_label)
	column.add_child(_separator())
	_scroll = ScrollContainer.new()
	_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	column.add_child(_scroll)
	_content = _vbox(13)
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_content)
	column.add_child(_separator())
	var footer := _wrapped("Esc / F8  ·  Close charter     Mouse wheel  ·  Scroll", 12, UIKit.DIM)
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(footer)

func _update_header() -> void:
	_role_badge.text = _role.to_upper()
	_role_badge.add_theme_color_override("font_color", _role_color(_role))
	var role_style := _role_badge.get_theme_stylebox("normal") as StyleBoxFlat
	if role_style != null:
		role_style.border_color = _role_color(_role).darkened(0.25)
	_gold_label.text = "Personal gold  ·  %d" % int(PlayerData.gold)

func _render() -> void:
	if _content == null:
		return
	var old_scroll := _scroll.scroll_vertical
	UIKit.clear(_content)
	_update_header()
	if _settlement.is_empty() and _report.is_empty():
		var missing := _section(_content, "CHARTER UNAVAILABLE", "The selected settlement no longer exists or its record could not be read.")
		missing.add_child(_wrapped("Close this panel and found or select another settlement.", 15, UIKit.BAD))
		return
	var shortages: Array = _report.get("shortages", [])
	if not shortages is Array:
		shortages = []
	if _wide_layout:
		var columns := _hbox(13)
		columns.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_content.add_child(columns)
		var overview := _vbox(13)
		var operations := _vbox(13)
		overview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		overview.size_flags_vertical = Control.SIZE_EXPAND_FILL
		operations.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		operations.size_flags_vertical = Control.SIZE_EXPAND_FILL
		columns.add_child(overview)
		columns.add_child(operations)
		_build_overview(overview, shortages)
		_build_operations(operations)
	else:
		_build_overview(_content, shortages)
		_build_operations(_content)
	_scroll.scroll_vertical = old_scroll

func _build_overview(parent: Container, shortages: Array) -> void:
	var section := _section(parent, "CHARTER & TERRITORY")
	var name := str(_report.get("name", _settlement.get("name", "Settlement")))
	section.add_child(_wrapped(name, 23, UIKit.GOLD_BRIGHT))
	var level := int(_report.get("level", _settlement.get("level", 1)))
	var region := str(_report.get("region_id", _settlement.get("region_id", "")))
	var region_name := "Uncharted region" if region.is_empty() else _humanize(region)
	var radius := int(_settlement.get("radius", 55.0))
	section.add_child(_wrapped("Level %d  ·  Territory: %s  ·  %dm charter radius" % [level, region_name, radius], 14, UIKit.DIM))
	var supply := clampf(float(_report.get("settlement_supply", 100.0)), 0.0, 100.0)
	var security := clampf(float(_report.get("security", 100.0)), 0.0, 100.0)
	var status := "Secure"
	var status_color := UIKit.GOOD
	if not shortages.is_empty() or supply < 45.0 or security < 40.0:
		status = "At risk"
		status_color = UIKit.BAD
	elif supply < 70.0 or security < 65.0:
		status = "Strained"
		status_color = UIKit.GOLD
	var status_label := _wrapped("Settlement status  ·  %s" % status, 15, status_color)
	section.add_child(status_label)
	var metrics: Array = [
		["LEVEL", str(level), UIKit.TEXT],
		["POPULATION", str(int(_report.get("population", 1))), UIKit.TEXT],
		["STRUCTURES", str(int(_report.get("structures", 1))), UIKit.TEXT],
		["SUPPLY", "%d%%" % roundi(supply), UIKit.TEAL],
		["SECURITY", "%d%%" % roundi(security), UIKit.TEAL],
		["TAXES COLLECTED", "%d gold" % int(_report.get("taxes_collected", 0)), UIKit.GOLD],
	]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.add_child(grid)
	for metric in metrics:
		var key: String = metric[0]
		var value: String = metric[1]
		var color: Color = metric[2]
		var tile := PanelContainer.new()
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.add_theme_stylebox_override("panel", UIKit.style(Color(0.038, 0.052, 0.075), Color(0.16, 0.19, 0.24), 7, 1, 11, 8))
		var tile_column := _vbox(1)
		tile.add_child(tile_column)
		tile_column.add_child(_wrapped(key, 11, UIKit.DIM))
		tile_column.add_child(_wrapped(value, 18, color))
		grid.add_child(tile)
	var shortage_names := PackedStringArray()
	for shortage in shortages:
		shortage_names.append(str(shortage))
	var shortage_text := "No recorded shortages" if shortage_names.is_empty() else "Shortages: " + ", ".join(shortage_names)
	section.add_child(_wrapped(shortage_text, 14, UIKit.GOOD if shortage_names.is_empty() else UIKit.BAD))
	var steward := _can_manage and _role == "steward"
	section.add_child(_wrapped(_access_note(), 13, UIKit.DIM))
	section.add_child(_separator())
	section.add_child(_wrapped("CHARTER NAME  ·  STEWARD ONLY", 12, UIKit.GOLD))
	var rename_row := _hbox(8)
	section.add_child(rename_row)
	var name_input := LineEdit.new()
	name_input.text = _draft_name
	name_input.placeholder_text = "New charter name (3–32 characters)"
	name_input.max_length = 32
	name_input.editable = steward
	name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_input.custom_minimum_size = Vector2(0, 36)
	_style_input(name_input)
	name_input.text_changed.connect(_on_name_changed)
	name_input.text_submitted.connect(func(_text: String) -> void: _rename_current())
	rename_row.add_child(name_input)
	var rename_button := UIKit.button("Rename", 14)
	rename_button.disabled = not steward
	rename_button.tooltip_text = "Only the steward may rename the settlement."
	rename_button.pressed.connect(_rename_current)
	rename_row.add_child(rename_button)

func _build_operations(parent: Container) -> void:
	var left := _vbox(13)
	var right := _vbox(13)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if _wide_layout:
		left.size_flags_vertical = Control.SIZE_EXPAND_FILL
		right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(left)
	parent.add_child(right)
	_build_treasury(left)
	_build_policy(left)
	_build_public_works(right)
	_build_civic(right)

func _build_treasury(parent: Container) -> void:
	var section := _section(parent, "TREASURY", "Settlement funds public works. Deposits and contributions spend your personal gold.")
	section.add_child(_wrapped("%d gold" % int(_report.get("treasury", 0)), 27, UIKit.GOLD_BRIGHT))
	section.add_child(_wrapped("Lifetime taxes collected: %d gold" % int(_report.get("taxes_collected", 0)), 13, UIKit.DIM))
	var amount_row := _hbox(10)
	section.add_child(amount_row)
	var amount_label := _wrapped("Funding amount", 14, UIKit.TEXT)
	amount_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	amount_row.add_child(amount_label)
	var amount := _gold_spinbox(_treasury_amount, _can_manage)
	amount.value_changed.connect(func(value: float) -> void: _treasury_amount = maxi(1, roundi(value)))
	amount_row.add_child(amount)
	var actions := _hbox(8)
	section.add_child(actions)
	var deposit := UIKit.button("Deposit", 14, UIKit.TEAL)
	deposit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deposit.disabled = not _can_manage
	deposit.pressed.connect(_deposit)
	actions.add_child(deposit)
	var steward := _can_manage and _role == "steward"
	var withdraw := UIKit.button("Withdraw", 14)
	withdraw.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	withdraw.disabled = not steward
	withdraw.tooltip_text = "Only the steward may withdraw treasury gold."
	withdraw.pressed.connect(_withdraw)
	actions.add_child(withdraw)

func _build_policy(parent: Container) -> void:
	var section := _section(parent, "CHARTER POLICY", "Officers and stewards may set tax and production policy.")
	var tax_row := _hbox(10)
	section.add_child(tax_row)
	var tax_label := _wrapped("Tax rate", 14, UIKit.TEXT)
	tax_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tax_row.add_child(tax_label)
	var tax_value := _wrapped("%d%%" % roundi(_pending_tax_percent), 14, UIKit.GOLD)
	tax_value.custom_minimum_size = Vector2(48, 0)
	tax_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	tax_value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tax_row.add_child(tax_value)
	var tax_slider := HSlider.new()
	tax_slider.min_value = 0.0
	tax_slider.max_value = 25.0
	tax_slider.step = 1.0
	tax_slider.value = _pending_tax_percent
	tax_slider.editable = _can_manage
	tax_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tax_slider.custom_minimum_size = Vector2(0, 24)
	tax_slider.add_theme_stylebox_override("slider", UIKit.style(Color(0.10, 0.12, 0.16), Color(0.24, 0.26, 0.30), 4, 1, 0, 0))
	tax_slider.add_theme_stylebox_override("grabber_area", UIKit.style(UIKit.GOLD, UIKit.GOLD_BRIGHT, 4, 1, 0, 0))
	tax_slider.add_theme_stylebox_override("grabber_area_highlight", UIKit.style(UIKit.GOLD_BRIGHT, UIKit.GOLD_BRIGHT, 4, 1, 0, 0))
	tax_slider.value_changed.connect(func(value: float) -> void:
		_pending_tax_percent = value
		tax_value.text = "%d%%" % roundi(value))
	tax_row.add_child(tax_slider)
	var apply_tax := UIKit.button("Apply tax", 13)
	apply_tax.disabled = not _can_manage
	apply_tax.pressed.connect(_apply_tax)
	tax_row.add_child(apply_tax)
	section.add_child(_wrapped("Allowed range: 0%–25%.", 12, UIKit.DIM))
	section.add_child(_separator())
	section.add_child(_wrapped("PRODUCTION PRIORITY", 12, UIKit.GOLD))
	var priority_picker := OptionButton.new()
	priority_picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	priority_picker.custom_minimum_size = Vector2(0, 36)
	priority_picker.disabled = not _can_manage
	_style_option_button(priority_picker)
	for priority in PRIORITIES:
		priority_picker.add_item(_humanize(priority))
		priority_picker.set_item_metadata(priority_picker.item_count - 1, priority)
	var current_priority := str(_report.get("production_priority", "balanced"))
	var selected_index := maxi(0, PRIORITIES.find(current_priority))
	priority_picker.select(selected_index)
	priority_picker.item_selected.connect(_on_priority_selected)
	section.add_child(priority_picker)

func _build_public_works(parent: Container) -> void:
	var section := _section(parent, "PUBLIC WORKS", "Commission civic projects with treasury gold, then contribute personal gold to active works.")
	var projects := _public_projects()
	var project_id := str(_report.get("project", "none"))
	var complete := bool(_report.get("project_complete", false))
	var active := not project_id.is_empty() and project_id != "none" and not complete
	var project_value: Variant = projects.get(project_id, {})
	var project: Dictionary = project_value if project_value is Dictionary else {}
	var project_name := str(project.get("name", _humanize(project_id))) if not project.is_empty() else _humanize(project_id)
	var cost := int(_report.get("project_cost", project.get("cost", 0)))
	var progress := int(_report.get("project_progress", 0))
	if active:
		section.add_child(_wrapped("ACTIVE  ·  %s" % project_name, 16, UIKit.GOLD_BRIGHT))
		var description := str(project.get("description", ""))
		if not description.is_empty():
			section.add_child(_wrapped(description, 13, UIKit.DIM))
		var benefit := str(project.get("benefit", ""))
		if not benefit.is_empty():
			section.add_child(_wrapped("Benefit: %s" % benefit, 13, UIKit.TEAL))
		var fraction := 0.0 if cost <= 0 else clampf(float(progress) / float(cost), 0.0, 1.0)
		var bar := UIKit.bar(UIKit.GOLD, 10)
		bar.value = fraction
		section.add_child(bar)
		section.add_child(_wrapped("Progress: %d / %d gold  ·  %d%%" % [progress, cost, roundi(fraction * 100.0)], 13, UIKit.TEXT))
	elif complete and project_id != "none":
		section.add_child(_wrapped("COMPLETED  ·  %s" % project_name, 15, UIKit.GOOD))
		var benefit := str(project.get("benefit", ""))
		if not benefit.is_empty():
			section.add_child(_wrapped("Benefit: %s" % benefit, 13, UIKit.TEAL))
	else:
		section.add_child(_wrapped("No public project is currently active.", 14, UIKit.DIM))
	var contribution_row := _hbox(8)
	section.add_child(contribution_row)
	var contribution := _gold_spinbox(_contribution_amount, _can_manage)
	contribution.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	contribution.value_changed.connect(func(value: float) -> void: _contribution_amount = maxi(1, roundi(value)))
	contribution_row.add_child(contribution)
	var contribute_button := UIKit.button("Contribute", 13, UIKit.TEAL)
	contribute_button.disabled = not (_can_manage and active)
	contribute_button.tooltip_text = "Contribute personal gold to the active project."
	contribute_button.pressed.connect(_contribute)
	contribution_row.add_child(contribute_button)
	section.add_child(_wrapped("Available personal gold: %d" % int(PlayerData.gold), 12, UIKit.DIM))
	section.add_child(_separator())
	section.add_child(_wrapped("AVAILABLE PUBLIC WORKS", 12, UIKit.GOLD))
	var available_treasury := int(_report.get("treasury", 0))
	for id in PROJECT_IDS:
		if not projects.has(id):
			continue
		var definition_value: Variant = projects[id]
		if not definition_value is Dictionary:
			continue
		var definition: Dictionary = definition_value
		var project_cost := int(definition.get("cost", 0))
		var title := str(definition.get("name", _humanize(id)))
		var description := str(definition.get("description", ""))
		var benefit := str(definition.get("benefit", "No listed benefit"))
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.add_theme_stylebox_override("panel", UIKit.style(Color(0.035, 0.047, 0.068), Color(0.19, 0.22, 0.27), 7, 1, 11, 8))
		var card_column := _vbox(4)
		card.add_child(card_column)
		card_column.add_child(_wrapped(title, 15, UIKit.TEXT))
		card_column.add_child(_wrapped(description, 12, UIKit.DIM))
		card_column.add_child(_wrapped("Benefit: %s" % benefit, 12, UIKit.TEAL))
		card_column.add_child(_wrapped("Cost: %d gold  ·  Treasury available: %d" % [project_cost, available_treasury], 12, UIKit.GOLD if available_treasury >= project_cost else UIKit.DIM))
		var begin := UIKit.button("Begin  ·  %d gold\n%s" % [project_cost, benefit], 13)
		begin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		begin.custom_minimum_size = Vector2(0, 50)
		begin.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		begin.disabled = not _can_manage or active
		if not _can_manage:
			begin.tooltip_text = "Requires steward or officer access."
		elif active:
			begin.tooltip_text = "Finish the active public project first."
		else:
			begin.tooltip_text = "Begin with treasury gold, then contribute personal gold for any remainder."
		begin.pressed.connect(_start_project.bind(id))
		card_column.add_child(begin)
		section.add_child(card)

func _build_civic(parent: Container) -> void:
	var section := _section(parent, "CIVIC ROLES & RESIDENTS", "Name a resident, appoint an officer, or remove a civic role.")
	var member_input := LineEdit.new()
	member_input.text = _draft_member
	member_input.placeholder_text = "Resident or officer name"
	member_input.editable = _can_manage
	member_input.custom_minimum_size = Vector2(0, 36)
	_style_input(member_input)
	member_input.text_changed.connect(_on_member_changed)
	section.add_child(member_input)
	var role_actions := GridContainer.new()
	role_actions.columns = 3 if get_viewport().get_visible_rect().size.x >= 760.0 else 1
	role_actions.add_theme_constant_override("h_separation", 7)
	role_actions.add_theme_constant_override("v_separation", 7)
	role_actions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	section.add_child(role_actions)
	var steward := _can_manage and _role == "steward"
	var add_resident := UIKit.button("Add resident", 13, UIKit.TEAL)
	add_resident.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_resident.disabled = not _can_manage
	add_resident.pressed.connect(_set_member_role.bind("resident"))
	role_actions.add_child(add_resident)
	var make_officer := UIKit.button("Make officer", 13)
	make_officer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	make_officer.disabled = not steward
	make_officer.tooltip_text = "Only the steward may appoint officers."
	make_officer.pressed.connect(_set_member_role.bind("officer"))
	role_actions.add_child(make_officer)
	var remove_role := UIKit.button("Remove role", 13)
	remove_role.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	remove_role.disabled = not _can_manage
	remove_role.pressed.connect(_set_member_role.bind("none"))
	role_actions.add_child(remove_role)
	section.add_child(_separator())
	var rows := _civic_rows()
	section.add_child(_wrapped("CHARTER ROSTER  ·  %d NAMED" % rows.size(), 12, UIKit.GOLD))
	if rows.is_empty():
		section.add_child(_wrapped("No residents are recorded in this charter.", 14, UIKit.DIM))
	for index in range(rows.size()):
		var row: Dictionary = rows[index]
		var member_name := str(row.get("name", "Unknown resident"))
		var member_role := str(row.get("role", "resident"))
		var member_row := _hbox(8)
		section.add_child(member_row)
		var member_label := _wrapped(member_name, 14, UIKit.TEXT)
		member_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		member_row.add_child(member_label)
		var role_label := UIKit.label(_humanize(member_role), 12, _role_color(member_role))
		role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		role_label.custom_minimum_size = Vector2(78, 26)
		role_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		role_label.add_theme_stylebox_override("normal", UIKit.style(Color(0.05, 0.065, 0.09), _role_color(member_role).darkened(0.25), 6, 1, 6, 3))
		member_row.add_child(role_label)
		var remove := UIKit.button("Remove role", 12)
		remove.disabled = not _can_manage
		remove.pressed.connect(_remove_member.bind(member_name))
		member_row.add_child(remove)
		if index < rows.size() - 1:
			section.add_child(_separator())

func _civic_rows() -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var owner_id := str(_settlement.get("owner_id", ""))
	var owner_name := str(_settlement.get("owner_name", "Steward"))
	if not owner_id.is_empty():
		rows.append({"name": owner_name, "role": "steward"})
	var officers_value: Variant = _settlement.get("officers", {})
	var officers: Dictionary = officers_value if officers_value is Dictionary else {}
	var residents_value: Variant = _settlement.get("residents", {})
	var residents: Dictionary = residents_value if residents_value is Dictionary else {}
	for member_id_value in officers.keys():
		var member_id := str(member_id_value)
		if member_id == owner_id:
			continue
		rows.append({"name": str(officers[member_id_value]), "role": "officer"})
	for member_id_value in residents.keys():
		var member_id := str(member_id_value)
		if member_id == owner_id or officers.has(member_id_value):
			continue
		rows.append({"name": str(residents[member_id_value]), "role": "resident"})
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("name", "")).to_lower() < str(b.get("name", "")).to_lower())
	return rows

func _on_name_changed(text: String) -> void:
	_draft_name = text

func _on_member_changed(text: String) -> void:
	_draft_member = text

func _on_gold_changed(_gold: int) -> void:
	if visible:
		_render()

func _on_viewport_resized() -> void:
	var next_wide := get_viewport().get_visible_rect().size.x >= WIDE_LAYOUT_WIDTH
	if next_wide != _wide_layout:
		_wide_layout = next_wide
		if visible:
			_render()

func _rename_current() -> void:
	if not _require_steward():
		return
	if _run_action("set_settlement_name", [_settlement_id, _draft_name], "Rename failed. Use a 3–32 character name and steward access."):
		_draft_name = ""
		refresh()

func _apply_tax() -> void:
	if not _require_manage():
		return
	var rate := _pending_tax_percent / 100.0
	if _run_action("set_settlement_tax_rate", [_settlement_id, rate], "Tax rate unchanged. Choose a rate from 0% to 25%."):
		refresh()

func _on_priority_selected(index: int) -> void:
	if not _require_manage() or index < 0 or index >= PRIORITIES.size():
		return
	var priority: String = PRIORITIES[index]
	if _run_action("set_production_priority", [_settlement_id, priority], "Production priority could not be changed."):
		refresh()

func _deposit() -> void:
	if not _require_manage():
		return
	if _run_action("deposit_to_treasury", [_settlement_id, _treasury_amount], "Deposit failed. Check your personal gold and civic access."):
		refresh()

func _withdraw() -> void:
	if not _require_steward():
		return
	if _run_action("withdraw_from_treasury", [_settlement_id, _treasury_amount], "Withdrawal failed. Steward access and sufficient treasury are required."):
		refresh()

func _start_project(project_id: String) -> void:
	if not _require_manage():
		return
	if _run_action("start_public_project", [_settlement_id, project_id], "Project could not begin. Check treasury, access and active public works."):
		refresh()

func _contribute() -> void:
	if not _require_manage():
		return
	if _run_action("contribute_to_project", [_settlement_id, _contribution_amount], "Contribution failed. Check your gold and active public works."):
		refresh()

func _set_member_role(role: String) -> void:
	if not _require_manage():
		return
	if role == "officer" and not _require_steward():
		return
	if _run_action("set_civic_role", [_settlement_id, _draft_member, role], "Civic role could not be changed. Check the name and your authority."):
		_draft_member = ""
		refresh()

func _remove_member(member_name: String) -> void:
	if not _require_manage():
		return
	if _run_action("set_civic_role", [_settlement_id, member_name, "none"], "Civic role could not be removed. Check your authority."):
		refresh()

func _run_action(method: String, args: Array, failure: String) -> bool:
	var result: Variant = _business_call(method, args)
	if result is bool and bool(result):
		return true
	EventBus.toast.emit(failure, "warning")
	_render()
	return false

func _require_manage() -> bool:
	if _can_manage:
		return true
	EventBus.toast.emit("This charter is read-only without civic management access.", "warning")
	return false

func _require_steward() -> bool:
	if _can_manage and _role == "steward":
		return true
	EventBus.toast.emit("Only the settlement steward may use this power.", "warning")
	return false

func _access_note() -> String:
	match _role:
		"steward":
			return "Steward access: full charter authority, officer appointments and treasury withdrawals."
		"officer":
			return "Officer access: policy, deposits, public works and resident appointments. Steward powers are restricted."
		"resident":
			return "Resident access: the charter is read-only for residents."
		_:
			return "Visitor access: the charter is read-only."

func _role_color(role: String) -> Color:
	match role:
		"steward":
			return UIKit.GOLD_BRIGHT
		"officer":
			return UIKit.VIOLET
		"resident":
			return UIKit.TEAL
		_:
			return UIKit.DIM

func _humanize(value: String) -> String:
	if value.is_empty():
		return "Unknown"
	return value.replace("_", " ").capitalize()

func _vbox(separation: int = 0) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box

func _hbox(separation: int = 0) -> HBoxContainer:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", separation)
	return box

func _wrapped(text: String, size: int = 14, color: Color = UIKit.TEXT) -> Label:
	return UIKit.label(text, size, color, false, true)

func _separator() -> HSeparator:
	var separator := HSeparator.new()
	separator.custom_minimum_size = Vector2(0, 1)
	separator.add_theme_stylebox_override("separator", UIKit.style(Color(0.20, 0.22, 0.27), Color(0, 0, 0, 0), 1, 0, 0, 0))
	return separator

func _section(parent: Container, title: String, description: String = "") -> VBoxContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", UIKit.style(UIKit.BG_LIGHT, Color(0.29, 0.25, 0.20), 10, 1, 15, 11))
	parent.add_child(card)
	var column := _vbox(8)
	card.add_child(column)
	column.add_child(_wrapped(title, 16, UIKit.GOLD))
	if not description.is_empty():
		column.add_child(_wrapped(description, 12, UIKit.DIM))
	return column

func _style_input(control: Control) -> void:
	control.add_theme_font_size_override("font_size", 14)
	control.add_theme_color_override("font_color", UIKit.TEXT)
	control.add_theme_color_override("font_placeholder_color", Color(0.43, 0.47, 0.54))
	control.add_theme_color_override("caret_color", UIKit.GOLD_BRIGHT)
	control.add_theme_stylebox_override("normal", UIKit.style(Color(0.028, 0.038, 0.056), Color(0.25, 0.28, 0.34), 6, 1, 10, 7))
	control.add_theme_stylebox_override("focus", UIKit.style(Color(0.038, 0.050, 0.070), UIKit.GOLD, 6, 1, 10, 7))
	control.add_theme_stylebox_override("read_only", UIKit.style(Color(0.028, 0.038, 0.056), Color(0.16, 0.18, 0.22), 6, 1, 10, 7))

func _style_option_button(control: OptionButton) -> void:
	control.add_theme_font_size_override("font_size", 14)
	control.add_theme_color_override("font_color", UIKit.TEXT)
	control.add_theme_color_override("font_hover_color", UIKit.GOLD_BRIGHT)
	control.add_theme_color_override("font_disabled_color", Color(0.43, 0.45, 0.50))
	control.add_theme_stylebox_override("normal", UIKit.style(Color(0.045, 0.058, 0.080), Color(0.29, 0.27, 0.23), 6, 1, 11, 7))
	control.add_theme_stylebox_override("hover", UIKit.style(Color(0.075, 0.088, 0.115), UIKit.GOLD, 6, 1, 11, 7))
	control.add_theme_stylebox_override("pressed", UIKit.style(Color(0.10, 0.090, 0.065), UIKit.GOLD, 6, 1, 11, 7))
	control.add_theme_stylebox_override("focus", UIKit.style(Color(0.075, 0.088, 0.115), UIKit.GOLD, 6, 1, 11, 7))
	control.add_theme_stylebox_override("disabled", UIKit.style(Color(0.030, 0.038, 0.052), Color(0.15, 0.17, 0.20), 6, 1, 11, 7))

func _gold_spinbox(amount: int, editable: bool) -> SpinBox:
	var spin := SpinBox.new()
	spin.min_value = 1.0
	spin.max_value = 1000000000.0
	spin.step = 1.0
	spin.value = float(amount)
	spin.allow_greater = true
	spin.editable = editable
	spin.prefix = ""
	spin.suffix = " gold"
	spin.custom_minimum_size = Vector2(138, 36)
	spin.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_style_input(spin)
	return spin
