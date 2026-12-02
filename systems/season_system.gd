extends Node
class_name SeasonClock

## One authoritative season clock for the shared Mortal World. All gameplay
## systems (climate, gathering, fishing, farming and ecology) read this clock.

signal season_changed(season: String)

const SEASONS := ["Spring", "Summer", "Autumn", "Winter"]
const SEASON_LENGTH := 900.0
const WORLD_SECTION := "environment"
const WORLD_KEY := "season_clock"

var season_index: int = 0
var season_time: float = 0.0
var _restored: bool = false
var _save_timer: float = 0.0
var _sync_timer: float = 0.0

func _ready() -> void:
	add_to_group("seasons")
	# Safe offline: MultiplayerAPI always exists; peer may not.
	if multiplayer != null and multiplayer.has_signal("peer_connected"):
		if not multiplayer.peer_connected.is_connected(_on_peer_connected):
			multiplayer.peer_connected.connect(_on_peer_connected)
	call_deferred("_restore_shared_season")

func _process(delta: float) -> void:
	if not _restored:
		_restore_shared_season()
		if not _restored:
			return
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	# A multiplayer client never advances the calendar independently.
	if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
		return
	season_time += delta
	var changed := false
	while season_time >= SEASON_LENGTH:
		season_time -= SEASON_LENGTH
		season_index = (season_index + 1) % SEASONS.size()
		changed = true
		season_changed.emit(current())
		EventBus.toast.emit("Season changes: %s" % current(), "scene")
		EventBus.activity.emit("It is now %s" % current(), "world")
	if changed:
		_persist_shared_season()
		if MMORPGNetwork.is_online():
			rpc("_receive_season_clock", season_index, season_time)
	_save_timer += delta
	if _save_timer >= 30.0:
		_save_timer = 0.0
		_persist_shared_season()
	_sync_timer += delta
	if MMORPGNetwork.is_online() and _sync_timer >= 5.0:
		_sync_timer = 0.0
		rpc("_receive_season_clock", season_index, season_time)

func _restore_shared_season() -> void:
	if _restored or not is_instance_valid(MMORPGWorldState):
		return
	if WorldDeploymentGuard.production_mode and not MMORPGWorldState.central_hydration_complete:
		return
	var saved: Variant = MMORPGWorldState.get_world_value(WORLD_SECTION, WORLD_KEY, {})
	if saved is Dictionary:
		from_save(saved)
	_restored = true
	if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
		# The server's next reliable clock snapshot corrects any local fallback.
		return
	_persist_shared_season()

func _persist_shared_season() -> void:
	if not _restored or not MMORPGNetwork.is_authority():
		return
	MMORPGWorldState.set_world_value(WORLD_SECTION, WORLD_KEY, to_save())

func _on_peer_connected(peer_id: int) -> void:
	if MMORPGNetwork.is_authority() and MMORPGNetwork.is_online():
		rpc_id(peer_id, "_receive_season_clock", season_index, season_time)

@rpc("authority", "call_remote", "reliable")
func _receive_season_clock(index: int, elapsed: float) -> void:
	if MMORPGNetwork.is_authority():
		return
	var safe_index := posmod(index, SEASONS.size())
	var safe_elapsed := clampf(elapsed, 0.0, SEASON_LENGTH - 0.001)
	var changed := safe_index != season_index
	season_index = safe_index
	season_time = safe_elapsed
	_restored = true
	if changed:
		season_changed.emit(current())

func current() -> String:
	return SEASONS[clampi(season_index, 0, SEASONS.size() - 1)]

func get_season_index() -> int:
	return clampi(season_index, 0, SEASONS.size() - 1)

func get_season_progress() -> float:
	return clampf(season_time / SEASON_LENGTH, 0.0, 1.0)

func gather_mult() -> float:
	match current():
		"Spring": return 1.15
		"Summer": return 1.05
		"Autumn": return 1.20
		"Winter": return 0.75
	return 1.0

func fish_mult() -> float:
	match current():
		"Spring": return 1.1
		"Summer": return 1.0
		"Autumn": return 0.95
		"Winter": return 0.7
	return 1.0

func enemy_spawn_mult() -> float:
	match current():
		"Winter": return 1.25
		"Autumn": return 1.1
		_: return 1.0

func to_save() -> Dictionary:
	return {"version": 1, "season_index": season_index, "season_time": season_time}

func from_save(data: Dictionary) -> void:
	season_index = posmod(int(data.get("season_index", 0)), SEASONS.size())
	season_time = fposmod(maxf(0.0, float(data.get("season_time", 0.0))), SEASON_LENGTH)
