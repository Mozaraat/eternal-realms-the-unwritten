## Canonical authored geography for the Mortal World. Terrain, atlas, streaming,
## discovery and regional simulation resolve identity through this resource.
class_name WorldGeography
extends RefCounted

const START_CENTER: Vector2 = Vector2(0.0, -20.0)
# Survey cells recorded while travelling; the atlas chart is built from them.
const SURVEY_CELL: float = 128.0

const CONTINENTS: Array[Dictionary] = [
	{"id":"elyndor_mainland", "name":"Elyndor Mainland", "center":Vector2(-20.0, 0.0), "rx":6200.0, "rz":5600.0},
	{"id":"frostveil_continent", "name":"Frostveil Continent", "center":Vector2(-250.0, -200.0), "rx":132.0, "rz":116.0},
	{"id":"cinderwake_continent", "name":"Cinderwake Continent", "center":Vector2(220.0, 150.0), "rx":48.0, "rz":42.0}
]

# Danger tiers turn each territory into a distinct difficulty band. The level
# range is what the survey map shows the player; the scales drive overworld
# monster health, damage and rewards.
const DANGER_TIERS: Array[Dictionary] = [
	{"name": "Calm", "levels": [1, 6], "hp_scale": 1.0, "damage_scale": 1.0, "reward_scale": 1.0, "color": Color(0.55, 0.86, 0.52)},
	{"name": "Low", "levels": [7, 14], "hp_scale": 1.35, "damage_scale": 1.16, "reward_scale": 1.3, "color": Color(0.78, 0.88, 0.52)},
	{"name": "Moderate", "levels": [15, 24], "hp_scale": 1.85, "damage_scale": 1.36, "reward_scale": 1.7, "color": Color(1.0, 0.84, 0.38)},
	{"name": "High", "levels": [25, 36], "hp_scale": 2.5, "damage_scale": 1.58, "reward_scale": 2.2, "color": Color(1.0, 0.6, 0.28)},
	{"name": "Severe", "levels": [37, 50], "hp_scale": 3.4, "damage_scale": 1.85, "reward_scale": 2.9, "color": Color(0.95, 0.4, 0.3)},
	{"name": "Deadly", "levels": [51, 70], "hp_scale": 4.6, "damage_scale": 2.15, "reward_scale": 3.8, "color": Color(0.85, 0.22, 0.35)},
]

