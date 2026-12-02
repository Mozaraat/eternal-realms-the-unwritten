# Living overworld threat: keeps hostile bands around the travelling player and
# grows monster dens that spread across the map until the player clears them.
# BossDirector still owns authored bosses and scripted arrivals; this director
# owns the ordinary danger of leaving the road.
extends Node3D
class_name OverworldThreatDirector

const MONSTER_SCENE = preload("res://scenes/monster.tscn")

const ENCOUNTER_INTERVAL := 5.0
const DESPAWN_INTERVAL := 12.0
const TERRITORY_INTERVAL := 18.0
const NEAR_RADIUS := 130.0
const DESPAWN_RADIUS := 240.0
const ACTIVE_CAP := 30
const MAX_TERRITORIES := 22
const TERRITORIES_PER_REGION := 4
const TERRITORY_SPAWN_RADIUS := 18.0
const BROOD_GESTATION := 126.0
const BROOD_MIN_STRENGTH := 3
const BROOD_MAX_PER_DEN := 4
const SAVE_KEY := "threat_territories_v1"
# Index 0 is unused so the danger tier reads directly.
const NEARBY_TARGET := [0, 3, 4, 6, 8, 10, 12]

var noise: TerrainNoise
var _species: Dictionary = {}
var _territories: Array[Dictionary] = []
var _next_territory_id := 1
var _last_region_id := ""
var _region_timer := 0.0
var _seen_species: Dictionary = {}
var _encounter_timer := 1.5
var _despawn_timer := 8.0
var _territory_timer := 6.0
var _announce_cooldown := 0.0
var _spawn_serial := 0

func _ready() -> void:
	add_to_group("threat_director")
	noise = TerrainNoise.new(GameManager.world_seed)
	_build_species_catalog()
	EventBus.entity_died.connect(_on_entity_died)
	_load_territories()
	if not WorldLifeSimulation.regional_security_funded.is_connected(_on_regional_security_funded):
		WorldLifeSimulation.regional_security_funded.connect(_on_regional_security_funded)
	# Far-away dens still exert pressure even though their bodies stay unloaded.
	_publish_regional_threat()

