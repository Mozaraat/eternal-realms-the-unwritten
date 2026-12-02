extends Node3D
## Ambient fauna of the labyrinth: bats wheel through the tall chambers, rats
## scurry along corridor floors and glowmoths drift near fungus and lamplight.
## Purely decorative; each critter idles itself unless its own floor is explored.

var kind: String = "rat"
var floor_index: int = 0
var anchor: Vector3 = Vector3.ZERO
var roam_radius: float = 2.4
var body_color: Color = Color(0.3, 0.24, 0.2)
var glow_color: Color = Color(0.62, 0.9, 0.55)

var _t: float = 0.0
var _phase: float = 0.0
var _speed: float = 1.0
var _pause: float = 0.0
var _flee: float = 0.0
var _target: Vector3 = Vector3.ZERO
var _body: Node3D = null
var _wing_l: Node3D = null
var _wing_r: Node3D = null
var _dungeon: Node = null

func _ready() -> void:
	add_to_group("dungeon_critter")
	_phase = randf() * TAU
	_speed = 0.85 + randf() * 0.45
	_dungeon = get_tree().get_first_node_in_group("dungeon")
	position = anchor
	_target = anchor
	match kind:
		"bat":
			_build_bat()
		"moth":
			_build_moth()
		_:
			_build_rat()

func _process(delta: float) -> void:
	if not _floor_explored():
		visible = false
		return
	visible = true
	_t += delta * _speed
	match kind:
		"bat":
			_fly_bat()
		"moth":
			_fly_moth(delta)
		_:
			_scurry_rat(delta)

func _floor_explored() -> bool:
	if _dungeon == null or not is_instance_valid(_dungeon):
		_dungeon = get_tree().get_first_node_in_group("dungeon")
		if _dungeon == null:
			return false
	return bool(_dungeon.get("inside")) and int(_dungeon.get("current_floor")) == floor_index

# --- builders ---------------------------------------------------------------