# biome uses TerrainNoise.Biome numeric values. Existing region IDs/names are
# retained verbatim so old saves, quests and backend records remain compatible.
const REGIONS: Array[Dictionary] = [
	{"id":"greenveil", "name":"Greenveil Rainforest", "center":Vector2(-450.0,120.0), "rx":112.0, "rz":94.0, "biome":11, "tier":3, "continent":"elyndor_mainland", "neighbors":["mirefen","whispering_woods"], "populations":{"deer":38,"boar":34,"fungal_stalker":28}, "resources":{"herbs":96.0,"timber":94.0,"ore":18.0,"fish":34.0,"spirit_motes":72.0}},
	{"id":"thornwild", "name":"Thornwild Jungle", "center":Vector2(420.0,-60.0), "rx":118.0, "rz":102.0, "biome":12, "tier":3, "continent":"elyndor_mainland", "neighbors":["emberfall","sunscorch","ironback"], "populations":{"boar":42,"grey_wolf":22,"abyss_mantis":24}, "resources":{"herbs":88.0,"timber":86.0,"ore":28.0,"fish":22.0,"spirit_motes":64.0}},
	# The deep jungle east of Thornwild. The canopy never breaks and the apex
	# beasts own the interior, but the seams beneath it are the richest growth
	# in the heartland's reach.
	{"id":"dreadwood", "name":"Dreadwood", "center":Vector2(650.0,-55.0), "rx":102.0, "rz":94.0, "biome":12, "tier":6, "continent":"elyndor_mainland", "neighbors":[], "populations":{"rootbound_guardian":32,"abyss_mantis":36,"prism_stalker":16,"grave_hound":20}, "resources":{"herbs":100.0,"timber":100.0,"ore":20.0,"fish":8.0,"spirit_motes":92.0}},
	{"id":"frostveil", "name":"Frostveil Continent", "center":Vector2(-250.0,-200.0), "rx":118.0, "rz":104.0, "biome":5, "tier":3, "continent":"frostveil_continent", "neighbors":["elyndor","whispering_woods"], "populations":{"frost_lynx":42,"grey_wolf":34,"snowstag":58}, "resources":{"herbs":52.0,"timber":38.0,"ore":62.0,"fish":18.0,"spirit_motes":35.0}},
	{"id":"cinderwake", "name":"Cinderwake Continent", "center":Vector2(220.0,150.0), "rx":48.0, "rz":42.0, "biome":10, "tier":4, "continent":"cinderwake_continent", "neighbors":["sunscorch","emberfall"], "populations":{"ember_wyrm":8,"ash_imp":43,"cinder_hound":37}, "resources":{"herbs":20.0,"timber":12.0,"ore":76.0,"fish":8.0,"spirit_motes":28.0}},
	{"id":"mirrorwater", "name":"Mirrorwater Basin", "center":Vector2(47.0,-9.0), "rx":38.0, "rz":31.0, "biome":2, "tier":2, "continent":"elyndor_mainland", "neighbors":["elyndor","amberleaf"], "populations":{"reef_crab":72,"drowned_guard":16,"tide_serpent":5}, "resources":{"herbs":48.0,"timber":26.0,"ore":22.0,"fish":82.0,"spirit_motes":44.0}},
	# The Heartlands is deliberately broad: the first few hundred metres around
	# the village read as one settled meadow country instead of a patchwork of
	# neighbouring biome islands. Smaller neighbours still win at their centres.
	{"id":"elyndor", "name":"Elyndor Heartlands", "center":Vector2(-25.0,-30.0), "rx":220.0, "rz":200.0, "biome":2, "tier":1, "continent":"elyndor_mainland", "neighbors":["mirrorwater","whispering_woods","amberleaf","mirefen","sunscorch","frostveil"], "populations":{"grey_wolf":22,"deer":46,"rabbit":58,"boar":24,"slime":48,"bandit":18}, "resources":{"herbs":68.0,"timber":52.0,"ore":36.0,"fish":35.0,"spirit_motes":40.0}},
	{"id":"whispering_woods", "name":"Whispering Woods", "center":Vector2(-112.0,12.0), "rx":82.0, "rz":76.0, "biome":3, "tier":2, "continent":"elyndor_mainland", "neighbors":["elyndor","frostveil","mirefen","amberleaf","greenveil"], "populations":{"fungal_stalker":34,"grave_hound":17,"grey_wolf":49}, "resources":{"herbs":85.0,"timber":91.0,"ore":24.0,"fish":28.0,"spirit_motes":58.0}},
	{"id":"amberleaf", "name":"Amberleaf Glade", "center":Vector2(18.0,-112.0), "rx":72.0, "rz":58.0, "biome":9, "tier":2, "continent":"elyndor_mainland", "neighbors":["elyndor","mirrorwater","whispering_woods"], "populations":{"rootbound_guardian":12,"moonpetal_deer":56,"spore_moth":32}, "resources":{"herbs":94.0,"timber":72.0,"ore":18.0,"fish":20.0,"spirit_motes":67.0}},
	# Ironback sits north-east of the village, beyond the Heartlands basin. The
	# old belt began barely a hundred metres from the plaza and its crest rose
	# inside the starting meadow; the mountain now only exists inside its own
	# territory and its foothills fade out before they reach the village.
	{"id":"ironback", "name":"Ironback Range", "center":Vector2(360.0,-250.0), "rx":120.0, "rz":95.0, "biome":5, "tier":4, "continent":"elyndor_mainland", "neighbors":["emberfall","thornwild"], "populations":{"stone_crawler":45,"frost_lynx":18,"bronze_sentinel":12}, "resources":{"herbs":25.0,"timber":33.0,"ore":95.0,"fish":10.0,"spirit_motes":46.0}},
	{"id":"mirefen", "name":"Mirefen Wetlands", "center":Vector2(-150.0,112.0), "rx":72.0, "rz":64.0, "biome":7, "tier":2, "continent":"elyndor_mainland", "neighbors":["elyndor","whispering_woods","sunscorch","greenveil"], "populations":{"abyss_mantis":26,"fungal_stalker":42,"reef_crab":28}, "resources":{"herbs":82.0,"timber":37.0,"ore":15.0,"fish":75.0,"spirit_motes":52.0}},
	{"id":"sunscorch", "name":"Sunscorch Expanse", "center":Vector2(148.0,104.0), "rx":78.0, "rz":68.0, "biome":8, "tier":2, "continent":"elyndor_mainland", "neighbors":["elyndor","mirefen","cinderwake","emberfall","thornwild"], "populations":{"ash_imp":52,"cinder_hound":30,"stone_crawler":16}, "resources":{"herbs":17.0,"timber":9.0,"ore":72.0,"fish":8.0,"spirit_motes":31.0}},
	{"id":"emberfall", "name":"Emberfall Reach", "center":Vector2(206.0,-8.0), "rx":54.0, "rz":76.0, "biome":10, "tier":3, "continent":"elyndor_mainland", "neighbors":["ironback","sunscorch","cinderwake","thornwild"], "populations":{"ember_wyrm":14,"ash_imp":35,"night_wisp":24}, "resources":{"herbs":24.0,"timber":18.0,"ore":83.0,"fish":14.0,"spirit_motes":61.0}},
	# Expedition territories. Their biomes are left to the climate model rather
	# than pinned, so each one is a large natural region instead of a painted
	# single-biome disc. They give the map and the regional simulation names for
	# the country beyond the heartland.
	{"id":"verdant_reach", "name":"Verdant Reach", "center":Vector2(0.0,-1250.0), "rx":1500.0, "rz":360.0, "biome":2, "tier":4, "continent":"elyndor_mainland", "neighbors":[], "populations":{"red_deer":64,"wild_boar":38,"grey_wolf":22}, "resources":{"herbs":72.0,"timber":48.0,"ore":22.0,"fish":40.0,"spirit_motes":36.0}},
	{"id":"sentinel_highlands", "name":"Sentinel Highlands", "center":Vector2(-1200.0,-2500.0), "rx":1800.0, "rz":520.0, "biome":5, "tier":6, "continent":"elyndor_mainland", "neighbors":[], "populations":{"mountain_goat":48,"grey_wolf":30,"brown_bear":18}, "resources":{"herbs":24.0,"timber":30.0,"ore":88.0,"fish":12.0,"spirit_motes":52.0}},
	{"id":"duskwall_marches", "name":"Duskwall Marches", "center":Vector2(-3600.0,-100.0), "rx":520.0, "rz":1500.0, "biome":3, "tier":5, "continent":"elyndor_mainland", "neighbors":[], "populations":{"elk":54,"lynx":26,"brown_bear":20}, "resources":{"herbs":66.0,"timber":84.0,"ore":30.0,"fish":38.0,"spirit_motes":58.0}},
	{"id":"sunspine_uplands", "name":"Sunspine Uplands", "center":Vector2(3300.0,2650.0), "rx":950.0, "rz":650.0, "biome":15, "tier":5, "continent":"elyndor_mainland", "neighbors":[], "populations":{"desert_gazelle":42,"hyena":28,"savanna_elephant":14}, "resources":{"herbs":34.0,"timber":22.0,"ore":58.0,"fish":16.0,"spirit_motes":40.0}},
	{"id":"frostfjord", "name":"Frostfjord Coast", "center":Vector2(2600.0,-4400.0), "rx":1300.0, "rz":650.0, "biome":14, "tier":5, "continent":"elyndor_mainland", "neighbors":[], "populations":{"arctic_hare":44,"snow_fox":30,"tundra_muskox":16}, "resources":{"herbs":18.0,"timber":14.0,"ore":62.0,"fish":46.0,"spirit_motes":44.0}},
	# Biome identities for the far country. Each of these has a silhouette the
	# climate model would only produce in scraps, so the territory itself names
	# the biome and the ground colour, trees and wildlife tables follow it.
	{"id":"goldvale_downs", "name":"Goldvale Downs", "center":Vector2(-2400.0,1200.0), "rx":650.0, "rz":450.0, "biome":4, "tier":4, "continent":"elyndor_mainland", "neighbors":[], "populations":{"red_deer":52,"wild_boar":30,"brown_bear":12}, "resources":{"herbs":64.0,"timber":58.0,"ore":34.0,"fish":26.0,"spirit_motes":42.0}},
	{"id":"saltwind_coast", "name":"Saltwind Coast", "center":Vector2(2600.0,1800.0), "rx":600.0, "rz":420.0, "biome":16, "tier":4, "continent":"elyndor_mainland", "neighbors":[], "populations":{"desert_gazelle":38,"hyena":24,"savanna_elephant":10}, "resources":{"herbs":58.0,"timber":30.0,"ore":26.0,"fish":54.0,"spirit_motes":38.0}},
	{"id":"hoarfrost_pines", "name":"Hoarfrost Pines", "center":Vector2(-2200.0,-3000.0), "rx":600.0, "rz":400.0, "biome":13, "tier":5, "continent":"elyndor_mainland", "neighbors":[], "populations":{"lynx":32,"grey_wolf":28,"snow_fox":22}, "resources":{"herbs":36.0,"timber":72.0,"ore":30.0,"fish":20.0,"spirit_motes":48.0}},
	{"id":"whitecrown_glacier", "name":"Whitecrown Glacier", "center":Vector2(900.0,-4700.0), "rx":520.0, "rz":300.0, "biome":6, "tier":6, "continent":"elyndor_mainland", "neighbors":[], "populations":{"arctic_hare":40,"snow_fox":26,"tundra_muskox":18}, "resources":{"herbs":8.0,"timber":6.0,"ore":54.0,"fish":4.0,"spirit_motes":66.0}}
]

