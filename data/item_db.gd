# ItemDB - static item definitions + helpers.
# Item *instances* are plain Dictionaries: {"id", "count", "grade", "dur"}.
# Grades (Normal -> Legendary) multiply an item's stats - the "Grid" of this game.
class_name ItemDB
extends RefCounted

const GRADES: Array = [
	{"name": "Normal", "color": Color(0.82, 0.82, 0.84), "mult": 1.0},
	{"name": "Fine", "color": Color(0.45, 0.88, 0.50), "mult": 1.15},
	{"name": "Rare", "color": Color(0.42, 0.68, 1.00), "mult": 1.35},
	{"name": "Unique", "color": Color(0.78, 0.48, 1.00), "mult": 1.70},
	{"name": "Epic", "color": Color(1.00, 0.66, 0.22), "mult": 2.20},
	{"name": "Legendary", "color": Color(1.00, 0.32, 0.28), "mult": 3.00},
]

# Armour is worn as separate pieces. "chest" is the old single-armour slot,
# so legacy saves migrate onto a real piece instead of being dropped.
const ARMOR_SLOTS: Array = ["head", "shoulders", "chest", "hands", "legs", "feet", "back"]
const EQUIP_SLOTS: Array = ["weapon", "head", "shoulders", "chest", "hands", "legs", "feet", "back"]
const SLOT_LABELS: Dictionary = {
	"weapon": "Weapon",
	"head": "Head",
	"shoulders": "Shoulders",
	"chest": "Chest",
	"hands": "Hands",
	"legs": "Legs",
	"feet": "Feet",
	"back": "Back",
}

const TYPE_COLORS: Dictionary = {
	"material": Color(0.35, 0.42, 0.52),
	"weapon": Color(0.55, 0.30, 0.30),
	"armor": Color(0.30, 0.42, 0.58),
	"consumable": Color(0.30, 0.52, 0.36),
	"tool": Color(0.46, 0.36, 0.22),
}

