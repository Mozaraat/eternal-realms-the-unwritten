extends Node

# Temporary profiling probe: after the chunk queue drains, disables _process on
# candidate systems one at a time and reports the frame-time change.

const WINDOW := 5.0

var _main: Node3D
var _t := 0.0
var _drained := false
var _candidates: Array = []
var _index := -1
var _window_t := 0.0
var _window_frames := 0
var _window_proc := 0.0
var _window_phys := 0.0
var _baseline := {}
var _current: Node = null
var _warm := 0.0

func _ready() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)

func _candidate_list() -> Array:
	var names := [
		"WorldLifeSimulation", "LivingEcosystem", "HydrologySystem", "ClimateSystem",
		"PhysicalWorldSystem", "TideSystem", "ElyndorRegionLife", "UnderwaterExploration",
		"WorldActivitySystem", "ResourceSpawner", "EnemySpawner", "AmbientLife",
		"POISystem", "SettlementBuilder", "DungeonSystem",
	]
	var found: Array = []
	for n in names:
		var node := get_node_or_null("/root/" + n)
		if node == null:
			node = get_tree().get_first_node_in_group(n.to_snake_case())
		if node != null:
			found.append({"name": n, "node": node})
	return found

func _process(delta: float) -> void:
	_t += delta
	if not _drained:
		_warm += delta
		var manager := get_tree().get_first_node_in_group("chunk_manager")
		if _warm > 2.0 and (manager == null or manager._building.is_empty()):
			_drained = true
			_candidates = _candidate_list()
			print("PROFILE drained candidates=%d" % _candidates.size())
			_begin_window("baseline", null)
		return

	_window_t += delta
	_window_frames += 1
	_window_proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_window_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0

	# let the baseline run twice to warm caches
	if _window_t >= WINDOW:
		var fps := float(_window_frames) / maxf(_window_t, 0.001)
		var label: String = "baseline" if _current == null and _index == -1 else ""
		if _index >= 0 and _index < _candidates.size():
			label = _candidates[_index].name
		print("PROFILE %-22s fps=%.2f process_ms=%.2f physics_ms=%.2f" % [
			label, fps, _window_proc / maxf(_window_frames, 1), _window_phys / maxf(_window_frames, 1),
		])
		if _current != null and is_instance_valid(_current):
			_current.set_process(true)
			_current.set_physics_process(true)
			_current = null
		_end_window()
	if _t > 240.0:
		print("PROFILE timeout")
		get_tree().quit(1)

func _begin_window(label: String, node: Node) -> void:
	_window_t = 0.0
	_window_frames = 0
	_window_proc = 0.0
	_window_phys = 0.0
	_current = node
	if node != null:
		node.set_process(false)
		node.set_physics_process(false)

func _end_window() -> void:
	_index += 1
	if _index >= _candidates.size():
		print("PROFILE done")
		get_tree().quit()
		return
	_begin_window(_candidates[_index].name, _candidates[_index].node)
