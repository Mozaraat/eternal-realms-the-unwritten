extends Node

# Development probe: proves the closed gate and curtain wall stop a monster body.

var _t := 0.0
var _wait := 4.0
var _step := 0
var _gate: Node3D = null
var _walker: CharacterBody3D = null
var _outward := Vector3.ZERO
var _curtain_start := Vector3.ZERO

func _make_walker(pos: Vector3) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.collision_layer = 8
	body.collision_mask = 1
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.45
	capsule.height = 1.7
	shape.shape = capsule
	shape.position = Vector3(0, 0.85, 0)
	body.add_child(shape)
	body.position = pos
	add_child(body)
	return body

func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)

func _process(delta: float) -> void:
	_t += delta
	if _t < _wait:
		return
	match _step:
		0:
			_gate = get_tree().get_root().find_child("Gate_South_Gate", true, false) as Node3D
			print("WALL_CHECK gate found: %s" % ("PASS" if _gate != null else "FAIL"))
			if _gate == null:
				get_tree().quit()
				return
			_gate._manual_hold = 70.0
			if _gate.is_open:
				_gate.interact(null)
			_step = 1
			_wait = _t + 2.0
		1:
			print("WALL_CHECK gate barred: %s" % ("PASS" if not bool(_gate.is_open) else "FAIL"))
			_outward = _gate.global_transform.basis.z.normalized()
			_walker = _make_walker(_gate.global_position - _outward * 2.0 + Vector3(0, 0.2, 0))
			_walker.set_meta("dir", _outward)
			_step = 2
			_wait = _t + 2.5
		2:
			var signed: float = (_walker.global_position - _gate.global_position).dot(_outward)
			print("WALL_CHECK closed gate stops walker: %s (outside_offset %.2fm)" % ["PASS" if signed < 0.0 else "FAIL", signed])
			_walker.queue_free()
			var c: Vector2 = TerrainNoise.VILLAGE_CENTER
			var inside_point := c + Vector2(0.0, SettlementWall.RING_RADIUS - 2.0)
			var noise := TerrainNoise.new(GameManager.world_seed)
			_curtain_start = Vector3(inside_point.x, noise.get_height(inside_point.x, inside_point.y) + 0.2, inside_point.y)
			_walker = _make_walker(_curtain_start)
			_walker.set_meta("dir", Vector3(0, 0, 1))
			_step = 3
			_wait = _t + 2.5
		3:
			print("WALL_CHECK curtain stops walker: %s (crossed to z=%.2f, wall inner face ~3.05)" % ["PASS" if _walker.global_position.z < 3.2 else "FAIL", _walker.global_position.z])
			print("WALL_RESULT done")
			get_tree().quit()

func _physics_process(_delta: float) -> void:
	if _walker != null and is_instance_valid(_walker):
		var dir: Vector3 = _walker.get_meta("dir")
		_walker.velocity = dir * 3.0
		_walker.move_and_slide()