const ITEMS: Dictionary = {
	# --- Materials ---
	"iron_ore": {"name": "Iron Ore", "type": "material", "value": 6, "stack": 99, "glyph": "Fe",
		"desc": "Heavy, rust-flecked ore. Smelt it at a forge."},
	"iron_ingot": {"name": "Iron Ingot", "type": "material", "value": 15, "stack": 99, "glyph": "In",
		"desc": "A bar of smelted iron. The start of every good blade."},
	"wood_log": {"name": "Wood Log", "type": "material", "value": 4, "stack": 99, "glyph": "Wd",
		"desc": "A sturdy log. Handles, hafts and fuel."},
	"stone": {"name": "Stone", "type": "material", "value": 1, "stack": 99, "glyph": "St",
		"desc": "A rounded field stone. Sling ammo, a wall course, or a hammer stone."},
	"branch": {"name": "Branch", "type": "material", "value": 2, "stack": 99, "glyph": "Bn",
		"desc": "A sound fallen branch. Kindling and the start of every haft."},
	"river_clay": {"name": "River Clay", "type": "material", "value": 3, "stack": 99, "glyph": "Rc",
		"desc": "Smooth wet clay from a stream bank. Potters and daubers want it."},
	"reed_bundle": {"name": "Reed Bundle", "type": "material", "value": 3, "stack": 99, "glyph": "Rb",
		"desc": "Cut river reeds. Thatching, weaving and light bindings."},
	"moonpetal": {"name": "Moonpetal", "type": "material", "value": 8, "stack": 99, "glyph": "Mp",
		"desc": "A pale flower that glows softly at night. Alchemists prize it."},
	"peat": {"name": "Peat Moss", "type": "material", "value": 5, "stack": 99, "glyph": "Pt", "desc": "Dense marsh fuel and soil amendment."},
	"cactus_fiber": {"name": "Cactus Fiber", "type": "material", "value": 9, "stack": 99, "glyph": "Cf", "desc": "Tough desert fiber used for bindings."},
	"obsidian_shard": {"name": "Obsidian Shard", "type": "material", "value": 22, "stack": 99, "glyph": "Ob", "desc": "Sharp volcanic glass."},
	"rare_orchid": {"name": "Marsh Orchid", "type": "material", "value": 32, "stack": 30, "glyph": "Or", "desc": "A rare flower from deep wetlands."},
	"amber_resin": {"name": "Amber Resin", "type": "material", "value": 18, "stack": 99, "glyph": "Ar", "desc": "Golden resin gathered from ancient trees."},
	"pine_resin": {"name": "Pine Resin", "type": "material", "value": 12, "stack": 99, "glyph": "Pr", "desc": "Aromatic sap tapped from taiga pines. Binds poultices and bowstrings."},
	"dry_herb": {"name": "Sun-Dried Herbs", "type": "material", "value": 6, "stack": 99, "glyph": "Dh", "desc": "Cured savanna herbs that keep well on long roads."},
	"olive": {"name": "Olives", "type": "material", "value": 7, "stack": 99, "glyph": "Ol", "desc": "Oil-rich fruit from warm coastal groves."},
	"wild_apple": {"name": "Wild Apple", "type": "consumable", "value": 6, "stack": 30, "glyph": "Ap",
		"heal": 12.0, "desc": "A crisp wild apple from the orchard. Restores 12 health."},
	"orange": {"name": "Orange", "type": "consumable", "value": 7, "stack": 30, "glyph": "Og",
		"heal": 14.0, "desc": "A sweet orange from the grove. Restores 14 health."},
	"pear": {"name": "Pear", "type": "consumable", "value": 6, "stack": 30, "glyph": "Pr",
		"heal": 11.0, "desc": "A buttery pear from the orchard. Restores 11 health."},
	"plum": {"name": "Plum", "type": "consumable", "value": 7, "stack": 30, "glyph": "Pu",
		"heal": 13.0, "desc": "A juicy plum from the tree. Restores 13 health."},
	"peach": {"name": "Peach", "type": "consumable", "value": 8, "stack": 30, "glyph": "Ph",
		"heal": 16.0, "desc": "A ripe peach from the orchard. Restores 16 health."},
	"banana": {"name": "Banana", "type": "consumable", "value": 5, "stack": 30, "glyph": "Bn",
		"heal": 9.0, "desc": "A starchy banana from the jungle. Restores 9 health."},
	"hide": {"name": "Animal Hide", "type": "material", "value": 10, "stack": 99, "glyph": "Hd", "desc": "A tough hide, cured for leather and bindings."},
	"moonberry_preserve": {"name": "Moonberry Preserve", "type": "consumable", "value": 28, "stack": 20, "glyph": "Mb", "heal": 32.0, "desc": "A sweet preserve discovered through cooking experiments."},
	"slime_gel": {"name": "Slime Gel", "type": "material", "value": 3, "stack": 99, "glyph": "Gl",
		"desc": "Sticky, faintly warm. Good alchemical binder."},
	"slime_core": {"name": "Slime Core", "type": "material", "value": 40, "stack": 99, "glyph": "Co",
		"desc": "A dense glowing core. Arcane scholars pay well for these."},
	# --- Farming, husbandry and settlement production ---
	"wheat_seed": {"name": "Wheat Seeds", "type": "material", "value": 2, "stack": 99, "glyph": "Ws", "desc": "Plant in prepared soil. Water and tend until ripe."},
	"carrot_seed": {"name": "Carrot Seeds", "type": "material", "value": 3, "stack": 99, "glyph": "Cs", "desc": "A hardy root crop for kitchen gardens."},
	"berry_seed": {"name": "Berry Seeds", "type": "material", "value": 4, "stack": 99, "glyph": "Bs", "desc": "Plant a berry bush and prune it as it grows."},
	"hay": {"name": "Hay Bundle", "type": "material", "value": 3, "stack": 99, "glyph": "Hy", "desc": "Feed for penned livestock."},
	"wheat": {"name": "Wheat", "type": "material", "value": 5, "stack": 99, "glyph": "Wh", "desc": "Harvested grain for flour and feed."},
	"carrot": {"name": "Carrot", "type": "material", "value": 6, "stack": 99, "glyph": "Cr", "desc": "A fresh garden root."},
	"farm_berries": {"name": "Cultivated Berries", "type": "material", "value": 8, "stack": 99, "glyph": "Cb", "desc": "Sweet berries from a tended bush."},
	"egg": {"name": "Fresh Egg", "type": "material", "value": 7, "stack": 99, "glyph": "Eg", "desc": "Collected from a well-cared-for hen."},
	"milk": {"name": "Fresh Milk", "type": "material", "value": 10, "stack": 99, "glyph": "Mi", "desc": "Fresh milk from a healthy cow."},
	"wool": {"name": "Raw Wool", "type": "material", "value": 9, "stack": 99, "glyph": "Wo", "desc": "A fleece ready for spinning."},
	"animal_fur": {"name": "Soft Animal Fur", "type": "material", "value": 6, "stack": 99, "glyph": "Af", "desc": "Collected during seasonal grooming."},
	"flour": {"name": "Stoneground Flour", "type": "material", "value": 7, "stack": 99, "glyph": "Fl", "desc": "Ground grain ready for baking."},
	"bread": {"name": "Country Bread", "type": "consumable", "value": 16, "stack": 20, "glyph": "Br", "heal": 18.0, "desc": "Fresh bread made from player-grown grain."},
	"wood_plank": {"name": "Cut Wood Plank", "type": "material", "value": 7, "stack": 99, "glyph": "Wp", "desc": "Seasoned lumber prepared by a carpenter."},
	"cheese": {"name": "Farmstead Cheese", "type": "consumable", "value": 22, "stack": 20, "glyph": "Ch", "heal": 24.0, "desc": "Aged cheese from a small dairy."},
	# --- Gathering tools ---
	# Tools live in the pack, not an equipment slot (the fishing rod set the
	# precedent). tool_tier gates the resource tiers the tool can work.
	"worn_pickaxe": {"name": "Worn Pickaxe", "type": "tool", "value": 8, "stack": 1, "glyph": "Pk", "tool_class": "pickaxe", "tool_tier": 1,
		"desc": "A chipped but serviceable pickaxe. Enough for surface iron and copper."},
	"copper_pickaxe": {"name": "Copper Pickaxe", "type": "tool", "value": 60, "stack": 1, "glyph": "Pk", "tool_class": "pickaxe", "tool_tier": 2,
		"desc": "A smithed copper pickaxe. Cuts into silver seams and harder stone."},
	"iron_pickaxe": {"name": "Iron Pickaxe", "type": "tool", "value": 180, "stack": 1, "glyph": "Pk", "tool_class": "pickaxe", "tool_tier": 3,
		"desc": "A heavy iron pickaxe built for mountain seams and crystal veins."},
	"silversteel_pickaxe": {"name": "Silversteel Pickaxe", "type": "tool", "value": 520, "stack": 1, "glyph": "Pk", "tool_class": "pickaxe", "tool_tier": 4,
		"desc": "A master smith's pickaxe that rings like a bell on glacial crystal."},
	"worn_hatchet": {"name": "Worn Hatchet", "type": "tool", "value": 8, "stack": 1, "glyph": "Ht", "tool_class": "axe", "tool_tier": 1,
		"desc": "A dull hatchet for soft timber. Replace it before felling hardwoods."},
	"worn_sickle": {"name": "Worn Sickle", "type": "tool", "value": 8, "stack": 1, "glyph": "Sk", "tool_class": "sickle", "tool_tier": 1,
		"desc": "A small harvest sickle. Proper for common herbs and berries."},
	"copper_sickle": {"name": "Copper Sickle", "type": "tool", "value": 55, "stack": 1, "glyph": "Sk", "tool_class": "sickle", "tool_tier": 2,
		"desc": "A bright copper sickle that parts fibrous stems cleanly."},
	"iron_sickle": {"name": "Iron Sickle", "type": "tool", "value": 170, "stack": 1, "glyph": "Sk", "tool_class": "sickle", "tool_tier": 3,
		"desc": "An iron sickle for rare blooms in dangerous country."},
	# --- Weapons ---
	"rusty_sword": {"name": "Rusty Sword", "type": "weapon", "value": 4, "stack": 1, "glyph": "Sw",
		"damage": 10.0, "durability": 50.0, "weapon_class": "sword", "desc": "Seen better days. Better than nothing."},
	"iron_sword": {"name": "Iron Sword", "type": "weapon", "value": 70, "stack": 1, "glyph": "Is",
		"damage": 18.0, "durability": 120.0, "weapon_class": "sword", "desc": "A properly forged blade."},
	# --- Armor ---
	"cloth_tunic": {"name": "Cloth Tunic", "type": "armor", "slot": "chest", "value": 3, "stack": 1, "glyph": "Ct",
		"armor": 1.0, "durability": 80.0, "desc": "Patched, but warm."},
	"iron_chestplate": {"name": "Iron Chestplate", "type": "armor", "slot": "chest", "value": 110, "stack": 1, "glyph": "Ic",
		"armor": 5.0, "durability": 200.0, "desc": "Heavy plate. It will turn a few blows."},
	# --- Consumables ---
	"healing_potion": {"name": "Healing Potion", "type": "consumable", "value": 20, "stack": 20, "glyph": "Hp",
		"heal": 45.0, "desc": "Restores 45 health. Press Q to drink."},
	# --- Monster / boss materials ---
	"wolf_pelt": {"name": "Wolf Pelt", "type": "material", "value": 12, "stack": 99, "glyph": "Wp",
		"desc": "Thick grey fur from wild wolves."},
	"wolf_fang": {"name": "Wolf Fang", "type": "material", "value": 10, "stack": 99, "glyph": "Wf",
		"desc": "Sharp fang. Trophy and craft material."},
	"alpha_fang": {"name": "Alpha Fang", "type": "material", "value": 55, "stack": 20, "glyph": "Af",
		"desc": "Massive fang from an Alpha Wolf."},
	"bone": {"name": "Bone", "type": "material", "value": 4, "stack": 99, "glyph": "Bn",
		"desc": "Creature bone."},
	"beast_hide": {"name": "Beast Hide", "type": "material", "value": 16, "stack": 99, "glyph": "Bh",
		"desc": "Tough hide from a large beast."},
	"bandit_coin": {"name": "Worn Coin", "type": "material", "value": 5, "stack": 99, "glyph": "Bc",
		"desc": "Looted currency."},
	"captain_badge": {"name": "Captain Badge", "type": "material", "value": 35, "stack": 20, "glyph": "Cb",
		"desc": "Proof of a warlord's fall."},
	"chitin": {"name": "Chitin", "type": "material", "value": 11, "stack": 99, "glyph": "Ch",
		"desc": "Hard plate from crawlers."},
	"ectoplasm": {"name": "Ectoplasm", "type": "material", "value": 18, "stack": 99, "glyph": "Ec",
		"desc": "Wispy residue of night wisps."},
	"mana_crystal": {"name": "Mana Crystal", "type": "material", "value": 28, "stack": 99, "glyph": "Mc",
		"desc": "Condensed magic."},
	"royal_slime_gel": {"name": "Royal Slime Gel", "type": "material", "value": 60, "stack": 20, "glyph": "Rg",
		"desc": "Gel from the King Slime. Rare reagent."},
	"serpent_scale": {"name": "Serpent Scale", "type": "material", "value": 22, "stack": 99, "glyph": "Ss",
		"desc": "Iridescent scale of the Tide Serpent."},
	"pearl": {"name": "Pearl", "type": "material", "value": 40, "stack": 50, "glyph": "Pr",
		"desc": "Smooth ocean pearl."},
	"coral_fragment": {"name": "Coral Fragment", "type": "material", "value": 14, "stack": 99, "glyph": "Cf",
		"desc": "Hard reef piece."},
	"tide_fang": {"name": "Tide Fang", "type": "material", "value": 70, "stack": 10, "glyph": "Tf",
		"desc": "A fang torn from the Tide Serpent."},
	"warlord_blade": {"name": "Warlord Blade", "type": "weapon", "value": 160, "stack": 1, "glyph": "Wb",
		"damage": 26.0, "durability": 160.0, "weapon_class": "sword", "desc": "Heavy curved blade of the Bandit Warlord."},

	"fish_minnow": {"name": "Minnow", "type": "material", "value": 3, "stack": 99, "glyph": "Mn", "desc": "Tiny freshwater fish."},
	"fish_trout": {"name": "River Trout", "type": "material", "value": 8, "stack": 99, "glyph": "Tr", "desc": "Common river fish. Good eating."},
	"fish_bass": {"name": "Bass", "type": "material", "value": 12, "stack": 99, "glyph": "Bs", "desc": "Meaty freshwater catch."},
	"fish_mackerel": {"name": "Mackerel", "type": "material", "value": 14, "stack": 99, "glyph": "Mk", "desc": "Oily sea fish."},
	"fish_glowfin": {"name": "Glowfin", "type": "material", "value": 55, "stack": 20, "glyph": "Gf", "desc": "Rare luminescent fish."},
	"fish_koi": {"name": "Moonlit Koi", "type": "material", "value": 28, "stack": 40, "glyph": "Koi", "desc": "A colourful freshwater fish found in quiet lakes."},
	"fish_sunfish": {"name": "Sunfish", "type": "material", "value": 32, "stack": 40, "glyph": "Sun", "desc": "A deep-bodied fish that drifts through warm coastal waters."},
	"fish_parrotfish": {"name": "Parrotfish", "type": "material", "value": 38, "stack": 40, "glyph": "Prt", "desc": "A reef grazer with vivid scales and a beak-like mouth."},
	"fish_angler": {"name": "Abyss Angler", "type": "material", "value": 72, "stack": 20, "glyph": "Ang", "desc": "A rare deep-water fish with a luminous lure."},
	"fish_swordfish": {"name": "Swordfish", "type": "material", "value": 64, "stack": 20, "glyph": "Swf", "desc": "A powerful pelagic fish with a long pointed bill."},
	"fish_puffer": {"name": "Pufferfish", "type": "material", "value": 24, "stack": 40, "glyph": "Puf", "desc": "A round reef fish covered in defensive spines."},
	"seaweed": {"name": "Seaweed", "type": "material", "value": 3, "stack": 99, "glyph": "Sw", "desc": "Edible marine plant."},
	"scale_shard": {"name": "Scale Shard", "type": "material", "value": 9, "stack": 99, "glyph": "Sc", "desc": "Shiny fish scale."},
	"fishing_rod": {"name": "Fishing Rod", "type": "material", "value": 30, "stack": 1, "glyph": "Rd", "desc": "Cast near water (F)."},
	"leather_strip": {"name": "Leather Strip", "type": "material", "value": 8, "stack": 99, "glyph": "Ls", "desc": "Cut from pelts."},
	"cooked_trout": {"name": "Cooked Trout", "type": "consumable", "value": 18, "stack": 20, "glyph": "Ct", "heal": 25.0, "desc": "Restores 25 health."},
	"cooked_bass": {"name": "Cooked Bass", "type": "consumable", "value": 24, "stack": 20, "glyph": "Cb", "heal": 40.0, "desc": "Restores 40 health."},
	"cooked_mackerel": {"name": "Grilled Mackerel", "type": "consumable", "value": 28, "stack": 20, "glyph": "Cm", "heal": 34.0, "desc": "A smoky sea meal. Restores 34 health."},
	"fish_stew": {"name": "Fish Stew", "type": "consumable", "value": 35, "stack": 20, "glyph": "Fs", "heal": 60.0, "desc": "Hearty meal. Restores 60 health."},
	"copper_ore": {"name": "Copper Ore", "type": "material", "value": 5, "stack": 99, "glyph": "Cu", "desc": "Soft metal ore."},
	"copper_ingot": {"name": "Copper Ingot", "type": "material", "value": 12, "stack": 99, "glyph": "Ci", "desc": "Smelted copper."},
	"silver_ore": {"name": "Silver Ore", "type": "material", "value": 22, "stack": 99, "glyph": "Ag", "desc": "Pale precious ore used for fine alloys and charms."},
	"gold_ore": {"name": "Gold Ore", "type": "material", "value": 38, "stack": 99, "glyph": "Au", "desc": "Rare gold-bearing stone from high mountain seams."},
	"sulfur": {"name": "Sulfur", "type": "material", "value": 9, "stack": 99, "glyph": "Su", "desc": "Sharp-smelling mineral used in alchemy and explosives."},
	"glowcap": {"name": "Glowcap Mushroom", "type": "material", "value": 11, "stack": 99, "glyph": "Gc", "desc": "A luminous mushroom found in damp forest shade."},
	"wild_berries": {"name": "Wild Berries", "type": "material", "value": 5, "stack": 99, "glyph": "Wb", "desc": "Sweet seasonal berries gathered from thorny shrubs."},
	"salt_crystal": {"name": "Salt Crystal", "type": "material", "value": 7, "stack": 99, "glyph": "Na", "desc": "Mineral salt gathered from coastal flats."},
	"redwood_heartwood": {"name": "Redwood Heartwood", "type": "material", "value": 28, "stack": 99, "glyph": "Rh", "desc": "Dense, ancient timber from monumental redwoods."},
	"silver_ingot": {"name": "Silver Ingot", "type": "material", "value": 48, "stack": 99, "glyph": "Ag", "desc": "Refined silver for fine weapons, fittings and jewellery."},
	"gold_ingot": {"name": "Gold Ingot", "type": "material", "value": 82, "stack": 99, "glyph": "Au", "desc": "Refined gold prized by merchants and master artisans."},
	"redwood_longbow": {"name": "Elder Redwood Longbow", "type": "weapon", "value": 185, "stack": 1, "glyph": "Rb", "damage": 25.0, "durability": 180.0, "weapon_class": "bow", "desc": "A powerful longbow carved from ancient heartwood."},
	"willow_bark": {"name": "Silver Willow Bark", "type": "material", "value": 10, "stack": 99, "glyph": "Wb", "desc": "Flexible bark prized by herbalists and bowyers."},
	"baobab_fiber": {"name": "Baobab Fibre", "type": "material", "value": 16, "stack": 99, "glyph": "Bf", "desc": "Strong fibrous material from giant dryland trees."},
	"cherrywood": {"name": "Cherrywood", "type": "material", "value": 18, "stack": 99, "glyph": "Cw", "desc": "Fine-grained timber with a warm rose colour."},
	"jungle_hardwood": {"name": "Jungle Hardwood", "type": "material", "value": 23, "stack": 99, "glyph": "Jh", "desc": "Heavy tropical timber used for durable tools and structures."},
	"fang_dagger": {"name": "Fang Dagger", "type": "weapon", "value": 55, "stack": 1, "glyph": "Fd", "damage": 14.0, "durability": 90.0, "weapon_class": "dagger", "desc": "Crafted from wolf fangs."},
	"wolf_leather": {"name": "Wolf Leather Armor", "type": "armor", "slot": "chest", "value": 85, "stack": 1, "glyph": "Wl", "armor": 3.5, "durability": 140.0, "desc": "Light armor from wolf pelts."},
	"guardian_blade": {"name": "Guardian Blade", "type": "weapon", "value": 200, "stack": 1, "glyph": "Gb",
		"damage": 28.0, "durability": 180.0, "weapon_class": "sword", "set": "guardian", "desc": "Depths unique. Set: Guardian."},
	"guardian_plate": {"name": "Guardian Plate", "type": "armor", "slot": "chest", "value": 180, "stack": 1, "glyph": "Gp",
		"armor": 7.0, "durability": 220.0, "set": "guardian", "desc": "Depths unique. Set: Guardian."},
	"packlord_fang": {"name": "Packlord Fang", "type": "weapon", "value": 210, "stack": 1, "glyph": "Pf",
		"damage": 30.0, "durability": 170.0, "weapon_class": "dagger", "set": "packlord", "desc": "Alpha unique. Set: Packlord."},
	"packlord_cloak": {"name": "Packlord Cloak", "type": "armor", "slot": "back", "value": 190, "stack": 1, "glyph": "Pc",
		"armor": 5.5, "durability": 160.0, "set": "packlord", "desc": "Alpha unique. Set: Packlord."},


	"moonstone_ore": {"name": "Moonstone Ore", "type": "material", "value": 95, "stack": 30, "glyph": "Mo", "desc": "A pale ore found only in the deepest crystal seams."},
	"voidsilk": {"name": "Voidsilk", "type": "material", "value": 130, "stack": 20, "glyph": "Vs", "desc": "Silk spun by abyssal cave hunters. Used for rare armour linings."},
	"dragonbone": {"name": "Dragonbone", "type": "material", "value": 220, "stack": 10, "glyph": "Db", "desc": "A dense bone fragment from an ancient subterranean wyrm."},
	"ancient_scale": {"name": "Ancient Scale", "type": "material", "value": 260, "stack": 10, "glyph": "As", "desc": "A scale shed by a rare elder beast deep below the world."},
	"heart_of_depths": {"name": "Heart of the Depths", "type": "material", "value": 600, "stack": 3, "glyph": "Hd", "desc": "A living mineral heart carried by the rarest dungeon guardians."},
	"forgotten_essence": {"name": "Forgotten Essence", "type": "material", "value": 180, "stack": 10, "glyph": "Fe", "desc": "A relic left by a rare dungeon predator."},
	"runebound_core": {"name": "Runebound Core", "type": "material", "value": 240, "stack": 10, "glyph": "Rc", "desc": "A core pulsing with ancient runic power."},
	"abyssal_relic": {"name": "Abyssal Relic", "type": "material", "value": 350, "stack": 5, "glyph": "Ar", "desc": "A relic from a creature touched by the abyss."},
	"eclipse_edge": {"name": "Eclipse Edge", "type": "weapon", "value": 950, "stack": 1, "glyph": "Ee", "damage": 46.0, "durability": 320.0, "weapon_class": "sword", "desc": "Legendary blade. Its strikes resonate with the abyss."},
	"warden_heartplate": {"name": "Warden Heartplate", "type": "armor", "slot": "chest", "value": 900, "stack": 1, "glyph": "Wh", "armor": 13.0, "durability": 380.0, "desc": "Legendary armour forged around a living core."},
	"spore_sac": {"name": "Spore Sac", "type": "material", "value": 16, "stack": 99, "glyph": "Sp", "desc": "A glowing sac harvested from fungal stalkers."},
	"field_notes": {"name": "Field Notes", "type": "material", "value": 12, "stack": 99, "glyph": "Fn", "desc": "Observations and sketches collected while exploring the living world."},
	"hearthroot_survey_seal": {"name": "Hearthroot Survey Seal", "type": "tool", "value": 180, "stack": 1, "glyph": "Hs", "desc": "The first dungeon's victory seal. Opens the hidden Hearthroot old-road route and records a new overworld lead."},
	"bronze_charter": {"name": "Bronze Charter", "type": "material", "value": 320, "stack": 5, "glyph": "Bc", "desc": "The Gilded Concord's founding oath, engraved on a surviving bronze leaf."},
	"choir_seed": {"name": "Choir Seed", "type": "material", "value": 350, "stack": 5, "glyph": "Cs", "desc": "A living seed that remembers the songs of the Verdant Choir."},
	"prism_heart": {"name": "Prism Heart", "type": "material", "value": 390, "stack": 5, "glyph": "Ph", "desc": "A resonant crystal holding a memory from the Prism Enclave."},
	"king_signet": {"name": "Sepulchral Signet", "type": "material", "value": 420, "stack": 5, "glyph": "Ks", "desc": "The seal of the last monarch of the Sepulchral Court."},
	"ember_insignia": {"name": "Cinder Insignia", "type": "material", "value": 450, "stack": 5, "glyph": "Ei", "desc": "A forge-mark granted to the smith-priests of the Cinder Dominion."},
	"glacier_scripture": {"name": "Glacier Scripture", "type": "material", "value": 480, "stack": 5, "glyph": "Gs", "desc": "A page preserved in perfect ice by the Glacial Monastery."},
	"drowned_signet": {"name": "Thalassian Signet", "type": "material", "value": 520, "stack": 5, "glyph": "Ts", "desc": "The insignia of the rulers of the drowned ports."},
	"worldroot_sapling": {"name": "Worldroot Sapling", "type": "material", "value": 570, "stack": 5, "glyph": "Ws", "desc": "A living offshoot carrying the memory of the Worldroot Communion."},
	"starless_crown": {"name": "Starless Crown", "type": "material", "value": 640, "stack": 5, "glyph": "Sc", "desc": "A dark circlet forged by the Starless Court."},
	"celestial_codex": {"name": "Celestial Codex", "type": "material", "value": 750, "stack": 5, "glyph": "Cc", "desc": "A star-map and archive of all ten subterranean civilizations."},
	"void_essence": {"name": "Void Essence", "type": "material", "value": 175, "stack": 30, "glyph": "Ve", "desc": "A cold residue left by abyssal organisms."},
	"astral_dust": {"name": "Astral Dust", "type": "material", "value": 210, "stack": 30, "glyph": "Ad", "desc": "A luminous powder shed by the Archive's star-bound guardians."},

	"prism_shard": {"name": "Prism Shard", "type": "material", "value": 34, "stack": 99, "glyph": "Ps", "desc": "A resonant shard from a crystal mimic."},
	"cinder_core": {"name": "Cinder Core", "type": "material", "value": 28, "stack": 99, "glyph": "Cc", "desc": "A smouldering core from a cinder hound."},
	"drowned_sigil": {"name": "Drowned Sigil", "type": "material", "value": 32, "stack": 99, "glyph": "Ds", "desc": "A waterlogged rune carried by drowned guards."},
	"rune_fragment": {"name": "Rune Fragment", "type": "material", "value": 38, "stack": 99, "glyph": "Rf", "desc": "A fragment of ancient labyrinth magic."},
	"abyssal_chitin": {"name": "Abyssal Chitin", "type": "material", "value": 42, "stack": 99, "glyph": "Ac", "desc": "Dense armour plate from an abyss mantis."},


	# --- Expanded weapon families ---
	"copper_axe": {"name": "Copper Hatchet", "type": "weapon", "value": 48, "stack": 1, "glyph": "Ha", "damage": 13.0, "durability": 95.0, "weapon_class": "axe", "attack_speed": 0.92, "tool_class": "axe", "tool_tier": 2, "desc": "A practical chopping axe that doubles as a weapon."},
	"iron_battleaxe": {"name": "Iron Battleaxe", "type": "weapon", "value": 145, "stack": 1, "glyph": "Ba", "damage": 25.0, "durability": 175.0, "weapon_class": "axe", "attack_speed": 0.78, "tool_class": "axe", "tool_tier": 3, "desc": "A broad, heavy axe built to split shields and armour."},
	"deepforged_cleaver": {"name": "Deepforged Cleaver", "type": "weapon", "value": 520, "stack": 1, "glyph": "Dc", "damage": 39.0, "durability": 290.0, "weapon_class": "axe", "attack_speed": 0.74, "tool_class": "axe", "tool_tier": 4, "desc": "A dungeon-forged executioner's axe with a mineral-dark edge."},
	"ash_spear": {"name": "Ashwood Spear", "type": "weapon", "value": 52, "stack": 1, "glyph": "As", "damage": 13.5, "durability": 105.0, "weapon_class": "spear", "attack_speed": 1.08, "reach": 3.8, "desc": "A balanced spear with a hardened ashwood shaft."},
	"iron_lance": {"name": "Iron Lance", "type": "weapon", "value": 155, "stack": 1, "glyph": "Il", "damage": 24.0, "durability": 185.0, "weapon_class": "spear", "attack_speed": 0.98, "reach": 4.2, "desc": "A long thrusting weapon made for controlling narrow passages."},
	"tidecaller_trident": {"name": "Tidecaller Trident", "type": "weapon", "value": 480, "stack": 1, "glyph": "Tt", "damage": 36.0, "durability": 260.0, "weapon_class": "spear", "attack_speed": 0.95, "reach": 4.5, "desc": "A three-pronged relic recovered from drowned ruins."},
	"stone_maul": {"name": "Stone Maul", "type": "weapon", "value": 60, "stack": 1, "glyph": "Sm", "damage": 16.0, "durability": 125.0, "weapon_class": "blunt", "attack_speed": 0.78, "desc": "A crude but devastating two-handed hammer."},
	"iron_warhammer": {"name": "Iron Warhammer", "type": "weapon", "value": 170, "stack": 1, "glyph": "Iw", "damage": 27.0, "durability": 210.0, "weapon_class": "blunt", "attack_speed": 0.72, "desc": "A heavy hammer designed to stagger armoured enemies."},
	"catacomb_breaker": {"name": "Catacomb Breaker", "type": "weapon", "value": 560, "stack": 1, "glyph": "Cb", "damage": 41.0, "durability": 310.0, "weapon_class": "blunt", "attack_speed": 0.68, "desc": "A massive relic hammer that carries the weight of the deep."},
	"shortbow": {"name": "Hunter's Shortbow", "type": "weapon", "value": 65, "stack": 1, "glyph": "Sb", "damage": 12.0, "durability": 100.0, "weapon_class": "bow", "attack_speed": 1.12, "reach": 15.0, "desc": "A compact bow suited to quick shots in tight tunnels."},
	"longbow": {"name": "Recurve Longbow", "type": "weapon", "value": 185, "stack": 1, "glyph": "Lb", "damage": 23.0, "durability": 175.0, "weapon_class": "bow", "attack_speed": 0.92, "reach": 20.0, "desc": "A powerful bow for accurate shots across large caverns."},
	"prism_longbow": {"name": "Prism Longbow", "type": "weapon", "value": 590, "stack": 1, "glyph": "Pl", "damage": 37.0, "durability": 280.0, "weapon_class": "bow", "attack_speed": 0.9, "reach": 23.0, "desc": "A crystal-limbed bow that focuses light into piercing arrows."},
	"apprentice_staff": {"name": "Apprentice Staff", "type": "weapon", "value": 72, "stack": 1, "glyph": "St", "damage": 14.0, "durability": 115.0, "weapon_class": "staff", "attack_speed": 0.96, "reach": 13.0, "desc": "A simple focus for shaping elemental energy."},
	"ember_staff": {"name": "Emberstaff", "type": "weapon", "value": 210, "stack": 1, "glyph": "Es", "damage": 26.0, "durability": 190.0, "weapon_class": "staff", "attack_speed": 0.9, "reach": 16.0, "element": "fire", "desc": "A fire-attuned staff that burns with a contained ember."},
	"voidweaver_staff": {"name": "Voidweaver Staff", "type": "weapon", "value": 650, "stack": 1, "glyph": "Vs", "damage": 40.0, "durability": 300.0, "weapon_class": "staff", "attack_speed": 0.88, "reach": 18.0, "element": "void", "desc": "A rare staff woven around a fragment of abyssal crystal."},
	"rune_wand": {"name": "Runescribe Wand", "type": "weapon", "value": 165, "stack": 1, "glyph": "Rw", "damage": 21.0, "durability": 150.0, "weapon_class": "wand", "attack_speed": 1.08, "reach": 12.0, "desc": "A compact arcane focus for precise ranged spell strikes."},
	"paired_fang_daggers": {"name": "Paired Fang Daggers", "type": "weapon", "value": 190, "stack": 1, "glyph": "Fd", "damage": 22.0, "durability": 155.0, "weapon_class": "dagger", "attack_speed": 1.28, "desc": "Twin blades made for fast close-range combinations."},
	"moonshadow_stilettos": {"name": "Moonshadow Stilettos", "type": "weapon", "value": 620, "stack": 1, "glyph": "Ms", "damage": 35.0, "durability": 265.0, "weapon_class": "dagger", "attack_speed": 1.34, "desc": "Rare dungeon daggers that reward precision and timing."},

	# --- Mid-tier weapon families ---
	"copper_sword": {"name": "Copper Sword", "type": "weapon", "value": 42, "stack": 1, "glyph": "Cs", "damage": 13.0, "durability": 100.0, "weapon_class": "sword", "desc": "A soft-metal blade for a first real fight."},
	"steel_sword": {"name": "Steel Sword", "type": "weapon", "value": 130, "stack": 1, "glyph": "Ss", "damage": 22.0, "durability": 150.0, "weapon_class": "sword", "desc": "A balanced steel blade with a keen edge."},
	"knightly_sword": {"name": "Knightly Sword", "type": "weapon", "value": 210, "stack": 1, "glyph": "Ks", "damage": 27.0, "durability": 180.0, "weapon_class": "sword", "desc": "A longsword with a guard and a proud, plain pommel."},
	"bone_dagger": {"name": "Bone Dagger", "type": "weapon", "value": 18, "stack": 1, "glyph": "Bd", "damage": 9.0, "durability": 70.0, "weapon_class": "dagger", "attack_speed": 1.3, "desc": "A sharpened bone blade. Better than bare hands."},
	"iron_dagger": {"name": "Iron Dagger", "type": "weapon", "value": 60, "stack": 1, "glyph": "Id", "damage": 15.0, "durability": 100.0, "weapon_class": "dagger", "attack_speed": 1.3, "desc": "A quick iron blade for close work."},
	"silver_rapier": {"name": "Silver Rapier", "type": "weapon", "value": 205, "stack": 1, "glyph": "Sr", "damage": 24.0, "durability": 150.0, "weapon_class": "sword", "attack_speed": 1.3, "reach": 3.0, "desc": "A slender duelling blade that rewards footwork."},
	"flint_hatchet": {"name": "Flint Hatchet", "type": "weapon", "value": 22, "stack": 1, "glyph": "Fh", "damage": 10.0, "durability": 80.0, "weapon_class": "axe", "attack_speed": 0.95, "tool_class": "axe", "tool_tier": 1, "desc": "A knapped stone axe lashed to a haft."},
	"copper_spear": {"name": "Copper Spear", "type": "weapon", "value": 60, "stack": 1, "glyph": "Cp", "damage": 15.0, "durability": 110.0, "weapon_class": "spear", "attack_speed": 1.05, "reach": 3.6, "desc": "A light spear with a copper point."},
	"iron_spear": {"name": "Iron Spear", "type": "weapon", "value": 140, "stack": 1, "glyph": "Ip", "damage": 22.0, "durability": 170.0, "weapon_class": "spear", "attack_speed": 1.02, "reach": 4.0, "desc": "A soldier's spear, balanced for the shield wall."},
	"hunting_bow": {"name": "Hunting Bow", "type": "weapon", "value": 95, "stack": 1, "glyph": "Hb", "damage": 16.0, "durability": 110.0, "weapon_class": "bow", "attack_speed": 1.05, "reach": 17.0, "desc": "A plain bow for putting meat on the table."},
	"yew_bow": {"name": "Yew Bow", "type": "weapon", "value": 155, "stack": 1, "glyph": "Yb", "damage": 20.0, "durability": 140.0, "weapon_class": "bow", "attack_speed": 0.98, "reach": 19.0, "desc": "A yew self-bow with a smooth, strong draw."},
	"oak_staff": {"name": "Oak Staff", "type": "weapon", "value": 85, "stack": 1, "glyph": "Os", "damage": 16.0, "durability": 120.0, "weapon_class": "staff", "attack_speed": 0.95, "reach": 14.0, "desc": "A gnarled oak focus bound with plain iron."},
	"crystal_wand": {"name": "Crystal Wand", "type": "weapon", "value": 220, "stack": 1, "glyph": "Cw", "damage": 24.0, "durability": 150.0, "weapon_class": "wand", "attack_speed": 1.1, "reach": 13.0, "desc": "A wand tipped with a resonant crystal."},
	"scholar_wand": {"name": "Scholar's Wand", "type": "weapon", "value": 115, "stack": 1, "glyph": "Sw", "damage": 18.0, "durability": 130.0, "weapon_class": "wand", "attack_speed": 1.08, "reach": 12.0, "desc": "A neat academic focus with a brass ferrule."},

	# --- Expanded armour: head ---
	"worn_cap": {"name": "Worn Cap", "type": "armor", "slot": "head", "value": 4, "stack": 1, "glyph": "Wc", "armor": 0.3, "durability": 55.0, "desc": "A patched cap. It keeps the rain off."},
	"leather_hood": {"name": "Leather Hood", "type": "armor", "slot": "head", "value": 26, "stack": 1, "glyph": "Lh", "armor": 0.7, "durability": 110.0, "desc": "A supple hood that turns a glancing blow."},
	"wolf_hood": {"name": "Wolf Hood", "type": "armor", "slot": "head", "value": 70, "stack": 1, "glyph": "Wh", "armor": 0.9, "durability": 130.0, "desc": "A furred hood stitched from a wolf's mantle."},
	"ranger_hood": {"name": "Ranger Hood", "type": "armor", "slot": "head", "value": 130, "stack": 1, "glyph": "Rh", "armor": 1.0, "durability": 150.0, "desc": "A close hood in forest colours, lined with linen."},
	"iron_helm": {"name": "Iron Helm", "type": "armor", "slot": "head", "value": 90, "stack": 1, "glyph": "Ih", "armor": 1.4, "durability": 180.0, "desc": "A plain iron helm with a nose guard."},
	"guardian_helm": {"name": "Guardian Helm", "type": "armor", "slot": "head", "value": 190, "stack": 1, "glyph": "Gh", "armor": 2.2, "durability": 220.0, "set": "guardian", "desc": "Depths unique. Set: Guardian."},
	"packlord_hood": {"name": "Packlord Hood", "type": "armor", "slot": "head", "value": 170, "stack": 1, "glyph": "Ph", "armor": 1.8, "durability": 160.0, "set": "packlord", "desc": "Alpha unique. Set: Packlord."},
	"warden_crown": {"name": "Warden Crown", "type": "armor", "slot": "head", "value": 780, "stack": 1, "glyph": "Wc", "armor": 3.6, "durability": 360.0, "desc": "A legendary circlet of living mineral."},

	# --- Expanded armour: shoulders ---
	"patched_mantle": {"name": "Patched Mantle", "type": "armor", "slot": "shoulders", "value": 5, "stack": 1, "glyph": "Pm", "armor": 0.3, "durability": 55.0, "desc": "A rough mantle that keeps the worst of the weather off."},
	"leather_pauldrons": {"name": "Leather Pauldrons", "type": "armor", "slot": "shoulders", "value": 28, "stack": 1, "glyph": "Lp", "armor": 0.6, "durability": 105.0, "desc": "Layered leather caps for the shoulders."},
	"iron_pauldrons": {"name": "Iron Pauldrons", "type": "armor", "slot": "shoulders", "value": 95, "stack": 1, "glyph": "Ip", "armor": 1.1, "durability": 175.0, "desc": "Hammered iron plates that sit over the collarbone."},
	"guardian_spaulders": {"name": "Guardian Spaulders", "type": "armor", "slot": "shoulders", "value": 180, "stack": 1, "glyph": "Gs", "armor": 1.6, "durability": 215.0, "set": "guardian", "desc": "Depths unique. Set: Guardian."},
	"packlord_mantle": {"name": "Packlord Mantle", "type": "armor", "slot": "shoulders", "value": 165, "stack": 1, "glyph": "Pm", "armor": 1.3, "durability": 155.0, "set": "packlord", "desc": "Alpha unique. Set: Packlord."},
	"warden_shoulderguards": {"name": "Warden Shoulderguards", "type": "armor", "slot": "shoulders", "value": 760, "stack": 1, "glyph": "Ws", "armor": 2.8, "durability": 355.0, "desc": "Legendary plates grown around a mineral seam."},

	# --- Expanded armour: chest and body ---
	"leather_vest": {"name": "Leather Vest", "type": "armor", "slot": "chest", "value": 45, "stack": 1, "glyph": "Lv", "armor": 1.1, "durability": 120.0, "desc": "A simple cured-leather vest."},
	"studded_jerkin": {"name": "Studded Jerkin", "type": "armor", "slot": "chest", "value": 70, "stack": 1, "glyph": "Sj", "armor": 1.5, "durability": 140.0, "desc": "Leather reinforced with iron studs."},
	"ranger_tunic": {"name": "Ranger Tunic", "type": "armor", "slot": "chest", "value": 110, "stack": 1, "glyph": "Rt", "armor": 1.5, "durability": 160.0, "desc": "A quiet tunic with hidden padding at the vitals."},
	"steel_cuirass": {"name": "Steel Cuirass", "type": "armor", "slot": "chest", "value": 170, "stack": 1, "glyph": "Sc", "armor": 3.2, "durability": 230.0, "desc": "A fitted steel breastplate for a working soldier."},

	# --- Expanded armour: hands ---
	"cloth_wraps": {"name": "Cloth Wraps", "type": "armor", "slot": "hands", "value": 2, "stack": 1, "glyph": "Cw", "armor": 0.25, "durability": 45.0, "desc": "Strips of cloth wound around the knuckles."},
	"leather_gloves": {"name": "Leather Gloves", "type": "armor", "slot": "hands", "value": 18, "stack": 1, "glyph": "Lg", "armor": 0.5, "durability": 95.0, "desc": "Flexible gloves that save the hands from splinters and edges."},
	"iron_gauntlets": {"name": "Iron Gauntlets", "type": "armor", "slot": "hands", "value": 80, "stack": 1, "glyph": "Ig", "armor": 0.9, "durability": 170.0, "desc": "Articulated iron gauntlets."},
	"guardian_gauntlets": {"name": "Guardian Gauntlets", "type": "armor", "slot": "hands", "value": 165, "stack": 1, "glyph": "Gg", "armor": 1.3, "durability": 205.0, "set": "guardian", "desc": "Depths unique. Set: Guardian."},
	"packlord_claws": {"name": "Packlord Claws", "type": "armor", "slot": "hands", "value": 150, "stack": 1, "glyph": "Pc", "armor": 1.0, "durability": 150.0, "set": "packlord", "desc": "Alpha unique. Set: Packlord."},
	"warden_gauntlets": {"name": "Warden Gauntlets", "type": "armor", "slot": "hands", "value": 700, "stack": 1, "glyph": "Wg", "armor": 2.2, "durability": 340.0, "desc": "Legendary gauntlets veined with living core."},

	# --- Expanded armour: legs ---
	"patched_trousers": {"name": "Patched Trousers", "type": "armor", "slot": "legs", "value": 4, "stack": 1, "glyph": "Pt", "armor": 0.4, "durability": 55.0, "desc": "Sturdy trousers with more patches than cloth."},
	"leather_leggings": {"name": "Leather Leggings", "type": "armor", "slot": "legs", "value": 30, "stack": 1, "glyph": "Ll", "armor": 0.9, "durability": 115.0, "desc": "Cured leather leggings with reinforced knees."},
	"wolf_leggings": {"name": "Wolf Leggings", "type": "armor", "slot": "legs", "value": 75, "stack": 1, "glyph": "Wl", "armor": 1.1, "durability": 135.0, "desc": "Furred leggings cut from wolf pelts."},
	"ranger_leggings": {"name": "Ranger Leggings", "type": "armor", "slot": "legs", "value": 125, "stack": 1, "glyph": "Rl", "armor": 1.3, "durability": 160.0, "desc": "Soft, silent leggings with leather panels."},
	"iron_greaves": {"name": "Iron Greaves", "type": "armor", "slot": "legs", "value": 100, "stack": 1, "glyph": "Ig", "armor": 1.7, "durability": 185.0, "desc": "Iron plates strapped over heavy cloth."},
	"guardian_leggings": {"name": "Guardian Leggings", "type": "armor", "slot": "legs", "value": 185, "stack": 1, "glyph": "Gl", "armor": 2.4, "durability": 220.0, "set": "guardian", "desc": "Depths unique. Set: Guardian."},
	"packlord_leggings": {"name": "Packlord Leggings", "type": "armor", "slot": "legs", "value": 170, "stack": 1, "glyph": "Pl", "armor": 2.0, "durability": 160.0, "set": "packlord", "desc": "Alpha unique. Set: Packlord."},
	"warden_leggings": {"name": "Warden Leggings", "type": "armor", "slot": "legs", "value": 740, "stack": 1, "glyph": "Wl", "armor": 4.0, "durability": 360.0, "desc": "Legendary leg armour that flexes like stone under pressure."},

	# --- Expanded armour: feet ---
	"worn_boots": {"name": "Worn Boots", "type": "armor", "slot": "feet", "value": 3, "stack": 1, "glyph": "Wb", "armor": 0.3, "durability": 50.0, "desc": "Scuffed boots with thin soles."},
	"leather_boots": {"name": "Leather Boots", "type": "armor", "slot": "feet", "value": 20, "stack": 1, "glyph": "Lb", "armor": 0.6, "durability": 100.0, "desc": "Solid travelling boots."},
	"ranger_boots": {"name": "Ranger Boots", "type": "armor", "slot": "feet", "value": 120, "stack": 1, "glyph": "Rb", "armor": 0.9, "durability": 150.0, "desc": "Soft-soled boots that leave little trace."},
	"iron_sabatons": {"name": "Iron Sabatons", "type": "armor", "slot": "feet", "value": 85, "stack": 1, "glyph": "Is", "armor": 0.9, "durability": 175.0, "desc": "Iron-plated boots for standing in a line."},
	"warden_sabatons": {"name": "Warden Sabatons", "type": "armor", "slot": "feet", "value": 680, "stack": 1, "glyph": "Ws", "armor": 2.0, "durability": 345.0, "desc": "Legendary boots that anchor their wearer to the earth."},

	# --- Expanded armour: back ---
	"tattered_cloak": {"name": "Tattered Cloak", "type": "armor", "slot": "back", "value": 5, "stack": 1, "glyph": "Tc", "armor": 0.3, "durability": 55.0, "desc": "A travel-stained cloak. Warm enough."},
	"wool_cloak": {"name": "Wool Cloak", "type": "armor", "slot": "back", "value": 26, "stack": 1, "glyph": "Wc", "armor": 0.4, "durability": 100.0, "desc": "Thick wool that sheds rain and cold."},
	"leather_cape": {"name": "Leather Cape", "type": "armor", "slot": "back", "value": 55, "stack": 1, "glyph": "Lc", "armor": 0.6, "durability": 120.0, "desc": "A long leather cape with a broad shoulder yoke."},
	"ranger_cloak": {"name": "Ranger Cloak", "type": "armor", "slot": "back", "value": 100, "stack": 1, "glyph": "Rc", "armor": 0.8, "durability": 150.0, "desc": "A weatherproof cloak that breaks up the silhouette."},
	"guardian_cloak": {"name": "Guardian Cloak", "type": "armor", "slot": "back", "value": 175, "stack": 1, "glyph": "Gc", "armor": 1.0, "durability": 210.0, "set": "guardian", "desc": "Depths unique. Set: Guardian."},
	"warden_cloak": {"name": "Warden Cloak", "type": "armor", "slot": "back", "value": 720, "stack": 1, "glyph": "Wc", "armor": 2.4, "durability": 345.0, "desc": "Legendary cloak woven with mineral thread."},

	# --- Expanded consumables and crafting materials ---
	"mana_potion": {"name": "Spirit Potion", "type": "consumable", "value": 30, "stack": 20, "glyph": "Mp", "spirit": 22.0, "desc": "Restores 22 spiritual energy. Cultivators swear by it."},
	"greater_healing_potion": {"name": "Greater Healing Potion", "type": "consumable", "value": 55, "stack": 20, "glyph": "Gh", "heal": 90.0, "desc": "Restores 90 health. Press Q to drink."},
	"trail_ration": {"name": "Trail Ration", "type": "consumable", "value": 10, "stack": 20, "glyph": "Tr", "heal": 14.0, "desc": "Hard bread and dried meat. Restores 14 health."},
	"honey_loaf": {"name": "Honey Loaf", "type": "consumable", "value": 20, "stack": 20, "glyph": "Hl", "heal": 26.0, "desc": "A dense sweet loaf. Restores 26 health."},
	"herbal_tonic": {"name": "Herbal Tonic", "type": "consumable", "value": 30, "stack": 20, "glyph": "Ht", "heal": 35.0, "desc": "A bitter green tonic. Restores 35 health."},
	"bandage": {"name": "Linen Bandage", "type": "consumable", "value": 8, "stack": 20, "glyph": "Bg", "heal": 12.0, "desc": "Clean linen and a firm knot. Restores 12 health."},
	"spiced_tea": {"name": "Spiced Tea", "type": "consumable", "value": 14, "stack": 20, "glyph": "St", "heal": 10.0, "spirit": 8.0, "desc": "Warm tea with resin and honey. Restores 10 health and 8 spirit."},
	"linen_scrap": {"name": "Linen Scrap", "type": "material", "value": 4, "stack": 99, "glyph": "Ls", "desc": "Clean offcuts for bandages and padding."},
	"hardened_leather": {"name": "Hardened Leather", "type": "material", "value": 24, "stack": 99, "glyph": "Hl", "desc": "Boiled and pressed hide, ready for armour panels."},
	"steel_ingot": {"name": "Steel Ingot", "type": "material", "value": 34, "stack": 99, "glyph": "Si", "desc": "Iron and carbon worked into a tough bar."},
	"iron_buckle": {"name": "Iron Buckle", "type": "material", "value": 9, "stack": 99, "glyph": "Ib", "desc": "A small fitting for straps and harnesses."},
	"silver_thread": {"name": "Silver Thread", "type": "material", "value": 40, "stack": 99, "glyph": "St", "desc": "Fine drawn wire for ornament and reinforcement."},
	"spirit_dust": {"name": "Spirit Dust", "type": "material", "value": 18, "stack": 99, "glyph": "Sd", "desc": "Luminous residue gathered from quiet places."},
	"rune_thread": {"name": "Rune Thread", "type": "material", "value": 58, "stack": 50, "glyph": "Rt", "desc": "Thread spun around a rune fragment. Binds enchantment into cloth."},

}


