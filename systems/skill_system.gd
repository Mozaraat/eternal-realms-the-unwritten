# SkillSystem - Entropia-style progression, built around THIS game.
# * No player level. Every skill is a decimal value that only grows by USING it.
# * Gains slow down as a skill rises (diminishing returns).
# * Professions are weighted groups of skills - your "class" is whatever you actually do.
class_name SkillSystem
extends Node

signal skill_changed(skill_id: String, value: float, delta: float)
signal rank_up(skill_id: String, rank_name: String)
signal technique_discovered(technique_id: String, technique_name: String)
signal insight_changed(total: int)
signal technique_mastered(technique_id: String, grade: String)

const SKILLS: Dictionary = {
	# Combat
	"swordsmanship": {"name": "Swordsmanship", "cat": "Combat", "desc": "Master one-handed and two-handed blades."},
	"axe_mastery": {"name": "Axe Mastery", "cat": "Combat", "desc": "Improve axe damage and unlock armour-breaking attacks."},
	"dagger_mastery": {"name": "Dagger Mastery", "cat": "Combat", "desc": "Improve dagger damage, critical strikes and quick attacks."},
	"spear_mastery": {"name": "Spear Mastery", "cat": "Combat", "desc": "Improve reach, thrust damage and control of space."},
	"blunt_mastery": {"name": "Blunt Weapon Mastery", "cat": "Combat", "desc": "Improve hammers, maces and stagger attacks."},
	"archery": {"name": "Archery", "cat": "Combat", "desc": "Improve bow damage, accuracy and ranged techniques."},
	"elemental_magic": {"name": "Elemental Magic", "cat": "Combat", "desc": "Improve elemental staves, wands and spell attacks."},
	"fire_affinity": {"name": "Fire Affinity", "cat": "Cultivation", "desc": "Develop heat, flame shaping and explosive force."},
	"water_affinity": {"name": "Water Affinity", "cat": "Cultivation", "desc": "Develop fluid control, healing and adaptability."},
	"wind_affinity": {"name": "Wind Affinity", "cat": "Cultivation", "desc": "Develop movement, pressure and ranged control."},
	"earth_affinity": {"name": "Earth Affinity", "cat": "Cultivation", "desc": "Develop stone shaping, stability and defence."},
	"lightning_affinity": {"name": "Lightning Affinity", "cat": "Cultivation", "desc": "Develop speed, conduction and focused bursts."},
	"ice_affinity": {"name": "Ice Affinity", "cat": "Cultivation", "desc": "Develop frost, restraint and precision."},
	"dual_wield": {"name": "Dual Wielding", "cat": "Combat", "desc": "Improve paired weapon techniques and off-hand control."},
	"precision": {"name": "Precision", "cat": "Combat", "desc": "Critical strike chance. Grows from landing hits."},
	"evasion": {"name": "Evasion", "cat": "Combat", "desc": "Chance to dodge blows. Grows when enemies attack you."},
	"vitality": {"name": "Vitality", "cat": "Combat", "desc": "Maximum health. Grows when you take punishment."},
	"strength": {"name": "Strength", "cat": "Combat", "desc": "Raw force behind every blow. Grows from landing heavy and unarmed strikes."},
	# Body & World
	"constitution": {"name": "Constitution", "cat": "Body", "desc": "Wind, recovery and guard stamina. Grows by taking hits and holding your ground."},
	"agility": {"name": "Agility", "cat": "Body", "desc": "Movement speed. Grows as you run and jump."},
	"stealth": {"name": "Stealth", "cat": "Body", "desc": "Reduce detection while moving quietly and using cover."},
	"exploration": {"name": "Exploration", "cat": "Body", "desc": "Discover places, walk far. Boosts discovery rewards."},
	# Gathering
	"mining": {"name": "Mining", "cat": "Gathering", "desc": "Success chance and yield when mining ore."},
	"woodcutting": {"name": "Woodcutting", "cat": "Gathering", "desc": "Success chance and yield when felling trees."},
	"herbalism": {"name": "Herbalism", "cat": "Gathering", "desc": "Success chance and yield when picking herbs."},
	"fishing": {"name": "Fishing", "cat": "Gathering", "desc": "Catch river and ocean fish near water."},
	"farming": {"name": "Farming", "cat": "Gathering", "desc": "Cultivate crops, tend plots and improve harvest quality."},
	"marine_lore": {"name": "Marine Lore", "cat": "Exploration", "desc": "Identify marine species, migration patterns and coastal resources."},
	"tracking": {"name": "Tracking", "cat": "Exploration", "desc": "Read animal tracks, direction, age and movement through the wilderness."},
	"archaeology": {"name": "Archaeology", "cat": "Wisdom & Knowledge", "desc": "Recover histories and artefacts by examining ruins and inscriptions."},
	"cooking": {"name": "Cooking", "cat": "Crafting", "desc": "Prepare food at a campfire for better meals."},
	"enchanting": {"name": "Enchanting", "cat": "Crafting", "desc": "Imbue gear with minor magic."},
	"swimming": {"name": "Swimming", "cat": "Body", "desc": "Move faster in water."},
	"shield": {"name": "Shield", "cat": "Combat", "desc": "Block and mitigate incoming blows."},
	"heavy_armor": {"name": "Heavy Armour", "cat": "Combat", "desc": "Master of plate: it counts for more, turns blows back on attackers, and holds firm when you are nearly beaten."},
	"unarmed": {"name": "Unarmed", "cat": "Combat", "desc": "Fist fighting when no weapon is equipped."},
	"dungeon_delving": {"name": "Dungeon Delving", "cat": "Exploration", "desc": "Earned by exploring floors, finding secrets and surviving the labyrinth."},
	"monster_lore": {"name": "Monster Lore", "cat": "Combat", "desc": "Learn enemy weaknesses by defeating creatures in the depths."},
	"arcane_attunement": {"name": "Arcane Attunement", "cat": "Cultivation", "desc": "Sense and harmonise with ambient spiritual energy."},
	"cultivation": {"name": "Cultivation", "cat": "Cultivation", "desc": "Refine internal energy through controlled circulation and breakthrough practice."},
	"spiritual_sense": {"name": "Spiritual Sense", "cat": "Cultivation", "desc": "Notice hidden energy traces, formations and unusual presences."},
	# Mind and insight are earned through study, interpretation and meaningful choices.
	"wisdom": {"name": "Wisdom", "cat": "Wisdom & Knowledge", "desc": "Read situations, recognise patterns, weigh consequences and make sound judgements."},
	"knowledge": {"name": "Knowledge", "cat": "Wisdom & Knowledge", "desc": "Understand lore, languages, creatures, materials, techniques and ancient systems."},
	"observation": {"name": "Observation", "cat": "Wisdom & Knowledge", "desc": "Notice tracks, hidden mechanisms, enemy tells and details others overlook."},
	"appraisal": {"name": "Appraisal", "cat": "Wisdom & Knowledge", "desc": "Identify creatures, resources, quality, value and hidden properties by careful inspection."},
	"ancient_lore": {"name": "Ancient Lore", "cat": "Wisdom & Knowledge", "desc": "Interpret inscriptions, forgotten histories and lost cultivation methods."},
	"compassion": {"name": "Compassion", "cat": "Wisdom & Knowledge", "desc": "Earned by helping captives, protecting others and choosing aid over exploitation."},
	# Crafting
	"smithing": {"name": "Smithing", "cat": "Crafting", "desc": "Forging success and better item grades."},
	"alchemy": {"name": "Alchemy", "cat": "Crafting", "desc": "Brewing success and potion potency."},
	# Trade
	"bartering": {"name": "Bartering", "cat": "Trade", "desc": "Better prices when buying and selling."},
}

const CATEGORY_ORDER: Array = ["Combat", "Body", "Cultivation", "Gathering", "Crafting", "Trade", "Exploration", "Wisdom & Knowledge"]

const RANKS: Array = [
	[0.0, "Untrained"], [3.0, "Novice"], [10.0, "Apprentice"], [25.0, "Adept"],
	[50.0, "Expert"], [80.0, "Master"], [120.0, "Grandmaster"],
]

# Skills open in stages. A child can brawl and run long before they can study
# formation magic. Practice after the decline age still works, just slowly, and
# physical disciplines shed a little yearly mastery once age takes its due.
const DEFAULT_AGE_WINDOW := {"min": 5, "peak": 35, "decline": 65}
const AGE_WINDOWS: Dictionary = {
	"unarmed": {"min": 3, "peak": 30, "decline": 58},
	"strength": {"min": 3, "peak": 30, "decline": 58},
	"constitution": {"min": 3, "peak": 32, "decline": 62},
	"vitality": {"min": 3, "peak": 38, "decline": 68},
	"swimming": {"min": 3, "peak": 30, "decline": 62},
	"agility": {"min": 4, "peak": 30, "decline": 58},
	"exploration": {"min": 4, "peak": 42, "decline": 68},
	"stealth": {"min": 6, "peak": 35, "decline": 60},
	"swordsmanship": {"min": 5, "peak": 32, "decline": 60},
	"axe_mastery": {"min": 5, "peak": 32, "decline": 58},
	"dagger_mastery": {"min": 5, "peak": 32, "decline": 60},
	"spear_mastery": {"min": 5, "peak": 32, "decline": 60},
	"blunt_mastery": {"min": 5, "peak": 32, "decline": 58},
	"shield": {"min": 5, "peak": 34, "decline": 62},
	"heavy_armor": {"min": 5, "peak": 36, "decline": 64},
	"precision": {"min": 5, "peak": 30, "decline": 58},
	"evasion": {"min": 5, "peak": 30, "decline": 58},
	"dual_wield": {"min": 7, "peak": 32, "decline": 58},
	"archery": {"min": 6, "peak": 32, "decline": 60},
	"monster_lore": {"min": 6, "peak": 48, "decline": 78},
	"elemental_magic": {"min": 6, "peak": 40, "decline": 72},
	"arcane_attunement": {"min": 7, "peak": 42, "decline": 76},
	"spiritual_sense": {"min": 6, "peak": 48, "decline": 80},
	"cultivation": {"min": 8, "peak": 48, "decline": 82},
	"fire_affinity": {"min": 7, "peak": 42, "decline": 76},
	"water_affinity": {"min": 7, "peak": 42, "decline": 76},
	"wind_affinity": {"min": 7, "peak": 42, "decline": 76},
	"earth_affinity": {"min": 7, "peak": 42, "decline": 76},
	"lightning_affinity": {"min": 7, "peak": 42, "decline": 76},
	"ice_affinity": {"min": 7, "peak": 42, "decline": 76},
	"mining": {"min": 4, "peak": 45, "decline": 68},
	"woodcutting": {"min": 4, "peak": 45, "decline": 68},
	"herbalism": {"min": 4, "peak": 48, "decline": 74},
	"fishing": {"min": 4, "peak": 45, "decline": 70},
	"farming": {"min": 4, "peak": 48, "decline": 72},
	"cooking": {"min": 4, "peak": 48, "decline": 74},
	"smithing": {"min": 5, "peak": 48, "decline": 70},
	"alchemy": {"min": 5, "peak": 50, "decline": 76},
	"enchanting": {"min": 6, "peak": 50, "decline": 78},
	"bartering": {"min": 6, "peak": 50, "decline": 78},
	"wisdom": {"min": 5, "peak": 55, "decline": 85},
	"knowledge": {"min": 5, "peak": 55, "decline": 85},
	"observation": {"min": 5, "peak": 50, "decline": 80},
	"appraisal": {"min": 5, "peak": 50, "decline": 80},
	"ancient_lore": {"min": 7, "peak": 58, "decline": 88},
	"archaeology": {"min": 6, "peak": 55, "decline": 85},
	"compassion": {"min": 5, "peak": 55, "decline": 88},
	"tracking": {"min": 5, "peak": 45, "decline": 72},
	"marine_lore": {"min": 5, "peak": 48, "decline": 78},
	"dungeon_delving": {"min": 6, "peak": 40, "decline": 68},
}
const PHYSICAL_CATEGORIES: Array = ["Combat", "Body", "Gathering"]

