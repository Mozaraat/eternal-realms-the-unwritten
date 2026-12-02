class_name EngineerOverlay
extends CanvasLayer

const STAGES: Array[String] = ["BOOT", "EXPLORE", "FIGHT", "SETTLEMENT", "HANDS_ON", "TOUR", "WEATHER", "WATER", "SAVE", "SHUTDOWN"]
const PASS_COLOR := Color(0.45, 0.95, 0.65)
const FAIL_COLOR := Color(1.0, 0.38, 0.32)
const RUN_COLOR := Color(0.95, 0.78, 0.34)
const MUTED_COLOR := Color(0.55, 0.62, 0.7)

var _status_label: Label
var _checks_label: Label
var _stage_labels: Dictionary = {}
var _current_stage := ""
var _last_failures := 0
var _last_warnings := 0


func _ready() -> void:
	layer = 128
	var panel := PanelContainer.new()
	panel.position = Vector2(20.0, 20.0)
	panel.custom_minimum_size = Vector2(680.0, 0.0)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.025, 0.04, 0.065, 0.92)
	style.border_color = Color(0.25, 0.5, 0.65, 0.9)
	style.set_border_width_all(2)
	style.set_corner_radius_all(8)
	style.content_margin_left = 18.0
	style.content_margin_right = 18.0
	style.content_margin_top = 14.0
	style.content_margin_bottom = 14.0
	panel.add_theme_stylebox_override("panel", style)
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	var title := _label("ETERNAL REALMS / ENGINEERING RUN", 19, Color(0.86, 0.94, 1.0))
	column.add_child(title)
	var subtitle := _label("Real gameplay slice - sandboxed verification", 13, MUTED_COLOR)
	column.add_child(subtitle)
	column.add_child(HSeparator.new())
	var progress := HBoxContainer.new()
	progress.add_theme_constant_override("separation", 10)
	progress.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(progress)
	for stage in STAGES:
		var label := _label(stage, 12, MUTED_COLOR)
		_stage_labels[stage] = label
		progress.add_child(label)
	_status_label = _label("Initializing", 22, RUN_COLOR)
	column.add_child(_status_label)
	_checks_label = _label("Waiting for first stage", 13, Color(0.78, 0.84, 0.9))
	column.add_child(_checks_label)


func set_stage(stage_name: String) -> void:
	var stage_key := stage_name.to_upper()
	_current_stage = stage_key
	for stage in _stage_labels:
		var label: Label = _stage_labels[stage]
		if stage == stage_key:
			label.add_theme_color_override("font_color", RUN_COLOR)
		elif STAGES.find(stage) > STAGES.find(stage_key):
			label.add_theme_color_override("font_color", MUTED_COLOR)
	_status_label.text = stage_name.capitalize()
	_status_label.add_theme_color_override("font_color", RUN_COLOR)
	_checks_label.text = "Running checks and sampling runtime metrics"


func set_checks(checks: int, failures: int, warnings: int) -> void:
	_checks_label.text = "Checks: %d    Failures: %d    Warnings: %d" % [checks, failures, warnings]
	if not _current_stage.is_empty():
		var stage_label: Label = _stage_labels[_current_stage]
		if failures > _last_failures:
			stage_label.add_theme_color_override("font_color", FAIL_COLOR)
		elif warnings > _last_warnings:
			stage_label.add_theme_color_override("font_color", RUN_COLOR)
		else:
			stage_label.add_theme_color_override("font_color", PASS_COLOR)
	_last_failures = failures
	_last_warnings = warnings
	if failures > 0:
		_status_label.add_theme_color_override("font_color", FAIL_COLOR)
	elif warnings > 0:
		_status_label.add_theme_color_override("font_color", RUN_COLOR)


func set_tour_stop(label: String, index: int, total: int) -> void:
	_checks_label.text = "World tour %d/%d - %s" % [index, total, label]


func set_finished(status: String, checks: int, failures: int, warnings: int) -> void:
	_status_label.text = "Run " + status.to_upper()
	_status_label.add_theme_color_override("font_color", FAIL_COLOR if failures > 0 else PASS_COLOR)
	_checks_label.text = "Checks: %d    Failures: %d    Warnings: %d" % [checks, failures, warnings]
	_current_stage = ""


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
