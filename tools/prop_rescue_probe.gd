extends Node

# Development probe: the ambient-prop recovery path. A kickable stone that
# outlives the collision under it must be lifted back to the surface on the
# next tick instead of falling forever, must be detected as buried, must not
# save that buried transform when its chunk streams out, and must stay inert
# while the game is not in PLAYING.
const WorldTeardown := preload("res://tools/world_teardown.gd")
const AmbientPropsScript := preload("res://systems/ambient_props.gd")

const CHUNK_KEY := Vector2i(999999, 999999)

var _checks := 0
var _failures := 0
var _main: Node3D
var _props: Node3D
var _cm: ChunkManager
var _noise: TerrainNoise
var _ground := 0.0

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	_run()

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_PROPRESCUE %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " - " + detail)])

func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout

func _run() -> void:
	await _wait(3.0)
	_props = AmbientPropsScript.instance
	_cm = GameManager.chunk_manager as ChunkManager
	_check(_props != null and is_instance_valid(_props), "ambient props are live in the world")
	_check(_cm != null, "chunk manager is live in the world")
	if _props == null or _cm == null:
		_finish()
		return

	_noise = TerrainNoise.new(GameManager.world_seed)
	var spot := TerrainNoise.VILLAGE_CENTER + Vector2(64.0, 28.0)
	_ground = _cm.get_height(spot.x, spot.y)
	var player: Player = GameManager.player
	_check(player != null, "player is present")
	if player != null:
		player.set("_invuln", 999.0)
		player.set_physics_process(false)
		player.global_position = Vector3(spot.x, _noise.get_height(spot.x, spot.y) + 1.5, spot.y)
	if GameManager.current_state != GameManager.GameState.PLAYING:
		GameManager.current_state = GameManager.GameState.PLAYING
	await _wait(2.0)

	var origin := Vector3(spot.x, _ground, spot.y)
	var spots: Array[Dictionary] = [
		{"pos": origin + Vector3(2.0, 0, 0), "kind": "stone"},
		{"pos": origin + Vector3(4.0, 0, 0), "kind": "stone"},
		{"pos": origin + Vector3(6.0, 0, 0), "kind": "stone"},
	]
	_props.register_chunk(CHUNK_KEY, spots)
	var stored: Array = _props._spots.get(CHUNK_KEY, [])
	_check(stored.size() == 3, "rescue test spots register", str(stored.size()))
	if stored.size() < 3:
		_finish()
		return
	for entry in stored:
		_props._materialize(entry, CHUNK_KEY)
	await _wait(0.2)

	# --- buried stone is detected and lifted back up by the tick ---
	var id_a: Vector2i = stored[0]["id"]
	var body_a: RigidBody3D = _props._active.get(id_a)
	_check(body_a != null, "the stone materialised as a rigid body")
	if body_a == null:
		_finish()
		return
	var a_pos: Vector3 = body_a.global_position
	var a_ground: float = _cm.get_height(a_pos.x, a_pos.z)
	body_a.freeze = false
	body_a.global_position = Vector3(a_pos.x, a_ground - 6.0, a_pos.z)
	body_a.linear_velocity = Vector3.ZERO
	body_a.angular_velocity = Vector3.ZERO
	_check(_props._is_below_ground(body_a), "a stone under the streamed ground is detected", "y=%.1f ground=%.1f" % [body_a.global_position.y, a_ground])
	await _wait(1.2)
	var rescued: float = body_a.global_position.y
	_check(rescued > a_ground - 1.0, "the tick lifts a buried stone back to the surface", "y=%.2f ground=%.2f" % [rescued, a_ground])
	_check(not _props._is_below_ground(body_a), "the rescued stone is no longer buried")

	# --- buried transforms must never be saved as a resting place ---
	var id_b: Vector2i = stored[1]["id"]
	var body_b: RigidBody3D = _props._active.get(id_b)
	_check(body_b != null, "the second stone materialised")
	if body_b != null:
		body_b.freeze = false
		body_b.global_position = Vector3(origin.x + 4.0, _ground - 6.0, origin.z)
		_check(_props._is_below_ground(body_b), "the second stone is buried")
		_props._dematerialize(id_b)
		_check(not (_props._moved as Dictionary).has(id_b), "a buried stone is not remembered as a resting place")

	# --- a normal rest is remembered ---
	var id_c: Vector2i = stored[2]["id"]
	var body_c: RigidBody3D = _props._active.get(id_c)
	_check(body_c != null, "the third stone materialised")
	if body_c != null:
		body_c.freeze = false
		var c_ground: float = _cm.get_height(origin.x + 6.0, origin.z)
		body_c.global_position = Vector3(origin.x + 6.0, c_ground + 0.5, origin.z)
		_check(not _props._is_below_ground(body_c), "a surface stone is not buried")
		_props._dematerialize(id_c)
		_check((_props._moved as Dictionary).has(id_c), "a resting stone remembers where it was left")

	# --- the rescue never runs while the game is not PLAYING ---
	var id_d: Vector2i = stored[0]["id"]
	var body_d: RigidBody3D = _props._active.get(id_d)
	if body_d != null:
		GameManager.current_state = GameManager.GameState.MENU
		body_d.freeze = false
		body_d.global_position = Vector3(origin.x + 2.0, _ground - 6.0, origin.z)
		await _wait(1.2)
		_check(_props._is_below_ground(body_d), "outside PLAYING a buried stone is left alone")
		GameManager.current_state = GameManager.GameState.PLAYING
	await _wait(1.0)

	_finish()

func _finish() -> void:
	if _props != null and is_instance_valid(_props):
		_props.unregister_chunk(CHUNK_KEY)
	print("PROBE_PROPRESCUE RESULT checks=%d failures=%d" % [_checks, _failures])
	await WorldTeardown.drain(get_tree(), _main)
	get_tree().quit(1 if _failures > 0 else 0)