# BiomeProfiles - one data table per biome for trees, gatherables and wildlife.
#
# Chunk dressing, the resource field and the regional wildlife director all read
# from here, so tuning a biome never means editing placement code in three
# systems. Weights are relative; `pick()` consumes a single deterministic roll.
class_name BiomeProfiles
extends RefCounted

const TREE_SPECIES := ["broadleaf", "pine", "redwood", "willow", "baobab", "cherry", "jungle", "deadwood"]

# Region overrides win over the biome table so authored territories keep their
# signature silhouette (deep rainforest, dead Cinderwake, redwood old growth).
const REGION_TREES: Dictionary = {
	"Greenveil Rainforest": {"jungle": 10.0, "redwood": 4.0},
	"Thornwild Jungle": {"jungle": 10.0, "baobab": 2.0},
	"Frostveil Continent": {"pine": 6.0, "deadwood": 2.0},
	"Cinderwake Continent": {"deadwood": 8.0, "baobab": 2.0},
	"Whispering Woods": {"redwood": 3.0, "willow": 4.0, "broadleaf": 4.0},
	"Mirefen Wetlands": {"willow": 8.0, "jungle": 3.0},
	"Mirrorwater Basin": {"willow": 6.0, "cherry": 3.0},
	"Amberleaf Glade": {"cherry": 6.0, "willow": 3.0},
	"Ironback Range": {"pine": 8.0, "deadwood": 2.0},
	"Emberfall Reach": {"deadwood": 8.0, "baobab": 2.0},
	"Sunscorch Expanse": {"baobab": 6.0, "deadwood": 4.0},
	"Goldvale Downs": {"broadleaf": 5.0, "cherry": 2.0, "pine": 1.0},
	"Saltwind Coast": {"cherry": 5.0, "willow": 3.0, "broadleaf": 1.0},
	"Hoarfrost Pines": {"pine": 8.0, "deadwood": 2.0},
	"Whitecrown Glacier": {"deadwood": 3.0, "pine": 1.0},
}

const TREE_TABLE: Dictionary = {
	TerrainNoise.Biome.BEACH: {"willow": 1.0},
	TerrainNoise.Biome.PLAINS: {"broadleaf": 3.0, "cherry": 2.0, "willow": 1.0},
	TerrainNoise.Biome.FOREST: {"broadleaf": 3.0, "pine": 2.0, "cherry": 1.5, "willow": 1.0, "redwood": 0.6},
	TerrainNoise.Biome.AUTUMN_WOOD: {"cherry": 3.0, "willow": 2.0, "broadleaf": 2.0, "redwood": 0.5},
	TerrainNoise.Biome.HILLS: {"pine": 3.0, "redwood": 1.4, "broadleaf": 1.0},
	TerrainNoise.Biome.MOUNTAIN: {"pine": 3.0, "deadwood": 1.0},
	TerrainNoise.Biome.SNOW: {"pine": 1.5, "deadwood": 1.2},
	TerrainNoise.Biome.TUNDRA: {"pine": 1.5, "deadwood": 1.0},
	TerrainNoise.Biome.TAIGA: {"pine": 3.0, "deadwood": 1.0, "redwood": 0.8},
	TerrainNoise.Biome.SWAMP: {"willow": 3.0, "jungle": 1.5},
	TerrainNoise.Biome.RAINFOREST: {"jungle": 3.0, "redwood": 1.0, "broadleaf": 0.8},
	TerrainNoise.Biome.JUNGLE: {"jungle": 3.0, "baobab": 0.6, "broadleaf": 0.5},
	TerrainNoise.Biome.SAVANNA: {"baobab": 3.0, "broadleaf": 0.8},
	TerrainNoise.Biome.DESERT: {"deadwood": 1.0, "baobab": 0.6},
	TerrainNoise.Biome.VOLCANIC: {"deadwood": 3.0, "baobab": 0.5},
	TerrainNoise.Biome.MEDITERRANEAN: {"cherry": 2.0, "broadleaf": 2.0, "willow": 1.0},
}