const PROFESSIONS: Dictionary = {
	"Swordsman": {"swordsmanship": 0.5, "precision": 0.3, "evasion": 0.2},
	"Survivor": {"vitality": 0.6, "evasion": 0.2, "agility": 0.2},
	"Miner": {"mining": 0.8, "vitality": 0.2},
	"Woodsman": {"woodcutting": 0.8, "agility": 0.2},
	"Herbalist": {"herbalism": 0.8, "alchemy": 0.2},
	"Blacksmith": {"smithing": 0.7, "mining": 0.3},
	"Alchemist": {"alchemy": 0.7, "herbalism": 0.3},
	"Merchant": {"bartering": 1.0},
	"Explorer": {"exploration": 0.6, "agility": 0.4},
	"Fisher": {"fishing": 0.8, "exploration": 0.2},
	"Farmer": {"farming": 0.8, "herbalism": 0.2},
	"Cook": {"cooking": 0.8, "herbalism": 0.2},
	"Enchanter": {"enchanting": 0.7, "alchemy": 0.3},
	"Guardian": {"shield": 0.5, "vitality": 0.25, "constitution": 0.25},
	"Heavy Knight": {"heavy_armor": 0.45, "shield": 0.25, "constitution": 0.2, "strength": 0.1},
	"Berserker": {"axe_mastery": 0.5, "strength": 0.2, "vitality": 0.15, "evasion": 0.15},
	"Laborer": {"strength": 0.45, "constitution": 0.35, "mining": 0.2},
	"Duelist": {"dagger_mastery": 0.45, "dual_wield": 0.35, "precision": 0.2},
	"Lancer": {"spear_mastery": 0.7, "agility": 0.3},
	"Archer": {"archery": 0.7, "precision": 0.2, "agility": 0.1},
	"Battlemage": {"elemental_magic": 0.6, "arcane_attunement": 0.3, "vitality": 0.1},
	"Naturalist": {"tracking": 0.28, "marine_lore": 0.25, "observation": 0.22, "herbalism": 0.15, "exploration": 0.1},
	"Archaeologist": {"archaeology": 0.42, "ancient_lore": 0.28, "knowledge": 0.2, "wisdom": 0.1},
	"Appraiser": {"appraisal": 0.55, "observation": 0.25, "bartering": 0.2},
	"Spiritual Adept": {"cultivation": 0.4, "spiritual_sense": 0.25, "arcane_attunement": 0.2, "wisdom": 0.15},
}


# Cultivation is a slow discipline with many mutually distinct traditions.
# Progress is earned through the relevant play loop; no character class is forced.
const CULTIVATION_PATHS: Dictionary = {
	"body_refinement": {"name":"Body Refinement", "focus":"Vitality, endurance and close combat", "skills":["cultivation", "vitality", "unarmed"]},
	"sword_intent": {"name":"Sword Intent", "focus":"Precision, weapon flow and blade mastery", "skills":["cultivation", "swordsmanship", "precision"]},
	"elemental_core": {"name":"Elemental Core", "focus":"Elemental magic and arcane attunement", "skills":["cultivation", "elemental_magic", "arcane_attunement"]},
	"flame_path": {"name":"Crimson Flame Path", "focus":"Fire affinity, pressure and destructive release", "skills":["cultivation", "fire_affinity", "elemental_magic"]},
	"tide_path": {"name":"Azure Tide Path", "focus":"Water affinity, restoration and flowing defence", "skills":["cultivation", "water_affinity", "swimming"]},
	"gale_path": {"name":"Gale Path", "focus":"Wind affinity, movement and ranged control", "skills":["cultivation", "wind_affinity", "agility"]},
	"stone_path": {"name":"Mountain Root Path", "focus":"Earth affinity, endurance and stability", "skills":["cultivation", "earth_affinity", "vitality"]},
	"storm_path": {"name":"Storm Vein Path", "focus":"Lightning affinity, speed and focused power", "skills":["cultivation", "lightning_affinity", "precision"]},
	"frost_path": {"name":"Frost Lotus Path", "focus":"Ice affinity, control and precise technique", "skills":["cultivation", "ice_affinity", "observation"]},
	"spirit_sense": {"name":"Spirit Sense", "focus":"Perception, hidden energies and ancient knowledge", "skills":["cultivation", "spiritual_sense", "observation"]},
	"shadow_step": {"name":"Shadow Step", "focus":"Stealth, agility and dagger techniques", "skills":["cultivation", "stealth", "dagger_mastery"]},
	"nature_harmony": {"name":"Nature Harmony", "focus":"Herbalism, survival and living ecosystems", "skills":["cultivation", "herbalism", "tracking"]},
	"flowing_water": {"name":"Flowing Water", "focus":"Swimming, adaptability and defensive movement", "skills":["cultivation", "swimming", "evasion"]}
}

func cultivation_path_progress(path_id: String) -> float:
	if not CULTIVATION_PATHS.has(path_id):
		return 0.0
	var total: float = 0.0
	var ids: Array = CULTIVATION_PATHS[path_id]["skills"]
	for sid in ids:
		total += get_value(str(sid))
	return total / float(ids.size())

func available_cultivation_paths() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for path_id in CULTIVATION_PATHS.keys():
		var data: Dictionary = CULTIVATION_PATHS[path_id].duplicate(true)
		data["id"] = path_id
		data["progress"] = cultivation_path_progress(str(path_id))
		if float(data["progress"]) >= 0.5:
			out.append(data)
	return out

# Realm advancement is deliberately slow and uses real training plus meridian
# conditioning. It is not a level-up menu and never forces a single path.
const CULTIVATION_REALMS: Array[Dictionary] = [
	{"name":"Mortal Foundation", "cultivation":0.0, "meridians":0, "capacity":0.0},
	{"name":"Qi Gathering", "cultivation":2.0, "meridians":1, "capacity":8.0},
	{"name":"Foundation Establishment", "cultivation":8.0, "meridians":3, "capacity":14.0},
	{"name":"Core Formation", "cultivation":18.0, "meridians":5, "capacity":22.0},
	{"name":"Nascent Soul", "cultivation":32.0, "meridians":7, "capacity":32.0},
	{"name":"Soul Transformation", "cultivation":50.0, "meridians":8, "capacity":46.0},
	{"name":"Ascendant Immortal", "cultivation":85.0, "meridians":8, "capacity":64.0}
]
const REALM_LIFESPANS: Array[float] = [80.0, 120.0, 200.0, 500.0, 1000.0, 2500.0, INF]

const ELEMENTS: Array[String] = ["fire", "water", "wind", "earth", "lightning", "ice"]
const ELEMENT_SKILLS: Dictionary = {
	"fire":"fire_affinity", "water":"water_affinity", "wind":"wind_affinity",
	"earth":"earth_affinity", "lightning":"lightning_affinity", "ice":"ice_affinity"
}
const MERIDIAN_REQUIREMENTS: Dictionary = {
	"central_vessel":{"name":"Central Vessel", "skill":"cultivation", "threshold":2.0},
	"heart_meridian":{"name":"Heart Meridian", "skill":"fire_affinity", "threshold":2.0},
	"kidney_meridian":{"name":"Kidney Meridian", "skill":"water_affinity", "threshold":2.0},
	"lung_meridian":{"name":"Lung Meridian", "skill":"wind_affinity", "threshold":2.0},
	"spleen_meridian":{"name":"Spleen Meridian", "skill":"earth_affinity", "threshold":2.0},
	"thunder_gate":{"name":"Thunder Gate", "skill":"lightning_affinity", "threshold":2.0},
	"ice_marrow":{"name":"Ice Marrow Gate", "skill":"ice_affinity", "threshold":2.0},
	"spirit_gate":{"name":"Spirit Gate", "skill":"spiritual_sense", "threshold":3.0}
}
const ELEMENTAL_FORMS: Dictionary = {
	"fire":{"basic":"Ember Lance", "adept":"Cinder Serpent", "master":"Solar Rupture"},
	"water":{"basic":"Tidal Needle", "adept":"Rising Current", "master":"Moonwell Renewal"},
	"wind":{"basic":"Gale Edge", "adept":"Crosswind Spiral", "master":"Skybreaker Vortex"},
	"earth":{"basic":"Stone Spear", "adept":"Faultline Fist", "master":"Mountainheart Bastion"},
	"lightning":{"basic":"Spark Javelin", "adept":"Chain Arc", "master":"Storm Dragon"},
	"ice":{"basic":"Frost Shard", "adept":"Rime Bind", "master":"Winter Crown"}
}

const CULTIVATION_TECHNIQUES: Dictionary = {
	"still_mind": {"name":"Still-Mind Breathing", "skill":"cultivation", "threshold":2.0, "realm":1, "path":""},
	"iron_skin_breath": {"name":"Iron-Skin Breathing", "skill":"vitality", "threshold":3.0, "realm":1, "path":"body_refinement"},
	"flame_resonance": {"name":"Crimson Flame Resonance", "skill":"fire_affinity", "threshold":4.0, "realm":1, "path":"flame_path"},
	"tide_recovery": {"name":"Moon-Tide Recovery", "skill":"water_affinity", "threshold":4.0, "realm":1, "path":"tide_path"},
	"gale_footwork": {"name":"Gale-Step Footwork", "skill":"wind_affinity", "threshold":4.0, "realm":1, "path":"gale_path"},
	"stone_heart": {"name":"Stone-Heart Stance", "skill":"earth_affinity", "threshold":4.0, "realm":1, "path":"stone_path"},
	"storm_chain": {"name":"Storm Meridian Chain", "skill":"lightning_affinity", "threshold":4.0, "realm":1, "path":"storm_path"},
	"frost_prison": {"name":"Frost-Lotus Prison", "skill":"ice_affinity", "threshold":4.0, "realm":1, "path":"frost_path"},
	"shadow_breath": {"name":"Silent Shadow Breath", "skill":"stealth", "threshold":2.0, "realm":1, "path":"shadow_step"},
	"spirit_sight": {"name":"Spirit-Vein Sight", "skill":"spiritual_sense", "threshold":2.0, "realm":1, "path":"spirit_sense"},
	"meridian_spiral": {"name":"Eightfold Meridian Spiral", "skill":"arcane_attunement", "threshold":5.0, "realm":2, "path":"elemental_core"},
	"blade_intent": {"name":"Unbroken Blade Intent", "skill":"swordsmanship", "threshold":4.0, "realm":1, "path":"sword_intent"},
	"living_root": {"name":"Living Root Communion", "skill":"herbalism", "threshold":4.0, "realm":1, "path":"nature_harmony"},
	"flowing_breath": {"name":"Flowing-Breath Swimming Art", "skill":"swimming", "threshold":4.0, "realm":1, "path":"flowing_water"},
	# Deeper forms are learned slowly through repeated practical use and higher realms.
	"phoenix_reversal": {"name":"Phoenix Reversal Scripture", "skill":"fire_affinity", "threshold":12.0, "realm":2, "path":"flame_path"},
	"sunforge_palm": {"name":"Sunforge Palm", "skill":"elemental_magic", "threshold":18.0, "realm":3, "path":"flame_path"},
	"deepcurrent_guard": {"name":"Deepcurrent Guard", "skill":"water_affinity", "threshold":12.0, "realm":2, "path":"tide_path"},
	"moonwell_step": {"name":"Moonwell Step", "skill":"swimming", "threshold":14.0, "realm":3, "path":"tide_path"},
	"empty_sky_stride": {"name":"Empty-Sky Stride", "skill":"agility", "threshold":12.0, "realm":2, "path":"gale_path"},
	"ninefold_gale": {"name":"Ninefold Gale Formation", "skill":"wind_affinity", "threshold":18.0, "realm":3, "path":"gale_path"},
	"granite_meridian": {"name":"Granite Meridian Body", "skill":"vitality", "threshold":12.0, "realm":2, "path":"stone_path"},
	"mountain_anchor": {"name":"Mountain-Anchor Seal", "skill":"earth_affinity", "threshold":18.0, "realm":3, "path":"stone_path"},
	"thunderheart_pulse": {"name":"Thunderheart Pulse", "skill":"lightning_affinity", "threshold":12.0, "realm":2, "path":"storm_path"},
	"sky_lattice": {"name":"Sky-Lattice Meridian Art", "skill":"precision", "threshold":18.0, "realm":3, "path":"storm_path"},
	"frost_mirror_body": {"name":"Frost-Mirror Body", "skill":"ice_affinity", "threshold":12.0, "realm":2, "path":"frost_path"},
	"white_lotus_seal": {"name":"White Lotus Sealing Art", "skill":"observation", "threshold":18.0, "realm":3, "path":"frost_path"},
	"silent_river_step": {"name":"Silent River Step", "skill":"stealth", "threshold":10.0, "realm":2, "path":"shadow_step"},
	"veil_of_stillness": {"name":"Veil of Stillness", "skill":"dagger_mastery", "threshold":16.0, "realm":3, "path":"shadow_step"},
	"spirit_thread_sense": {"name":"Spirit-Thread Sense", "skill":"spiritual_sense", "threshold":10.0, "realm":2, "path":"spirit_sense"},
	"formation_eye": {"name":"Formation-Eye Survey", "skill":"observation", "threshold":16.0, "realm":3, "path":"spirit_sense"},
	"root_bloom_cycle": {"name":"Root-Bloom Cycle", "skill":"herbalism", "threshold":10.0, "realm":2, "path":"nature_harmony"},
	"beast_breath_link": {"name":"Beast-Breath Communion", "skill":"tracking", "threshold":16.0, "realm":3, "path":"nature_harmony"}
}

