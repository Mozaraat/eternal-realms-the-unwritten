extends Node

# Development probe for the WorldGovernor: tier settings stay presentation-only,
# the fall is fast but the recovery is slow, tiers never leave 0..3, and short
# frame dips cannot flap the detail budget.

var _checks := 0
var _failures := 0
var _governor: Node
const DetailDirectorScript := preload("res://systems/world_detail_director.gd")

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_run()

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_GOVERNOR %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _run() -> void:
	_governor = get_node_or_null("/root/WorldGovernor")
	_check(_governor != null, "governor is an autoload")
	if _governor == null:
		_finish()
		return
	_check(_governor.is_in_group("world_governor"), "governor joins its group")

	var full: Dictionary = _governor.tier_settings(0)
	var steady: Dictionary = _governor.tier_settings(1)
	var lean: Dictionary = _governor.tier_settings(2)
	var lowest: Dictionary = _governor.tier_settings(3)
	_check(float(full.range_scale) == 1.0 and int(full.render_distance) == 4 and float(full.render_scale) == 1.0, "tier 0 is the full world", "%.2f / %d / %.2f" % [full.range_scale, full.render_distance, full.render_scale])
	_check(float(steady.range_scale) < float(full.range_scale) and float(steady.render_scale) < 1.0, "tier 1 trims detail range and 3D scale", "%.2f / %.2f" % [steady.range_scale, steady.render_scale])
	_check(int(lean.render_distance) < int(steady.render_distance), "tier 2 trims chunk view", "%d" % lean.render_distance)
	_check(float(lowest.range_scale) >= 0.6 and int(lowest.render_distance) >= 2 and float(lowest.render_scale) >= 0.5, "lowest tier keeps a visible world", "%.2f / %d / %.2f" % [lowest.range_scale, lowest.render_distance, lowest.render_scale])
	_check(_governor.tier_settings(9).range_scale == lowest.range_scale and _governor.tier_settings(9).render_scale == lowest.render_scale, "out-of-range tiers clamp")

	# Fast fall under sustained low frame rate.
	_governor.force_tier(0)
	_governor.observe_fps(20.0)
	_governor.observe_fps(20.0)
	_check(int(_governor.tier) == 0, "two bad seconds are tolerated")
	_governor.observe_fps(20.0)
	_check(int(_governor.tier) == 1, "three bad seconds step detail down once", "tier %d" % _governor.tier)
	for i in range(3):
		_governor.observe_fps(20.0)
	_check(int(_governor.tier) == 2, "sustained trouble steps down again", "tier %d" % _governor.tier)
	for i in range(6):
		_governor.observe_fps(20.0)
	_check(int(_governor.tier) == 3, "sustained trouble reaches the floor", "tier %d" % _governor.tier)
	_governor.observe_fps(10.0)
	_governor.observe_fps(10.0)
	_governor.observe_fps(10.0)
	_check(int(_governor.tier) == 3, "tier never falls below the floor")

	# Slow recovery, and only after a long comfortable run.
	for i in range(11):
		_governor.observe_fps(59.0)
	_check(int(_governor.tier) == 3, "recovery waits for a long good run", "tier %d" % _governor.tier)
	_governor.observe_fps(59.0)
	_check(int(_governor.tier) == 2, "a long good run restores one tier", "tier %d" % _governor.tier)

	# A dip in the middle of recovery restarts the clock instead of escalating.
	_governor.force_tier(2)
	for i in range(8):
		_governor.observe_fps(59.0)
	_governor.observe_fps(40.0)
	for i in range(8):
		_governor.observe_fps(59.0)
	_check(int(_governor.tier) == 2, "a single dip restarts the recovery clock")

	# Alternating spikes cannot drive the tier up or down.
	_governor.force_tier(0)
	for fps in [20.0, 60.0, 20.0, 60.0, 20.0, 60.0]:
		_governor.observe_fps(fps)
	_check(int(_governor.tier) == 0, "alternating frame times do not flap the tier")

	# Mid-band frame rates (better than the down threshold, worse than recovery)
	# hold the current tier without collecting a streak.
	_governor.force_tier(0)
	for i in range(10):
		_governor.observe_fps(55.0)
	_check(int(_governor.tier) == 0, "mid-band frame rate holds the tier")

	# Forced tiers reach the live presentation knobs.
	var director = DetailDirectorScript.new()
	director.name = "GovernorTestDirector"
	add_child(director)
	director.set_range_scale(0.5)
	_check(is_equal_approx(float(director.range_scale), 0.5), "detail range accepts a trim", "%.2f" % director.range_scale)
	director.set_range_scale(9.0)
	_check(float(director.range_scale) <= 1.2, "detail range clamps above", "%.2f" % director.range_scale)

	_governor.force_tier(3)
	var report: Dictionary = _governor.get_report()
	_check(int(report.tier) == 3 and float(report.range_scale) <= 0.6 and float(report.render_scale) <= 0.55, "report reflects the lowest tier", "%.2f / %.2f / %d" % [report.range_scale, report.render_scale, report.render_distance])
	_check(int(report.render_distance) >= 2, "report keeps a usable view distance", "%d chunks" % report.render_distance)
	_check(is_equal_approx(get_viewport().scaling_3d_scale, float(report.render_scale)), "live 3D render scale follows the tier", "%.2f" % get_viewport().scaling_3d_scale)
	_governor.force_tier(0)
	_check(is_equal_approx(get_viewport().scaling_3d_scale, 1.0), "full tier restores native 3D scale", "%.2f" % get_viewport().scaling_3d_scale)
	_check(_governor.history.size() <= 12, "decision history stays bounded", "%d entries" % _governor.history.size())
	_governor.force_tier(0)

	_finish()

func _finish() -> void:
	print("PROBE_GOVERNOR SUMMARY %d/%d pass" % [_checks - _failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)