const RESOURCE_TABLE: Dictionary = {
	TerrainNoise.Biome.BEACH: {"salt": 3.0, "copper": 2.0},
	TerrainNoise.Biome.PLAINS: {"herb": 2.0, "berry": 1.5},
	TerrainNoise.Biome.FOREST: {"mushroom": 2.0, "berry": 2.0, "herb": 2.0, "tree_willow": 1.0, "amber": 1.0},
	TerrainNoise.Biome.AUTUMN_WOOD: {"mushroom": 2.0, "berry": 2.0, "herb": 1.5, "amber": 1.5, "tree_cherry": 1.0},
	TerrainNoise.Biome.HILLS: {"ore": 2.0, "copper": 2.0, "silver": 1.0, "tree_redwood": 1.0},
	TerrainNoise.Biome.MOUNTAIN: {"ore": 2.0, "silver": 2.0, "gold": 1.0, "sulfur": 2.0, "crystal": 2.0},
	TerrainNoise.Biome.SNOW: {"ore": 2.0, "silver": 2.0, "crystal": 2.0},
	TerrainNoise.Biome.TUNDRA: {"ore": 2.0, "silver": 1.0, "crystal": 2.0},
	TerrainNoise.Biome.TAIGA: {"pine_resin": 2.0, "mushroom": 2.0, "herb": 2.0, "iron_ore": 2.0},
	TerrainNoise.Biome.SWAMP: {"peat": 2.0, "orchid": 2.0, "mushroom": 1.0, "tree_willow": 1.0},
	TerrainNoise.Biome.RAINFOREST: {"orchid": 2.0, "mushroom": 2.0, "tree_jungle": 2.0, "amber": 1.0, "herb": 1.0},
	TerrainNoise.Biome.JUNGLE: {"orchid": 2.0, "mushroom": 2.0, "tree_jungle": 2.0, "berry": 1.0, "herb": 1.0},
	TerrainNoise.Biome.SAVANNA: {"dry_herb": 2.0, "hide": 2.0, "copper": 2.0, "salt": 2.0},
	TerrainNoise.Biome.DESERT: {"cactus": 3.0, "salt": 1.0},
	TerrainNoise.Biome.VOLCANIC: {"obsidian": 3.0, "sulfur": 2.0},
	TerrainNoise.Biome.MEDITERRANEAN: {"olive": 2.0, "herb": 2.0, "berry": 2.0, "copper": 1.0},
}

const CREATURE_TABLE: Dictionary = {
	TerrainNoise.Biome.BEACH: ["shorebird", "red_fox"],
	TerrainNoise.Biome.PLAINS: ["rabbit", "red_deer", "wild_boar", "red_fox", "shorebird"],
	TerrainNoise.Biome.FOREST: ["rabbit", "red_deer", "wild_boar", "red_fox", "grey_wolf", "brown_bear", "lynx", "river_otter"],
	TerrainNoise.Biome.HILLS: ["red_deer", "wild_boar", "red_fox", "grey_wolf", "mountain_goat", "elk"],
	TerrainNoise.Biome.MOUNTAIN: ["mountain_goat", "snow_leopard", "grey_wolf", "brown_bear"],
	TerrainNoise.Biome.SNOW: ["arctic_hare", "snow_fox", "snow_leopard", "tundra_muskox"],
	TerrainNoise.Biome.SWAMP: ["marsh_deer", "marsh_crocodile", "marsh_heron", "river_otter", "wild_boar"],
	TerrainNoise.Biome.DESERT: ["desert_gazelle", "sand_cat", "hyena", "vulture"],
	TerrainNoise.Biome.AUTUMN_WOOD: ["red_deer", "rabbit", "red_fox", "wild_boar", "brown_bear"],
	TerrainNoise.Biome.VOLCANIC: ["ash_goat", "ember_lizard", "vulture"],
	TerrainNoise.Biome.RAINFOREST: ["tapir", "jaguar", "monkey", "marsh_heron", "river_otter"],
	TerrainNoise.Biome.JUNGLE: ["tapir", "jaguar", "monkey", "marsh_crocodile", "marsh_heron"],
	TerrainNoise.Biome.TAIGA: ["elk", "lynx", "brown_bear", "grey_wolf", "snow_fox", "river_otter"],
	TerrainNoise.Biome.TUNDRA: ["arctic_hare", "snow_fox", "tundra_muskox", "snow_leopard"],
	TerrainNoise.Biome.SAVANNA: ["desert_gazelle", "hyena", "savanna_elephant", "savanna_lion", "vulture"],
	TerrainNoise.Biome.MEDITERRANEAN: ["rabbit", "red_deer", "red_fox", "wild_boar", "shorebird"],
}