func _build_species_catalog() -> void:
	_species = {
		"slime": {"name": "Slime", "hp": 42.0, "damage": 7.0, "color": Color(0.32, 0.82, 0.45), "speed": 2.6, "aggro": 13.0, "leash": 30.0, "pack": [2, 4], "tier": [1, 2], "xp": 0.3, "gold": [2, 7]},
		"grey_wolf": {"name": "Grey Wolf", "hp": 55.0, "damage": 11.0, "color": Color(0.42, 0.42, 0.48), "speed": 4.9, "aggro": 17.0, "leash": 48.0, "pack": [2, 4], "tier": [1, 5], "xp": 0.55, "gold": [3, 12]},
		"bandit": {"name": "Road Bandit", "hp": 70.0, "damage": 14.0, "color": Color(0.45, 0.28, 0.22), "speed": 4.0, "aggro": 16.0, "leash": 42.0, "pack": [2, 3], "tier": [1, 4], "xp": 0.65, "gold": [6, 18]},
		"night_wisp": {"name": "Night Wisp", "hp": 40.0, "damage": 13.0, "color": Color(0.45, 0.7, 1.0), "speed": 3.8, "aggro": 18.0, "leash": 46.0, "pack": [2, 3], "tier": [2, 6], "xp": 0.7, "gold": [4, 14]},
		"fungal_stalker": {"name": "Fungal Stalker", "hp": 82.0, "damage": 15.0, "color": Color(0.42, 0.58, 0.32), "speed": 3.2, "aggro": 16.0, "leash": 40.0, "pack": [2, 3], "tier": [2, 5], "xp": 0.7, "gold": [5, 15]},
		"grave_hound": {"name": "Grave Hound", "hp": 88.0, "damage": 17.0, "color": Color(0.34, 0.3, 0.38), "speed": 4.8, "aggro": 18.0, "leash": 50.0, "pack": [2, 3], "tier": [2, 6], "xp": 0.8, "gold": [6, 18]},
		"frost_lynx": {"name": "Frost Lynx", "hp": 92.0, "damage": 18.0, "color": Color(0.55, 0.76, 0.9), "speed": 5.0, "aggro": 18.0, "leash": 48.0, "pack": [1, 2], "tier": [2, 6], "xp": 0.85, "gold": [8, 20]},
		"cinder_hound": {"name": "Cinder Hound", "hp": 98.0, "damage": 20.0, "color": Color(0.75, 0.28, 0.16), "speed": 4.9, "aggro": 19.0, "leash": 52.0, "pack": [2, 3], "tier": [3, 6], "xp": 0.9, "gold": [9, 22]},
		"reef_crab": {"name": "Reef Crab", "hp": 86.0, "damage": 15.0, "color": Color(0.25, 0.62, 0.68), "speed": 2.7, "aggro": 14.0, "leash": 34.0, "pack": [2, 4], "tier": [2, 5], "xp": 0.6, "gold": [4, 13]},
		"abyss_mantis": {"name": "Abyss Mantis", "hp": 105.0, "damage": 20.0, "color": Color(0.3, 0.5, 0.35), "speed": 4.6, "aggro": 19.0, "leash": 50.0, "pack": [1, 2], "tier": [3, 6], "xp": 0.95, "gold": [10, 24]},
		"stone_crawler": {"name": "Stone Crawler", "hp": 120.0, "damage": 19.0, "color": Color(0.5, 0.45, 0.35), "speed": 3.0, "aggro": 16.0, "leash": 44.0, "pack": [2, 3], "tier": [3, 6], "xp": 0.9, "gold": [8, 22]},
		"ash_imp": {"name": "Ash Imp", "hp": 74.0, "damage": 18.0, "color": Color(0.7, 0.36, 0.2), "speed": 4.4, "aggro": 17.0, "leash": 44.0, "pack": [2, 4], "tier": [3, 6], "xp": 0.8, "gold": [7, 19]},
		"spore_moth": {"name": "Spore Moth", "hp": 62.0, "damage": 14.0, "color": Color(0.62, 0.52, 0.78), "speed": 3.6, "aggro": 16.0, "leash": 42.0, "pack": [2, 4], "tier": [2, 5], "xp": 0.6, "gold": [4, 14]},
		"prism_stalker": {"name": "Prism Stalker", "hp": 110.0, "damage": 21.0, "color": Color(0.55, 0.7, 0.85), "speed": 4.7, "aggro": 19.0, "leash": 50.0, "pack": [1, 2], "tier": [4, 6], "xp": 1.0, "gold": [12, 26]},
		"bronze_sentinel": {"name": "Bronze Sentinel", "hp": 160.0, "damage": 23.0, "color": Color(0.66, 0.5, 0.28), "speed": 3.2, "aggro": 18.0, "leash": 48.0, "pack": [1, 2], "tier": [4, 6], "xp": 1.2, "gold": [14, 30]},
		"ember_wyrm": {"name": "Ember Wyrm", "hp": 150.0, "damage": 26.0, "color": Color(0.8, 0.3, 0.14), "speed": 3.6, "aggro": 21.0, "leash": 56.0, "pack": [1, 1], "tier": [4, 6], "xp": 1.3, "gold": [18, 36]},
		"drowned_guard": {"name": "Drowned Guard", "hp": 130.0, "damage": 22.0, "color": Color(0.24, 0.46, 0.52), "speed": 3.4, "aggro": 18.0, "leash": 48.0, "pack": [2, 3], "tier": [3, 6], "xp": 1.0, "gold": [10, 24]},
		"tide_serpent": {"name": "Tide Serpent", "hp": 190.0, "damage": 28.0, "color": Color(0.15, 0.45, 0.55), "speed": 3.8, "aggro": 22.0, "leash": 58.0, "pack": [1, 1], "tier": [4, 6], "xp": 1.4, "gold": [22, 44]},
		"rootbound_guardian": {"name": "Rootbound Guardian", "hp": 170.0, "damage": 24.0, "color": Color(0.35, 0.5, 0.28), "speed": 3.1, "aggro": 18.0, "leash": 46.0, "pack": [1, 2], "tier": [4, 6], "xp": 1.3, "gold": [16, 34]},
		"void_jelly": {"name": "Void Jelly", "hp": 145.0, "damage": 25.0, "color": Color(0.35, 0.28, 0.55), "speed": 2.9, "aggro": 20.0, "leash": 50.0, "pack": [1, 2], "tier": [5, 6], "xp": 1.5, "gold": [20, 40]}
	}

