# Authored gatherables. The calm heartland keeps its tidy field; every authored
# region beyond it gets a pool matched to its danger band, so silver sits in
# tier 3 country and gold, obsidian and crystal wait in tier 4-6 country.
extends Node3D
class_name ResourceSpawner

const REGION_RESOURCES: Dictionary = {
	# Tier 2 country: local forage and soft timber around the settled ring.
	# Mirrorwater is a lake basin: its dry shore is already served by the start
	# field's salt and herbs, and its watery core cannot hold land nodes.
	"whispering_woods": {"tree": 3, "mushroom": 2, "berry": 2, "tree_willow": 2, "amber": 2},
	"amberleaf": {"tree_cherry": 3, "herb": 2, "mushroom": 2, "amber": 2},
	"mirefen": {"peat": 3, "mushroom": 2, "herb": 2, "tree_willow": 1},
	"sunscorch": {"dry_herb": 3, "copper": 2, "cactus": 2, "salt": 1},
	# Tier 3 country: the first genuinely valuable seams.
	"greenveil": {"silver": 2, "tree_jungle": 3, "amber": 2, "mushroom": 2, "herb": 2},
	"thornwild": {"silver": 2, "tree_jungle": 3, "amber": 2, "herb": 2, "mushroom": 1},
	"frostveil": {"silver": 2, "ore": 3, "pine_resin": 2, "herb": 1},
	"emberfall": {"sulfur": 2, "silver": 2, "ore": 2, "herb": 1},
	# Tier 4: gold, obsidian and ancient redwood country.
	"cinderwake": {"gold": 1, "obsidian": 2, "sulfur": 2},
	"ironback": {"gold": 2, "silver": 3, "sulfur": 2, "ore": 2, "pine_resin": 1},
	"verdant_reach": {"tree_redwood": 3, "gold": 2, "tree_baobab": 1, "amber": 2, "dry_herb": 2},
	"goldvale_downs": {"tree_redwood": 2, "tree_baobab": 2, "gold": 2, "dry_herb": 2, "amber": 1},
	"saltwind_coast": {"cactus": 2, "salt": 2, "gold": 1, "obsidian": 1, "dry_herb": 2},
	# Tier 5-6: the long roads' real prizes, crystal and cave orchids.
	"duskwall_marches": {"tree_redwood": 2, "amber": 2, "orchid": 1, "gold": 1, "silver": 2, "tree_willow": 1},
	"sunspine_uplands": {"obsidian": 2, "cactus": 2, "crystal": 1, "gold": 1, "silver": 1, "salt": 1},
	"frostfjord": {"crystal": 1, "silver": 2, "pine_resin": 2, "ore": 2},
	"hoarfrost_pines": {"pine_resin": 2, "silver": 2, "crystal": 1, "tree_redwood": 1, "ore": 1},
	"sentinel_highlands": {"gold": 2, "crystal": 2, "silver": 2, "obsidian": 1, "ore": 2},
	"whitecrown_glacier": {"crystal": 2, "silver": 2, "gold": 1, "ore": 1},
}

var noise: TerrainNoise

