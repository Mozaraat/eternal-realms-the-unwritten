# WorldGovernor - keeps the world smooth on any device without touching its state.
#
# It watches the real frame rate while the game is being played and, only after
# sustained trouble, trims presentation budgets: 3D render resolution, how far
# distant people and wildlife stay drawn, and how many terrain chunks stream.
# Simulation records, schedules, livestock, growth and combat keep running
# untouched, and nearby bodies have hard distance floors so nothing the player
# can see ever vanishes. Recovery is deliberately slower than the fall so tiers
# cannot flap. MSAA is never toggled at runtime; recompiling every shader on a
# slow device causes a multi-second stall, so only the 3D buffer is resized.
# FSR2 reconstructs the reduced buffer, so lowering the scale buys performance
# without the blurry bilinear look the old path had.
extends Node

const GROUP := "world_governor"
const SAMPLE_SECONDS := 1.0
const WARMUP_SECONDS := 5.0
const COOLDOWN_SECONDS := 5.0
const MAX_TIER := 3

# Tier order: fuller world -> leaner world. Render distance never drops below two
# chunks; detail ranges never drop below the floors in WorldDetailDirector.
# 3D render scale is the biggest lever on a high-DPI display, where the window
# renders at native resolution even though the design canvas is 1280x720.
const TIER_RANGE_SCALE: Array[float] = [1.0, 0.85, 0.7, 0.6]
const TIER_RENDER_DISTANCE: Array[int] = [4, 4, 3, 3]
const TIER_3D_SCALE: Array[float] = [1.0, 0.84, 0.7, 0.56]

# A tier is earned after this many consecutive low-FPS samples, and given back
# only after a longer run of comfortable samples.
const DOWN_FPS: Array[float] = [50.0, 42.0, 32.0]
const DOWN_SECONDS := 3
const UP_FPS := 58.0
const UP_SECONDS := 12

var tier: int = 0
var last_fps: float = 0.0
var history: Array[Dictionary] = []

var _sample_clock := 0.0
var _play_seconds := 0.0
var _cooldown := 0.0
var _down_streak := 0
var _up_streak := 0

func _ready() -> void:
	add_to_group(GROUP)
	assert(TIER_RANGE_SCALE.size() == MAX_TIER + 1 and TIER_RENDER_DISTANCE.size() == MAX_TIER + 1 and TIER_3D_SCALE.size() == MAX_TIER + 1,
		"every governor lever needs a value for each tier")
	_apply_tier()
	call_deferred("_apply_startup_budget")

## The first seconds of play are the most visible ones. On a high-DPI panel the
## native 3D buffer is several megapixels, so begin one tier lean instead of
## stalling at full resolution until the first samples catch up. Strong hardware
## climbs back to tier 0 through the normal recovery rule.
func _apply_startup_budget() -> void:
	if tier != 0:
		return
	var window := DisplayServer.window_get_size()
	var pixels := window.x * window.y
	if pixels >= 4_500_000:
		_set_tier(2, "%dx%d window" % [window.x, window.y])
	elif pixels >= 3_000_000:
		_set_tier(1, "%dx%d window" % [window.x, window.y])

func _process(delta: float) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING:
		_sample_clock = 0.0
		_play_seconds = 0.0
		return
	_play_seconds += delta
	_cooldown = maxf(0.0, _cooldown - delta)
	_sample_clock += delta
	if _sample_clock < SAMPLE_SECONDS:
		return
	_sample_clock = 0.0
	# Skip startup, where shader compilation and first chunk builds are not
	# representative of steady play.
	if _play_seconds < WARMUP_SECONDS or _cooldown > 0.0:
		return
	observe_fps(Engine.get_frames_per_second())

## One frame-rate sample. Split from _process so the hysteresis rules can be
## exercised by development probes without faking engine timing.
func observe_fps(fps: float) -> void:
	last_fps = fps
	if tier < MAX_TIER and fps < float(DOWN_FPS[tier]):
		_up_streak = 0
		_down_streak += 1
		if _down_streak >= DOWN_SECONDS:
			_set_tier(tier + 1, "fps %.0f under %.0f" % [fps, float(DOWN_FPS[tier])])
		return
	if tier > 0 and fps >= UP_FPS:
		_down_streak = 0
		_up_streak += 1
		if _up_streak >= UP_SECONDS:
			_set_tier(tier - 1, "fps %.0f recovered" % fps)
		return
	_down_streak = 0
	_up_streak = 0

func force_tier(value: int) -> void:
	var clamped := clampi(value, 0, MAX_TIER)
	if clamped == tier:
		_apply_tier()
		return
	_set_tier(clamped, "forced")

static func tier_settings(value: int) -> Dictionary:
	var clamped := clampi(value, 0, MAX_TIER)
	return {
		"range_scale": TIER_RANGE_SCALE[clamped],
		"render_distance": TIER_RENDER_DISTANCE[clamped],
		"render_scale": TIER_3D_SCALE[clamped],
	}

func _set_tier(value: int, reason: String) -> void:
	tier = clampi(value, 0, MAX_TIER)
	_down_streak = 0
	_up_streak = 0
	_cooldown = COOLDOWN_SECONDS
	history.append({"tier": tier, "fps": last_fps, "reason": reason, "at": Time.get_unix_time_from_system()})
	while history.size() > 12:
		history.pop_front()
	_apply_tier()
	print("[WorldGovernor] tier %d — detail %.2f, render %.2f, %d-chunk view (%s)" % [
		tier, TIER_RANGE_SCALE[tier], TIER_3D_SCALE[tier], TIER_RENDER_DISTANCE[tier], reason])

func _apply_tier() -> void:
	assert(tier >= 0 and tier <= MAX_TIER, "governor tier outside its range")
	var viewport := get_viewport()
	if viewport != null:
		# FSR2 reconstructs the reduced 3D buffer. It is set on every tier because
		# scene reloads create a fresh viewport; at scale 1.0 it still gives a
		# stable temporal image rather than raw aliasing.
		viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_FSR2
		viewport.scaling_3d_scale = TIER_3D_SCALE[tier]
	var director := get_tree().get_first_node_in_group("world_detail_director")
	if director != null and director.has_method("set_range_scale"):
		director.call("set_range_scale", TIER_RANGE_SCALE[tier])
	var manager: Node = GameManager.chunk_manager
	if manager != null and manager.has_method("set_render_distance"):
		manager.call("set_render_distance", TIER_RENDER_DISTANCE[tier])

func get_report() -> Dictionary:
	return {
		"tier": tier,
		"max_tier": MAX_TIER,
		"fps": last_fps,
		"range_scale": TIER_RANGE_SCALE[tier],
		"render_distance": TIER_RENDER_DISTANCE[tier],
		"render_scale": TIER_3D_SCALE[tier],
		"history": history.duplicate(true),
	}