static func has_item(id: String) -> bool:
	return ITEMS.has(id)

## Equipment slot an item belongs in ("weapon" or one of ARMOR_SLOTS).
static func slot_of(id: String) -> String:
	var d: Dictionary = ITEMS.get(id, {})
	if str(d.get("type", "")) == "weapon":
		return "weapon"
	if str(d.get("type", "")) != "armor":
		return ""
	var s: String = str(d.get("slot", "chest"))
	return s if ARMOR_SLOTS.has(s) else "chest"

static func armor_slot_of(id: String) -> String:
	return slot_of(id) if str(ITEMS.get(id, {}).get("type", "")) == "armor" else ""

static func slot_label(slot: String) -> String:
	return str(SLOT_LABELS.get(slot, slot.capitalize()))

## Combined armor: the chest is the anchor, other pieces add a reduced share
## so a full kit is a meaningful upgrade without flattening all incoming damage.
static func combined_armor_value(pieces: Dictionary) -> float:
	var total: float = 0.0
	var chest: Dictionary = pieces.get("chest", {})
	if not chest.is_empty():
		total += armor_value(chest)
	for slot in ARMOR_SLOTS:
		if slot == "chest":
			continue
		var it: Dictionary = pieces.get(slot, {})
		if not it.is_empty():
			total += armor_value(it) * 0.4
	return total

