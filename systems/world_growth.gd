# Light world growth: saplings appear and mature over time (cosmetic + choppable wood later)
extends Node
class_name WorldGrowth

const GROWTH_TICK := 14.0
const SEASON_FACTORS := {"Spring": 1.25, "Summer": 1.0, "Autumn": 0.75, "Winter": 0.35}

var growth_factor: float = 0.15
var _tick: float = 0.0
var _noise: TerrainNoise

func _ready() -> void:
	add_to_group("world_growth")
	_noise = TerrainNoise.new(GameManager.world_seed)
	await get_tree().process_frame
	for i in range(5):
		_spawn_sapling_village()

func _process(delta: float) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	growth_factor = clampf(0.15 + GameManager.game_time_seconds / 480.0 * 0.03, 0.0, 1.2)
	_tick += delta
	if _tick < GROWTH_TICK:
		return
	_tick = 0.0
	# Growing things follow the same weather the rest of the simulation reads:
	# wet ground and spring feed saplings, winter and a regional blight stall them.
	var season := ClimateSystem.get_season_name()
	var blighted := _region_blighted()
	var base := 0.09 + growth_factor * 0.05
	var saplings := get_tree().get_nodes_in_group("sapling")
	for n in saplings:
		if not n.has_method("grow"):
			continue
		var position: Vector3 = (n as Node3D).global_position
		var moisture := _noise.get_moisture(position.x, position.z)
		n.grow(base * growth_multiplier(season, moisture, blighted))
	if saplings.size() < 35 and randf() < 0.4:
		_spawn_sapling_near_player()

static func growth_multiplier(season: String, moisture: float, blighted: bool = false) -> float:
	var season_factor := float(SEASON_FACTORS.get(season, 1.0))
	var moisture_factor := clampf(0.55 + moisture * 1.1, 0.45, 1.35)
	var multiplier := season_factor * moisture_factor
	if blighted:
		multiplier *= 0.25
	return clampf(multiplier, 0.08, 1.7)

func _region_blighted() -> bool:
	if GameManager.player == null:
		return false
	var player_position: Vector3 = GameManager.player.global_position
	var region_id := WorldLifeSimulation.region_id_at(player_position.x, player_position.z)
	if region_id.is_empty():
		return false
	var report: Dictionary = WorldLifeSimulation.get_region_report(region_id)
	var event: Variant = report.get("event", {})
	return event is Dictionary and str(event.get("id", "")) == "blight"

func _spawn_sapling_village() -> void:
	var c: Vector2 = TerrainNoise.VILLAGE_CENTER
	var a := randf() * TAU
	var r := randf_range(26.0, 55.0)
	_spawn_at(c.x + cos(a) * r, c.y + sin(a) * r)

func _spawn_sapling_near_player() -> void:
	var player = GameManager.player
	if player and randf() < 0.7:
		var a := randf() * TAU
		var r := randf_range(12.0, 38.0)
		_spawn_at(player.global_position.x + cos(a) * r, player.global_position.z + sin(a) * r)
	else:
		_spawn_sapling_village()

func _spawn_at(wx: float, wz: float) -> void:
	var h: float = _noise.get_height(wx, wz)
	if h < 1.6 or h > 12.0:
		return
	if _noise.settlement_mask(wx, wz) > 0.05:
		return
	var s := GrowingTree.new()
	var moisture := _noise.get_moisture(wx, wz)
	var temperature := _noise.get_temperature(wx, wz)
	if h > 9.0 and temperature < -0.1:
		s.species = "pine" if randf() < 0.72 else "redwood"
	elif moisture > 0.28:
		s.species = ["willow", "jungle", "broadleaf"][randi_range(0, 2)]
	elif moisture < -0.2:
		s.species = "baobab" if randf() < 0.3 else "cherry"
	else:
		s.species = ["broadleaf", "cherry", "pine", "willow"][randi_range(0, 3)]
	if randf() < 0.025:
		s.species = "redwood" if moisture > -0.1 else "baobab"
	s.position = Vector3(wx, h, wz)
	s.maturity = randf_range(0.05, 0.3)
	get_parent().add_child(s)