var cultivation_state: Dictionary = {
	"realm_index":0,
	"meridians":{},
	"spiritual_root":"Unawakened",
	"active_path":"",
	"breakthrough_attempts":0,
	"breakthrough_failures":0,
	"techniques":{},
	"sealed_techniques":{}
}

func cultivation_realm_index() -> int:
	return clampi(int(cultivation_state.get("realm_index", 0)), 0, CULTIVATION_REALMS.size() - 1)

func lifespan_years() -> float:
	var realm := cultivation_realm_index() if CultivationDiscovery.is_cultivation_unlocked() else 0
	return REALM_LIFESPANS[realm]

func cultivation_realm_name() -> String:
	return str(CULTIVATION_REALMS[cultivation_realm_index()].get("name", "Mortal Foundation"))

func meridian_count() -> int:
	var opened: Variant = cultivation_state.get("meridians", {})
	if not opened is Dictionary:
		return 0
	var total := 0
	for value in opened.values():
		if bool(value):
			total += 1
	return total

func is_meridian_open(meridian_id: String) -> bool:
	var opened: Variant = cultivation_state.get("meridians", {})
	return opened is Dictionary and bool(opened.get(meridian_id, false))

func _cultivation_discovery() -> Node:
	# Detached systems (tests, tools) have no scene tree; absolute lookups
	# would raise engine errors, so treat them as "discovery unavailable".
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/CultivationDiscovery")

func refresh_meridian_unlocks() -> Array[String]:
	var discovery: Node = _cultivation_discovery()
	if discovery != null and not bool(discovery.call("is_cultivation_unlocked")):
		return []
	var opened: Dictionary = cultivation_state.get("meridians", {}).duplicate()
	var newly_opened: Array[String] = []
	for meridian_id in MERIDIAN_REQUIREMENTS.keys():
		if bool(opened.get(meridian_id, false)):
			continue
		var requirement: Dictionary = MERIDIAN_REQUIREMENTS[meridian_id]
		if get_value(str(requirement.skill)) >= float(requirement.threshold):
			opened[meridian_id] = true
			newly_opened.append(str(meridian_id))
	cultivation_state["meridians"] = opened
	for meridian_id in newly_opened:
		var data: Dictionary = MERIDIAN_REQUIREMENTS[meridian_id]
		EventBus.toast.emit("Meridian opened: %s" % str(data.name), "levelup")
		EventBus.activity.emit("Opened the %s through disciplined circulation" % str(data.name), "cultivation")
	return newly_opened

func has_cultivation_technique(technique_id: String) -> bool:
	var learned: Variant = cultivation_state.get("techniques", {})
	return learned is Dictionary and bool(learned.get(technique_id, false))

func cultivation_technique_count() -> int:
	var learned: Variant = cultivation_state.get("techniques", {})
	if not learned is Dictionary:
		return 0
	var total: int = 0
	for value in learned.values():
		if bool(value):
			total += 1
	return total

func is_cultivation_technique_active(technique_id: String) -> bool:
	var discovery: Node = _cultivation_discovery()
	if discovery != null and not bool(discovery.call("is_cultivation_unlocked")):
		return false
	if not has_cultivation_technique(technique_id):
		return false
	var data: Dictionary = CULTIVATION_TECHNIQUES.get(technique_id, {})
	var required_path: String = str(data.get("path", ""))
	return required_path == "" or str(cultivation_state.get("active_path", "")) == required_path

func refresh_cultivation_techniques() -> Array[String]:
	var discovery: Node = _cultivation_discovery()
	if discovery != null and not bool(discovery.call("is_cultivation_unlocked")):
		return []
	var learned_value: Variant = cultivation_state.get("techniques", {})
	var learned: Dictionary = learned_value.duplicate() if learned_value is Dictionary else {}
	var unlocked: Array[String] = []
	for technique_id in CULTIVATION_TECHNIQUES.keys():
		if bool(learned.get(technique_id, false)):
			continue
		var requirement: Dictionary = CULTIVATION_TECHNIQUES[technique_id]
		var rare_gate: Dictionary = TECHNIQUE_REQUIREMENTS.get(technique_id, {})
		if bool(rare_gate.get("rare", false)) and not discovered_techniques.has(technique_id):
			continue
		if cultivation_realm_index() < int(requirement.get("realm", 0)):
			continue
		if get_value(str(requirement.get("skill", "cultivation"))) < float(requirement.get("threshold", 0.0)):
			continue
		var path_id: String = str(requirement.get("path", ""))
		if path_id != "" and cultivation_path_progress(path_id) < 0.5:
			continue
		learned[technique_id] = true
		unlocked.append(str(technique_id))
	cultivation_state["techniques"] = learned
	for technique_id in unlocked:
		var data: Dictionary = CULTIVATION_TECHNIQUES[technique_id]
		EventBus.toast.emit("Cultivation technique learned: %s" % str(data.get("name", technique_id)), "levelup")
		EventBus.activity.emit("Learned %s through cultivation practice" % str(data.get("name", technique_id)), "cultivation")
	return unlocked

func breakthrough_requirement() -> Dictionary:
	var discovery: Node = _cultivation_discovery()
	if discovery != null and not bool(discovery.call("is_cultivation_unlocked")):
		return {"available":false, "reason":"You have not discovered and earned a legitimate cultivation method."}
	var next_index: int = cultivation_realm_index() + 1
	if next_index >= CULTIVATION_REALMS.size():
		return {"available":false, "reason":"The highest known realm has been reached."}
	var requirement: Dictionary = CULTIVATION_REALMS[next_index]
	var cultivation_value: float = get_value("cultivation")
	var needed_skill: float = float(requirement.get("cultivation", 0.0))
	var needed_meridians: int = int(requirement.get("meridians", 0))
	if cultivation_value < needed_skill:
		return {"available":false, "reason":"Cultivation %.1f / %.1f" % [cultivation_value, needed_skill]}
	if meridian_count() < needed_meridians:
		return {"available":false, "reason":"Meridians %d / %d" % [meridian_count(), needed_meridians]}
	return {"available":true, "realm":str(requirement.get("name", "Unknown")), "index":next_index}

func complete_breakthrough(success: bool) -> void:
	var discovery: Node = _cultivation_discovery()
	if discovery != null and not bool(discovery.call("is_cultivation_unlocked")):
		return
	cultivation_state["breakthrough_attempts"] = int(cultivation_state.get("breakthrough_attempts", 0)) + 1
	if success:
		cultivation_state["realm_index"] = mini(cultivation_realm_index() + 1, CULTIVATION_REALMS.size() - 1)
		if str(cultivation_state.get("spiritual_root", "Unawakened")) == "Unawakened":
			cultivation_state["spiritual_root"] = determine_spiritual_root()
		refresh_cultivation_techniques()
	else:
		cultivation_state["breakthrough_failures"] = int(cultivation_state.get("breakthrough_failures", 0)) + 1

func determine_spiritual_root() -> String:
	var ranked: Array[Dictionary] = []
	for element in ELEMENTS:
		var skill_id: String = str(ELEMENT_SKILLS[element])
		ranked.append({"element":element, "value":get_value(skill_id)})
	ranked.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.value) > float(b.value))
	if ranked.is_empty() or float(ranked[0].value) < 1.0:
		return "Balanced Root"
	var first: String = str(ranked[0].element)
	var first_value: float = float(ranked[0].value)
	if ranked.size() > 1 and float(ranked[1].value) >= first_value * 0.82 and float(ranked[1].value) >= 1.0:
		return "%s-%s Dual Root" % [first.capitalize(), str(ranked[1].element).capitalize()]
	if first_value >= 12.0:
		return "Pure %s Root" % first.capitalize()
	return "%s Root" % first.capitalize()

func elemental_root_multiplier(element: String) -> float:
	var discovery: Node = _cultivation_discovery()
	if discovery != null and not bool(discovery.call("is_cultivation_unlocked")):
		return 1.0
	var root: String = str(cultivation_state.get("spiritual_root", "" )).to_lower()
	if root.begins_with("pure ") and root.contains(element):
		return 1.18
	if root.contains("dual") and root.contains(element):
		return 1.08
	return 1.0

func get_elemental_form(element: String) -> String:
	var forms: Dictionary = ELEMENTAL_FORMS.get(element, {})
	if forms.is_empty():
		return "Arcane Bolt"
	var skill_id: String = str(ELEMENT_SKILLS.get(element, "elemental_magic"))
	var affinity: float = get_value(skill_id)
	if affinity >= 25.0:
		return str(forms.get("master", forms.get("basic", "Arcane Bolt")))
	if affinity >= 8.0:
		return str(forms.get("adept", forms.get("basic", "Arcane Bolt")))
	return str(forms.get("basic", "Arcane Bolt"))

func set_active_cultivation_path(path_id: String) -> bool:
	var discovery: Node = _cultivation_discovery()
	if discovery != null and not bool(discovery.call("is_cultivation_unlocked")):
		return false
	if not CULTIVATION_PATHS.has(path_id):
		return false
	cultivation_state["active_path"] = path_id
	return true

func active_cultivation_path_name() -> String:
	var path_id: String = str(cultivation_state.get("active_path", ""))
	return str(CULTIVATION_PATHS.get(path_id, {}).get("name", "Uncommitted"))

func cycle_cultivation_path(direction: int = 1) -> String:
	var discovery: Node = _cultivation_discovery()
	if discovery != null and not bool(discovery.call("is_cultivation_unlocked")):
		return ""
	var choices: Array[String] = []
	for path_id in CULTIVATION_PATHS.keys():
		if cultivation_path_progress(str(path_id)) >= 0.5:
			choices.append(str(path_id))
	if choices.is_empty():
		return ""
	var current: String = str(cultivation_state.get("active_path", ""))
	var index: int = choices.find(current)
	index = posmod(index + direction, choices.size())
	cultivation_state["active_path"] = choices[index]
	return active_cultivation_path_name()