static func def(id: String) -> Dictionary:
	return ITEMS.get(id, {})

const TOOL_TIER_NAMES: Array = ["", "Worn", "Copper", "Iron", "Silversteel"]

static func is_gear(id: String) -> bool:
	var t: String = ITEMS.get(id, {}).get("type", "")
	return t == "weapon" or t == "armor"

static func tool_class_of(id: String) -> String:
	return str(ITEMS.get(id, {}).get("tool_class", ""))

static func tool_tier_of(id: String) -> int:
	return int(ITEMS.get(id, {}).get("tool_tier", 0))

static func tool_tier_name(tier: int) -> String:
	return str(TOOL_TIER_NAMES[clampi(tier, 0, TOOL_TIER_NAMES.size() - 1)])

static func tool_requirement_label(tool_class: String, tier: int) -> String:
	return "%s %s" % [tool_tier_name(tier), tool_class.capitalize()]

static func max_stack(id: String) -> int:
	return int(ITEMS.get(id, {}).get("stack", 1))

static func grade_info(g: int) -> Dictionary:
	return GRADES[clampi(g, 0, GRADES.size() - 1)]

static func grade_color(g: int) -> Color:
	return grade_info(g)["color"]

static func grade_mult(g: int) -> float:
	return grade_info(g)["mult"]