static func region_at(x: float, z: float) -> Dictionary:
	var point := Vector2(x, z)
	var best: Dictionary = {}
	var best_score: float = INF
	for region in REGIONS:
		var center: Vector2 = region["center"]
		var nx: float = (point.x - center.x) / float(region["rx"])
		var nz: float = (point.y - center.y) / float(region["rz"])
		var score: float = nx * nx + nz * nz
		if score <= 1.0 and score < best_score:
			best = region
			best_score = score
	return best.duplicate(true)

static func region_id_at(x: float, z: float) -> String:
	return str(region_at(x, z).get("id", ""))

static func region_name_at(x: float, z: float) -> String:
	return str(region_at(x, z).get("name", "The Uncharted Wilds"))

static func region_id_from_name(value: String) -> String:
	var query := value.strip_edges().to_lower()
	for region in REGIONS:
		if query == str(region.get("id", "")).to_lower() or query == str(region.get("name", "")).to_lower():
			return str(region["id"])
	return ""

static func danger_for_tier(tier: int) -> Dictionary:
	var clamped := clampi(tier, 1, DANGER_TIERS.size())
	var danger: Dictionary = DANGER_TIERS[clamped - 1].duplicate(true)
	danger["tier"] = clamped
	var levels: Array = danger.get("levels", [1, 6])
	danger["level_text"] = "Lv %d-%d" % [int(levels[0]), int(levels[1])]
	return danger