var values: Dictionary = {}
var known_skills: Dictionary = {}
var _age_blocked: Dictionary = {}
var _ability_cooldowns: Dictionary = {}
var _cooldown_before_use: Dictionary = {}
var discovered_techniques: Dictionary = {}
var discovered_traits: Dictionary = {}
var technique_practice: Dictionary = {}
var combat_insight: int = 0

# Techniques are knowledge, not level-up rewards. They must be discovered from
# teachers, manuals, ruins or earned through a deliberate combat feat.
const TECHNIQUE_REQUIREMENTS: Dictionary = {
	"cleave": {"skill":"swordsmanship", "minimum":3.0, "description":"A committed sweeping cut."},
	"heavy_strike": {"skill":"swordsmanship", "minimum":12.0, "description":"A focused strike that commits the whole body."},
	"shadow_flurry": {"skill":"dagger_mastery", "minimum":3.0, "description":"A rapid sequence built around footwork."},
	"sundering_chop": {"skill":"axe_mastery", "minimum":3.0, "description":"A deliberate blow aimed at a weak point."},
	"piercing_thrust": {"skill":"spear_mastery", "minimum":3.0, "description":"A long-reaching thrust using precise alignment."},
	"groundbreaker": {"skill":"blunt_mastery", "minimum":3.0, "description":"A grounded impact that transfers weight."},
	"piercing_shot": {"skill":"archery", "minimum":3.0, "description":"A controlled shot through a narrow opening."},
	"arcane_burst": {"skill":"elemental_magic", "minimum":3.0, "description":"A shaped release of gathered elemental energy."},
	"riposte": {"skill":"shield", "minimum":0.3, "description":"A counterattack opened by a perfectly timed guard."},
	"iron_retort": {"skill":"heavy_armor", "minimum":10.0, "description":"Plate that answers every blow: a share of what your armour absorbs strikes back."},
	"flowing_reprise": {"skill":"strength", "minimum":12.0, "secondary_skill":"evasion", "secondary_minimum":6.0, "description":"A light-blade counter thrown the instant a guard or dodge breaks the enemy's rhythm."},
	"hunters_mark": {"skill":"archery", "minimum":12.0, "secondary_skill":"tracking", "secondary_minimum":6.0, "description":"A planted shot that marks the target, opening it to follow-up bow damage."},
	"arcane_echo": {"skill":"elemental_magic", "minimum":12.0, "secondary_skill":"arcane_attunement", "secondary_minimum":6.0, "description":"A full-attunement spell that repeats a share of its force a heartbeat after impact."},
	# Discipline ladders: one line per weapon culture, three ranks deep and an
	# expert sidegrade. None of them locks another ladder out.
	"riposte_cut": {"skill":"swordsmanship", "minimum":25.0, "secondary_skill":"shield", "secondary_minimum":8.0, "description":"A compact counter-cut that turns a parried blow into a decisive answer."},
	"cleaving_arc": {"skill":"axe_mastery", "minimum":12.0, "description":"A wide horizontal arc that sweeps the whole reach of the haft."},
	"breakers_cadence": {"skill":"axe_mastery", "minimum":25.0, "description":"Two chopping beats followed by a shoulder-driven impact that folds a guard."},
	"hamstring": {"skill":"dagger_mastery", "minimum":12.0, "description":"A low, crouching cut at leg height that robs a foe of its stride."},
	"measured_guard": {"skill":"spear_mastery", "minimum":12.0, "description":"A level probing thrust thrown from a braced, retracted guard."},
	"skewering_line": {"skill":"spear_mastery", "minimum":25.0, "description":"A two-handed lunge that drives the point down a single straight line."},
	"steady_draw": {"skill":"archery", "minimum":12.0, "description":"A held draw that lets the eye settle before the string is loosed."},
	"pinning_volley": {"skill":"archery", "minimum":25.0, "description":"Three swift arrows nocked and loosed in one rhythm."},
	"reprise_guard": {"skill":"swordsmanship", "minimum":35.0, "secondary_skill":"shield", "secondary_minimum":15.0, "rare":true, "description":"An expert guard that invites the blow, turns it, and answers before the attacker recovers."},
	"worldsplitter": {"skill":"axe_mastery", "minimum":40.0, "secondary_skill":"strength", "secondary_minimum":15.0, "rare":true, "description":"A planted full-body drop that splits armour and the ground beneath it."},
	"skyfall_arrow": {"skill":"archery", "minimum":40.0, "secondary_skill":"precision", "secondary_minimum":15.0, "rare":true, "description":"A high arcing shot that falls from above the guard and into the mark."},
	"eclipse_counter": {"skill":"swordsmanship", "minimum":28.0, "secondary_skill":"precision", "secondary_minimum":12.0, "rare":true, "description":"A patient blade form that turns an enemy's commitment into a decisive counter-cut."},
	"dragon_piercer": {"skill":"spear_mastery", "minimum":24.0, "secondary_skill":"agility", "secondary_minimum":8.0, "rare":true, "description":"A long, aligned thrust that carries force through a narrow line."},
	"starfall_burst": {"skill":"elemental_magic", "minimum":24.0, "secondary_skill":"arcane_attunement", "secondary_minimum":10.0, "rare":true, "description":"A multi-stage release that fractures into a focused astral detonation."},
	"void_step": {"skill":"dagger_mastery", "minimum":20.0, "secondary_skill":"stealth", "secondary_minimum":12.0, "rare":true, "description":"A silent repositioning cut that strikes from the edge of an enemy's awareness."},
	"sunforge_palm": {"skill":"elemental_magic", "minimum":18.0, "secondary_skill":"fire_affinity", "secondary_minimum":10.0, "realm_min":3, "rare":true, "description":"A focused flame palm that compresses heat into a devastating close-range burst."},
	"moonwell_step": {"skill":"swimming", "minimum":14.0, "secondary_skill":"water_affinity", "secondary_minimum":8.0, "realm_min":3, "rare":true, "description":"A fluid repositioning art that carries the cultivator through water and around hostile strikes."},
	"sky_lattice": {"skill":"precision", "minimum":18.0, "secondary_skill":"lightning_affinity", "secondary_minimum":10.0, "realm_min":3, "rare":true, "description":"A precise lightning formation that links marked targets through a meridian lattice."},
	"veil_of_stillness": {"skill":"dagger_mastery", "minimum":16.0, "secondary_skill":"stealth", "secondary_minimum":10.0, "realm_min":3, "rare":true, "description":"A silent stillness form that suppresses the final trace before a decisive strike."},
	"beast_breath_link": {"skill":"tracking", "minimum":16.0, "secondary_skill":"herbalism", "secondary_minimum":8.0, "realm_min":3, "rare":true, "description":"A communion form that reads and briefly synchronises with the breath of spirit beasts."}
}

# Techniques sharpen through successful use. Knowledge alone makes a form usable;
# repeated execution turns it into a reliable part of the character's style.
const TECHNIQUE_GRADES: Array[Dictionary] = [
	{"uses": 0, "name": "Learned", "power": 1.0, "cooldown": 1.0},
	{"uses": 5, "name": "Practised", "power": 1.05, "cooldown": 0.92},
	{"uses": 15, "name": "Instilled", "power": 1.10, "cooldown": 0.85},
	{"uses": 30, "name": "Mastered", "power": 1.15, "cooldown": 0.75},
]

# Basic forms reveal themselves when the body performs the pattern under real
# pressure. Rare forms still require a record, teacher or inheritance.
const FLOW_DISCOVERIES: Dictionary = {
	"sword": [
		{"id": "riposte_cut", "combo": 4, "minimum": 25.0},
		{"id": "heavy_strike", "combo": 5, "minimum": 12.0},
		{"id": "cleave", "combo": 3, "minimum": 3.0},
	],
	"dagger": [
		{"id": "hamstring", "combo": 4, "minimum": 12.0},
		{"id": "shadow_flurry", "combo": 3, "minimum": 3.0},
	],
	"axe": [
		{"id": "breakers_cadence", "combo": 5, "minimum": 25.0},
		{"id": "cleaving_arc", "combo": 4, "minimum": 12.0},
		{"id": "sundering_chop", "combo": 3, "minimum": 3.0},
	],
	"spear": [
		{"id": "skewering_line", "combo": 5, "minimum": 25.0},
		{"id": "measured_guard", "combo": 4, "minimum": 12.0},
		{"id": "piercing_thrust", "combo": 3, "minimum": 3.0},
	],
	"blunt": [{"id": "groundbreaker", "combo": 3, "minimum": 3.0}],
	"bow": [
		{"id": "pinning_volley", "combo": 5, "minimum": 25.0},
		{"id": "steady_draw", "combo": 4, "minimum": 12.0},
		{"id": "piercing_shot", "combo": 3, "minimum": 3.0},
	],
	"staff": [{"id": "arcane_burst", "combo": 3, "minimum": 3.0}],
	"wand": [{"id": "arcane_burst", "combo": 3, "minimum": 3.0}],
}

# Traits are earned through play, never selected from a fixed class menu.
const TRAITS: Dictionary = {
	"blade_veteran": {"name": "Blade Veteran", "skill": "swordsmanship", "threshold": 25.0, "desc": "+4% sword damage", "bonus": "sword_damage"},
	"sunderer": {"name": "Sunderer", "skill": "axe_mastery", "threshold": 25.0, "desc": "+4% axe damage", "bonus": "axe_damage"},
	"quickdraw": {"name": "Quickdraw", "skill": "dagger_mastery", "threshold": 25.0, "desc": "+4% dagger damage", "bonus": "dagger_damage"},
	"lancer": {"name": "Lancer", "skill": "spear_mastery", "threshold": 25.0, "desc": "+4% spear damage", "bonus": "spear_damage"},
	"impact_adept": {"name": "Impact Adept", "skill": "blunt_mastery", "threshold": 25.0, "desc": "+4% blunt damage", "bonus": "blunt_damage"},
	"deadeye": {"name": "Deadeye", "skill": "archery", "threshold": 25.0, "desc": "+4% bow damage and +3% critical chance", "bonus": "bow_damage"},
	"arcane_conduit": {"name": "Arcane Conduit", "skill": "elemental_magic", "threshold": 25.0, "desc": "+5% staff and wand damage", "bonus": "magic_damage"},
	"iron_body": {"name": "Iron Body", "skill": "vitality", "threshold": 25.0, "desc": "+12 maximum health", "bonus": "health"},
	"iron_thews": {"name": "Iron Thews", "skill": "strength", "threshold": 25.0, "desc": "+4% melee damage", "bonus": "melee_damage"},
	"steadfast": {"name": "Steadfast", "skill": "constitution", "threshold": 25.0, "desc": "+15 guard stamina and faster recovery", "bonus": "guard_stamina"},
	"fleetfoot": {"name": "Fleetfoot", "skill": "agility", "threshold": 25.0, "desc": "+2.5% movement speed", "bonus": "speed"},
	"field_medic": {"name": "Field Medic", "skill": "alchemy", "threshold": 25.0, "desc": "+12% potion healing", "bonus": "healing"},
	"gatherers_instinct": {"name": "Gatherer's Instinct", "skill": "herbalism", "threshold": 25.0, "desc": "+4% gathering yield and success", "bonus": "gathering"},
	"deep_delver": {"name": "Deep Delver", "skill": "dungeon_delving", "threshold": 25.0, "desc": "+5% dungeon treasure luck", "bonus": "loot_luck"}
}