## Create an item instance.
static func make(id: String, count: int = 1, grade: int = 0, dur: float = -1.0) -> Dictionary:
	var d: Dictionary = def(id)
	var inst: Dictionary = {"id": id, "count": count, "grade": grade, "dur": 0.0}
	if is_gear(id):
		inst["count"] = 1
		inst["dur"] = dur if dur >= 0.0 else float(d.get("durability", 1.0))
	return inst

static func max_durability(inst: Dictionary) -> float:
	return float(def(inst.get("id", "")).get("durability", 0.0))

static func display_name(inst: Dictionary) -> String:
	var n: String = def(inst["id"]).get("name", inst["id"])
	if is_gear(inst["id"]) and int(inst.get("grade", 0)) > 0:
		return "%s %s" % [grade_info(inst["grade"])["name"], n]
	return n

## Stat value after grade and wear (broken gear is nearly useless).
static func weapon_damage(inst: Dictionary) -> float:
	if inst.is_empty():
		return 4.0   # bare hands
	var base: float = float(def(inst["id"]).get("damage", 4.0)) * grade_mult(inst.get("grade", 0))
	return base * (0.35 if float(inst.get("dur", 1.0)) <= 0.0 else 1.0)

static func armor_value(inst: Dictionary) -> float:
	if inst.is_empty():
		return 0.0
	var base: float = float(def(inst["id"]).get("armor", 0.0)) * grade_mult(inst.get("grade", 0))
	return base * (0.3 if float(inst.get("dur", 1.0)) <= 0.0 else 1.0)

