# AmbientLOD - distance-based physics throttling for ambient crowds.
#
# Villagers, wildlife and slimes are simulated on the physics tick so they can
# walk, fall and collide. A settlement plus the surrounding wilderness fields
# well over a hundred bodies, and every one of them costs a collision sweep per
# tick whether or not the player is anywhere near it. This helper lets an ambient
# agent skip most of its ticks once it is far away, which keeps the crowd
# affordable without changing what the player can actually see.
#
# Tiers are measured against the player:
#   0 .. 46 m   - full rate (interaction, combat and conversation all live here)
#   .. 110 m    - every other tick
#   .. 210 m    - every fourth tick
#   beyond      - every eighth tick
# The distance is only re-sampled a few times a second, so the check itself is
# negligible, and the sampling is staggered per agent so a crowd never rechecks
# on the same tick.
class_name AmbientLOD
extends RefCounted

const WorldOccupancy := preload("res://core/world_occupancy.gd")

const NEAR_METERS: float = 26.0
const MID_METERS: float = 64.0
const FAR_METERS: float = 140.0
const RECHECK_SECONDS: float = 0.4
const MAX_OWED_SECONDS: float = 0.09

var _stride: int = 1
var _countdown: int = 1
var _recheck: float = 0.0
var _owed: float = 0.0

func _init() -> void:
	_recheck = randf() * RECHECK_SECONDS

## Ticks to skip: 1 = every tick, 2 = every other, 4/8 = sparse.
func stride_for(world_position: Vector3) -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var distance: float = WorldOccupancy.nearest_anchor_distance(tree, world_position)
	if not is_finite(distance):
		return 1
	if distance <= NEAR_METERS:
		return 1
	if distance <= MID_METERS:
		return 2
	if distance <= FAR_METERS:
		return 4
	return 8

## Returns the elapsed time this tick should integrate with, or 0.0 when the tick
## can be skipped entirely. Callers apply it by replacing their local `delta`.
func step_delta(agent: Node3D, delta: float) -> float:
	_recheck -= delta
	if _recheck <= 0.0:
		_recheck = RECHECK_SECONDS
		_stride = stride_for(agent.global_position)
		if _countdown > _stride:
			_countdown = _stride
	if _stride <= 1:
		_owed = 0.0
		return delta
	_countdown -= 1
	if _countdown > 0:
		_owed = minf(_owed + delta, MAX_OWED_SECONDS)
		return 0.0
	_countdown = _stride
	var step: float = _owed + delta
	_owed = 0.0
	return step

## Forces the next tick to run at full rate. Used when an agent is woken by an
## interaction, a hit or a scripted journey.
func wake() -> void:
	_recheck = 0.0
	_stride = 1
	_countdown = 1
	_owed = 0.0