func _ready() -> void:
	noise = TerrainNoise.new(GameManager.world_seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = GameManager.world_seed * 7 + 13
	_place_starting_field(rng)
	_place_region_fields(rng)
	print("[ResourceSpawner] Gather nodes placed: %d" % get_child_count())

## The calm starting basin: only tier 1-2 nodes belong here.
func _place_starting_field(rng: RandomNumberGenerator) -> void:
	var vc: Vector2 = TerrainNoise.VILLAGE_CENTER
	var sc: Vector2 = TerrainNoise.SPIRE_CENTER
	# Iron ore: rocky hills near the Spire and up in the mountains
	_scatter(rng, "ore", 6, sc, 24.0, 55.0, 5.0, 14.0, 0.0, 1.0)
	_scatter(rng, "ore", 6, Vector2(-55, -98), 0.0, 32.0, 4.0, 16.0, 0.0, 1.0)
	_scatter(rng, "ore", 2, vc, 40.0, 70.0, 3.5, 10.0, 0.0, 1.0)
	# Copper ore: lower hills and river banks
	_scatter(rng, "copper", 5, vc, 25.0, 65.0, 2.0, 9.0, 0.0, 1.0)
	_scatter(rng, "copper", 4, Vector2(-40, -60), 10.0, 40.0, 2.5, 11.0, 0.0, 1.0)
	# Trees: forest around the village
	_scatter(rng, "tree", 14, vc, 30.0, 75.0, 2.0, 8.0, 0.55, 1.0)
	# Moonpetal, berries and mushrooms: distinct forage niches.
	_scatter(rng, "herb", 10, Vector2(12, -25), 0.0, 24.0, 1.8, 6.0, 0.0, 0.5)
	_scatter(rng, "herb", 8, vc, 30.0, 75.0, 1.8, 6.0, 0.0, 0.6)
	_scatter(rng, "mushroom", 12, Vector2(-72, -58), 8.0, 35.0, 1.5, 8.0, 0.35, 1.0)
	_scatter(rng, "berry", 10, Vector2(-62, -24), 8.0, 34.0, 1.5, 7.0, 0.15, 0.75)
	_scatter(rng, "salt", 5, Vector2(42, -12), 8.0, 34.0, 0.5, 4.0, 0.0, 0.6)
	# Low landmark trees with distinct silhouettes.
	_scatter(rng, "tree_willow", 3, Vector2(-8, -75), 5.0, 24.0, 1.5, 6.0, 0.2, 1.0)
	_scatter(rng, "tree_baobab", 2, Vector2(15, 5), 4.0, 22.0, 1.5, 7.0, 0.0, 0.35)
	_scatter(rng, "tree_cherry", 3, Vector2(-60, -12), 5.0, 24.0, 1.5, 7.0, 0.0, 0.7)

## Every authored region beyond the Heartlands gets its own authored pool. The
## count scales with the territory so a long expedition region is not a desert.
func _place_region_fields(rng: RandomNumberGenerator) -> void:
	for region in WorldGeography.REGIONS:
		var region_id := str(region.get("id", ""))
		if region_id == "elyndor":
			continue
		var pools: Variant = REGION_RESOURCES.get(region_id, {})
		if not (pools is Dictionary) or (pools as Dictionary).is_empty():
			continue
		var scale := _region_scale(region)
		var center: Vector2 = region["center"]
		for kind in pools:
			var count := maxi(1, int(round(float(pools[kind]) * scale)))
			_place_region_kind(rng, str(kind), count, center, float(region["rx"]), float(region["rz"]), region_id)

func _region_scale(region: Dictionary) -> float:
	var area := PI * float(region["rx"]) * float(region["rz"])
	# Dangerous regions keep at least their authored count even when compact.
	var floor_scale := 1.0 if int(region.get("tier", 1)) >= 4 else 0.7
	return clampf(sqrt(area / 36500.0), floor_scale, 2.4)

func _place_region_kind(rng: RandomNumberGenerator, kind: String, count: int, center: Vector2,
		rx: float, rz: float, region_id: String) -> void:
	var placed: int = 0
	var tries: int = 0
	while placed < count and tries < count * 120:
		tries += 1
		var a: float = rng.randf() * TAU
		var r: float = sqrt(rng.randf()) * 0.88
		var p: Vector2 = center + Vector2(cos(a) * rx * r, sin(a) * rz * r)
		if WorldGeography.region_id_at(p.x, p.y) != region_id:
			continue
		var h: float = noise.get_height(p.x, p.y)
		if h < 0.8 or noise.settlement_mask(p.x, p.y) > 0.02 or noise.get_path_amount(p.x, p.y) > 0.06:
			continue
		if not _terrain_ok(kind, p, h):
			continue
		var node := ResourceNode.new()
		node.kind = kind
		node.position = Vector3(p.x, h, p.y)
		add_child(node)
		placed += 1

func _slope(p: Vector2) -> float:
	var dx: float = (noise.get_height(p.x + 3.0, p.y) - noise.get_height(p.x - 3.0, p.y)) / 6.0
	var dz: float = (noise.get_height(p.x, p.y + 3.0) - noise.get_height(p.x, p.y - 3.0)) / 6.0
	return sqrt(dx * dx + dz * dz)

func _terrain_ok(kind: String, p: Vector2, h: float) -> bool:
	var slope := _slope(p)
	if kind.begins_with("tree"):
		if Vector2(p.x, p.y).distance_to(TerrainNoise.VILLAGE_CENTER) < SettlementWall.RING_RADIUS + 10.0:
			return false
		return slope <= 0.6 and noise.get_forest_density(p.x, p.y, h) >= 0.05
	match kind:
		"ore", "silver", "gold", "sulfur", "obsidian", "crystal":
			return slope <= 1.15
		"salt":
			return h <= 5.0 and slope <= 0.4
		"cactus", "peat", "orchid":
			return slope <= 0.5
		_:
			return slope <= 0.65

func _scatter(rng: RandomNumberGenerator, kind: String, count: int, center: Vector2, r_min: float, r_max: float,
		h_min: float, h_max: float, f_min: float, f_max: float) -> void:
	var placed: int = 0
	var tries: int = 0
	while placed < count and tries < 400:
		tries += 1
		var a: float = rng.randf() * TAU
		var r: float = rng.randf_range(r_min, r_max)
		var p: Vector2 = center + Vector2(cos(a), sin(a)) * r
		# stay inside the area that has collision at start-up
		if p.x < -520.0 or p.x > 520.0 or p.y < -520.0 or p.y > 520.0:
			continue
		var h: float = noise.get_height(p.x, p.y)
		if h < h_min or h > h_max or noise.settlement_mask(p.x, p.y) > 0.02 or noise.get_path_amount(p.x, p.y) > 0.05:
			continue
		# Harvestable trees obey the wall glacis too; nothing grows against the curtain.
		if kind.begins_with("tree") and Vector2(p.x, p.y).distance_to(TerrainNoise.VILLAGE_CENTER) < SettlementWall.RING_RADIUS + 10.0:
			continue
		var f: float = noise.get_forest_density(p.x, p.y, h)
		if f < f_min or f > f_max:
			continue
		var dx: float = (noise.get_height(p.x + 1.5, p.y) - noise.get_height(p.x - 1.5, p.y)) / 3.0
		var dz: float = (noise.get_height(p.x, p.y + 1.5) - noise.get_height(p.x, p.y - 1.5)) / 3.0
		if sqrt(dx * dx + dz * dz) > 0.6:
			continue
		var node := ResourceNode.new()
		node.kind = kind
		node.position = Vector3(p.x, h, p.y)
		add_child(node)
		placed += 1
