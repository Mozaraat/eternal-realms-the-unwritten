# GameManager - Central state and lifecycle
extends Node

enum GameState { MENU, PLAYING, PAUSED, DEAD }

# Stay on MENU until the player is in the world. Autoload systems gate work on PLAYING.
var current_state: GameState = GameState.MENU
var player: CharacterBody3D = null
var chunk_manager: Node = null
var world_seed: int = 42
var pending_load_game: bool = false
var pending_new_game_save: bool = false

# Time system (for aging)
var game_time_seconds: float = 0.0
var time_scale: float = 1.0  # 1 real second = 1 game second at scale 1

# UI panels take a lock so the player stops moving/attacking.
# Mouse is visible while any lock is held; captured when free (during PLAYING).
var _ui_locks: int = 0
var input_locked: bool:
	get:
		return _ui_locks > 0 or current_state == GameState.DEAD

func _ready() -> void:
	print("[GameManager] Initialized - Eternal Realms Foundation")
	current_state = GameState.MENU
	player = null
	_ui_locks = 0

func _process(delta: float) -> void:
	if current_state == GameState.PLAYING:
		game_time_seconds += delta * time_scale

## Ground height from the live world (includes erosion/road edits). A fresh
## TerrainNoise lacks that state, so spawns from one can be buried or float.
func ground_height(x: float, z: float) -> float:
	if is_instance_valid(chunk_manager) and chunk_manager.has_method("get_height"):
		return float(chunk_manager.get_height(x, z))
	return TerrainNoise.new(world_seed).get_height(x, z)

func spawn_position(lift: float = 0.4) -> Vector3:
	var sp: Vector2 = Constants.SPAWN_XZ
	return Vector3(sp.x, ground_height(sp.x, sp.y) + lift, sp.y)

func register_player(p: CharacterBody3D) -> void:
	assert(p != null, "cannot register a missing player")
	player = p
	_ui_locks = 0
	current_state = GameState.PLAYING
	_sync_mouse_for_ui()
	print("[GameManager] Player registered")

func unregister_player(expected: CharacterBody3D = null) -> void:
	if expected != null and player != expected:
		return
	player = null
	chunk_manager = null
	_ui_locks = 0
	current_state = GameState.MENU
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func return_to_menu() -> void:
	unregister_player()

func can_open_ui() -> bool:
	return current_state == GameState.PLAYING and _ui_locks == 0

func push_ui_lock() -> void:
	_ui_locks += 1
	_sync_mouse_for_ui()

func pop_ui_lock() -> void:
	_ui_locks = maxi(_ui_locks - 1, 0)
	_sync_mouse_for_ui()

## Clear stuck locks (e.g. panel closed without pop). Safe to call from Esc.
func force_clear_ui_locks() -> void:
	_ui_locks = 0
	_sync_mouse_for_ui()

func _sync_mouse_for_ui() -> void:
	if current_state != GameState.PLAYING:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		return
	if _ui_locks > 0:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func set_dead() -> void:
	current_state = GameState.DEAD
	if UIStack:
		UIStack.close_all()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func get_game_time_years() -> float:
	# Rough conversion for prototyping. Tune later.
	# 1 real second = 0.0001 game years -> ~1 real hour = 0.36 game years
	return game_time_seconds * 0.0001
