# Procedural ambience beds. Small looping WAVs are generated at runtime, so the
# world has audible atmosphere without requiring external copyrighted assets.
extends Node
class_name AudioDirector

var _players: Dictionary = {}
var _current: String = ""
var _fade_tweens: Dictionary = {}
var _detect_t: float = 0.0
var _weather_node: Node = null
var _sample_cache: Dictionary = {}
var _spatial_oneshots: Array[AudioStreamPlayer3D] = []
const SPATIAL_ONESHOT_LIMIT: int = 20
const SURFACE_ALIASES: Dictionary = {
	"rock": "stone", "masonry": "stone", "concrete": "stone",
	"timber": "wood", "plank": "wood", "bark": "wood",
	"iron": "metal", "copper": "metal", "steel": "metal",
	"dirt": "soil", "sand": "soil", "mud": "soil", "earth": "soil",
	"foliage": "grass", "leaves": "grass", "plant": "grass",
	"water": "water", "liquid": "water", "swim": "water",
	"skin": "flesh", "bone": "flesh", "body": "flesh", "enemy": "flesh",
}

## Creates missing category buses without disturbing user-authored bus settings.
func ensure_audio_buses() -> void:
	for name in ["Music", "SFX", "Ambience", "UI"]:
		var idx: int = AudioServer.get_bus_index(name)
		if idx < 0:
			idx = AudioServer.bus_count
			AudioServer.add_bus()
			AudioServer.set_bus_name(idx, name)
		if AudioServer.get_bus_send(idx) != "Master":
			AudioServer.set_bus_send(idx, "Master")

func set_bus_volume_db(bus_name: String, volume_db: float) -> void:
	ensure_audio_buses()
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, clampf(volume_db, -80.0, 24.0))

func get_bus_volume_db(bus_name: String) -> float:
	var idx: int = AudioServer.get_bus_index(bus_name)
	return AudioServer.get_bus_volume_db(idx) if idx >= 0 else 0.0

func set_bus_muted(bus_name: String, muted: bool) -> void:
	ensure_audio_buses()
	var idx: int = AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_mute(idx, muted)

func is_bus_muted(bus_name: String) -> bool:
	var idx: int = AudioServer.get_bus_index(bus_name)
	return AudioServer.is_bus_mute(idx) if idx >= 0 else false

func _ready() -> void:
	add_to_group("audio")
	ensure_audio_buses()
	for id in ["village", "wilds", "night", "boss", "dungeon", "rain"]:
		var p := AudioStreamPlayer.new()
		p.bus = "Music" if id == "boss" else "Ambience"
		p.volume_db = -24.0
		add_child(p)
		_players[id] = p
		_assign_ambience(p, id)
	_current = "village"
	_players["village"].play()

func _is_listener_indoors() -> bool:
	if get_tree().get_first_node_in_group("dungeon_active") != null:
		return true
	if get_tree().get_first_node_in_group("indoor") != null:
		return true
	var p: Variant = GameManager.player
	if p is Node3D:
		if p.get("in_dungeon") == true or p.get("inside_cave") == true:
			return true
		for group_name in ["indoors", "interior"]:
			if p.get(group_name) == true:
				return true
	return false

func _process(delta: float) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	# Scene detection walks several groups and enemy distances. Twice a second is
	# imperceptible for a music bed, so it no longer runs every frame.
	_detect_t -= delta
	if _detect_t <= 0.0:
		_detect_t = 0.5
		_weather_node = get_tree().get_first_node_in_group("weather")
		var want: String = _detect()
		if want != _current:
			_crossfade(_current, want)
			_current = want
	var raining: bool = _weather_node != null and is_instance_valid(_weather_node) and str(_weather_node.get("kind")) in ["rain", "storm"]
	# Dungeons/caves and buildings shelter the listener; weather should not be
	# doubled by an outdoor rain bed while the local ambience is active.
	if _is_listener_indoors():
		raining = false
	var rp: AudioStreamPlayer = _players["rain"]
	if raining and not rp.playing:
		rp.volume_db = -29.0
		rp.play()
	elif not raining and rp.playing:
		rp.stop()

