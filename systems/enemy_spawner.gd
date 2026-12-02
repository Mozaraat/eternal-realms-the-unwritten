# Keeps a handful of slimes roaming the countryside around Elyndor.
extends Node3D
class_name EnemySpawner

const SLIME_SCENE = preload("res://scenes/slime.tscn")

@export var max_enemies: int = 24
@export var respawn_delay: float = 22.0
@export var colony_size: int = 4

var noise: TerrainNoise
var _alive: int = 0
const SETTLEMENT_SAFE_RADIUS := 105.0
const COLONY_COUNT := 6
const COLONY_MEMBER_RADIUS := 15.0
const TOPUP_INTERVAL := 8.0
var _topup_timer: float = TOPUP_INTERVAL
const _colors: Array[Color] = [Color(0.32, 0.85, 0.42), Color(0.30, 0.78, 0.85), Color(0.85, 0.78, 0.30), Color(0.78, 0.45, 0.85), Color(0.9, 0.5, 0.35), Color(0.45, 0.85, 0.55)]
var _colonies: Array[Dictionary] = []

func _ready() -> void:
	add_to_group("enemy_spawner")
	noise = TerrainNoise.new(GameManager.world_seed)
	EventBus.entity_died.connect(_on_entity_died)
	_build_colonies()
	for colony_index in range(_colonies.size()):
		for _member in range(mini(colony_size, maxi(max_enemies - _alive, 0))):
			_spawn_into_colony(colony_index)
	print("ENEMY_SPAWNER colonies=%d alive=%d" % [_colonies.size(), _alive])

func _process(delta: float) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	if get_tree().get_first_node_in_group("dungeon_active"):
		return
	_topup_timer -= delta
	if _topup_timer > 0.0:
		return
	_topup_timer = TOPUP_INTERVAL
	for _index in range(mini(2, max_enemies - _alive)):
		_spawn()

func _build_colonies() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("elyndor-slime-colonies:%d" % GameManager.world_seed)
	var home: Vector2 = TerrainNoise.VILLAGE_CENTER
	var attempts := 0
	while _colonies.size() < COLONY_COUNT and attempts < 2200:
		attempts += 1
		var angle := rng.randf_range(0.0, TAU)
		var radius := rng.randf_range(Constants.ROOKIE_SAFE_RADIUS + 14.0, Constants.ROOKIE_SAFE_RADIUS + 78.0)
		var point := home + Vector2(cos(angle), sin(angle)) * radius
		if not _valid_spawn_point(point) or _near_existing_colony(point, 28.0):
			continue
		_colonies.append({"center": point, "alive": 0})

func _near_existing_colony(point: Vector2, clearance: float) -> bool:
	for colony in _colonies:
		if point.distance_to(colony["center"]) < clearance:
			return true
	return false

func _valid_spawn_point(point: Vector2) -> bool:
	if point.x < -240.0 or point.x > 220.0 or point.y < -240.0 or point.y > 200.0:
		return false
	var height: float = noise.get_height(point.x, point.y)
	return height >= 1.8 and height <= 16.0 and noise.settlement_mask(point.x, point.y) <= 0.01 and not _near_any_settlement(point)

func _spawn(near_player: bool = false) -> bool:
	if _alive >= max_enemies or _colonies.is_empty():
		return false
	var chosen := -1
	var smallest_population := 2147483647
	var player_position := TerrainNoise.VILLAGE_CENTER
	if near_player and is_instance_valid(GameManager.player):
		player_position = Vector2(GameManager.player.global_position.x, GameManager.player.global_position.z)
	var nearest_distance := INF
	for index in range(_colonies.size()):
		var colony: Dictionary = _colonies[index]
		if int(colony["alive"]) >= colony_size + 1:
			continue
		if near_player:
			var distance: float = player_position.distance_squared_to(colony["center"])
			if distance < nearest_distance:
				nearest_distance = distance
				chosen = index
		elif int(colony["alive"]) < smallest_population:
			smallest_population = int(colony["alive"])
			chosen = index
	return _spawn_into_colony(chosen) if chosen >= 0 else false

func _spawn_into_colony(colony_index: int) -> bool:
	if _alive >= max_enemies or colony_index < 0 or colony_index >= _colonies.size():
		return false
	var colony: Dictionary = _colonies[colony_index]
	if int(colony["alive"]) >= colony_size + 1:
		return false
	var center: Vector2 = colony["center"]
	for attempt in range(64):
		var a: float = randf() * TAU
		var radius: float = 2.5 if attempt == 0 else randf_range(4.0, COLONY_MEMBER_RADIUS)
		var point := center + Vector2(cos(a), sin(a)) * radius
		if not _valid_spawn_point(point):
			continue
		var s: Slime = SLIME_SCENE.instantiate()
		s.slime_color = _colors[colony_index % _colors.size()]
		s.position = Vector3(point.x, noise.get_height(point.x, point.y) + 0.6, point.y)
		s.set_meta("slime_colony", colony_index)
		add_child(s)
		_alive += 1
		colony["alive"] = int(colony["alive"]) + 1
		return true
	return false

func _near_any_settlement(point: Vector2) -> bool:
	return point.distance_to(TerrainNoise.VILLAGE_CENTER) < SETTLEMENT_SAFE_RADIUS or point.distance_to(TerrainNoise.SPIRE_CENTER) < SETTLEMENT_SAFE_RADIUS
func _on_entity_died(entity: Node) -> void:
	if not entity is Slime or entity.get_parent() != self:
		return
	var colony_index := int(entity.get_meta("slime_colony", -1))
	if colony_index < 0 or colony_index >= _colonies.size():
		return
	_alive = maxi(_alive - 1, 0)
	_colonies[colony_index]["alive"] = maxi(int(_colonies[colony_index]["alive"]) - 1, 0)
	get_tree().create_timer(respawn_delay).timeout.connect(func() -> void:
		if is_inside_tree() and colony_index >= 0 and colony_index < _colonies.size():
			_spawn_into_colony(colony_index))