static func sell_value(inst: Dictionary) -> int:
	var v: float = float(def(inst["id"]).get("value", 1))
	if is_gear(inst["id"]):
		v *= grade_mult(inst.get("grade", 0)) * grade_mult(inst.get("grade", 0))
		var mx: float = max_durability(inst)
		if mx > 0.0:
			v *= 0.4 + 0.6 * clampf(float(inst.get("dur", mx)) / mx, 0.0, 1.0)
	return maxi(int(round(v * 0.5)), 1)

static func buy_value(id: String) -> int:
	return maxi(int(ITEMS.get(id, {}).get("value", 1)), 1)

## Grade weights for crafted gear. Higher skill shifts odds upward (rare "Epic" rolls are the dream).
static func grade_weights(skill_value: float) -> Array[float]:
	var w: Array[float] = [
		100.0,
		22.0 + skill_value * 0.5,
		5.0 + skill_value * 0.3,
		1.0 + skill_value * 0.12,
		0.2 + skill_value * 0.04,
		0.02 + skill_value * 0.006,
	]
	return w

static func grade_odds(skill_value: float) -> Array[float]:
	var w: Array[float] = grade_weights(skill_value)
	var total: float = 0.0
	for x in w:
		total += x
	var out: Array[float] = []
	for x in w:
		out.append(x / total)
	return out