static func difficulty_for_region(region_id: String) -> Dictionary:
	for region in REGIONS:
		if str(region.get("id", "")) == region_id:
			return danger_for_tier(int(region.get("tier", 1)))
	return danger_for_tier(1)

static func _wild_tier(x: float, z: float) -> int:
	# Regionless frontier: the further from the settled heart, the harsher the
	# country. The first ring outside the Heartlands stays approachable.
	var distance := Vector2(x, z).distance_to(START_CENTER)
	return clampi(2 + int(maxf(0.0, distance - 420.0) / 900.0), 2, DANGER_TIERS.size())

static func difficulty_at(x: float, z: float) -> Dictionary:
	var region := region_at(x, z)
	var tier: int = _wild_tier(x, z) if region.is_empty() else int(region.get("tier", 1))
	# The Goldvale cities keep a safer core than the open downs: a walled city
	# should not begin as a Lv 25-36 frontier at its own gate.
	var point := Vector2(x, z)
	if point.distance_to(Vector2(-2750.0, 1300.0)) <= 400.0 or point.distance_to(Vector2(-2230.0, 1240.0)) <= 400.0:
		tier = mini(tier, 3)
	var danger: Dictionary = danger_for_tier(tier)
	danger["region"] = "The Uncharted Wilds" if region.is_empty() else str(region.get("name", "The Uncharted Wilds"))
	return danger

