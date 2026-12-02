# Rain, fog, storms — visual + light gameplay modifiers
extends Node
class_name WeatherSystem

signal weather_changed(kind: String)

var kind: String = "clear"  # clear, rain, fog, storm
var _timer: float = 40.0
var _particles: CPUParticles3D
var _fog_strength: float = 0.0
var _wetness: float = 0.0
var _environment_timer: float = 0.0

func _ready() -> void:
	add_to_group("weather")
	if multiplayer.multiplayer_peer != null and not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	await get_tree().process_frame
	_build_particles()
	_update_particles()

func _on_peer_connected(peer_id: int) -> void:
	if MMORPGNetwork.is_authority() and MMORPGNetwork.is_online():
		rpc_id(peer_id, "_receive_weather_state", kind)

func _process(delta: float) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = randf_range(50.0, 120.0)
		_roll()
	_follow_player()
	var indoors: bool = get_tree().get_first_node_in_group("dungeon_active") != null
	if _particles:
		_particles.emitting = not indoors and kind in ["rain", "storm"]
	_apply_env(delta)

func wind_multiplier() -> float:
	match kind:
		"storm": return 2.4
		"rain": return 1.45
		"fog": return 0.55
		_: return 1.0

func _roll() -> void:
	# Weather is part of the shared environment: only the authoritative server
	# chooses a state. Clients receive the committed state over the scene RPC.
	if not MMORPGNetwork.is_authority():
		return
	var r := randf()
	var next := "clear"
	if r < 0.45:
		next = "clear"
	elif r < 0.7:
		next = "rain"
	elif r < 0.88:
		next = "fog"
	else:
		next = "storm"
	if next == kind:
		return
	_apply_weather_state(next)
	if MMORPGNetwork.is_online():
		rpc("_receive_weather_state", next)

@rpc("authority", "call_remote", "reliable")
func _receive_weather_state(next_kind: String) -> void:
	if next_kind not in ["clear", "rain", "fog", "storm"]:
		return
	_apply_weather_state(next_kind)

func _apply_weather_state(next_kind: String) -> void:
	if next_kind == kind:
		return
	kind = next_kind
	weather_changed.emit(kind)
	EventBus.toast.emit("Weather: %s" % kind.capitalize(), "info")
	_update_particles()

func _build_particles() -> void:
	_particles = CPUParticles3D.new()
	_particles.emitting = false
	_particles.amount = 400
	_particles.lifetime = 1.2
	_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_particles.emission_box_extents = Vector3(28, 1, 28)
	_particles.direction = Vector3(0.15, -1, 0.05)
	_particles.spread = 8.0
	_particles.initial_velocity_min = 4.0
	_particles.initial_velocity_max = 9.0
	_particles.gravity = Vector3(0, -9.80665, 0)
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.012
	mesh.bottom_radius = 0.006
	mesh.height = 0.65
	mesh.radial_segments = 4
	_particles.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.72, 0.82, 1.0, 0.32)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_particles.material_override = mat
	add_child(_particles)

func _update_particles() -> void:
	if _particles == null:
		return
	match kind:
		"rain", "storm":
			_particles.emitting = true
			_particles.amount = 700 if kind == "storm" else 350
			_particles.initial_velocity_min = 6.0 if kind == "storm" else 4.0
			_particles.initial_velocity_max = 11.0 if kind == "storm" else 9.0
		_:
			_particles.emitting = false

func _follow_player() -> void:
	var p = GameManager.player
	if p and _particles:
		_particles.global_position = p.global_position + Vector3(0, 12, 0)
		var wind: Vector3 = PhysicalWorldSystem.wind_velocity * wind_multiplier()
		_particles.direction = Vector3(wind.x, -1.0, wind.z).normalized()

func _apply_env(delta: float) -> void:
	var indoors: bool = get_tree().get_first_node_in_group("dungeon_active") != null
	var target: float = 0.0 if indoors else (0.55 if kind == "fog" else (0.35 if kind == "storm" else (0.15 if kind == "rain" else 0.0)))
	var blend: float = 1.0 - exp(-maxf(delta, 0.0) * 1.4)
	_fog_strength = lerpf(_fog_strength, target, blend)
	var wet_target: float = 1.0 if kind == "storm" else (0.55 if kind == "rain" else 0.0)
	_wetness = lerpf(_wetness, wet_target, blend * (0.35 if indoors else 1.0))
	var update_vegetation: bool = _environment_timer <= 0.0
	if update_vegetation:
		_environment_timer = 0.2
	else:
		_environment_timer -= delta
	var weights := _season_weights()
	var chunk_manager: Node = GameManager.chunk_manager
	if chunk_manager != null and chunk_manager.get("terrain_material") != null:
		var terrain_material: ShaderMaterial = chunk_manager.terrain_material
		terrain_material.set_shader_parameter("rain_wetness", _wetness)
		terrain_material.set_shader_parameter("season_autumn", weights[2])
		terrain_material.set_shader_parameter("season_winter", weights[3])
		terrain_material.set_shader_parameter("season_summer", weights[1])
	BuildingKit.set_rain_wetness(_wetness)
	var wind: Vector3 = PhysicalWorldSystem.wind_velocity * wind_multiplier()
	var gust: float = 0.85 + wind.length() * 0.11 + _fog_strength * 0.15
	if update_vegetation:
		VegetationKit.apply_environment(wind, gust, weights[2], weights[3])
	var env_node = get_tree().get_first_node_in_group("day_night")
	if env_node == null:
		return
	env_node.set("weather_fog_strength", _fog_strength)
	env_node.set("weather_cloud_cover", 0.92 if kind == "storm" else (0.72 if kind in ["rain", "fog"] else 0.08))
	var e: Environment = env_node.get("env") as Environment
	if e != null and not indoors:
		e.fog_depth_end = lerpf(430.0, 165.0, _fog_strength)

func _season_weights() -> Array[float]:
	var result: Array[float] = [0.0, 0.0, 0.0, 0.0]
	var clock: Node = get_tree().get_first_node_in_group("seasons")
	if clock == null:
		return result
	var index: int = int(clock.get_season_index())
	var progress: float = float(clock.get_season_progress())
	var transition: float = smoothstep(0.78, 1.0, progress)
	result[index] = 1.0 - transition
	result[(index + 1) % 4] = transition
	return result

## Couples visible weather to the hydrology water budget.
func precipitation_multiplier() -> float:
	match kind:
		"rain": return 5.0
		"storm": return 18.0
		"fog": return 0.03
		_: return 0.01

func combat_mult() -> float:
	match kind:
		"storm": return 0.95  # slightly harder to fight
		"fog": return 0.9
		_: return 1.0

func gather_mult() -> float:
	match kind:
		"rain": return 1.05
		"storm": return 0.85
		_: return 1.0