func _process(delta: float) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	# The shared world is server-authoritative for monster life, matching BossDirector.
	if MMORPGNetwork.is_online() and not multiplayer.is_server():
		return
	if get_tree().get_first_node_in_group("dungeon_active"):
		return
	var player: Node3D = GameManager.player as Node3D
	if player == null or not is_instance_valid(player):
		return
	_announce_cooldown = maxf(_announce_cooldown - delta, 0.0)
	var point := Vector2(player.global_position.x, player.global_position.z)
	# Region lookup builds and deep-copies a geography record; a border crossing
	# only needs to be noticed twice a second.
	_region_timer -= delta
	if _region_timer <= 0.0:
		_region_timer = 0.5
		var region_id := WorldGeography.region_id_at(point.x, point.y)
		if region_id != _last_region_id:
			_last_region_id = region_id
			_on_region_changed(region_id, point)

	_encounter_timer -= delta
	if _encounter_timer <= 0.0:
		_encounter_timer = ENCOUNTER_INTERVAL + randf() * 2.0
		_maintain_pressure(player, point)
	_despawn_timer -= delta
	if _despawn_timer <= 0.0:
		_despawn_timer = DESPAWN_INTERVAL
		_despawn_strays(player)
	_territory_timer -= delta
	if _territory_timer <= 0.0:
		_territory_timer = TERRITORY_INTERVAL
		_grow_territories(player, point)
		_publish_regional_threat()

func _on_region_changed(region_id: String, point: Vector2) -> void:
	var danger: Dictionary = WorldGeography.difficulty_at(point.x, point.y)
	var tier := int(danger.get("tier", 1))
	var region_name := str(danger.get("region", "The Uncharted Wilds"))
	var existing := _region_territory_count(region_id)
	var wanted := clampi(2 + int(tier / 3.0), 2, 3)
	if existing < wanted:
		_seed_region_territories(region_id, point, tier, wanted - existing)
	if tier >= 2 and _announce_cooldown <= 0.0:
		var tone := "warning" if tier >= 4 else "info"
		var levels: Array = danger.get("levels", [1, 6])
		var compare := ""
		if int(levels[0]) >= PlayerData.level + 5:
			compare = "  ·  ABOVE YOUR LEVEL"
		elif int(levels[1]) <= PlayerData.level - 5:
			compare = "  ·  trivial for you now"
		EventBus.toast.emit("%s  •  %s  •  %s — %s%s" % [region_name, str(danger.get("name", "Danger")), str(danger.get("level_text", "")), _region_species_text(region_id, tier), compare], tone)
		_announce_cooldown = 6.0

func _region_species_text(region_id: String, tier: int) -> String:
	var names := PackedStringArray()
	for species_id in _species_for_region(region_id, tier).slice(0, 3):
		names.append(str(_species[species_id].get("name", species_id)))
	if names.is_empty():
		return "hostiles roam"
	return ", ".join(names) + " stalk the wilds"

func _maintain_pressure(player: Node3D, point: Vector2) -> void:
	if _near_settlement(point, 64.0):
		return
	var danger: Dictionary = WorldGeography.difficulty_at(point.x, point.y)
	var tier := clampi(int(danger.get("tier", 1)), 1, 6)
	var target := int(NEARBY_TARGET[tier])
	var nearby := _hostiles_near(point, NEAR_RADIUS)
	if nearby >= target:
		return
	var room: int = ACTIVE_CAP - _director_child_count()
	if room <= 0:
		return
	var species_id := _pick_species(tier, point)
	if species_id == "":
		return
	var pack_range: Array = _species[species_id].get("pack", [1, 2])
	var pack_size := randi_range(int(pack_range[0]), int(pack_range[1]))
	pack_size = mini(pack_size, target - nearby)
	pack_size = mini(pack_size, room)
	var region_id := WorldGeography.region_id_at(point.x, point.y)
	var territory_id := _nearest_territory_id(point, 220.0)
	for _index in range(pack_size):
		var spawn_point := _find_encounter_point(player, point)
		if spawn_point == Vector2.INF:
			break
		_spawn_species(species_id, spawn_point, tier, region_id, territory_id)