# Maximum land animals per 96 m wildlife cell. Sparse biomes stay sparse and
# dense ones are capped instead of scaling with view distance.
const WILDLIFE_BUDGET: Dictionary = {
	TerrainNoise.Biome.BEACH: 3,
	TerrainNoise.Biome.PLAINS: 4,
	TerrainNoise.Biome.FOREST: 4,
	TerrainNoise.Biome.AUTUMN_WOOD: 4,
	TerrainNoise.Biome.HILLS: 3,
	TerrainNoise.Biome.MOUNTAIN: 2,
	TerrainNoise.Biome.SNOW: 2,
	TerrainNoise.Biome.TUNDRA: 2,
	TerrainNoise.Biome.TAIGA: 3,
	TerrainNoise.Biome.SWAMP: 4,
	TerrainNoise.Biome.RAINFOREST: 4,
	TerrainNoise.Biome.JUNGLE: 4,
	TerrainNoise.Biome.SAVANNA: 4,
	TerrainNoise.Biome.DESERT: 2,
	TerrainNoise.Biome.VOLCANIC: 2,
	TerrainNoise.Biome.MEDITERRANEAN: 3,
}

## Weighted single-roll pick. Dictionary order is insertion order, so the same
## roll always yields the same species for a given table.
static func pick(weights: Dictionary, roll: float) -> String:
	var total := 0.0
	for weight in weights.values():
		total += float(weight)
	if total <= 0.0:
		return ""
	var target: float = clampf(roll, 0.0, 0.9999) * total
	for key in weights:
		target -= float(weights[key])
		if target <= 0.0:
			return str(key)
	return str(weights.keys()[weights.size() - 1])

static func tree_species(biome: int, region_name: String, roll: float) -> String:
	var region_table: Variant = REGION_TREES.get(region_name)
	if region_table is Dictionary:
		return pick(region_table, roll)
	var table: Variant = TREE_TABLE.get(biome)
	if table is Dictionary and not (table as Dictionary).is_empty():
		return pick(table, roll)
	return "broadleaf"

static func resource_kinds(biome: int) -> Array:
	var table: Variant = RESOURCE_TABLE.get(biome, {})
	return (table as Dictionary).keys() if table is Dictionary else []

## max_tier keeps high-value kinds inside dangerous territory: a calm region
## never streams a gold seam just because its hills happen to be mountainous.
static func resource_kind(biome: int, rng: RandomNumberGenerator, max_tier: int = 99) -> String:
	var table: Variant = RESOURCE_TABLE.get(biome, {})
	if not (table is Dictionary) or (table as Dictionary).is_empty():
		return ""
	if max_tier >= 99:
		return pick(table, rng.randf())
	var filtered: Dictionary = {}
	for key in table:
		if ResourceNode.tier_for(str(key)) <= max_tier:
			filtered[key] = table[key]
	if filtered.is_empty():
		return ""
	return pick(filtered, rng.randf())

static func creature_species(biome: int) -> Array:
	var species: Variant = CREATURE_TABLE.get(biome, [])
	return species if species is Array else []

static func creature_pick(biome: int, rng: RandomNumberGenerator) -> String:
	var species := creature_species(biome)
	if species.is_empty():
		return ""
	return str(species[rng.randi_range(0, species.size() - 1)])

static func wildlife_budget(biome: int) -> int:
	return int(WILDLIFE_BUDGET.get(biome, 2))
