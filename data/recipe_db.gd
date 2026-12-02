# RecipeDB - crafting recipes per station.
# Success chance rises with skill; failures still teach a little (Entropia-style) but cost materials.
class_name RecipeDB
extends RefCounted

const RECIPES: Dictionary = {
	"smelt_iron": {"name": "Smelt Iron Ingot", "station": "forge", "skill": "smithing", "min": 0.0,
		"inputs": {"iron_ore": 2}, "output": "iron_ingot", "count": 1, "base": 0.90, "gain": 0.30},
	"forge_iron_sword": {"name": "Forge Iron Sword", "station": "forge", "skill": "smithing", "min": 1.0,
		"inputs": {"iron_ingot": 3, "wood_log": 1}, "output": "iron_sword", "count": 1, "base": 0.62, "gain": 0.80},
	"forge_iron_chestplate": {"name": "Forge Iron Chestplate", "station": "forge", "skill": "smithing", "min": 4.0,
		"inputs": {"iron_ingot": 6, "wood_log": 1}, "output": "iron_chestplate", "count": 1, "base": 0.50, "gain": 1.10},
	"brew_healing": {"name": "Brew Healing Potion", "station": "alchemy", "skill": "alchemy", "min": 0.0,
		"inputs": {"moonpetal": 2, "slime_gel": 1}, "output": "healing_potion", "count": 2, "base": 0.80, "gain": 0.40},
	"smelt_copper": {"name": "Smelt Copper Ingot", "station": "forge", "skill": "smithing", "min": 0.0,
		"inputs": {"copper_ore": 2}, "output": "copper_ingot", "count": 1, "base": 0.92, "gain": 0.25},
	"smelt_silver": {"name": "Refine Silver Ingot", "station": "forge", "skill": "smithing", "min": 5.0, "inputs": {"silver_ore": 2}, "output": "silver_ingot", "count": 1, "base": 0.72, "gain": 0.65},
	"smelt_gold": {"name": "Refine Gold Ingot", "station": "forge", "skill": "smithing", "min": 8.0, "inputs": {"gold_ore": 2}, "output": "gold_ingot", "count": 1, "base": 0.58, "gain": 0.85},
	"craft_redwood_longbow": {"name": "Craft Elder Redwood Longbow", "station": "forge", "skill": "smithing", "min": 8.0, "inputs": {"redwood_heartwood": 3, "silver_ingot": 2, "leather_strip": 2}, "output": "redwood_longbow", "count": 1, "base": 0.52, "gain": 1.0},
	"brew_glowcap_tonic": {"name": "Brew Glowcap Tonic", "station": "alchemy", "skill": "alchemy", "min": 2.0, "inputs": {"glowcap": 2, "wild_berries": 2, "moonpetal": 1}, "output": "healing_potion", "count": 2, "base": 0.72, "gain": 0.6},
	"leather_strip": {"name": "Cut Leather Strips", "station": "forge", "skill": "smithing", "min": 0.0,
		"inputs": {"wolf_pelt": 1}, "output": "leather_strip", "count": 2, "base": 0.88, "gain": 0.20},
	"fang_dagger": {"name": "Fang Dagger", "station": "forge", "skill": "smithing", "min": 2.0,
		"inputs": {"wolf_fang": 3, "leather_strip": 1}, "output": "fang_dagger", "count": 1, "base": 0.65, "gain": 0.70},
	"wolf_leather": {"name": "Wolf Leather Armor", "station": "forge", "skill": "smithing", "min": 3.0,
		"inputs": {"wolf_pelt": 4, "leather_strip": 2}, "output": "wolf_leather", "count": 1, "base": 0.55, "gain": 0.90},
	"make_rod": {"name": "Craft Fishing Rod", "station": "forge", "skill": "smithing", "min": 0.0,
		"inputs": {"wood_log": 2, "leather_strip": 1}, "output": "fishing_rod", "count": 1, "base": 0.85, "gain": 0.35},
	"cook_trout": {"name": "Cook Trout", "station": "campfire", "skill": "cooking", "min": 0.0,
		"inputs": {"fish_trout": 1, "moonpetal": 1}, "output": "cooked_trout", "count": 1, "base": 0.85, "gain": 0.30},
	"cook_bass": {"name": "Cook Bass", "station": "campfire", "skill": "cooking", "min": 0.5,
		"inputs": {"fish_bass": 1, "moonpetal": 1}, "output": "cooked_bass", "count": 1, "base": 0.80, "gain": 0.35},
	"fish_stew": {"name": "Fish Stew", "station": "campfire", "skill": "cooking", "min": 1.5,
		"inputs": {"fish_trout": 1, "fish_bass": 1, "seaweed": 1}, "output": "fish_stew", "count": 1, "base": 0.70, "gain": 0.55},
	"royal_potion": {"name": "Royal Slime Tonic", "station": "alchemy", "skill": "alchemy", "min": 5.0,
		"inputs": {"royal_slime_gel": 1, "slime_core": 1, "moonpetal": 2}, "output": "healing_potion", "count": 5, "base": 0.60, "gain": 1.20},
	"enchant_blade": {"name": "Mana-Edge Rune", "station": "alchemy", "skill": "enchanting", "min": 3.0,
		"inputs": {"mana_crystal": 2, "ectoplasm": 1, "iron_ingot": 1}, "output": "iron_sword", "count": 1, "base": 0.45, "gain": 1.0},

	"forge_copper_axe": {"name": "Forge Copper Hatchet", "station": "forge", "skill": "smithing", "min": 0.5, "inputs": {"copper_ingot": 2, "wood_log": 1}, "output": "copper_axe", "count": 1, "base": 0.78, "gain": 0.45},
	"forge_copper_pickaxe": {"name": "Forge Copper Pickaxe", "station": "forge", "skill": "smithing", "min": 1.0, "inputs": {"copper_ingot": 2, "wood_log": 1}, "output": "copper_pickaxe", "count": 1, "base": 0.76, "gain": 0.5},
	"forge_copper_sickle": {"name": "Forge Copper Sickle", "station": "forge", "skill": "smithing", "min": 1.0, "inputs": {"copper_ingot": 2, "wood_log": 1}, "output": "copper_sickle", "count": 1, "base": 0.76, "gain": 0.5},
	"forge_iron_pickaxe": {"name": "Forge Iron Pickaxe", "station": "forge", "skill": "smithing", "min": 6.0, "inputs": {"iron_ingot": 4, "wood_log": 1}, "output": "iron_pickaxe", "count": 1, "base": 0.58, "gain": 1.0},
	"forge_iron_sickle": {"name": "Forge Iron Sickle", "station": "forge", "skill": "smithing", "min": 6.0, "inputs": {"iron_ingot": 4, "wood_log": 1}, "output": "iron_sickle", "count": 1, "base": 0.58, "gain": 1.0},
	"forge_silversteel_pickaxe": {"name": "Forge Silversteel Pickaxe", "station": "forge", "skill": "smithing", "min": 20.0, "inputs": {"silver_ingot": 3, "iron_ingot": 2, "wood_log": 1}, "output": "silversteel_pickaxe", "count": 1, "base": 0.4, "gain": 2.0},
	"forge_ash_spear": {"name": "Forge Ashwood Spear", "station": "forge", "skill": "smithing", "min": 0.5, "inputs": {"iron_ingot": 1, "wood_log": 2}, "output": "ash_spear", "count": 1, "base": 0.76, "gain": 0.5},
	"forge_stone_maul": {"name": "Forge Stone Maul", "station": "forge", "skill": "smithing", "min": 1.0, "inputs": {"iron_ore": 3, "wood_log": 2}, "output": "stone_maul", "count": 1, "base": 0.7, "gain": 0.55},
	"craft_shortbow": {"name": "Craft Hunter's Shortbow", "station": "forge", "skill": "smithing", "min": 1.0, "inputs": {"wood_log": 3, "leather_strip": 2}, "output": "shortbow", "count": 1, "base": 0.72, "gain": 0.55},
	"craft_apprentice_staff": {"name": "Craft Apprentice Staff", "station": "forge", "skill": "smithing", "min": 1.5, "inputs": {"wood_log": 2, "mana_crystal": 1}, "output": "apprentice_staff", "count": 1, "base": 0.68, "gain": 0.65},
	"forge_iron_battleaxe": {"name": "Forge Iron Battleaxe", "station": "forge", "skill": "smithing", "min": 4.0, "inputs": {"iron_ingot": 5, "wood_log": 2, "leather_strip": 1}, "output": "iron_battleaxe", "count": 1, "base": 0.55, "gain": 0.9},
	"forge_iron_lance": {"name": "Forge Iron Lance", "station": "forge", "skill": "smithing", "min": 4.0, "inputs": {"iron_ingot": 3, "wood_log": 2}, "output": "iron_lance", "count": 1, "base": 0.58, "gain": 0.85},
	"forge_iron_warhammer": {"name": "Forge Iron Warhammer", "station": "forge", "skill": "smithing", "min": 5.0, "inputs": {"iron_ingot": 6, "wood_log": 2}, "output": "iron_warhammer", "count": 1, "base": 0.5, "gain": 1.0},
	"forge_paired_fangs": {"name": "Forge Paired Fang Daggers", "station": "forge", "skill": "smithing", "min": 4.0, "inputs": {"wolf_fang": 5, "leather_strip": 2, "iron_ingot": 1}, "output": "paired_fang_daggers", "count": 1, "base": 0.56, "gain": 0.9},
	"forge_deepforged_cleaver": {"name": "Forge Deepforged Cleaver", "station": "forge", "skill": "smithing", "min": 18.0, "inputs": {"moonstone_ore": 4, "dragonbone": 1, "iron_ingot": 5}, "output": "deepforged_cleaver", "count": 1, "base": 0.32, "gain": 1.8},
	"forge_tidecaller_trident": {"name": "Forge Tidecaller Trident", "station": "forge", "skill": "smithing", "min": 18.0, "inputs": {"ancient_scale": 2, "tide_fang": 2, "iron_ingot": 4}, "output": "tidecaller_trident", "count": 1, "base": 0.34, "gain": 1.8},
	"forge_catacomb_breaker": {"name": "Forge Catacomb Breaker", "station": "forge", "skill": "smithing", "min": 22.0, "inputs": {"dragonbone": 2, "abyssal_chitin": 4, "moonstone_ore": 3}, "output": "catacomb_breaker", "count": 1, "base": 0.28, "gain": 2.0},
	"enchant_voidweaver_staff": {"name": "Shape Voidweaver Staff", "station": "alchemy", "skill": "enchanting", "min": 20.0, "inputs": {"heart_of_depths": 1, "runebound_core": 2, "voidsilk": 3}, "output": "voidweaver_staff", "count": 1, "base": 0.3, "gain": 2.2},
	"craft_prism_longbow": {"name": "Craft Prism Longbow", "station": "forge", "skill": "smithing", "min": 20.0, "inputs": {"prism_shard": 5, "moonstone_ore": 3, "voidsilk": 2}, "output": "prism_longbow", "count": 1, "base": 0.3, "gain": 2.0},
	"enchant_rune_wand": {"name": "Shape Runescribe Wand", "station": "alchemy", "skill": "enchanting", "min": 6.0, "inputs": {"mana_crystal": 3, "rune_fragment": 2, "wood_log": 1}, "output": "rune_wand", "count": 1, "base": 0.58, "gain": 1.1},
	"forge_ember_staff": {"name": "Forge Emberstaff", "station": "alchemy", "skill": "enchanting", "min": 8.0, "inputs": {"cinder_core": 3, "mana_crystal": 3, "wood_log": 2}, "output": "ember_staff", "count": 1, "base": 0.5, "gain": 1.3},

	# --- Expanded materials and mid-tier gear ---
	"smelt_steel": {"name": "Smelt Steel Ingot", "station": "forge", "skill": "smithing", "min": 5.0, "inputs": {"iron_ingot": 2, "sulfur": 1}, "output": "steel_ingot", "count": 1, "base": 0.72, "gain": 0.6},
	"make_hardened_leather": {"name": "Harden Leather", "station": "forge", "skill": "smithing", "min": 2.0, "inputs": {"hide": 2, "pine_resin": 1}, "output": "hardened_leather", "count": 1, "base": 0.74, "gain": 0.5},
	"weave_linen": {"name": "Weave Linen Scraps", "station": "forge", "skill": "smithing", "min": 0.0, "inputs": {"wool": 2}, "output": "linen_scrap", "count": 2, "base": 0.86, "gain": 0.3},
	"forge_iron_buckles": {"name": "Forge Iron Buckles", "station": "forge", "skill": "smithing", "min": 0.5, "inputs": {"iron_ingot": 1}, "output": "iron_buckle", "count": 2, "base": 0.88, "gain": 0.25},

	"forge_copper_sword": {"name": "Forge Copper Sword", "station": "forge", "skill": "smithing", "min": 0.5, "inputs": {"copper_ingot": 2, "wood_log": 1}, "output": "copper_sword", "count": 1, "base": 0.8, "gain": 0.4},
	"forge_steel_sword": {"name": "Forge Steel Sword", "station": "forge", "skill": "smithing", "min": 5.0, "inputs": {"steel_ingot": 3, "hardened_leather": 1}, "output": "steel_sword", "count": 1, "base": 0.6, "gain": 0.95},
	"forge_knightly_sword": {"name": "Forge Knightly Sword", "station": "forge", "skill": "smithing", "min": 9.0, "inputs": {"steel_ingot": 3, "silver_ingot": 1, "iron_buckle": 1}, "output": "knightly_sword", "count": 1, "base": 0.52, "gain": 1.3},
	"carve_bone_dagger": {"name": "Carve Bone Dagger", "station": "forge", "skill": "smithing", "min": 0.0, "inputs": {"bone": 2, "leather_strip": 1}, "output": "bone_dagger", "count": 1, "base": 0.84, "gain": 0.3},
	"forge_iron_dagger": {"name": "Forge Iron Dagger", "station": "forge", "skill": "smithing", "min": 1.5, "inputs": {"iron_ingot": 1, "leather_strip": 1}, "output": "iron_dagger", "count": 1, "base": 0.78, "gain": 0.45},
	"forge_silver_rapier": {"name": "Forge Silver Rapier", "station": "forge", "skill": "smithing", "min": 8.0, "inputs": {"silver_ingot": 2, "steel_ingot": 1, "iron_buckle": 1}, "output": "silver_rapier", "count": 1, "base": 0.54, "gain": 1.2},
	"knap_flint_hatchet": {"name": "Knap Flint Hatchet", "station": "forge", "skill": "smithing", "min": 0.0, "inputs": {"stone": 2, "wood_log": 1, "leather_strip": 1}, "output": "flint_hatchet", "count": 1, "base": 0.82, "gain": 0.3},
	"forge_copper_spear": {"name": "Forge Copper Spear", "station": "forge", "skill": "smithing", "min": 1.0, "inputs": {"copper_ingot": 2, "wood_log": 2}, "output": "copper_spear", "count": 1, "base": 0.78, "gain": 0.5},
	"forge_iron_spear": {"name": "Forge Iron Spear", "station": "forge", "skill": "smithing", "min": 4.0, "inputs": {"iron_ingot": 2, "wood_log": 2, "leather_strip": 1}, "output": "iron_spear", "count": 1, "base": 0.62, "gain": 0.85},
	"craft_hunting_bow": {"name": "Craft Hunting Bow", "station": "forge", "skill": "smithing", "min": 2.0, "inputs": {"wood_log": 3, "leather_strip": 1, "pine_resin": 1}, "output": "hunting_bow", "count": 1, "base": 0.68, "gain": 0.6},
	"craft_yew_bow": {"name": "Craft Yew Bow", "station": "forge", "skill": "smithing", "min": 6.0, "inputs": {"willow_bark": 2, "wood_log": 2, "leather_strip": 2}, "output": "yew_bow", "count": 1, "base": 0.58, "gain": 0.9},
	"craft_oak_staff": {"name": "Craft Oak Staff", "station": "forge", "skill": "smithing", "min": 2.0, "inputs": {"wood_log": 3, "moonpetal": 1}, "output": "oak_staff", "count": 1, "base": 0.7, "gain": 0.55},
	"craft_crystal_wand": {"name": "Craft Crystal Wand", "station": "alchemy", "skill": "enchanting", "min": 7.0, "inputs": {"prism_shard": 2, "mana_crystal": 2, "wood_log": 1}, "output": "crystal_wand", "count": 1, "base": 0.56, "gain": 1.0},
	"craft_scholar_wand": {"name": "Craft Scholar's Wand", "station": "alchemy", "skill": "enchanting", "min": 3.0, "inputs": {"mana_crystal": 1, "wood_log": 1, "silver_ingot": 1}, "output": "scholar_wand", "count": 1, "base": 0.64, "gain": 0.75},

	"tailor_leather_hood": {"name": "Tailor Leather Hood", "station": "forge", "skill": "smithing", "min": 1.5, "inputs": {"hardened_leather": 1, "linen_scrap": 1}, "output": "leather_hood", "count": 1, "base": 0.72, "gain": 0.5},
	"tailor_leather_vest": {"name": "Tailor Leather Vest", "station": "forge", "skill": "smithing", "min": 2.0, "inputs": {"hardened_leather": 2, "linen_scrap": 2, "iron_buckle": 1}, "output": "leather_vest", "count": 1, "base": 0.68, "gain": 0.65},
	"tailor_leather_gloves": {"name": "Tailor Leather Gloves", "station": "forge", "skill": "smithing", "min": 1.0, "inputs": {"hardened_leather": 1, "linen_scrap": 1}, "output": "leather_gloves", "count": 1, "base": 0.76, "gain": 0.4},
	"tailor_leather_leggings": {"name": "Tailor Leather Leggings", "station": "forge", "skill": "smithing", "min": 2.0, "inputs": {"hardened_leather": 2, "linen_scrap": 1}, "output": "leather_leggings", "count": 1, "base": 0.7, "gain": 0.6},
	"tailor_leather_boots": {"name": "Tailor Leather Boots", "station": "forge", "skill": "smithing", "min": 1.0, "inputs": {"hardened_leather": 1, "leather_strip": 2}, "output": "leather_boots", "count": 1, "base": 0.74, "gain": 0.45},
	"tailor_leather_cape": {"name": "Tailor Leather Cape", "station": "forge", "skill": "smithing", "min": 2.0, "inputs": {"hardened_leather": 1, "linen_scrap": 2}, "output": "leather_cape", "count": 1, "base": 0.7, "gain": 0.55},
	"tailor_wool_cloak": {"name": "Tailor Wool Cloak", "station": "forge", "skill": "smithing", "min": 0.5, "inputs": {"wool": 2, "leather_strip": 1}, "output": "wool_cloak", "count": 1, "base": 0.8, "gain": 0.35},
	"tailor_ranger_hood": {"name": "Tailor Ranger Hood", "station": "forge", "skill": "smithing", "min": 5.0, "inputs": {"hardened_leather": 2, "linen_scrap": 2}, "output": "ranger_hood", "count": 1, "base": 0.62, "gain": 0.9},
	"tailor_ranger_tunic": {"name": "Tailor Ranger Tunic", "station": "forge", "skill": "smithing", "min": 6.0, "inputs": {"hardened_leather": 3, "linen_scrap": 3, "iron_buckle": 2}, "output": "ranger_tunic", "count": 1, "base": 0.58, "gain": 1.0},
	"tailor_ranger_leggings": {"name": "Tailor Ranger Leggings", "station": "forge", "skill": "smithing", "min": 5.5, "inputs": {"hardened_leather": 2, "linen_scrap": 2}, "output": "ranger_leggings", "count": 1, "base": 0.6, "gain": 0.9},
	"tailor_ranger_boots": {"name": "Tailor Ranger Boots", "station": "forge", "skill": "smithing", "min": 5.0, "inputs": {"hardened_leather": 2, "leather_strip": 2}, "output": "ranger_boots", "count": 1, "base": 0.64, "gain": 0.85},
	"tailor_ranger_cloak": {"name": "Tailor Ranger Cloak", "station": "forge", "skill": "smithing", "min": 5.0, "inputs": {"hardened_leather": 2, "linen_scrap": 2, "pine_resin": 1}, "output": "ranger_cloak", "count": 1, "base": 0.62, "gain": 0.9},
	"forge_iron_helm": {"name": "Forge Iron Helm", "station": "forge", "skill": "smithing", "min": 4.0, "inputs": {"iron_ingot": 2, "leather_strip": 1}, "output": "iron_helm", "count": 1, "base": 0.6, "gain": 0.85},
	"forge_iron_pauldrons": {"name": "Forge Iron Pauldrons", "station": "forge", "skill": "smithing", "min": 4.0, "inputs": {"iron_ingot": 2, "iron_buckle": 2}, "output": "iron_pauldrons", "count": 1, "base": 0.6, "gain": 0.85},
	"forge_iron_gauntlets": {"name": "Forge Iron Gauntlets", "station": "forge", "skill": "smithing", "min": 4.0, "inputs": {"iron_ingot": 2, "leather_strip": 2}, "output": "iron_gauntlets", "count": 1, "base": 0.62, "gain": 0.8},
	"forge_iron_greaves": {"name": "Forge Iron Greaves", "station": "forge", "skill": "smithing", "min": 4.5, "inputs": {"iron_ingot": 3, "leather_strip": 1}, "output": "iron_greaves", "count": 1, "base": 0.58, "gain": 0.9},
	"forge_iron_sabatons": {"name": "Forge Iron Sabatons", "station": "forge", "skill": "smithing", "min": 4.0, "inputs": {"iron_ingot": 2, "leather_strip": 2}, "output": "iron_sabatons", "count": 1, "base": 0.6, "gain": 0.85},
	"forge_steel_cuirass": {"name": "Forge Steel Cuirass", "station": "forge", "skill": "smithing", "min": 6.0, "inputs": {"steel_ingot": 4, "hardened_leather": 2, "iron_buckle": 2}, "output": "steel_cuirass", "count": 1, "base": 0.55, "gain": 1.1},

	"brew_greater_healing": {"name": "Brew Greater Healing Potion", "station": "alchemy", "skill": "alchemy", "min": 4.0, "inputs": {"healing_potion": 2, "royal_slime_gel": 1, "moonpetal": 1}, "output": "greater_healing_potion", "count": 1, "base": 0.68, "gain": 0.8},
	"brew_mana_potion": {"name": "Brew Spirit Potion", "station": "alchemy", "skill": "alchemy", "min": 2.0, "inputs": {"moonpetal": 2, "ectoplasm": 1}, "output": "mana_potion", "count": 2, "base": 0.72, "gain": 0.6},
	"brew_herbal_tonic": {"name": "Brew Herbal Tonic", "station": "alchemy", "skill": "alchemy", "min": 1.0, "inputs": {"glowcap": 1, "wild_berries": 1, "linen_scrap": 1}, "output": "herbal_tonic", "count": 2, "base": 0.78, "gain": 0.45},
	"make_bandages": {"name": "Roll Linen Bandages", "station": "campfire", "skill": "cooking", "min": 0.0, "inputs": {"linen_scrap": 2}, "output": "bandage", "count": 3, "base": 0.9, "gain": 0.2},
	"cook_trail_ration": {"name": "Pack Trail Rations", "station": "campfire", "skill": "cooking", "min": 0.5, "inputs": {"bread": 1, "cooked_trout": 1}, "output": "trail_ration", "count": 3, "base": 0.82, "gain": 0.35},
	"cook_honey_loaf": {"name": "Bake Honey Loaf", "station": "campfire", "skill": "cooking", "min": 2.0, "inputs": {"flour": 2, "egg": 1, "farm_berries": 1}, "output": "honey_loaf", "count": 2, "base": 0.74, "gain": 0.55},
	"brew_spiced_tea": {"name": "Brew Spiced Tea", "station": "campfire", "skill": "cooking", "min": 1.0, "inputs": {"pine_resin": 1, "moonpetal": 1, "wild_berries": 1}, "output": "spiced_tea", "count": 2, "base": 0.8, "gain": 0.4},

}


static func for_station(station: String) -> Array:
	var out: Array = []
	for id in RECIPES.keys():
		if RECIPES[id]["station"] == station:
			out.append(id)
	return out

static func success_chance(recipe_id: String, skill_value: float) -> float:
	var r: Dictionary = RECIPES[recipe_id]
	return clampf(float(r["base"]) + (skill_value - float(r["min"])) * 0.02, 0.10, 0.98)
