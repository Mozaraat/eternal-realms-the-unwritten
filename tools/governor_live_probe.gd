extends Node

# Live check: boot the real world, then force governor tiers and confirm the
# live ChunkManager actually changes render distance and unloads far chunks.

var _main: Node3D
var _elapsed := 0.0
var _forced := false

func _ready() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	var vp := get_viewport()
	print("LIVE device=%s viewport=%dx%d msaa_3d=%d scaling=%.2f" % [
		RenderingServer.get_video_adapter_name(), vp.get_visible_rect().size.x, vp.get_visible_rect().size.y,
		vp.msaa_3d, vp.scaling_3d_scale])

func _manager() -> Node:
	return GameManager.chunk_manager

func _process(delta: float) -> void:
	_elapsed += delta
	if _forced:
		return
	if _elapsed < 12.0:
		return
	_forced = true
	var manager := _manager()
	print("LIVE initial manager=%s render_distance=%s loaded=%d" % [
		str(manager != null),
		str(manager.render_distance if manager else -1),
		manager.loaded_chunks.size() if manager else -1])
	WorldGovernor.force_tier(2)
	print("LIVE after force_tier(2) tier=%d render_distance=%s render_scale=%.2f loaded=%d" % [
		WorldGovernor.tier,
		str(manager.render_distance if manager else -1),
		get_viewport().scaling_3d_scale,
		manager.loaded_chunks.size() if manager else -1])
	await get_tree().create_timer(2.0).timeout
	print("LIVE settled render_distance=%s render_scale=%.2f loaded=%d" % [
		str(manager.render_distance if manager else -1),
		get_viewport().scaling_3d_scale,
		manager.loaded_chunks.size() if manager else -1])
	WorldGovernor.force_tier(0)
	await get_tree().create_timer(1.0).timeout
	print("LIVE restored render_distance=%s render_scale=%.2f loaded=%d" % [
		str(manager.render_distance if manager else -1),
		get_viewport().scaling_3d_scale,
		manager.loaded_chunks.size() if manager else -1])
	await _measure("tier0", 0)
	await _measure("tier1", 1)
	await _measure("tier2", 2)
	await _measure("tier3", 3)
	WorldGovernor.force_tier(0)
	get_tree().quit()

# Forced-tier A/B at the window's native resolution.
func _measure(label: String, tier: int) -> void:
	WorldGovernor.force_tier(tier)
	await get_tree().create_timer(1.0).timeout
	var start := Time.get_ticks_usec()
	var frames := 0
	while Time.get_ticks_usec() - start < 3_000_000:
		await get_tree().process_frame
		frames += 1
	var secs: float = float(Time.get_ticks_usec() - start) / 1_000_000.0
	var manager := _manager()
	print("LIVE %s fps=%.1f render_scale=%.2f loaded=%d" % [
		label, float(frames) / secs, get_viewport().scaling_3d_scale,
		manager.loaded_chunks.size() if manager else -1])