func _grow_territories(player: Node3D, point: Vector2) -> void:
	var player_distance := INF
	for territory in _territories.duplicate():
		var center: Vector2 = territory["center"]
		player_distance = center.distance_to(point)
		if player_distance > 280.0:
			continue
		# A patrol funded through governance or a commission pins this den down.
		if Time.get_unix_time_from_system() < int(territory.get("patrol_until", 0)):
			continue
		territory["strength"] = mini(int(territory["strength"]) + 1, 8)
		if player_distance <= 210.0:
			_spawn_territory_member(territory)
			if int(territory["strength"]) >= BROOD_MIN_STRENGTH and int(territory.get("births", 0)) < BROOD_MAX_PER_DEN:
				territory["brood"] = float(territory.get("brood", 0.0)) + TERRITORY_INTERVAL
				if float(territory["brood"]) >= BROOD_GESTATION:
					if _birth_from_territory(territory):
						territory["brood"] = 0.0
					else:
						territory["brood"] = BROOD_GESTATION
		# Dens that are left alone send out a new settlement. The spread stops at
		# the rookie ground, so the starting valley stays survivable.
		if int(territory["strength"]) >= 5 \
				and _territories.size() < MAX_TERRITORIES \
				and _region_territory_count(str(territory["region"])) < TERRITORIES_PER_REGION \
				and randf() < 0.32:
			var expansion := _find_territory_point(center, 55.0, 115.0)
			if expansion != Vector2.INF:
				var spawned := _create_territory(expansion, str(territory["species"]), str(territory["region"]))
				spawned["strength"] = 1
				_persist()
				EventBus.toast.emit("%s has spread into %s. Travel is no longer safe." % [spawned["name"], _region_display(str(spawned["region"]))], "warning")
				EventBus.activity.emit("Threat spread: %s" % str(spawned["name"]), "world")
				_publish_regional_threat()

func _seed_region_territories(region_id: String, anchor: Vector2, tier: int, count: int) -> void:
	var pool := _species_for_region(region_id, tier)
	if pool.is_empty():
		return
	for _index in range(count):
		var point := _find_territory_point(anchor, 70.0, 170.0)
		if point == Vector2.INF:
			continue
		var species_id := str(pool[randi_range(0, pool.size() - 1)])
		var territory := _create_territory(point, species_id, region_id)
		territory["strength"] = 2
		_persist()

func _create_territory(point: Vector2, species_id: String, region_id: String) -> Dictionary:
	var danger: Dictionary = WorldGeography.difficulty_at(point.x, point.y)
	var tier := int(danger.get("tier", 1))
	var resolved_region := region_id
	if resolved_region.is_empty():
		resolved_region = WorldGeography.region_id_at(point.x, point.y)
	var territory := {
		"id": _next_territory_id,
		"center": point,
		"species": species_id,
		"region": resolved_region,
		"strength": 2,
		"tier": tier,
		"name": _den_name(species_id),
		"brood": 0.0,
		"births": 0,
	}
	_next_territory_id += 1
	_territories.append(territory)
	return territory

func _den_name(species_id: String) -> String:
	var base_name := str(_species.get(species_id, {}).get("name", species_id.capitalize()))
	match species_id:
		"bandit": return "Bandit Camp"
		"night_wisp": return "Wisp Hollow"
		"reef_crab": return "Crab Shallows"
		"drowned_guard": return "Drowned Watch"
		"rootbound_guardian": return "Rootbound Grove"
		"stone_crawler": return "Crawler Warren"
		"ember_wyrm": return "Ember Aerie"
		_: return "%s Den" % base_name

