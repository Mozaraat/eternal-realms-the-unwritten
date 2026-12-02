extends Node

# Development probe: verifies loose village stock is real rigid mass (settles,
# can be shoved) and that walking into it transfers force.

var _t := 0.0
var _wait := 0.0
var _step := 0
var _fails: Array = []
var _props: Array = []
var _player: Node3D = null
var _barrel: RigidBody3D = null
var _barrel_start := Vector3.ZERO
var _push_until := 0.0
var _log: RigidBody3D = null
var _log_start := Vector3.ZERO
var _log_rot := Quaternion.IDENTITY

func _check(label: String, ok: bool) -> void:
	print("LOOSE_CHECK %s: %s" % [label, "PASS" if ok else "FAIL"])
	if not ok:
		_fails.append(label)

func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	_wait = 5.0

func _find_inn_barrel() -> RigidBody3D:
	# The plaza barrel sits in the open beside the market stall, clear of walls.
	for n in _props:
		var b := n as RigidBody3D
		if b == null or not is_equal_approx(b.mass, 45.0):
			continue
		var local := b.global_position - Vector3(TerrainNoise.VILLAGE_CENTER.x, 0.0, TerrainNoise.VILLAGE_CENTER.y)
		if absf(local.x - 17.5) < 2.0 and absf(local.z - 7.0) < 2.0:
			return b
	return null

func _physics_process(_delta: float) -> void:
	if _step == 2 and _player != null and is_instance_valid(_player):
		_player.set("velocity", Vector3(0.0, 0.0, -3.0))
		_player.call("_push_loose_props")

func _process(delta: float) -> void:
	_t += delta
	if _t < _wait:
		return
	match _step:
		0:
			for n in get_tree().get_nodes_in_group("loose_prop"):
				_props.append(n)
			_check("loose props exist", _props.size() >= 14)
			var barrels := 0
			var crates := 0
			var bales := 0
			var logs := 0
			for n in _props:
				var b := n as RigidBody3D
				if b == null:
					continue
				if is_equal_approx(b.mass, 45.0):
					barrels += 1
				elif is_equal_approx(b.mass, 30.0):
					crates += 1
				elif is_equal_approx(b.mass, 28.0):
					bales += 1
				elif is_equal_approx(b.mass, 12.0):
					logs += 1
			_check("barrels weigh 45 kg", barrels >= 4)
			_check("crates weigh 30 kg", crates >= 3)
			_check("bales weigh 28 kg", bales >= 3)
			_check("split logs weigh 12 kg", logs >= 4)
			_log = null
			for n in _props:
				var b := n as RigidBody3D
				if b != null and is_equal_approx(b.mass, 12.0):
					_log = b
					break
			_barrel = _find_inn_barrel()
			_check("runtime barrel found", _barrel != null)
			_step = 1
			_wait = _t + 2.5
		1:
			var settled := true
			for n in _props:
				var b := n as RigidBody3D
				if b == null or not is_instance_valid(b):
					continue
				if b.linear_velocity.length() > 0.35 or b.angular_velocity.length() > 1.2:
					settled = false
					print("LOOSE_DRIFT name=%s mass=%.0f pos=%s vel=%s ang=%s" % [b.name, b.mass, str(b.global_position), str(b.linear_velocity), str(b.angular_velocity)])
				if b.global_position.y < -40.0:
					settled = false
			_check("stock settles instead of sliding or sinking", settled)
			if _barrel == null:
				print("LOOSE_RESULT failures=%d" % _fails.size())
				get_tree().quit()
				return
			_player = get_tree().get_first_node_in_group("player") as Node3D
			if _player == null:
				_check("player found", false)
				print("LOOSE_RESULT failures=%d" % _fails.size())
				get_tree().quit()
				return
			_player.set_physics_process(false)
			var bp := _barrel.global_position
			_player.global_position = Vector3(bp.x, bp.y + 0.2, bp.z + 1.1)
			_player.set("velocity", Vector3.ZERO)
			_barrel_start = bp
			_step = 2
			_push_until = _t + 2.0
		2:
			if _t >= _push_until:
				_step = 3
				_wait = _t + 0.8
		3:
			var moved: float = Vector2(_barrel.global_position.x - _barrel_start.x, _barrel.global_position.z - _barrel_start.z).length()
			print("LOOSE_PUSH moved=%.2fm speed=%.2f" % [moved, _barrel.linear_velocity.length()])
			_check("walking into a barrel shoves it", moved > 0.05)
			_check("barrel stays upright and on the ground", _barrel.global_position.y > -40.0)
			if _log != null:
				_log_start = _log.global_position
				_log_rot = _log.global_transform.basis.get_rotation_quaternion()
				_log.apply_central_impulse(Vector3(6.0, 0.0, -35.0))
				_step = 4
				_wait = _t + 1.4
				return
			print("LOOSE_RESULT failures=%d" % _fails.size())
			get_tree().quit()
		4:
			var rolled: float = Vector2(_log.global_position.x - _log_start.x, _log.global_position.z - _log_start.z).length()
			var spun: float = _log_rot.angle_to(_log.global_transform.basis.get_rotation_quaternion())
			print("LOOSE_ROLL moved=%.2fm spun=%.2frad" % [rolled, spun])
			_check("split log rolls when kicked", rolled > 0.15 and spun > 0.25)
			print("LOOSE_RESULT failures=%d" % _fails.size())
			get_tree().quit()