const TECHNIQUE_NAMES: Dictionary = {
	"cleave": "Cleave", "heavy_strike": "Heavy Strike", "shadow_flurry": "Shadow Flurry", "riposte": "Riposte",
	"iron_retort": "Iron Retort",
	"flowing_reprise": "Flowing Reprise", "hunters_mark": "Hunter's Mark", "arcane_echo": "Arcane Echo",
	"sundering_chop": "Sundering Chop", "piercing_thrust": "Piercing Thrust",
	"groundbreaker": "Groundbreaker", "piercing_shot": "Piercing Shot", "arcane_burst": "Arcane Burst",
	"eclipse_counter": "Eclipse Counter", "dragon_piercer": "Dragon Piercer",
	"starfall_burst": "Starfall Burst", "void_step": "Void Step",
	"riposte_cut": "Riposte Cut", "reprise_guard": "Reprise Guard",
	"cleaving_arc": "Cleaving Arc", "breakers_cadence": "Breaker's Cadence", "worldsplitter": "Worldsplitter",
	"hamstring": "Hamstring", "measured_guard": "Measured Guard", "skewering_line": "Skewering Line",
	"steady_draw": "Steady Draw", "pinning_volley": "Pinning Volley", "skyfall_arrow": "Skyfall Arrow"
}

# Each discipline form has its own body language. The model reads this map so a
# technique selected in the combo is also the pose the player actually performs.
const TECHNIQUE_STYLES: Dictionary = {
	"riposte_cut": "riposte", "reprise_guard": "riposte",
	"cleaving_arc": "sweep", "breakers_cadence": "breaker", "worldsplitter": "worldsplitter",
	"hamstring": "hamstring", "measured_guard": "guard_thrust", "skewering_line": "line_thrust",
	"steady_draw": "draw", "pinning_volley": "volley", "skyfall_arrow": "skyfall",
	"flowing_reprise": "riposte", "hunters_mark": "draw", "arcane_echo": "skyfall"
}

func technique_style(technique_id: String) -> String:
	return str(TECHNIQUE_STYLES.get(technique_id, ""))

## Whether the body currently satisfies a technique's practical requirements.
## Used by the perfect-guard path so a counter pattern is only recorded when it
## would actually be understood.
func can_learn(technique_id: String) -> bool:
	return TECHNIQUE_REQUIREMENTS.has(technique_id) and _technique_requirements_met(technique_id)

func _ready() -> void:
	reset()
	print("[SkillSystem] Initialized with %d skills" % values.size())

func reset() -> void:
	_ability_cooldowns.clear()
	_cooldown_before_use.clear()
	discovered_techniques.clear()
	discovered_traits.clear()
	technique_practice.clear()
	known_skills.clear()
	combat_insight = 0
	cultivation_state = {
		"realm_index":0,
		"meridians":{},
		"spiritual_root":"Unawakened",
		"active_path":"",
		"breakthrough_attempts":0,
		"breakthrough_failures":0,
		"techniques":{},
		"sealed_techniques":{}
	}
	values.clear()
	for id in SKILLS.keys():
		values[id] = 0.0
	# Every character starts with one discipline: their own two hands. Everything
	# else is learned by doing, from a teacher or at a school.
	known_skills["unarmed"] = true
	values["unarmed"] = 1.0
	_age_blocked.clear()

## A skill is not granted at character creation. It becomes known through
## practice, instruction, a manual or a meaningful discovery.
func is_skill_discovered(id: String) -> bool:
	return bool(known_skills.get(id, false))

func age_window(skill_id: String) -> Dictionary:
	var base: Dictionary = DEFAULT_AGE_WINDOW.duplicate()
	var override: Variant = AGE_WINDOWS.get(skill_id, {})
	if override is Dictionary:
		for key in override.keys():
			base[key] = override[key]
	return base

func min_age_for(skill_id: String) -> int:
	return int(age_window(skill_id).get("min", 5))

func age_requirement_text(skill_id: String) -> String:
	var w: Dictionary = age_window(skill_id)
	return "Ages %d+  ·  peak %d  ·  decline %d" % [int(w.min), int(w.peak), int(w.decline)]

func age_training_mult(skill_id: String, age: float) -> float:
	var w: Dictionary = age_window(skill_id)
	var min_age: float = float(w.get("min", 5))
	var peak: float = float(w.get("peak", 35))
	var decline: float = float(w.get("decline", 65))
	if age < min_age:
		return 0.0
	var cat: String = str(SKILLS.get(skill_id, {}).get("cat", "Body"))
	var physical: bool = cat in PHYSICAL_CATEGORIES
	var mult: float = 1.0
	if age < min_age + 2.0:
		mult = lerpf(0.5, 1.0, clampf((age - min_age) / 2.0, 0.0, 1.0))
	elif age > peak:
		mult = lerpf(1.0, 0.7 if age <= decline else (0.35 if physical else 0.7), clampf((age - peak) / maxf(decline - peak, 1.0), 0.0, 1.0))
	if age > decline:
		mult = 0.35 if physical else 0.7
		if age > decline + 15.0:
			mult *= 0.75
	return clampf(mult, 0.1, 1.0)

## On each birthday after a skill's decline age, physical mastery frays a little.
## The floor keeps old characters competent rather than erasing a lifetime.
func apply_ageing(age: float) -> int:
	var decayed: int = 0
	for id in SKILLS.keys():
		var w: Dictionary = age_window(str(id))
		if age <= float(w.get("decline", 65)):
			continue
		var cat: String = str(SKILLS[id].get("cat", "Body"))
		if cat not in PHYSICAL_CATEGORIES:
			continue
		var value: float = get_value(str(id))
		if value <= 1.0:
			continue
		var loss: float = maxf(0.05, value * 0.01)
		values[id] = maxf(1.0, value - loss)
		decayed += 1
		skill_changed.emit(str(id), values[id], -loss)
	if decayed > 0:
		EventBus.activity.emit("Age has softened %d physical disciplines" % decayed, "skill")
	return decayed

func discover_skill(id: String, source: String = "discovery") -> bool:
	if not SKILLS.has(id) or is_skill_discovered(id):
		return false
	var actor_age: float = _actor_age()
	if actor_age < float(min_age_for(id)):
		return false
	known_skills[id] = true
	grant_combat_insight(1, "new discipline: %s" % str(SKILLS[id].get("name", id)), false)
	var skill_name: String = str(SKILLS[id].get("name", id))
	EventBus.activity.emit("Discovered %s: %s" % [skill_name, source], "skill")
	EventBus.toast.emit("Skill discovered: %s" % skill_name, "levelup")
	return true

func grant_combat_insight(amount: int, source: String = "", announce: bool = true) -> void:
	if amount <= 0:
		return
	combat_insight += amount
	insight_changed.emit(combat_insight)
	if source != "":
		EventBus.activity.emit("Combat insight +%d — %s" % [amount, source], "skill")
	if announce:
		EventBus.toast.emit("Combat insight +%d — new patterns can be resolved in the Skills codex." % amount, "discovery")

func technique_insight_cost(technique_id: String) -> int:
	var requirement: Dictionary = TECHNIQUE_REQUIREMENTS.get(technique_id, {})
	return 3 if bool(requirement.get("rare", false)) else 1

func technique_grade_index(technique_id: String) -> int:
	var uses: int = technique_practice_count(technique_id)
	var index: int = 0
	for i in range(TECHNIQUE_GRADES.size()):
		if uses >= int(TECHNIQUE_GRADES[i]["uses"]):
			index = i
	return index

func technique_grade(technique_id: String) -> String:
	var index: int = technique_grade_index(technique_id)
	return str(TECHNIQUE_GRADES[index]["name"])

func technique_power_mult(technique_id: String) -> float:
	var index: int = technique_grade_index(technique_id)
	return float(TECHNIQUE_GRADES[index]["power"])

func technique_cooldown_mult(technique_id: String) -> float:
	var index: int = technique_grade_index(technique_id)
	return float(TECHNIQUE_GRADES[index]["cooldown"])

func known_technique_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var ids: Array = discovered_techniques.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool:
		return str(TECHNIQUE_NAMES.get(str(a), a)).naturalnocasecmp_to(str(TECHNIQUE_NAMES.get(str(b), b))) < 0)
	for technique_variant in ids:
		var technique_id: String = str(technique_variant)
		var requirement: Dictionary = TECHNIQUE_REQUIREMENTS.get(technique_id, {})
		var grade_index: int = technique_grade_index(technique_id)
		var uses: int = technique_practice_count(technique_id)
		var next_target: int = 0
		var next_grade: String = ""
		if grade_index + 1 < TECHNIQUE_GRADES.size():
			next_target = int(TECHNIQUE_GRADES[grade_index + 1]["uses"])
			next_grade = str(TECHNIQUE_GRADES[grade_index + 1]["name"])
		out.append({
			"id": technique_id,
			"name": str(TECHNIQUE_NAMES.get(technique_id, technique_id.replace("_", " ").capitalize())),
			"description": str(requirement.get("description", "A form learned through practice.")),
			"grade": str(TECHNIQUE_GRADES[grade_index]["name"]),
			"uses": uses,
			"next_target": next_target,
			"next_grade": next_grade,
			"power_mult": float(TECHNIQUE_GRADES[grade_index]["power"]),
			"cooldown_mult": float(TECHNIQUE_GRADES[grade_index]["cooldown"]),
		})
	return out

func undecoded_technique_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var sealed_value: Variant = cultivation_state.get("sealed_techniques", {})
	var sealed: Dictionary = sealed_value if sealed_value is Dictionary else {}
	for technique_variant in TECHNIQUE_REQUIREMENTS.keys():
		var technique_id: String = str(technique_variant)
		if discovered_techniques.has(technique_id):
			continue
		var state: String = technique_state(technique_id)
		if state == "hidden" or state == "known":
			continue
		var requirement: Dictionary = TECHNIQUE_REQUIREMENTS[technique_id]
		var name_out: String = str(TECHNIQUE_NAMES.get(technique_id, technique_id.replace("_", " ").capitalize()))
		out.append({
			"id": technique_id,
			"name": name_out,
			"description": str(requirement.get("description", "An unresolved combat pattern.")),
			"state": state,
			"cost": technique_insight_cost(technique_id),
			"reason": technique_requirement_text(technique_id),
			"hint": technique_hint(technique_id, state, sealed),
		})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("name", "")).naturalnocasecmp_to(str(b.get("name", ""))) < 0)
	return out

func technique_state(technique_id: String) -> String:
	if discovered_techniques.has(technique_id):
		return "known"
	if not TECHNIQUE_REQUIREMENTS.has(technique_id):
		return "hidden"
	var sealed_value: Variant = cultivation_state.get("sealed_techniques", {})
	var sealed: Dictionary = sealed_value if sealed_value is Dictionary else {}
	if sealed.has(technique_id):
		return "sealed" if not _technique_requirements_met(technique_id) else "decodable"
	if not _technique_is_revealed(technique_id):
		return "hidden"
	return "decodable" if _technique_requirements_met(technique_id) else "locked"

func _technique_is_revealed(technique_id: String) -> bool:
	var requirement: Dictionary = TECHNIQUE_REQUIREMENTS.get(technique_id, {})
	if bool(requirement.get("rare", false)):
		return false
	var skill_id: String = str(requirement.get("skill", ""))
	if skill_id == "" or not is_skill_discovered(skill_id):
		return false
	var minimum: float = float(requirement.get("minimum", 0.0))
	return minimum <= 0.0 or get_value(skill_id) >= minimum * 0.6