func _spawn_territory_member(territory: Dictionary) -> void:
	if _director_child_count() >= ACTIVE_CAP:
		return
	var territory_id := int(territory["id"])
	if _territory_member_count(territory_id) >= int(territory["strength"]):
		return
	var center: Vector2 = territory["center"]
	for _attempt in range(24):
		var angle := randf() * TAU
		var radius := randf_range(3.0, TERRITORY_SPAWN_RADIUS)
		var point := center + Vector2(cos(angle), sin(angle)) * radius
		if not _valid_point(point):
			continue
		var danger: Dictionary = WorldGeography.difficulty_at(point.x, point.y)
		_spawn_species(str(territory["species"]), point, int(danger.get("tier", 1)), str(territory["region"]), territory_id)
		return

## A settled den that has been left alone long enough produces a young member.
## Broodlings are weaker than adults but grow the den's living population.
func _birth_from_territory(territory: Dictionary) -> bool:
	if _director_child_count() >= ACTIVE_CAP:
		return false
	var center: Vector2 = territory["center"]
	var spawn_point := center
	for _attempt in range(24):
		var angle := randf() * TAU
		var radius := randf_range(2.0, TERRITORY_SPAWN_RADIUS * 0.6)
		var point := center + Vector2(cos(angle), sin(angle)) * radius
		if _valid_point(point):
			spawn_point = point
			break
	var danger: Dictionary = WorldGeography.difficulty_at(spawn_point.x, spawn_point.y)
	var young := _spawn_species(str(territory["species"]), spawn_point, int(danger.get("tier", 1)), str(territory["region"]), int(territory["id"]), true)
	if young == null:
		return false
	young.set_meta("den_birth", true)
	young.set_meta("birth_den_id", int(territory["id"]))
	territory["births"] = int(territory.get("births", 0)) + 1
	_persist()
	var species_name := str(_species.get(str(territory["species"]), {}).get("name", "monster"))
	EventBus.toast.emit("A new brood of %s stirs in %s." % [species_name, str(territory["name"])], "warning")
	EventBus.activity.emit("Monster birth: young %s at %s" % [species_name, str(territory["name"])], "world")
	return true

func _spawn_species(species_id: String, point: Vector2, tier: int, region_id: String, territory_id: int, young: bool = false) -> Monster:
	var base: Dictionary = _species.get(species_id, {})
	if base.is_empty():
		base = _species["grey_wolf"]
		species_id = "grey_wolf"
	var danger: Dictionary = WorldGeography.difficulty_at(point.x, point.y)
	var levels: Array = danger.get("levels", [1, 6])
	var low_level := int(levels[0])
	var high_level := int(levels[1])
	var level := randi_range(low_level, high_level)
	var hp_scale := float(danger.get("hp_scale", 1.0))
	var damage_scale := float(danger.get("damage_scale", 1.0))
	var reward_scale := float(danger.get("reward_scale", 1.0))
	var level_growth := 1.0 + float(level - low_level) * 0.035
	var monster: Monster = MONSTER_SCENE.instantiate()
	monster.monster_id = species_id
	monster.display_name = str(base.get("name", species_id.capitalize()))
	monster.level = level
	monster.max_hp = float(base.get("hp", 60.0)) * hp_scale * level_growth
	monster.damage = float(base.get("damage", 12.0)) * damage_scale * (1.0 + float(level) * 0.012)
	monster.body_color = base.get("color", Color(0.45, 0.48, 0.42))
	monster.move_speed = float(base.get("speed", 3.8)) * (1.0 + float(tier) * 0.03)
	monster.aggro_range = float(base.get("aggro", 16.0)) + float(tier) * 0.8
	monster.leash_range = float(base.get("leash", 42.0)) + float(tier) * 4.0
	monster.xp_train = float(base.get("xp", 0.6)) * reward_scale * (1.0 + float(level) * 0.02)
	var gold_range: Array = base.get("gold", [3, 12])
	monster.gold_min = maxi(1, int(round(float(gold_range[0]) * reward_scale)))
	monster.gold_max = maxi(monster.gold_min, int(round(float(gold_range[1]) * reward_scale)))
	var veteran_chance := 0.06 + float(tier) * 0.015
	var alpha_chance := 0.01 + float(tier) * 0.006
	if randf() < alpha_chance:
		monster.growth_rank = 2
	elif randf() < veteran_chance:
		monster.growth_rank = 1
	if young:
		monster.growth_rank = -1
	monster.position = Vector3(point.x, noise.get_height(point.x, point.y) + 0.8, point.y)
	monster.set_meta("threat_director_spawn", true)
	monster.set_meta("danger_tier", tier)
	monster.set_meta("region_id", region_id)
	monster.set_meta("threat_territory_id", territory_id)
	add_child(monster)
	_spawn_serial += 1
	if MMORPGNetwork.is_online() and multiplayer.is_server():
		MMORPGNetwork.broadcast_world_monster_spawn(monster)
	if not _seen_species.has(species_id):
		_seen_species[species_id] = true
		EventBus.activity.emit("%s sighted in %s" % [monster.display_name, _region_display(region_id)], "world")
	return monster