func _detect() -> String:
	var p = GameManager.player
	if p == null:
		return "village"
	if get_tree().get_first_node_in_group("dungeon_active"):
		return "dungeon"
	for e in get_tree().get_nodes_in_group("enemy"):
		if e is Node3D and e.get("is_boss") and bool(e.is_boss) and p.global_position.distance_to(e.global_position) < 28.0:
			return "boss"
	var dn = get_tree().get_first_node_in_group("day_night")
	if dn and not bool(dn.is_day):
		return "night"
	var d: float = Vector2(p.global_position.x, p.global_position.z).distance_to(TerrainNoise.VILLAGE_CENTER)
	return "village" if d < 40.0 else "wilds"

func _crossfade(from_id: String, to_id: String) -> void:
	if _players.has(to_id):
		var incoming: AudioStreamPlayer = _players[to_id]
		incoming.volume_db = -42.0
		if not incoming.playing:
			incoming.play()
			_fade_volume(to_id, -23.0, 1.8, false)
	if _players.has(from_id):
		_fade_volume(from_id, -42.0, 1.8, true)
	EventBus.activity.emit("Ambience shifts: %s" % to_id, "world")

func _fade_volume(id: String, target_db: float, duration: float, stop_after: bool) -> void:
	if _fade_tweens.has(id) and is_instance_valid(_fade_tweens[id]):
		_fade_tweens[id].kill()
	var player: AudioStreamPlayer = _players[id]
	var tw: Tween = create_tween()
	_fade_tweens[id] = tw
	tw.tween_property(player, "volume_db", target_db, duration).set_trans(Tween.TRANS_SINE)
	if stop_after:
		tw.tween_callback(player.stop)

