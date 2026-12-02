extends Node

# Calibration probe: reports headless frame throughput for a nearly empty scene.

var _t := 0.0
var _frames := 0

func _process(delta: float) -> void:
	_t += delta
	_frames += 1
	if _t >= 5.0:
		print("CALIB fps=%.2f measured=%.2f frames=%d" % [Engine.get_frames_per_second(), float(_frames) / _t, _frames])
		get_tree().quit()