func _technique_requirements_met(technique_id: String) -> bool:
	var requirement: Dictionary = TECHNIQUE_REQUIREMENTS.get(technique_id, {})
	if requirement.is_empty():
		return false
	if cultivation_realm_index() < int(requirement.get("realm_min", 0)):
		return false
	var primary: String = str(requirement.get("skill", ""))
	if primary == "" or not is_skill_discovered(primary):
		return false
	if get_value(primary) < float(requirement.get("minimum", 0.0)):
		return false
	var secondary: String = str(requirement.get("secondary_skill", ""))
	if secondary != "" and get_value(secondary) < float(requirement.get("secondary_minimum", 0.0)):
		return false
	return true

func technique_requirement_text(technique_id: String) -> String:
	var requirement: Dictionary = TECHNIQUE_REQUIREMENTS.get(technique_id, {})
	if requirement.is_empty():
		return "The pattern cannot be read."
	var parts: Array[String] = []
	var primary: String = str(requirement.get("skill", ""))
	if primary != "":
		var primary_name: String = str(SKILLS.get(primary, {}).get("name", primary.capitalize()))
		parts.append("%s %.1f / %.1f" % [primary_name, get_value(primary), float(requirement.get("minimum", 0.0))])
	var secondary: String = str(requirement.get("secondary_skill", ""))
	if secondary != "":
		var secondary_name: String = str(SKILLS.get(secondary, {}).get("name", secondary.capitalize()))
		parts.append("%s %.1f / %.1f" % [secondary_name, get_value(secondary), float(requirement.get("secondary_minimum", 0.0))])
	var realm_min: int = int(requirement.get("realm_min", 0))
	if realm_min > 0:
		var realm_name: String = str(CULTIVATION_REALMS[clampi(realm_min, 0, CULTIVATION_REALMS.size() - 1)]["name"])
		parts.append("%s realm" % realm_name)
	return "  ·  ".join(parts) if not parts.is_empty() else "No known prerequisite."

func technique_hint(technique_id: String, state: String, sealed: Dictionary = {}) -> String:
	match state:
		"sealed":
			var source: String = str(sealed.get(technique_id, "an ancient record"))
			return "Sealed in %s. Raise the required mastery, then decode it with insight." % source
		"decodable":
			return "Your practical mastery can support the pattern. Spend insight to resolve it."
		"locked":
			return "The shape is visible but your body has not caught up. Keep practising."
	return "Further patterns reveal themselves through combat, teachers and ruins."

func decode_technique(technique_id: String) -> bool:
	if discovered_techniques.has(technique_id) or not TECHNIQUE_REQUIREMENTS.has(technique_id):
		return false
	if technique_state(technique_id) != "decodable":
		EventBus.toast.emit("That pattern is not ready to be decoded.", "warning")
		return false
	var cost: int = technique_insight_cost(technique_id)
	if combat_insight < cost:
		EventBus.toast.emit("Combat insight %d / %d — keep fighting, studying and discovering." % [combat_insight, cost], "warning")
		return false
	combat_insight -= cost
	insight_changed.emit(combat_insight)
	if not discover_technique(technique_id, "decoded from combat insight"):
		combat_insight += cost
		insight_changed.emit(combat_insight)
		return false
	return true

func _discover_from_flow(weapon_class: String, combo_count: int) -> void:
	var entries: Array = FLOW_DISCOVERIES.get(weapon_class, [])
	for entry_variant in entries:
		var entry: Dictionary = entry_variant
		var technique_id: String = str(entry.get("id", ""))
		if technique_id == "" or combo_count < int(entry.get("combo", 99)) or discovered_techniques.has(technique_id):
			continue
		var requirement: Dictionary = TECHNIQUE_REQUIREMENTS.get(technique_id, {})
		if requirement.is_empty() or bool(requirement.get("rare", false)):
			continue
		var skill_id: String = str(requirement.get("skill", ""))
		if get_value(skill_id) < maxf(float(entry.get("minimum", 0.0)), 0.0):
			continue
		if discover_technique(technique_id, "first completed in a %d-hit %s chain" % [combo_count, weapon_class]):
			return

func _actor_age() -> float:
	var actor: Node = get_parent()
	if actor != null and actor.get("current_age") != null:
		return float(actor.get("current_age"))
	return 30.0

## Train a skill by use. Returns the points actually gained.
func train(id: String, amount: float, quiet: bool = false) -> float:
	if amount <= 0.0 or not values.has(id):
		return 0.0
	# Cultivation itself cannot be trained before a legitimate method is acquired.
	# Elemental magic and ordinary RPG skills remain usable by every character.
	if id == "cultivation" or id == "arcane_attunement":
		var discovery: Node = _cultivation_discovery()
		if discovery != null and not bool(discovery.call("is_cultivation_unlocked")):
			return 0.0
	var actor_age: float = _actor_age()
	var age_mult: float = age_training_mult(id, actor_age)
	if age_mult <= 0.0:
		if not _age_blocked.has(id):
			_age_blocked[id] = true
			var skill_label: String = str(SKILLS[id].get("name", id))
			EventBus.toast.emit("%s needs a few more years before it can be learned (age %d)." % [skill_label, min_age_for(id)], "info")
			EventBus.activity.emit("Too young to learn %s" % skill_label, "skill")
		return 0.0
	if not is_skill_discovered(id):
		discover_skill(id, "learned through first practical use at age %d" % int(actor_age))
	var old: float = values[id]
	var gain: float = amount * age_mult / (1.0 + old * 0.012)
	values[id] = old + gain
	if id in ["cultivation", "vitality", "swordsmanship", "herbalism", "swimming", "fire_affinity", "water_affinity", "wind_affinity", "earth_affinity", "lightning_affinity", "ice_affinity", "stealth", "spiritual_sense", "arcane_attunement"]:
		refresh_cultivation_techniques()
	var sealed_value: Variant = cultivation_state.get("sealed_techniques", {})
	if sealed_value is Dictionary and not sealed_value.is_empty():
		refresh_sealed_techniques()
	var old_rank: String = rank_name_for(old)
	var new_rank: String = rank_name_for(values[id])
	skill_changed.emit(id, values[id], gain)
	if not quiet and gain >= 0.02:
		EventBus.activity.emit("%s +%.2f  (%.2f)" % [SKILLS[id]["name"], gain, values[id]], "skill")
	_check_trait_unlocks(id, old, values[id])
	if new_rank != old_rank:
		rank_up.emit(id, new_rank)
		EventBus.player_leveled_skill.emit(id, int(values[id]))
		EventBus.toast.emit("%s is now %s!" % [SKILLS[id]["name"], new_rank], "levelup")
	return gain

func get_value(id: String) -> float:
	return float(values.get(id, 0.0))

func _check_trait_unlocks(skill_id: String, old_value: float, new_value: float) -> void:
	for id in values.keys():
		if float(values[id]) > 0.0:
			known_skills[id] = true
	for trait_id in TRAITS.keys():
		var trait_data: Dictionary = TRAITS[trait_id]
		if str(trait_data.skill) != skill_id or old_value >= float(trait_data.threshold) or new_value < float(trait_data.threshold):
			continue
		if discovered_traits.has(trait_id):
			continue
		discovered_traits[trait_id] = true
		var trait_name: String = str(trait_data.name)
		EventBus.toast.emit("Trait unlocked: %s" % trait_name, "levelup")
		EventBus.activity.emit("Mastery trait learned: %s — %s" % [trait_name, str(trait_data.desc)], "skill")

func has_trait(trait_id: String) -> bool:
	return bool(discovered_traits.get(trait_id, false))

func trait_bonus(bonus_id: String) -> float:
	match bonus_id:
		"sword_damage": return 0.04 if has_trait("blade_veteran") else 0.0
		"axe_damage": return 0.04 if has_trait("sunderer") else 0.0
		"dagger_damage": return 0.04 if has_trait("quickdraw") else 0.0
		"spear_damage": return 0.04 if has_trait("lancer") else 0.0
		"blunt_damage": return 0.04 if has_trait("impact_adept") else 0.0
		"bow_damage": return 0.04 if has_trait("deadeye") else 0.0
		"bow_crit": return 0.03 if has_trait("deadeye") else 0.0
		"magic_damage": return 0.05 if has_trait("arcane_conduit") else 0.0
		"health": return 12.0 if has_trait("iron_body") else 0.0
		"melee_damage": return 0.04 if has_trait("iron_thews") else 0.0
		"guard_stamina": return 15.0 if has_trait("steadfast") else 0.0
		"speed": return 0.025 if has_trait("fleetfoot") else 0.0
		"healing": return 0.12 if has_trait("field_medic") else 0.0
		"gathering": return 0.04 if has_trait("gatherers_instinct") else 0.0
		"loot_luck": return 0.05 if has_trait("deep_delver") else 0.0
	return 0.0

func attribute_summary() -> Dictionary:
	# Five readable RPG attributes are derived from what the character actually practises.
	return {
		"Might": _weighted_attribute(["strength", "swordsmanship", "axe_mastery", "blunt_mastery", "spear_mastery"]),
		"Finesse": _weighted_attribute(["dagger_mastery", "archery", "precision", "agility"]),
		"Endurance": _weighted_attribute(["vitality", "constitution", "shield", "heavy_armor", "swimming"]),
		"Intellect": _weighted_attribute(["elemental_magic", "arcane_attunement", "cultivation", "spiritual_sense", "enchanting", "alchemy", "knowledge", "ancient_lore"]),
		"Wisdom": _weighted_attribute(["wisdom", "observation", "ancient_lore"]),
		"Survival": _weighted_attribute(["exploration", "mining", "woodcutting", "herbalism", "fishing"])
	}

func _weighted_attribute(skill_ids: Array) -> float:
	if skill_ids.is_empty():
		return 0.0
	var total: float = 0.0
	for skill_id in skill_ids:
		total += get_value(str(skill_id))
	return total / float(skill_ids.size())

static func rank_name_for(v: float) -> String:
	var name_out: String = RANKS[0][1]
	for r in RANKS:
		if v >= float(r[0]):
			name_out = r[1]
	return name_out

func get_rank_name(id: String) -> String:
	return rank_name_for(get_value(id))

## 0..1 progress toward the next rank.
func rank_progress(id: String) -> float:
	var v: float = get_value(id)
	for i in range(RANKS.size() - 1):
		var lo: float = RANKS[i][0]
		var hi: float = RANKS[i + 1][0]
		if v >= lo and v < hi:
			return (v - lo) / (hi - lo)
	return 1.0

func profession_value(prof: String) -> float:
	var total: float = 0.0
	var weights: Dictionary = PROFESSIONS[prof]
	for sid in weights.keys():
		total += get_value(sid) * float(weights[sid])
	return total