func _assign_ambience(player: AudioStreamPlayer, id: String) -> void:
	const RATE: int = 22050
	const SECONDS: int = 4
	var bytes := PackedByteArray()
	bytes.resize(RATE * SECONDS * 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) ^ absi(id.hash())
	var brown_l: float = 0.0
	var brown_r: float = 0.0
	var previous_l: float = 0.0
	var previous_r: float = 0.0
	for i in range(RATE * SECONDS):
		var t: float = float(i) / float(RATE)
		var white_l: float = rng.randf_range(-1.0, 1.0)
		var white_r: float = rng.randf_range(-1.0, 1.0)
		brown_l = brown_l * 0.985 + white_l * 0.015
		brown_r = brown_r * 0.985 + white_r * 0.015
		var wind_l: float = brown_l * 2.4 + sin(TAU * 0.17 * t) * 0.012
		var wind_r: float = brown_r * 2.4 + sin(TAU * 0.13 * t + 1.7) * 0.012
		var left: float = wind_l * 0.35
		var right: float = wind_r * 0.35
		var high_l: float = white_l - previous_l
		var high_r: float = white_r - previous_r
		previous_l = white_l
		previous_r = white_r
		match id:
			"wilds":
				left += brown_l * 0.65
				right += brown_r * 0.65
				var bird_time: float = fmod(t, 2.0)
				var bird_env: float = 0.0
				for start in [0.24, 0.48, 0.71]:
					var local_t: float = bird_time - start
					if local_t >= 0.0 and local_t < 0.16:
						bird_env += sin(PI * local_t / 0.16) * (1.0 - local_t / 0.16)
				var bird: float = sin(TAU * (1750.0 * bird_time + 820.0 * bird_time * bird_time)) * bird_env * 0.055
				left += bird * 0.8
				right += bird
				var insect: float = maxf(0.0, sin(TAU * 4300.0 * t)) * (0.5 + 0.5 * sin(TAU * 17.0 * t))
				left += insect * high_l * 0.018
				right += insect * high_r * 0.018
			"village":
				left += brown_l * 0.7 + sin(TAU * 118.0 * t) * 0.008
				right += brown_r * 0.7 + sin(TAU * 121.0 * t + 0.4) * 0.008
				var bell_time: float = t - 0.72
				if bell_time >= 0.0:
					var bell_env: float = exp(-bell_time * 2.8)
					var bell: float = (sin(TAU * 698.0 * t) * 0.06 + sin(TAU * 1047.0 * t) * 0.025 + sin(TAU * 1396.0 * t) * 0.012) * bell_env
					left += bell * 0.7
					right += bell
			"night":
				left += brown_l * 0.45
				right += brown_r * 0.45
				var cricket_gate: float = 0.5 + 0.5 * sin(TAU * 7.0 * t)
				var cricket: float = maxf(0.0, sin(TAU * 3900.0 * t)) * cricket_gate
				left += cricket * high_l * 0.032
				right += cricket * high_r * 0.032
				var owl_time: float = t - 2.55
				if owl_time >= 0.0 and owl_time < 0.7:
					var owl: float = sin(TAU * (310.0 * owl_time - 35.0 * owl_time * owl_time)) * sin(PI * owl_time / 0.7) * 0.045
					left += owl
					right += owl * 0.85
			"rain":
				left += high_l * 0.24 + brown_l * 0.9
				right += high_r * 0.24 + brown_r * 0.9
				for drop_time in [0.19, 0.63, 1.37, 2.08, 2.79, 3.46]:
					var local_t: float = t - drop_time
					if local_t >= 0.0 and local_t < 0.055:
						var drop: float = sin(TAU * (950.0 + float(drop_time * 1000.0) * local_t) * local_t) * exp(-local_t * 75.0) * 0.06
						left += drop
						right += drop * 0.75
			"dungeon":
				left += brown_l * 1.1
				right += brown_r * 1.1
				for drip_time in [0.37, 1.62, 2.83]:
					var local_t: float = t - drip_time
					if local_t >= 0.0 and local_t < 0.5:
						var drip: float = sin(TAU * (1260.0 * local_t - 900.0 * local_t * local_t)) * exp(-local_t * 12.0) * 0.12
						left += drip * 0.65
						right += drip
			"boss":
				var beat: float = fmod(t, 0.8)
				var drum: float = sin(TAU * (58.0 * beat - 18.0 * beat * beat)) * exp(-beat * 9.0) * 0.18
				left += brown_l * 0.8 + drum
				right += brown_r * 0.8 + drum
		var fade: float = minf(minf(t, SECONDS - t) * 30.0, 1.0)
		var amplitude: float = 0.12
		bytes.encode_s16(i * 4, int(clampf(left * amplitude * fade, -1.0, 1.0) * 32767.0))
		bytes.encode_s16(i * 4 + 2, int(clampf(right * amplitude * fade, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = true
	wav.data = bytes
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = RATE * SECONDS
	player.stream = wav


## Material-aware compatibility entry point (stone, wood, metal, soil, grass,
## water, flesh). Existing hit_* SFX names remain accepted by play_sfx().
func play_surface_sfx(surface: StringName, volume_db: float = -12.0, world_position: Vector3 = Vector3.INF) -> void:
	var key: String = String(surface).to_lower().strip_edges()
	key = SURFACE_ALIASES.get(key, key)
	if key.is_empty():
		return
	play_sfx("hit_%s" % key, volume_db, world_position)

## SOUND_EFFECT is always cached: repeated playback never regenerates PCM.
func play_sfx(kind: String, volume_db: float = -12.0, world_position: Vector3 = Vector3.INF) -> void:
	ensure_audio_buses()
	var variant: int = 0
	if world_position.is_finite():
		variant = absi(int(world_position.x * 17.0 + world_position.y * 31.0 + world_position.z * 47.0)) % 3
		var priority: float = volume_db
		if _spatial_oneshots.size() >= SPATIAL_ONESHOT_LIMIT:
			_spatial_oneshots = _spatial_oneshots.filter(is_instance_valid)
			if _spatial_oneshots.size() >= SPATIAL_ONESHOT_LIMIT:
				var weakest: AudioStreamPlayer3D = null
				var weakest_score: float = INF
				for active in _spatial_oneshots:
					var distance: float = active.global_position.distance_to(world_position)
					var score: float = active.volume_db + minf(distance * 0.15, 10.0)
					if score < weakest_score:
						weakest_score = score
						weakest = active
				if priority <= weakest_score:
					return
				weakest.stop()
		var stream: AudioStreamWAV = _cached_impact(kind, variant)
		if stream == null:
			return
		var spatial_player := AudioStreamPlayer3D.new()
		spatial_player.max_distance = 22.0
		spatial_player.unit_size = 5.0
		spatial_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		spatial_player.bus = "SFX"
		spatial_player.volume_db = volume_db
		spatial_player.stream = stream
		add_child(spatial_player)
		spatial_player.global_position = world_position
		_spatial_oneshots.append(spatial_player)
		spatial_player.finished.connect(_release_spatial.bind(spatial_player))
		spatial_player.play()
		return
	var stream: AudioStreamWAV = _cached_impact(kind, 0)
	if stream == null:
		return
	var player := AudioStreamPlayer.new()
	player.bus = "UI" if String(kind).begins_with("ui") else "SFX"
	player.volume_db = volume_db
	player.stream = stream
	add_child(player)
	player.finished.connect(player.queue_free)
	player.play()

func _release_spatial(player: AudioStreamPlayer3D) -> void:
	_spatial_oneshots.erase(player)
	if is_instance_valid(player):
		player.queue_free()

func _cached_impact(kind: String, variant: int) -> AudioStreamWAV:
	var cache_key: String = "%s:%d" % [kind, variant]
	if _sample_cache.has(cache_key):
		return _sample_cache[cache_key]
	var stream: AudioStreamWAV = _make_impact(kind, variant)
	_sample_cache[cache_key] = stream
	return stream

func _make_impact(kind: String, variant: int = 0) -> AudioStreamWAV:
	var sample_rate := 22050
	var seconds: float = 0.12
	match kind:
		"swing": seconds = 0.18
		"hit_metal", "parry": seconds = 0.32
		"hit_flesh", "hit_soil", "hit_grass", "hit_water": seconds = 0.28
		"loot": seconds = 0.22
		"ui": seconds = 0.055
	var n: int = maxi(int(sample_rate * seconds), 32)
	var data := PackedByteArray()
	data.resize(n * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = absi(kind.hash()) ^ (variant * 104729)
	var noise: float = 0.0
	for i in range(n):
		var t: float = float(i) / float(sample_rate)
		var progress: float = float(i) / float(n)
		var white: float = rng.randf_range(-1.0, 1.0)
		noise = lerpf(noise, white, 0.32)
		var envelope: float = exp(-progress * 6.0)
		var sample: float = 0.0
		match kind:
			"swing":
				envelope = sin(PI * progress) * (1.0 - progress)
				sample = noise * 0.52 + sin(TAU * 210.0 * t) * 0.035
			"hit", "hit_flesh", "hurt":
				sample = sin(TAU * (82.0 if kind != "hurt" else 64.0) * t) * 0.42 + noise * 0.34
			"hit_stone":
				sample = noise * 0.48 + sin(TAU * 1180.0 * t) * 0.12 + sin(TAU * 1730.0 * t) * 0.05
			"hit_wood":
				sample = sin(TAU * 246.0 * t) * 0.28 + sin(TAU * 590.0 * t) * 0.1 + noise * 0.22
			"hit_bone":
				sample = sin(TAU * 430.0 * t) * 0.17 + sin(TAU * 910.0 * t) * 0.08 + noise * 0.2
			"hit_soil":
				envelope = exp(-progress * 8.0)
				sample = noise * 0.45 + sin(TAU * (96.0 - progress * 25.0) * t) * 0.16
			"hit_grass":
				envelope = sin(PI * progress) * (1.0 - progress)
				sample = white * 0.25 + sin(TAU * 340.0 * t) * 0.05
			"hit_water":
				envelope = sin(PI * minf(progress * 4.0, 1.0)) * exp(-progress * 5.0)
				sample = white * 0.22 + sin(TAU * (520.0 * t + 1600.0 * t * t)) * 0.16
			"hit_flesh":
				sample = sin(TAU * (94.0 - progress * 20.0) * t) * 0.38 + noise * 0.24
			"hit_metal", "parry":
				sample = sin(TAU * 810.0 * t) * 0.18 + sin(TAU * 1327.0 * t) * 0.12 + sin(TAU * 2140.0 * t) * 0.07 + noise * 0.25
			"ui":
				envelope = sin(PI * progress)
				sample = sin(TAU * 520.0 * t) * 0.12
			"loot":
				envelope = sin(PI * progress) * exp(-progress * 1.4)
				sample = sin(TAU * 660.0 * t) * 0.16 + sin(TAU * 990.0 * t) * 0.09
			_:
				sample = sin(TAU * 200.0 * t) * 0.22 + noise * 0.08
		var value: int = clampi(int(sample * envelope * 32767.0), -32768, 32767)
		data.encode_s16(i * 2, value)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = sample_rate
	wav.stereo = false
	wav.data = data
	return wav