func _find_encounter_point(player: Node3D, player_point: Vector2) -> Vector2:
	var forward := -player.global_transform.basis.z
	var direction := Vector2(forward.x, forward.z)
	if direction.length_squared() < 0.01:
		direction = Vector2(0.0, -1.0)
	direction = direction.normalized()
	for attempt in range(44):
		var distance := randf_range(40.0, 68.0)
		# Most bands appear in the direction of travel, so walking into the wilds
		# meets resistance instead of leaving a wake of unused spawns.
		var angle := randf_range(-1.15, 1.15) if attempt < 34 else randf_range(-PI, PI)
		var point := player_point + direction.rotated(angle) * distance
		if _valid_point(point):
			return point
	return Vector2.INF

func _find_territory_point(anchor: Vector2, min_radius: float, max_radius: float) -> Vector2:
	for _attempt in range(90):
		var angle := randf() * TAU
		var point := anchor + Vector2(cos(angle), sin(angle)) * randf_range(min_radius, max_radius)
		if _valid_point(point):
			return point
	return Vector2.INF

func _valid_point(point: Vector2) -> bool:
	var height := noise.get_height(point.x, point.y)
	if height < Constants.WATER_LEVEL + 1.2 or height > 68.0:
		return false
	if point.distance_to(TerrainNoise.VILLAGE_CENTER) < Constants.ROOKIE_SAFE_RADIUS + 10.0:
		return false
	if point.distance_to(TerrainNoise.SPIRE_CENTER) < Constants.ROOKIE_SAFE_RADIUS + 10.0:
		return false
	if noise.settlement_mask(point.x, point.y) > 0.04:
		return false
	return true

func _near_settlement(point: Vector2, radius: float) -> bool:
	return point.distance_to(TerrainNoise.VILLAGE_CENTER) < radius or point.distance_to(TerrainNoise.SPIRE_CENTER) < radius

func _pick_species(tier: int, point: Vector2) -> String:
	var region_id := WorldGeography.region_id_at(point.x, point.y)
	var pool := _species_for_region(region_id, tier)
	if pool.is_empty():
		pool = _fallback_species(tier)
	if pool.is_empty():
		return ""
	return str(pool[randi_range(0, pool.size() - 1)])

func _species_for_region(region_id: String, tier: int) -> Array[String]:
	var out: Array[String] = []
	var region: Dictionary = {}
	for candidate in WorldGeography.REGIONS:
		if str(candidate.get("id", "")) == region_id:
			region = candidate
			break
	if not region.is_empty():
		var populations: Dictionary = region.get("populations", {})
		for key in populations.keys():
			var species_id := str(key)
			if not _species.has(species_id):
				continue
			var tiers: Array = _species[species_id].get("tier", [1, 6])
			if tier < int(tiers[0]) or tier > int(tiers[1]):
				continue
			out.append(species_id)
			# Population weight: a common species appears more than a rare one.
			if int(populations[key]) >= 30:
				out.append(species_id)
	if out.is_empty():
		out = _fallback_species(tier)
	return out

func _fallback_species(tier: int) -> Array[String]:
	var out: Array[String] = []
	for species_id in _species.keys():
		var tiers: Array = _species[species_id].get("tier", [1, 6])
		if tier >= int(tiers[0]) and tier <= int(tiers[1]):
			out.append(str(species_id))
	return out

