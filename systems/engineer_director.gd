class_name EngineerDirector
extends RefCounted

const STAGE_ORDER: Array[String] = ["boot", "explore", "fight", "settlement", "hands_on", "tour", "weather", "water", "save", "shutdown"]

var _run: Dictionary = {}
var _current_stage: Dictionary = {}
var _fps_samples: Array[float] = []
var _process_samples: Array[float] = []
var _physics_samples: Array[float] = []
var _stage_started_usec := 0
var _run_started_usec := 0


func begin_run(mode: String, visual: bool) -> void:
	_run_started_usec = Time.get_ticks_usec()
	_run = {
		"schema_version": 1,
		"started_utc": Time.get_datetime_string_from_system(true),
		"mode": mode,
		"visual": visual,
		"project": ProjectSettings.get_setting("application/config/name", "unknown"),
		"godot_version": Engine.get_version_info().string,
		"status": "running",
		"stages": [],
		"findings": [],
		"check_log": [],
		"checks": 0,
		"failures": 0,
		"warnings": 0,
	}


func begin_stage(stage_name: String) -> void:
	if not STAGE_ORDER.has(stage_name):
		push_warning("EngineerDirector received an unknown stage: " + stage_name)
		return
	_stage_started_usec = Time.get_ticks_usec()
	_fps_samples.clear()
	_process_samples.clear()
	_physics_samples.clear()
	_current_stage = {
		"name": stage_name,
		"status": "running",
		"started_usec": _stage_started_usec,
		"checks": 0,
		"failures": 0,
		"warnings": 0,
		"metrics": {},
		"captures": [],
	}
	_run["stages"].append(_current_stage)


func sample() -> void:
	if _current_stage.is_empty():
		return
	_fps_samples.append(float(Engine.get_frames_per_second()))
	_process_samples.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000.0)
	_physics_samples.append(float(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)) * 1000.0)
	if _fps_samples.size() > 3600:
		_fps_samples.remove_at(0)
		_process_samples.remove_at(0)
		_physics_samples.remove_at(0)


func set_metric(key: String, value: Variant) -> void:
	if not _current_stage.is_empty():
		_current_stage["metrics"][key] = _json_safe(value)


func add_capture(path: String) -> void:
	if not _current_stage.is_empty() and not _current_stage["captures"].has(path):
		_current_stage["captures"].append(path)


func check(id: String, condition: bool, message: String, expected: Variant = "", actual: Variant = "", suggestion: String = "", severity: String = "error") -> void:
	if _current_stage.is_empty():
		push_warning("EngineerDirector check ignored outside a stage: " + id)
		return
	var expected_value: Variant = _json_safe(expected)
	var actual_value: Variant = _json_safe(actual)
	_current_stage["checks"] += 1
	_run["checks"] += 1
	_run["check_log"].append({
		"id": id,
		"stage": _current_stage["name"],
		"passed": condition,
		"message": message,
		"expected": expected_value,
		"actual": actual_value,
	})
	if condition:
		return
	if severity == "warning":
		_current_stage["warnings"] += 1
		_run["warnings"] += 1
	else:
		_current_stage["failures"] += 1
		_run["failures"] += 1
	var finding := {
		"id": id,
		"stage": _current_stage["name"],
		"severity": severity,
		"message": message,
		"expected": expected_value,
		"actual": actual_value,
		"suggestion": suggestion if not suggestion.is_empty() else "Reproduce this check in isolation and correct the owning system before retesting the gameplay slice.",
	}
	_run["findings"].append(finding)
	print("ENGINEER_FAIL stage=%s id=%s severity=%s message=%s expected=%s actual=%s suggestion=%s" % [
		finding["stage"], finding["id"], finding["severity"], finding["message"], expected_value, actual_value, finding["suggestion"]
	])