func _mat(color: Color, emission: float = 0.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	if emission > 0.0:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = emission
	return mat

func _box(parent: Node3D, pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var part := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	part.mesh = mesh
	part.material_override = mat
	part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.position = pos
	parent.add_child(part)
	return part

func _build_rat() -> void:
	_body = Node3D.new()
	_body.name = "RatBody"
	add_child(_body)
	var fur := _mat(body_color)
	var pale := _mat(body_color.darkened(0.3))
	_box(_body, Vector3(0, 0.17, 0), Vector3(0.3, 0.16, 0.46), fur)
	_box(_body, Vector3(0, 0.2, 0.27), Vector3(0.18, 0.13, 0.18), fur)
	_box(_body, Vector3(0, 0.3, 0.24), Vector3(0.05, 0.07, 0.05), pale)
	_box(_body, Vector3(0, 0.16, -0.32), Vector3(0.04, 0.04, 0.3), pale)
	for side in [-1.0, 1.0]:
		_box(_body, Vector3(side * 0.12, 0.06, 0.14), Vector3(0.05, 0.12, 0.05), pale)
		_box(_body, Vector3(side * 0.12, 0.06, -0.14), Vector3(0.05, 0.12, 0.05), pale)
		_box(_body, Vector3(side * 0.05, 0.24, 0.36), Vector3(0.035, 0.035, 0.02), _mat(Color(1.0, 0.62, 0.25), 2.2))

func _build_bat() -> void:
	_body = Node3D.new()
	_body.name = "BatBody"
	add_child(_body)
	var hide := _mat(body_color)
	_box(_body, Vector3(0, 0, 0), Vector3(0.14, 0.12, 0.24), hide)
	_box(_body, Vector3(0, 0.02, 0.15), Vector3(0.1, 0.09, 0.1), hide)
	for side in [-1.0, 1.0]:
		_box(_body, Vector3(side * 0.045, 0.02, 0.2), Vector3(0.03, 0.03, 0.02), _mat(Color(1.0, 0.45, 0.2), 2.4))
		var wing := Node3D.new()
		wing.name = "WingNode"
		wing.position = Vector3(side * 0.07, 0.02, 0)
		_body.add_child(wing)
		_box(wing, Vector3(side * 0.24, 0, 0), Vector3(0.44, 0.015, 0.2), hide)
		if side < 0.0:
			_wing_l = wing
		else:
			_wing_r = wing

func _build_moth() -> void:
	_body = Node3D.new()
	_body.name = "MothBody"
	add_child(_body)
	var hide := _mat(body_color.darkened(0.2))
	var wing_mat := _mat(glow_color, 1.8)
	_box(_body, Vector3(0, 0, 0), Vector3(0.04, 0.04, 0.11), hide)
	for side in [-1.0, 1.0]:
		var wing := Node3D.new()
		wing.position = Vector3(side * 0.02, 0.01, 0)
		_body.add_child(wing)
		_box(wing, Vector3(side * 0.1, 0, 0), Vector3(0.17, 0.008, 0.12), wing_mat)
		if side < 0.0:
			_wing_l = wing
		else:
			_wing_r = wing

# --- behaviour --------------------------------------------------------------

func _fly_bat() -> void:
	var orbit := _phase + _t * 0.62
	var radius: float = roam_radius * (0.8 + 0.2 * sin(_t * 0.31 + _phase))
	var swoop: float = sin(_t * 0.9 + _phase * 1.3) * 0.8
	position = anchor + Vector3(cos(orbit) * radius, sin(_t * 1.7) * 0.4 + swoop, sin(orbit) * radius)
	_body.rotation.y = -orbit + PI * 0.5
	var flap: float = sin(_t * 21.0 + _phase) * 0.7
	_wing_l.rotation.z = flap
	_wing_r.rotation.z = -flap

func _fly_moth(delta: float) -> void:
	var hover := Vector3(
		sin(_t * 0.61 + _phase) * roam_radius,
		sin(_t * 1.9 + _phase * 0.7) * 0.22,
		cos(_t * 0.47 + _phase * 2.1) * roam_radius * 0.7
	)
	var player: Node3D = GameManager.player
	var scatter := Vector3.ZERO
	if player != null and is_instance_valid(player):
		var away: Vector3 = to_global(Vector3.ZERO) - player.global_position
		var dist: float = away.length()
		if dist < 2.4:
			scatter = Vector3(away.x, 1.4, away.z).normalized() * (2.4 - dist) * 0.9
	position = anchor + hover + scatter
	_body.rotation.y += delta * 1.6
	var flap: float = sin(_t * 34.0 + _phase) * 0.9
	_wing_l.rotation.x = flap
	_wing_r.rotation.x = -flap

func _scurry_rat(delta: float) -> void:
	var player: Node3D = GameManager.player
	if player != null and is_instance_valid(player) and _flee <= 0.0:
		var away: Vector3 = to_global(Vector3.ZERO) - player.global_position
		away.y = 0.0
		if away.length() < 4.6:
			_flee = 1.4
			var retreat: Vector3 = anchor + away.normalized() * (roam_radius * 2.0)
			_target = retreat
	if _flee > 0.0:
		_flee -= delta
	if _pause > 0.0:
		_pause -= delta
		_body.position.y = absf(sin(_t * 9.0)) * 0.008
		return
	var to_target: Vector3 = _target - position
	to_target.y = 0.0
	if to_target.length() < 0.3:
		_pause = 0.7 + absf(sin(_t * 13.7 + _phase)) * 2.8
		_target = anchor + Vector3(randf_range(-roam_radius, roam_radius), 0.0, randf_range(-roam_radius, roam_radius))
		return
	var speed: float = 2.7 if _flee > 0.0 else 1.05
	position += to_target.normalized() * speed * delta
	position.y = anchor.y
	rotation.y = lerp_angle(rotation.y, atan2(to_target.x, to_target.z), 9.0 * delta)
	_body.rotation.z = sin(_t * 17.0) * 0.09
	_body.position.y = absf(sin(_t * 17.0)) * 0.012
