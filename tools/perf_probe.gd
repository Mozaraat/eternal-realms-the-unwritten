extends Node

const WorldTeardown := preload("res://tools/world_teardown.gd")

# Temporary performance probe: instantiates the real world, waits for the chunk
# streaming queue to drain, then reports steady-state frame cost.

var _main: Node3D
var _elapsed := 0.0
var _report := 0.0
var _frames := 0
var _drained_at := -1.0
var _warm := 0.0
var _warm_frames := 0

func _ready() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)

func _chunk_manager() -> Node:
	return get_tree().get_first_node_in_group("chunk_manager")

func _process(delta: float) -> void:
	_elapsed += delta
	_frames += 1
	_report += delta
	var manager := _chunk_manager()
	var building := -1
	var loaded := -1
	if manager != null:
		building = manager._building.size()
		loaded = manager.loaded_chunks.size()
	if building == 0 and _drained_at < 0.0 and _elapsed > 2.0:
		_drained_at = _elapsed
		print("PERF drained at %.1fs loaded_chunks=%d nodes=%d" % [_elapsed, loaded, int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])
	if _drained_at >= 0.0 and _elapsed > _drained_at:
		_warm += delta
		_warm_frames += 1
	if _report >= 3.0:
		_report = 0.0
		print("PERF t=%.1fs fps=%.2f process_ms=%.2f physics_ms=%.2f building=%d loaded=%d nodes=%d objects=%d" % [
			_elapsed,
			Engine.get_frames_per_second(),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			building,
			loaded,
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
			int(Performance.get_monitor(Performance.OBJECT_COUNT)),
		])
	if _drained_at >= 0.0 and _warm >= 12.0:
		print("PERF steady fps=%.2f process_ms=%.2f physics_ms=%.2f nodes=%d" % [
			float(_warm_frames) / maxf(_warm, 0.001),
			Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
			int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		])
		set_process(false)
		if is_instance_valid(_main):
			await WorldTeardown.drain(get_tree(), _main)
		get_tree().quit()
	if _elapsed > 180.0:
		print("PERF timeout building=%d loaded=%d" % [building, loaded])
		get_tree().quit(1)
