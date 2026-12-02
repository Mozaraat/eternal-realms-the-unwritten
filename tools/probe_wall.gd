extends Node

# Development probe: ground-level views of the settlement wall and its gates.

var _t := 0.0
var _stage := 0
var _cam: Camera3D
var _shots: Array = []
var _shot_at: Array = []

var _noise: TerrainNoise

func _ground(x: float, z: float) -> float:
	return _noise.get_height(x, z)

func _eye(p: Vector2, height: float = 1.75) -> Vector3:
	return Vector3(p.x, _ground(p.x, p.y) + height, p.y)

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_noise = TerrainNoise.new(GameManager.world_seed)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	_cam = Camera3D.new()
	_cam.name = "WallProbeCamera"
	_cam.fov = 68.0
	_cam.far = 420.0
	add_child(_cam)
	_cam.current = true

	var c: Vector2 = TerrainNoise.VILLAGE_CENTER
	var gate_dir := (Vector2(72.0, 112.0) - c).normalized()
	var gate := c + gate_dir * SettlementWall.RING_RADIUS
	var woodland_dir := (Vector2(-92.0, 42.0) - c).normalized()
	var woodland := c + woodland_dir * SettlementWall.RING_RADIUS
	var old_road_dir := (Vector2(-112.0, -82.0) - c).normalized()
	var old_road := c + old_road_dir * SettlementWall.RING_RADIUS
	var postern_dir := Vector2(30.0, -39.0).normalized()
	var postern := c + postern_dir * SettlementWall.RING_RADIUS
	var gate_look := Vector3(gate.x, _ground(gate.x, gate.y) + 3.1, gate.y)

	_shots = [
		{"pos": Vector3(c.x, _ground(c.x, c.y + 50.0) + 2.6, c.y + 50.0), "look": Vector3(c.x + 2.0, 4.0, c.y - 6.0), "file": "captures/12_south_ridge_overview.png"},
		{"pos": Vector3(c.x + 1.0, _ground(c.x, c.y + 16.0) + 1.8, c.y + 16.0), "look": Vector3(c.x, 4.8, c.y + 34.0), "file": "captures/13_south_curtain_inside.png"},
		{"pos": _eye(gate + gate_dir * 10.0), "look": gate_look, "file": "captures/14_south_gate_outside.png"},
		{"pos": _eye(gate - gate_dir * 11.0), "look": Vector3(gate.x, _ground(gate.x, gate.y) + 2.6, gate.y), "file": "captures/15_south_gate_inside.png"},
		{"pos": _eye(woodland + woodland_dir * 9.0), "look": Vector3(woodland.x, _ground(woodland.x, woodland.y) + 2.6, woodland.y), "file": "captures/16_woodland_gate_outside.png"},
		{"pos": _eye(old_road + old_road_dir * 9.0), "look": Vector3(old_road.x, _ground(old_road.x, old_road.y) + 2.6, old_road.y), "file": "captures/17_old_road_gate_outside.png"},
		{"pos": _eye(postern + postern_dir * 8.0), "look": Vector3(postern.x, _ground(postern.x, postern.y) + 2.2, postern.y), "file": "captures/18_stable_postern.png"},
		{"pos": Vector3(c.x + 12.0, _ground(c.x + 12.0, c.y + 42.0) + 2.0, c.y + 42.0), "look": Vector3(c.x + 22.0, 4.0, c.y + 25.0), "file": "captures/19_wall_outside_angle.png"},
	]
	for s in _shots:
		_shot_at.append(0.0)

func _process(delta: float) -> void:
	_t += delta
	if _t < 6.0:
		return
	var index: int = mini(_stage, _shots.size() - 1)
	if _shot_at[index] == 0.0:
		var s: Dictionary = _shots[index]
		_cam.global_position = s["pos"]
		_cam.look_at(s["look"])
		_shot_at[index] = _t + 0.9
		return
	if _t >= _shot_at[index]:
		var file: String = _shots[index]["file"]
		var image := get_viewport().get_texture().get_image()
		var err := image.save_png("res://" + file)
		print("CAPTURE res://%s err=%d" % [file, err])
		_stage += 1
		if _stage >= _shots.size():
			get_tree().quit()