func _region_display(region_id: String) -> String:
	for region in WorldGeography.REGIONS:
		if str(region.get("id", "")) == region_id:
			return str(region.get("name", region_id))
	return "the wilds"

func _hostiles_near(point: Vector2, radius: float) -> int:
	var count := 0
	var radius_sq := radius * radius
	for node in get_tree().get_nodes_in_group("enemy"):
		if not node is Node3D or not is_instance_valid(node):
			continue
		if node.has_meta("dungeon_floor"):
			continue
		var position_3d: Vector3 = (node as Node3D).global_position
		if Vector2(position_3d.x, position_3d.z).distance_squared_to(point) <= radius_sq:
			count += 1
	return count

func _director_child_count() -> int:
	var count := 0
	for child in get_children():
		if child is Monster and (child as Monster).state != Monster.State.DEAD:
			count += 1
	return count

func _territory_member_count(territory_id: int) -> int:
	var count := 0
	for child in get_children():
		if child is Monster and int((child as Monster).get_meta("threat_territory_id", -1)) == territory_id:
			count += 1
	return count

func _nearest_territory_id(point: Vector2, radius: float) -> int:
	var best := -1
	var best_distance := radius
	for territory in _territories:
		var distance: float = (territory["center"] as Vector2).distance_to(point)
		if distance < best_distance:
			best_distance = distance
			best = int(territory["id"])
	return best

func _region_territory_count(region_id: String) -> int:
	var count := 0
	for territory in _territories:
		if str(territory["region"]) == region_id:
			count += 1
	return count

func _despawn_strays(player: Node3D) -> void:
	var player_position := player.global_position
	for child in get_children():
		if not child is Monster:
			continue
		var monster := child as Monster
		if monster.state == Monster.State.DEAD or monster.state in [Monster.State.CHASE, Monster.State.WINDUP]:
			continue
		if monster.global_position.distance_to(player_position) > DESPAWN_RADIUS:
			monster.queue_free()

func _on_entity_died(entity: Node) -> void:
	if not entity is Monster:
		return
	var territory_id := int(entity.get_meta("threat_territory_id", -1))
	if territory_id < 0:
		return
	for index in range(_territories.size() - 1, -1, -1):
		var territory: Dictionary = _territories[index]
		if int(territory["id"]) != territory_id:
			continue
		territory["strength"] = int(territory["strength"]) - 1
		if int(territory["strength"]) <= 0:
			_territories.remove_at(index)
			_reward_cleared_den(territory)
			EventBus.toast.emit("%s has been cleared. The roads breathe easier." % str(territory["name"]), "levelup")
			EventBus.activity.emit("Threat cleared: %s" % str(territory["name"]), "world")
		_persist()
		_publish_regional_threat()
		return

func _reward_cleared_den(territory: Dictionary) -> void:
	var center: Vector2 = territory["center"]
	var tier := int(territory["tier"])
	var reward_ids := ["healing_potion", "iron_ore", "mana_crystal", "moonstone_ore", "dragonbone"]
	var reward_id := str(reward_ids[clampi(tier - 1, 0, reward_ids.size() - 1)])
	var ground := noise.get_height(center.x, center.y)
	LootDrop.spawn_at(get_parent(), Vector3(center.x, ground + 0.45, center.y), reward_id, 2)

## Pure aggregation of what the dens actually are, keyed region -> species ->
## pressure. Persisted dens count even when their bodies are far and unloaded.
func regional_threat_targets() -> Dictionary:
	var targets: Dictionary = {}
	for territory in _territories:
		var region_id := str(territory.get("region", ""))
		if region_id == "":
			continue
		var species_id := str(territory.get("species", "hostiles"))
		var tier := clampi(int(territory.get("tier", 1)), 1, 6)
		var contribution := (8.0 + float(territory.get("strength", 1)) * 1.5) * (1.0 + 0.12 * float(tier - 1))
		var by_species: Dictionary = targets.get(region_id, {})
		by_species[species_id] = snappedf(float(by_species.get(species_id, 0.0)) + contribution, 0.1)
		targets[region_id] = by_species
	return targets