func finish_stage() -> void:
	if _current_stage.is_empty():
		return
	_current_stage["duration_ms"] = float(Time.get_ticks_usec() - _stage_started_usec) / 1000.0
	_current_stage["status"] = "failed" if int(_current_stage["failures"]) > 0 else ("warning" if int(_current_stage["warnings"]) > 0 else "passed")
	_current_stage["metrics"]["fps_avg"] = _mean(_fps_samples)
	_current_stage["metrics"]["fps_min"] = _minimum(_fps_samples)
	_current_stage["metrics"]["process_ms_avg"] = _mean(_process_samples)
	_current_stage["metrics"]["process_ms_p95"] = _percentile(_process_samples, 0.95)
	_current_stage["metrics"]["process_ms_max"] = _maximum(_process_samples)
	_current_stage["metrics"]["physics_ms_avg"] = _mean(_physics_samples)
	_current_stage["metrics"]["physics_ms_p95"] = _percentile(_physics_samples, 0.95)
	_current_stage["metrics"]["physics_ms_max"] = _maximum(_physics_samples)
	print("ENGINEER_STAGE stage=%s status=%s checks=%d failures=%d warnings=%d duration_ms=%.1f fps_avg=%.1f process_ms_p95=%.2f" % [
		_current_stage["name"], _current_stage["status"], _current_stage["checks"], _current_stage["failures"], _current_stage["warnings"],
		_current_stage["duration_ms"], _current_stage["metrics"]["fps_avg"], _current_stage["metrics"]["process_ms_p95"]
	])
	_current_stage = {}


func finish_run() -> void:
	var failures := int(_run.get("failures", 0))
	var warnings := int(_run.get("warnings", 0))
	_run["finished_utc"] = Time.get_datetime_string_from_system(true)
	_run["duration_ms"] = float(Time.get_ticks_usec() - _run_started_usec) / 1000.0
	_run["status"] = "failed" if failures > 0 else ("warning" if warnings > 0 else "passed")
	_run["object_nodes"] = Performance.get_monitor(Performance.OBJECT_NODE_COUNT)
	_run["orphan_nodes"] = Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	_run["resources"] = Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT)
	_run["static_memory_bytes"] = Performance.get_monitor(Performance.MEMORY_STATIC)
	_run["static_memory_max_bytes"] = Performance.get_monitor(Performance.MEMORY_STATIC_MAX)


func write_report(path: String) -> Error:
	var directory_error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if directory_error != OK:
		return directory_error
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(_json_safe(_run), "\t", true, true))
	file.close()
	return OK


func _json_safe(value: Variant) -> Variant:
	if value == null:
		return null
	if value is Node:
		return {
			"class": value.get_class(),
			"name": str(value.name),
			"path": str(value.get_path()) if value.is_inside_tree() else "",
		}
	if value is Object:
		return str(value)
	if value is Vector2 or value is Vector3 or value is Color or value is Rect2:
		return str(value)
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(_json_safe(item))
		return result
	if value is Dictionary:
		var result: Dictionary = {}
		for key in value:
			result[str(key)] = _json_safe(value[key])
		return result
	return value


func summary_line() -> String:
	return "ENGINEER_RESULT checks=%d failures=%d warnings=%d stages=%d" % [
		_run.get("checks", 0), _run.get("failures", 0), _run.get("warnings", 0), _run.get("stages", []).size()
	]


func failed() -> bool:
	return int(_run.get("failures", 0)) > 0


func status() -> String:
	return str(_run.get("status", "unknown"))


func totals() -> Dictionary:
	return {
		"checks": _run.get("checks", 0),
		"failures": _run.get("failures", 0),
		"warnings": _run.get("warnings", 0),
	}


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += value
	return total / float(values.size())


func _minimum(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var result := values[0]
	for value in values:
		result = minf(result, value)
	return result


func _maximum(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var result := values[0]
	for value in values:
		result = maxf(result, value)
	return result


func _percentile(values: Array[float], fraction: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	var index := int(ceil(float(sorted.size()) * fraction)) - 1
	return sorted[clampi(index, 0, sorted.size() - 1)]