# --- Earned active combat abilities ----------------------------------------
func available_abilities() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if get_value("swordsmanship") >= 10.0 and has_discovered_technique("cleave"):
		out.append({"id": "cleave", "name": "Cleave", "description": "A wide blade sweep.", "cooldown": 8.0, "weapon_class": "sword"})
	if get_value("swordsmanship") >= 25.0 and has_discovered_technique("heavy_strike"):
		out.append({"id": "heavy_strike", "name": "Heavy Strike", "description": "A powerful focused blade blow.", "cooldown": 12.0, "weapon_class": "sword"})
	if get_value("dagger_mastery") >= 10.0 and has_discovered_technique("shadow_flurry"):
		out.append({"id": "shadow_flurry", "name": "Shadow Flurry", "description": "A rapid sequence of dagger strikes.", "cooldown": 9.0, "weapon_class": "dagger"})
	if get_value("axe_mastery") >= 10.0 and has_discovered_technique("sundering_chop"):
		out.append({"id": "sundering_chop", "name": "Sundering Chop", "description": "A heavy armour-breaking blow.", "cooldown": 11.0, "weapon_class": "axe"})
	if get_value("spear_mastery") >= 10.0 and has_discovered_technique("piercing_thrust"):
		out.append({"id": "piercing_thrust", "name": "Piercing Thrust", "description": "A long-reaching focused thrust.", "cooldown": 8.0, "weapon_class": "spear"})
	if get_value("blunt_mastery") >= 10.0 and has_discovered_technique("groundbreaker"):
		out.append({"id": "groundbreaker", "name": "Groundbreaker", "description": "A crushing impact around the wielder.", "cooldown": 14.0, "weapon_class": "blunt"})
	if get_value("archery") >= 10.0 and has_discovered_technique("piercing_shot"):
		out.append({"id": "piercing_shot", "name": "Piercing Shot", "description": "A focused long-range arrow.", "cooldown": 7.0, "weapon_class": "bow"})
	if (get_value("elemental_magic") >= 10.0 or get_value("arcane_attunement") >= 10.0) and has_discovered_technique("arcane_burst"):
		out.append({"id": "arcane_burst", "name": "Arcane Burst", "description": "A magical shockwave.", "cooldown": 16.0, "weapon_class": "staff"})
	if get_value("swordsmanship") >= 28.0 and has_discovered_technique("eclipse_counter"):
		out.append({"id":"eclipse_counter", "name":"Eclipse Counter", "description":"A decisive counter-cut with a tight follow-through.", "cooldown":19.0, "weapon_class":"sword"})
	if get_value("spear_mastery") >= 24.0 and has_discovered_technique("dragon_piercer"):
		out.append({"id":"dragon_piercer", "name":"Dragon Piercer", "description":"A long, aligned thrust that reaches through a narrow line.", "cooldown":17.0, "weapon_class":"spear"})
	if get_value("elemental_magic") >= 24.0 and has_discovered_technique("starfall_burst"):
		out.append({"id":"starfall_burst", "name":"Starfall Burst", "description":"An astral detonation shaped by elemental mastery.", "cooldown":22.0, "weapon_class":"staff"})
	if get_value("dagger_mastery") >= 20.0 and has_discovered_technique("void_step"):
		out.append({"id":"void_step", "name":"Void Step", "description":"A silent cut from an unexpected angle.", "cooldown":16.0, "weapon_class":"dagger"})
	if get_value("swordsmanship") >= 25.0 and has_discovered_technique("riposte_cut"):
		out.append({"id":"riposte_cut", "name":"Riposte Cut", "description":"A compact answer thrown the instant a blow is turned aside.", "cooldown":10.0, "weapon_class":"sword"})
	if get_value("swordsmanship") >= 35.0 and has_discovered_technique("reprise_guard"):
		out.append({"id":"reprise_guard", "name":"Reprise Guard", "description":"An expert guard that invites the blow and answers before recovery.", "cooldown":20.0, "weapon_class":"sword"})
	if get_value("axe_mastery") >= 12.0 and has_discovered_technique("cleaving_arc"):
		out.append({"id":"cleaving_arc", "name":"Cleaving Arc", "description":"A wide horizontal sweep across the whole reach.", "cooldown":10.0, "weapon_class":"axe"})
	if get_value("axe_mastery") >= 25.0 and has_discovered_technique("breakers_cadence"):
		out.append({"id":"breakers_cadence", "name":"Breaker's Cadence", "description":"Two chops and a shoulder-driven fold.", "cooldown":14.0, "weapon_class":"axe"})
	if get_value("axe_mastery") >= 40.0 and has_discovered_technique("worldsplitter"):
		out.append({"id":"worldsplitter", "name":"Worldsplitter", "description":"A planted drop that splits armour and ground.", "cooldown":22.0, "weapon_class":"axe"})
	if get_value("dagger_mastery") >= 12.0 and has_discovered_technique("hamstring"):
		out.append({"id":"hamstring", "name":"Hamstring", "description":"A low cut that robs a foe of its stride.", "cooldown":9.0, "weapon_class":"dagger"})
	if get_value("spear_mastery") >= 12.0 and has_discovered_technique("measured_guard"):
		out.append({"id":"measured_guard", "name":"Measured Guard", "description":"A braced probing thrust from a retracted guard.", "cooldown":9.0, "weapon_class":"spear"})
	if get_value("spear_mastery") >= 25.0 and has_discovered_technique("skewering_line"):
		out.append({"id":"skewering_line", "name":"Skewering Line", "description":"A two-handed lunge down a single straight line.", "cooldown":14.0, "weapon_class":"spear"})
	if get_value("archery") >= 12.0 and has_discovered_technique("steady_draw"):
		out.append({"id":"steady_draw", "name":"Steady Draw", "description":"A held draw that settles the eye before the loose.", "cooldown":8.0, "weapon_class":"bow"})
	if get_value("archery") >= 25.0 and has_discovered_technique("pinning_volley"):
		out.append({"id":"pinning_volley", "name":"Pinning Volley", "description":"Three arrows nocked and loosed in one rhythm.", "cooldown":12.0, "weapon_class":"bow"})
	if get_value("archery") >= 40.0 and has_discovered_technique("skyfall_arrow"):
		out.append({"id":"skyfall_arrow", "name":"Skyfall Arrow", "description":"A high arcing shot that falls from above the guard.", "cooldown":18.0, "weapon_class":"bow"})
	return out


## Techniques emerge from combat rhythm. No hotkey or menu activation is required.
## A third consecutive hit can trigger a trained technique; deeper mastery
## allows stronger flow techniques later in a chain.
func try_flow_technique(weapon_class: String, combo_count: int) -> String:
	# Techniques are learned by reaching mastery, then physically performed by
	# maintaining a successful combat rhythm. No ability button is involved.
	if combo_count < 3:
		return ""
	var skill_id: String = weapon_skill_id(weapon_class)
	var mastery: float = get_value(skill_id)
	if mastery < 3.0:
		return ""
	var technique_id: String = ""
	match weapon_class:
		"sword":
			if mastery >= 35.0 and combo_count >= 6 and has_discovered_technique("reprise_guard"):
				technique_id = "reprise_guard"
			elif mastery >= 28.0 and combo_count >= 6 and has_discovered_technique("eclipse_counter"):
				technique_id = "eclipse_counter"
			elif mastery >= 25.0 and combo_count >= 5 and has_discovered_technique("riposte_cut"):
				technique_id = "riposte_cut"
			elif mastery >= 12.0 and combo_count >= 5 and has_discovered_technique("heavy_strike"):
				technique_id = "heavy_strike"
			else:
				technique_id = "cleave"
		"dagger":
			if mastery >= 20.0 and combo_count >= 5 and has_discovered_technique("void_step"):
				technique_id = "void_step"
			elif mastery >= 12.0 and combo_count >= 4 and has_discovered_technique("hamstring"):
				technique_id = "hamstring"
			else:
				technique_id = "shadow_flurry"
		"axe":
			if mastery >= 40.0 and combo_count >= 6 and has_discovered_technique("worldsplitter"):
				technique_id = "worldsplitter"
			elif mastery >= 25.0 and combo_count >= 5 and has_discovered_technique("breakers_cadence"):
				technique_id = "breakers_cadence"
			elif mastery >= 12.0 and combo_count >= 4 and has_discovered_technique("cleaving_arc"):
				technique_id = "cleaving_arc"
			else:
				technique_id = "sundering_chop"
		"spear":
			if mastery >= 24.0 and combo_count >= 5 and has_discovered_technique("dragon_piercer"):
				technique_id = "dragon_piercer"
			elif mastery >= 25.0 and combo_count >= 5 and has_discovered_technique("skewering_line"):
				technique_id = "skewering_line"
			elif mastery >= 12.0 and combo_count >= 4 and has_discovered_technique("measured_guard"):
				technique_id = "measured_guard"
			else:
				technique_id = "piercing_thrust"
		"blunt": technique_id = "groundbreaker"
		"bow":
			if mastery >= 40.0 and combo_count >= 6 and has_discovered_technique("skyfall_arrow"):
				technique_id = "skyfall_arrow"
			elif mastery >= 25.0 and combo_count >= 5 and has_discovered_technique("pinning_volley"):
				technique_id = "pinning_volley"
			elif mastery >= 12.0 and combo_count >= 4 and has_discovered_technique("steady_draw"):
				technique_id = "steady_draw"
			else:
				technique_id = "piercing_shot"
		"staff", "wand": technique_id = "starfall_burst" if mastery >= 24.0 and combo_count >= 5 and has_discovered_technique("starfall_burst") else "arcane_burst"
	if technique_id == "" or not has_discovered_technique(technique_id):
		return ""
	var now: float = Time.get_ticks_msec() / 1000.0
	var cooldowns: Dictionary = {"cleave": 8.0, "heavy_strike": 12.0, "shadow_flurry": 9.0, "sundering_chop": 11.0,
		"piercing_thrust": 8.0, "groundbreaker": 14.0, "piercing_shot": 7.0, "arcane_burst": 16.0,
		"eclipse_counter": 19.0, "dragon_piercer": 17.0, "starfall_burst": 22.0, "void_step": 16.0,
		"riposte_cut": 10.0, "reprise_guard": 20.0, "cleaving_arc": 10.0, "breakers_cadence": 14.0,
		"worldsplitter": 22.0, "hamstring": 9.0, "measured_guard": 9.0, "skewering_line": 14.0,
		"steady_draw": 8.0, "pinning_volley": 12.0, "skyfall_arrow": 18.0}
	var cooldown: float = float(cooldowns.get(technique_id, 8.0)) * technique_cooldown_mult(technique_id)
	if now < float(_ability_cooldowns.get(technique_id, 0.0)):
		return ""
	_cooldown_before_use[technique_id] = float(_ability_cooldowns.get(technique_id, 0.0))
	_ability_cooldowns[technique_id] = now + cooldown
	return technique_id

## Called only after a chain actually connects with an enemy. A missed swing
## never teaches a pattern.
func discover_from_flow(weapon_class: String, combo_count: int) -> void:
	_discover_from_flow(weapon_class, combo_count)

## Ancient records can preserve a rare technique before the character has
## enough practical mastery to understand it. The record persists with saves.
func seal_rare_technique(technique_id: String, source: String = "ancient record") -> bool:
	if not TECHNIQUE_REQUIREMENTS.has(technique_id) or discovered_techniques.has(technique_id):
		return false
	var requirement: Dictionary = TECHNIQUE_REQUIREMENTS[technique_id]
	if not bool(requirement.get("rare", false)):
		return false
	var sealed_value: Variant = cultivation_state.get("sealed_techniques", {})
	var sealed: Dictionary = sealed_value.duplicate(true) if sealed_value is Dictionary else {}
	if sealed.has(technique_id):
		return false
	sealed[technique_id] = source
	cultivation_state["sealed_techniques"] = sealed
	var technique_name: String = str(TECHNIQUE_NAMES.get(technique_id, technique_id.replace("_", " ").capitalize()))
	EventBus.activity.emit("Recorded sealed technique: %s (%s)" % [technique_name, source], "exploration")
	EventBus.toast.emit("Ancient technique recorded: %s. Its meaning will emerge through practice." % technique_name, "discovery")
	refresh_sealed_techniques()
	return true

func sealed_technique_count() -> int:
	var sealed_value: Variant = cultivation_state.get("sealed_techniques", {})
	return sealed_value.size() if sealed_value is Dictionary else 0

## Prunes sealed records that are already known or no longer valid. A sealed
## pattern never decodes itself: the character must still pay insight for it.
func refresh_sealed_techniques() -> Array[String]:
	var sealed_value: Variant = cultivation_state.get("sealed_techniques", {})
	if not sealed_value is Dictionary:
		return []
	var sealed: Dictionary = sealed_value.duplicate(true)
	for technique_variant in sealed.keys():
		var technique_id: String = str(technique_variant)
		var requirement: Dictionary = TECHNIQUE_REQUIREMENTS.get(technique_id, {})
		if discovered_techniques.has(technique_id) or requirement.is_empty() or not bool(requirement.get("rare", false)):
			sealed.erase(technique_id)
	cultivation_state["sealed_techniques"] = sealed
	return []