static func continent_at(x: float, z: float) -> Dictionary:
	# Inside an authored region, its explicit parent continent wins over
	# overlapping broad continent envelopes.
	var region := region_at(x, z)
	var parent_id := str(region.get("continent", ""))
	if not parent_id.is_empty():
		for continent in CONTINENTS:
			if str(continent.get("id", "")) == parent_id:
				return continent.duplicate(true)
	# Frostveil and Cinderwake are separate landmasses. Their authored envelopes
	# take precedence over the intentionally broad Elyndor mainland envelope.
	for continent in CONTINENTS:
		if str(continent.get("id", "")) == "elyndor_mainland":
			continue
		if _inside_ellipse(x, z, continent):
			return continent.duplicate(true)
	for continent in CONTINENTS:
		if str(continent.get("id", "")) == "elyndor_mainland" and _inside_ellipse(x, z, continent):
			return continent.duplicate(true)
	return {}

static func _inside_ellipse(x: float, z: float, definition: Dictionary) -> bool:
	var center: Vector2 = definition.get("center", Vector2.ZERO)
	var nx: float = (x - center.x) / maxf(float(definition.get("rx", 1.0)), 1.0)
	var nz: float = (z - center.y) / maxf(float(definition.get("rz", 1.0)), 1.0)
	return nx * nx + nz * nz <= 1.0

static func validate_definitions() -> PackedStringArray:
	var errors := PackedStringArray()
	var ids := {}
	var names := {}
	var continent_ids := {}
	for continent in CONTINENTS:
		var continent_id := str(continent.get("id", ""))
		if continent_id.is_empty() or continent_ids.has(continent_id):
			errors.append("Missing or duplicate continent id: %s" % continent_id)
		continent_ids[continent_id] = true
		if float(continent.get("rx", 0.0)) <= 0.0 or float(continent.get("rz", 0.0)) <= 0.0:
			errors.append("Invalid continent bounds: %s" % continent_id)
	for region in REGIONS:
		var region_id := str(region.get("id", ""))
		var region_name := str(region.get("name", ""))
		if region_id.is_empty() or ids.has(region_id):
			errors.append("Missing or duplicate region id: %s" % region_id)
		if region_name.is_empty() or names.has(region_name):
			errors.append("Missing or duplicate region name: %s" % region_name)
		ids[region_id] = true
		names[region_name] = true
		if float(region.get("rx", 0.0)) <= 0.0 or float(region.get("rz", 0.0)) <= 0.0:
			errors.append("Invalid region bounds: %s" % region_id)
		var tier := int(region.get("tier", 0))
		if tier < 1 or tier > DANGER_TIERS.size():
			errors.append("Invalid danger tier %d for region: %s" % [tier, region_id])
		if not continent_ids.has(str(region.get("continent", ""))):
			errors.append("Unknown parent continent for region: %s" % region_id)
	for region in REGIONS:
		var region_id := str(region.get("id", ""))
		for neighbor in region.get("neighbors", []):
			var neighbor_id := str(neighbor)
			if not ids.has(neighbor_id):
				errors.append("Unknown neighbor %s referenced by %s" % [neighbor_id, region_id])
			elif not _has_neighbor(neighbor_id, region_id):
				errors.append("Non-reciprocal adjacency %s -> %s" % [region_id, neighbor_id])
	return errors

static func _has_neighbor(region_id: String, expected_neighbor: String) -> bool:
	for region in REGIONS:
		if str(region.get("id", "")) == region_id:
			return expected_neighbor in region.get("neighbors", [])
	return false

static func _has_region_id(region_id: String) -> bool:
	for region in REGIONS:
		if str(region.get("id", "")) == region_id:
			return true
	return false