func _publish_regional_threat() -> void:
	if not MMORPGNetwork.is_authority():
		return
	var targets := regional_threat_targets()
	for definition in WorldGeography.REGIONS:
		var region_id := str(definition.get("id", ""))
		if region_id == "":
			continue
		var by_species: Dictionary = targets.get(region_id, {})
		WorldLifeSimulation.report_regional_threats(region_id, by_species)

## Governance or a completed commission pays for a patrol; the strongest den in
## that region loses strength and cannot grow or spread for one world day.
func _on_regional_security_funded(region_id: String, strength: int) -> void:
	if strength <= 0:
		return
	var target: Dictionary = {}
	for territory in _territories:
		if str(territory.get("region", "")) != region_id:
			continue
		if target.is_empty() or int(territory.get("strength", 0)) > int(target.get("strength", 0)):
			target = territory
	if target.is_empty():
		return
	var den_name := str(target.get("name", "the den"))
	target["strength"] = maxi(1, int(target.get("strength", 1)) - strength)
	target["patrol_until"] = Time.get_unix_time_from_system() + int(WorldLifeSimulation.WORLD_DAY_SECONDS)
	_persist()
	_publish_regional_threat()
	EventBus.toast.emit("A funded patrol presses on %s. The den cannot grow for a day." % den_name, "info")
	EventBus.activity.emit("Patrol dispatched against %s in %s" % [den_name, _region_display(region_id)], "world")

## Used by the HUD radar and map readouts.
func territory_snapshot() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for territory in _territories:
		out.append({
			"id": int(territory["id"]),
			"center": territory["center"],
			"name": str(territory["name"]),
			"tier": int(territory["tier"]),
			"strength": int(territory["strength"]),
			"region": str(territory["region"]),
			"species": str(territory["species"]),
			"births": int(territory.get("births", 0)),
			"brooding": float(territory.get("brood", 0.0)) >= BROOD_GESTATION,
		})
	return out

func _persist() -> void:
	var rows: Array = []
	for territory in _territories:
		var center: Vector2 = territory["center"]
		rows.append({
			"id": int(territory["id"]),
			"x": center.x,
			"z": center.y,
			"species": str(territory["species"]),
			"region": str(territory["region"]),
			"strength": int(territory["strength"]),
			"tier": int(territory["tier"]),
			"name": str(territory["name"]),
			"brood": float(territory.get("brood", 0.0)),
			"births": int(territory.get("births", 0)),
			"patrol_until": int(territory.get("patrol_until", 0)),
		})
	PlayerData.stats[SAVE_KEY] = {"seed": GameManager.world_seed, "next_id": _next_territory_id, "rows": rows}

func _load_territories() -> void:
	var saved_value: Variant = PlayerData.stats.get(SAVE_KEY, {})
	if not saved_value is Dictionary:
		return
	var saved: Dictionary = saved_value
	if int(saved.get("seed", -1)) != GameManager.world_seed:
		return
	_next_territory_id = maxi(int(saved.get("next_id", 1)), 1)
	var rows: Variant = saved.get("rows", [])
	if not rows is Array:
		return
	for row_value in rows:
		if not row_value is Dictionary:
			continue
		var row: Dictionary = row_value
		var point := Vector2(float(row.get("x", 0.0)), float(row.get("z", 0.0)))
		if not _valid_point(point):
			continue
		var territory := {
			"id": int(row.get("id", _next_territory_id)),
			"center": point,
			"species": str(row.get("species", "grey_wolf")),
			"region": str(row.get("region", "")),
			"strength": clampi(int(row.get("strength", 2)), 1, 8),
			"tier": clampi(int(row.get("tier", 1)), 1, 6),
			"name": str(row.get("name", "Monster Den")),
			"brood": float(row.get("brood", 0.0)),
			"births": int(row.get("births", 0)),
			"patrol_until": int(row.get("patrol_until", 0)),
		}
		_territories.append(territory)
		_next_territory_id = maxi(_next_territory_id, int(territory["id"]) + 1)