func discover_technique(technique_id: String, source: String = "unknown") -> bool:
	if technique_id == "" or discovered_techniques.has(technique_id):
		return false
	if not TECHNIQUE_REQUIREMENTS.has(technique_id):
		return false
	var req: Dictionary = TECHNIQUE_REQUIREMENTS[technique_id]
	if cultivation_realm_index() < int(req.get("realm_min", 0)):
		EventBus.toast.emit("Your cultivation realm is not yet strong enough to decipher this form.", "warning")
		return false
	var skill_id: String = str(req.get("skill", ""))
	var secondary_skill: String = str(req.get("secondary_skill", ""))
	if get_value(skill_id) < float(req.get("minimum", 0.0)) or (secondary_skill != "" and get_value(secondary_skill) < float(req.get("secondary_minimum", 0.0))):
		EventBus.toast.emit("You lack the practical experience to understand this technique", "warning")
		return false
	discovered_techniques[technique_id] = {"source": source, "learned_at": Time.get_unix_time_from_system(), "rare": bool(req.get("rare", false))}
	technique_practice[technique_id] = 0
	if CULTIVATION_TECHNIQUES.has(technique_id):
		var cultivation_learned: Dictionary = cultivation_state.get("techniques", {}).duplicate(true)
		cultivation_learned[technique_id] = true
		cultivation_state["techniques"] = cultivation_learned
	var technique_name: String = str(TECHNIQUE_NAMES.get(technique_id, technique_id.replace("_", " ").capitalize()))
	technique_discovered.emit(technique_id, technique_name)
	var sealed_value: Variant = cultivation_state.get("sealed_techniques", {})
	if sealed_value is Dictionary and sealed_value.has(technique_id):
		var remaining_sealed: Dictionary = sealed_value.duplicate(true)
		remaining_sealed.erase(technique_id)
		cultivation_state["sealed_techniques"] = remaining_sealed
	EventBus.activity.emit("Technique knowledge acquired: %s (%s)" % [technique_name, source], "skill")
	EventBus.toast.emit("Technique discovered: %s — practise to master it" % technique_name, "levelup")
	return true

func record_technique_practice(technique_id: String, successful: bool) -> void:
	if not has_discovered_technique(technique_id) or not successful:
		return
	var previous_grade: int = technique_grade_index(technique_id)
	var count: int = technique_practice_count(technique_id) + 1
	technique_practice[technique_id] = count
	if count == 1 or count == 5 or count == 15 or count == 30:
		var stage: String = "First execution" if count == 1 else ("Developing control" if count == 5 else ("Reliable execution" if count == 15 else "Technique refined"))
		EventBus.activity.emit("%s: %s (%d successful uses)" % [stage, TECHNIQUE_NAMES.get(technique_id, technique_id), count], "skill")
	var grade_index: int = technique_grade_index(technique_id)
	if grade_index > previous_grade:
		var grade_name: String = str(TECHNIQUE_GRADES[grade_index]["name"])
		var technique_name: String = str(TECHNIQUE_NAMES.get(technique_id, technique_id.replace("_", " ").capitalize()))
		technique_mastered.emit(technique_id, grade_name)
		EventBus.toast.emit("%s is now %s — power and recovery improved." % [technique_name, grade_name], "levelup")
		EventBus.activity.emit("%s reached %s after %d successful executions" % [technique_name, grade_name, count], "skill")

func technique_practice_count(technique_id: String) -> int:
	var raw: Variant = technique_practice.get(technique_id, 0)
	if raw is int or raw is float:
		return maxi(0, int(raw))
	return 0

func has_discovered_technique(technique_id: String) -> bool:
	return discovered_techniques.has(technique_id)

func refund_flow_technique(technique_id: String) -> void:
	if technique_id == "":
		return
	# A technique that never landed keeps whatever recovery it had before the
	# attempt, so a whiff cannot be used to bypass the cooldown.
	if _cooldown_before_use.has(technique_id):
		_ability_cooldowns[technique_id] = float(_cooldown_before_use[technique_id])
		_cooldown_before_use.erase(technique_id)
	else:
		_ability_cooldowns.erase(technique_id)

## Legacy compatibility only. Gameplay does not call this; techniques flow from actions.
func use_best_ability() -> String:
	var abilities: Array[Dictionary] = available_abilities()
	if abilities.is_empty():
		return ""
	var equipped: Dictionary = PlayerData.equipment.get("weapon", {})
	var weapon_id: String = str(equipped.get("id", ""))
	var weapon_class: String = str(ItemDB.def(weapon_id).get("weapon_class", "sword"))
	for i in range(abilities.size() - 1, -1, -1):
		var ability: Dictionary = abilities[i]
		var ability_class: String = str(ability.get("weapon_class", ""))
		if ability_class != weapon_class and not (ability_class == "staff" and weapon_class == "wand"):
			continue
		var id: String = str(ability.id)
		if float(_ability_cooldowns.get(id, 0.0)) > Time.get_ticks_msec() / 1000.0:
			return ""
		_ability_cooldowns[id] = Time.get_ticks_msec() / 1000.0 + float(ability.cooldown)
		return id
	return ""

func weapon_skill_id(weapon_class: String) -> String:
	var mapping: Dictionary = {"sword": "swordsmanship", "dagger": "dagger_mastery", "axe": "axe_mastery", "spear": "spear_mastery", "blunt": "blunt_mastery", "bow": "archery", "staff": "elemental_magic", "wand": "elemental_magic", "unarmed": "unarmed"}
	return str(mapping.get(weapon_class, "swordsmanship"))

func weapon_damage_mult(skill_id: String) -> float:
	var mastery: float = get_value(skill_id)
	if skill_id == "dagger_mastery":
		mastery += get_value("dual_wield") * 0.5
	var trait_bonus_value: float = 0.0
	match skill_id:
		"swordsmanship": trait_bonus_value += trait_bonus("sword_damage")
		"axe_mastery": trait_bonus_value += trait_bonus("axe_damage")
		"dagger_mastery": trait_bonus_value += trait_bonus("dagger_damage")
		"spear_mastery": trait_bonus_value += trait_bonus("spear_damage")
		"blunt_mastery": trait_bonus_value += trait_bonus("blunt_damage")
		"archery": trait_bonus_value += trait_bonus("bow_damage")
		"elemental_magic": trait_bonus_value += trait_bonus("magic_damage")
	return (1.0 + 0.012 * mastery + trait_bonus_value) * (1.0 + PlayerData.title_bonus("dmg")) * PlayerData.level_damage_mult()

# --- Derived stats (skills + title bonuses) --------------------------------
func damage_mult() -> float:
	var equipped: Dictionary = PlayerData.equipment.get("weapon", {})
	var weapon_id: String = str(equipped.get("id", ""))
	var weapon_class: String = str(ItemDB.def(weapon_id).get("weapon_class", "sword"))
	return weapon_damage_mult(weapon_skill_id(weapon_class))

func crit_chance() -> float:
	return clampf(0.04 + get_value("precision") * 0.004 + PlayerData.title_bonus("crit"), 0.0, 0.6)

func ranged_crit_bonus() -> float:
	return trait_bonus("bow_crit")

func dodge_chance() -> float:
	return clampf(get_value("evasion") * 0.004, 0.0, 0.35)

func max_health() -> float:
	return 100.0 + get_value("vitality") * 3.0 + get_value("constitution") * 1.5 + PlayerData.title_bonus("hp") + trait_bonus("health") + PlayerData.level_health_bonus()

func guard_stamina_max() -> float:
	return 100.0 + minf(get_value("constitution") * 0.6, 60.0) + trait_bonus("guard_stamina")

func guard_recovery_mult() -> float:
	return 1.0 + minf(get_value("constitution") * 0.002, 0.35) + (0.12 if has_trait("steadfast") else 0.0)

func melee_power_mult() -> float:
	return 1.0 + minf(get_value("strength") * 0.004, 0.6) + trait_bonus("melee_damage")

func speed_mult() -> float:
	return 1.0 + minf(get_value("agility") * 0.003, 0.25) + PlayerData.title_bonus("speed") + trait_bonus("speed")

func barter_rate() -> float:
	return clampf(get_value("bartering") * 0.004, 0.0, 0.30)

func gather_bonus(skill_id: String) -> float:
	return minf(get_value(skill_id) * 0.012, 0.45) + PlayerData.title_bonus("gather") + trait_bonus("gathering")

# --- Persistence ------------------------------------------------------------
func to_dict() -> Dictionary:
	var result: Dictionary = values.duplicate(true)
	result["__discovered_techniques"] = discovered_techniques.duplicate(true)
	result["__discovered_traits"] = discovered_traits.duplicate(true)
	result["__technique_practice"] = technique_practice.duplicate(true)
	result["__known_skills"] = known_skills.duplicate(true)
	result["__cultivation_state"] = cultivation_state.duplicate(true)
	result["__combat_insight"] = combat_insight
	return result

func from_dict(d: Dictionary) -> void:
	var preserved_cooldowns: Dictionary = _ability_cooldowns.duplicate(true)
	reset()
	var saved_cultivation: Variant = d.get("__cultivation_state", {})
	if saved_cultivation is Dictionary:
		var merged_cultivation: Dictionary = cultivation_state.duplicate(true)
		for state_key in saved_cultivation.keys():
			merged_cultivation[state_key] = saved_cultivation[state_key]
		cultivation_state = merged_cultivation
	var saved_techniques: Variant = d.get("__discovered_techniques", {})
	if saved_techniques is Dictionary:
		discovered_techniques = saved_techniques.duplicate()
	var saved_known: Variant = d.get("__known_skills", {})
	if saved_known is Dictionary:
		known_skills = saved_known.duplicate()
	var saved_practice: Variant = d.get("__technique_practice", {})
	if saved_practice is Dictionary:
		for practice_key in saved_practice.keys():
			var saved_count: Variant = saved_practice[practice_key]
			if saved_count is int or saved_count is float:
				technique_practice[practice_key] = maxi(0, int(saved_count))
	var saved_traits: Variant = d.get("__discovered_traits", {})
	if saved_traits is Dictionary:
		discovered_traits = saved_traits.duplicate()
	if d.has("__combat_insight"):
		combat_insight = maxi(0, int(d.get("__combat_insight", 0)))
	else:
		# Older saves predate insight. Give those characters a small starting
		# reserve so their already-earned disciplines can still be decoded.
		var legacy_disciplines: int = 0
		for id in known_skills.keys():
			if str(id) != "unarmed":
				legacy_disciplines += 1
		combat_insight = clampi(legacy_disciplines, 0, 5)
	insight_changed.emit(combat_insight)
	for id in d.keys():
		if values.has(id):
			values[id] = float(d[id])
	for id in values.keys():
		if float(values[id]) > 0.0:
			known_skills[id] = true
	known_skills["unarmed"] = true
	values["unarmed"] = maxf(float(values.get("unarmed", 0.0)), 1.0)
	for trait_id in TRAITS.keys():
		var trait_data: Dictionary = TRAITS[trait_id]
		if get_value(str(trait_data.skill)) >= float(trait_data.threshold):
			discovered_traits[trait_id] = true
	for id in values.keys():
		skill_changed.emit(id, values[id], 0.0)
	refresh_meridian_unlocks()
	refresh_cultivation_techniques()
	refresh_sealed_techniques()
	# Snapshot reloads must not hand the player a free technique reset.
	var now: float = Time.get_ticks_msec() / 1000.0
	for cooldown_key in preserved_cooldowns.keys():
		if float(preserved_cooldowns[cooldown_key]) > now:
			_ability_cooldowns[cooldown_key] = float(preserved_cooldowns[cooldown_key])