static func roll_grade(skill_value: float, rng: RandomNumberGenerator) -> int:
	var odds: Array[float] = grade_odds(skill_value)
	var r: float = rng.randf()
	for i in range(odds.size()):
		r -= odds[i]
		if r <= 0.0:
			return i
	return 0

static func tooltip(inst: Dictionary) -> String:
	var d: Dictionary = def(inst["id"])
	var lines: Array[String] = []
	var t: String = d.get("type", "")
	if t == "weapon":
		lines.append("Damage: %.1f" % (float(d.get("damage", 0.0)) * grade_mult(inst.get("grade", 0))))
		var family: String = str(d.get("weapon_class", "sword")).capitalize()
		lines.append("Weapon style: %s" % family)
		if d.has("reach"):
			lines.append("Reach: %.1fm" % float(d["reach"]))
		if d.has("attack_speed"):
			lines.append("Attack speed: %s" % ("Fast" if float(d["attack_speed"]) > 1.05 else ("Heavy" if float(d["attack_speed"]) < 0.82 else "Balanced")))
	elif t == "armor":
		lines.append("Armor: %.1f" % (float(d.get("armor", 0.0)) * grade_mult(inst.get("grade", 0))))
		lines.append("Slot: %s" % slot_label(slot_of(inst["id"])))
	elif t == "consumable":
		if d.has("heal"):
			lines.append("Heals: %d" % int(d.get("heal", 0.0)))
		if d.has("spirit"):
			lines.append("Spirit: +%d" % int(d.get("spirit", 0.0)))
	elif d.has("tool_class"):
		lines.append("Tool: %s" % tool_requirement_label(str(d["tool_class"]), int(d.get("tool_tier", 1))))
	if is_gear(inst["id"]):
		lines.append("Durability: %d / %d" % [int(inst.get("dur", 0.0)), int(max_durability(inst))])
	lines.append("Value: %d gold" % sell_value(inst))
	lines.append("")
	lines.append(d.get("desc", ""))
	return "\n".join(lines)
