# RankedDungeon - the System's normal dungeons.
#
# Every normal dungeon is a ranked, self-contained delve: a threshold hall, two
# combat chambers, a reliquary and a warden's arena. The System states a clear
# condition, the rank scales the inhabitants, and the first clear leaves a
# permanent record plus progression the character can actually use (insight,
# trained disciplines and, at higher ranks, a sealed rare pattern).
#
# Saves live in PlayerData.stats["dungeon_clears"] so this works offline and in
# the sandboxed validation scene. The 100-floor Depths (DungeonSystem) are a
# separate structure and are not touched here.
class_name RankedDungeon
extends RefCounted

const RANKS: Array[Dictionary] = [
	{"name": "F", "color": Color(0.70, 0.74, 0.80), "insight": 1, "gold": 14,
		"items": {"iron_ore": 3, "glowcap": 2}, "rare": ""},
	{"name": "E", "color": Color(0.52, 0.86, 0.60), "insight": 1, "gold": 24,
		"items": {"glowcap": 3, "mana_crystal": 1}, "rare": ""},
	{"name": "D", "color": Color(0.38, 0.66, 0.96), "insight": 2, "gold": 38,
		"items": {"mana_crystal": 2, "amber_resin": 2}, "rare": ""},
	{"name": "C", "color": Color(0.66, 0.50, 0.95), "insight": 2, "gold": 56,
		"items": {"rune_fragment": 2, "prism_shard": 2}, "rare": "void_step"},
	{"name": "B", "color": Color(0.98, 0.62, 0.26), "insight": 3, "gold": 84,
		"items": {"rune_fragment": 3, "moonstone_ore": 1}, "rare": "dragon_piercer", "rare_alt": "worldsplitter"},
	{"name": "A", "color": Color(0.94, 0.30, 0.28), "insight": 4, "gold": 120,
		"items": {"runebound_core": 1, "forgotten_essence": 1}, "rare": "eclipse_counter", "rare_alt": "skyfall_arrow"},
]

## Authored dungeon sites. Rank is assigned by distance from the village so the
## heartland teaches the System's rules before the far dungeons demand them.
const SITES: Array[Dictionary] = [
	{"id": "ashen_hollow", "name": "Ashen Hollow", "pos": Vector2(36, -108), "yaw": 0.0,
		"tint": Color(0.86, 0.40, 0.18), "cache": "obsidian_shard",
		"chambers": ["SCORCHED THRESHOLD", "EMBER GALLERY", "CINDER HALL", "FORGE RELIQUARY", "THE ASH DUKE'S RING"],
		"monsters": ["cinder_hound", "cinder_hound", "ember_wyrm"],
		"boss": {"id": "boss_ash_duke", "name": "Ash Duke Vharn"},
		"resources": [
			{"name": "Sulfur Vein", "drop": "sulfur", "qty": 3, "color": Color(0.92, 0.84, 0.30), "hp": 3},
			{"name": "Obsidian Seam", "drop": "obsidian_shard", "qty": 1, "color": Color(0.20, 0.19, 0.24), "hp": 5},
		]},
	{"id": "mosslight_grotto", "name": "Mosslight Grotto", "pos": Vector2(-104, -78), "yaw": 0.0,
		"tint": Color(0.20, 0.66, 0.48), "cache": "moonpetal",
		"chambers": ["SPORE THRESHOLD", "FUNGAL GALLERY", "DROWNED HALL", "SEALED FUNGARIUM", "THE GROTTO MOTHER'S COURT"],
		"monsters": ["cave_slime", "cave_slime", "spore_moth"],
		"boss": {"id": "boss_gel_guardian", "name": "The Grotto Mother"},
		"resources": [
			{"name": "Glowcap Cluster", "drop": "glowcap", "qty": 3, "color": Color(0.36, 0.86, 0.46), "hp": 3},
			{"name": "Peat Seep", "drop": "peat", "qty": 2, "color": Color(0.34, 0.27, 0.18), "hp": 3},
		]},
	{"id": "singing_cavern", "name": "Singing Crystal Cavern", "pos": Vector2(-58, -142), "yaw": PI * 0.5,
		"tint": Color(0.30, 0.60, 0.96), "cache": "forgotten_essence",
		"chambers": ["RESONANT THRESHOLD", "CHORUS GALLERY", "PRISM HALL", "ATTUNED RELIQUARY", "THE CHOIR'S CORE"],
		"monsters": ["prism_stalker", "night_wisp", "crystal_mimic"],
		"boss": {"id": "boss_void_wisp", "name": "The Resonant Choir"},
		"resources": [
			{"name": "Mana Crystal Cluster", "drop": "mana_crystal", "qty": 2, "color": Color(0.34, 0.66, 1.0), "hp": 4},
			{"name": "Resin Seep", "drop": "amber_resin", "qty": 2, "color": Color(0.85, 0.62, 0.26), "hp": 3},
		]},
	{"id": "sunscorch_cistern", "name": "Sunscorch Cistern", "pos": Vector2(126, 90), "yaw": 0.0,
		"tint": Color(0.92, 0.72, 0.30), "cache": "amber_resin",
		"chambers": ["DUST THRESHOLD", "DRY GALLERY", "SALT HALL", "SUNKEN RELIQUARY", "THE CISTERN WARDEN'S POOL"],
		"monsters": ["crystal_mimic", "spore_moth", "bone_skitter"],
		"boss": {"id": "boss_depth_captain", "name": "The Cistern Warden"},
		"resources": [
			{"name": "Amber Seep", "drop": "amber_resin", "qty": 2, "color": Color(0.88, 0.60, 0.22), "hp": 4},
			{"name": "Salt Crust", "drop": "sulfur", "qty": 3, "color": Color(0.88, 0.86, 0.72), "hp": 3},
		]},
	{"id": "mirefen_vault", "name": "Mirefen Sunken Vault", "pos": Vector2(-136, 144), "yaw": -PI * 0.5,
		"tint": Color(0.44, 0.72, 0.60), "cache": "ectoplasm",
		"chambers": ["MARSH THRESHOLD", "SUNKEN GALLERY", "TIDE HALL", "DROWNED RELIQUARY", "THE TIDELOST THRONE"],
		"monsters": ["void_jelly", "tide_serpent", "shadow_bat"],
		"boss": {"id": "boss_depth_serpent", "name": "The Tidelost"},
		"resources": [
			{"name": "Pearl Cluster", "drop": "pearl", "qty": 2, "color": Color(0.92, 0.92, 0.96), "hp": 4},
			{"name": "Marsh Orchid", "drop": "rare_orchid", "qty": 1, "color": Color(0.78, 0.44, 0.86), "hp": 3},
		]},
	{"id": "frostveil_hoard", "name": "Frostveil Hoard", "pos": Vector2(-182, -130), "yaw": 0.0,
		"tint": Color(0.66, 0.82, 1.0), "cache": "rune_fragment",
		"chambers": ["RIME THRESHOLD", "FROST GALLERY", "GLASS HALL", "GLACIER RELIQUARY", "THE HERALD'S FROZEN COURT"],
		"monsters": ["frost_lynx", "shadow_bat", "void_jelly"],
		"boss": {"id": "boss_void_herald", "name": "Rime Herald"},
		"resources": [
			{"name": "Rime Crystal", "drop": "mana_crystal", "qty": 2, "color": Color(0.62, 0.86, 1.0), "hp": 5},
			{"name": "Silver Seam", "drop": "silver_ore", "qty": 2, "color": Color(0.84, 0.86, 0.90), "hp": 4},
		]},
	{"id": "dreadmaw_sanctum", "name": "Dreadmaw Sanctum", "pos": Vector2(-280, 60), "yaw": 0.0,
		"tint": Color(0.62, 0.36, 0.86), "cache": "runebound_core",
		"chambers": ["BLACK THRESHOLD", "BONE GALLERY", "WHISPER HALL", "SANCTUM RELIQUARY", "THE DREADMAW'S PIT"],
		"monsters": ["bone_skitter", "shadow_bat", "grave_hound", "void_jelly"],
		"boss": {"id": "boss_bone_tyrant", "name": "The Dreadmaw Tyrant"},
		"resources": [
			{"name": "Rune Seam", "drop": "rune_fragment", "qty": 2, "color": Color(0.62, 0.48, 0.92), "hp": 5},
			{"name": "Bone Cache", "drop": "bone", "qty": 4, "color": Color(0.86, 0.84, 0.76), "hp": 3},
		]},
	{"id": "verdant_reliquary", "name": "Verdant Reliquary", "pos": Vector2(250, 170), "yaw": 0.0,
		"tint": Color(0.40, 0.86, 0.44), "cache": "moonstone_ore",
		"chambers": ["ROOT THRESHOLD", "OVERGROWN GALLERY", "BLOOM HALL", "GREEN RELIQUARY", "THE VERDANT BEAST'S GROVE"],
		"monsters": ["prism_stalker", "spore_moth", "grave_hound", "frost_lynx"],
		"boss": {"id": "boss_packlord", "name": "The Verdant Beast"},
		"resources": [
			{"name": "Moonstone Bloom", "drop": "moonstone_ore", "qty": 1, "color": Color(0.82, 0.90, 0.98), "hp": 6},
			{"name": "Ancient Bark", "drop": "amber_resin", "qty": 3, "color": Color(0.66, 0.48, 0.26), "hp": 4},
		]},
	{"id": "ironback_delve", "name": "Ironback Delve", "pos": Vector2(320, -228), "yaw": 0.0,
		"tint": Color(0.74, 0.76, 0.82), "cache": "gold_ore",
		"chambers": ["QUARRY THRESHOLD", "ORE GALLERY", "DEEP HALL", "MASTER RELIQUARY", "THE IRONBACK COLOSSUS'S HALL"],
		"monsters": ["grave_hound", "bone_skitter", "crystal_mimic", "ember_wyrm"],
		"boss": {"id": "boss_iron_warden", "name": "Ironback Colossus"},
		"resources": [
			{"name": "Iron Seam", "drop": "iron_ore", "qty": 3, "color": Color(0.50, 0.52, 0.56), "hp": 4},
			{"name": "Gold Seam", "drop": "gold_ore", "qty": 1, "color": Color(0.94, 0.76, 0.30), "hp": 6},
		]},
]

## The catalogue ordered by distance, with rank and System text resolved.
static func catalogue(world_seed: int) -> Array[Dictionary]:
	var specs: Array[Dictionary] = []
	for site in SITES:
		specs.append(site.duplicate(true))
	specs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return (a["pos"] as Vector2).distance_to(TerrainNoise.VILLAGE_CENTER) < (b["pos"] as Vector2).distance_to(TerrainNoise.VILLAGE_CENTER))
	# Nine sites across six ranks: two F, two E, two D, then C, B, A.
	var rank_for_index: Array[int] = [0, 0, 1, 1, 2, 2, 3, 4, 5]
	for i in range(specs.size()):
		var rank_index: int = rank_for_index[mini(i, rank_for_index.size() - 1)]
		var rank: Dictionary = RANKS[rank_index]
		specs[i]["rank_index"] = rank_index
		specs[i]["rank"] = str(rank["name"])
		specs[i]["rank_color"] = rank["color"]
		specs[i]["insight"] = int(rank["insight"])
		specs[i]["reward_items"] = (rank["items"] as Dictionary).duplicate(true)
		specs[i]["reward_gold"] = int(rank["gold"])
		specs[i]["rare_technique"] = str(rank["rare"])
		specs[i]["rare_alt"] = str(rank.get("rare_alt", ""))
		var boss: Dictionary = specs[i]["boss"]
		specs[i]["objective"] = "Defeat %s and break the core seal." % str(boss.get("name", "the warden"))
		specs[i]["system_text"] = _system_text(specs[i])
		# A world seed may rotate approach and vary the boss's title, so two worlds
		# do not read as the same lockstep arrangement.
		var rng := RandomNumberGenerator.new()
		rng.seed = world_seed + int(hash(str(specs[i]["id"])) & 0x7fffffff)
		specs[i]["yaw"] = float(specs[i]["yaw"]) + rng.randf_range(-0.06, 0.06)
	return specs

static func _system_text(spec: Dictionary) -> String:
	var rare: String = str(spec.get("rare_technique", ""))
	var bonus: String = "\nSEALED PATTERN: %s" % rare.replace("_", " ").capitalize() if rare != "" else ""
	return "⟨ THE SYSTEM ⟩\nRANK %s · %s\n\nCLEAR CONDITION\n%s\n\nFIRST CLEAR\nCombat insight +%d · Dungeon Delving%s" % [
		str(spec.get("rank", "F")), str(spec.get("name", "Dungeon")),
		str(spec.get("objective", "Defeat the warden.")),
		int(spec.get("insight", 1)), bonus]

static func rank_color(rank_index: int) -> Color:
	return RANKS[clampi(rank_index, 0, RANKS.size() - 1)]["color"]

static func rank_name(rank_index: int) -> String:
	return str(RANKS[clampi(rank_index, 0, RANKS.size() - 1)]["name"])

static func clears() -> Dictionary:
	# A missing key must be created inside stats itself; .get(key, {}) would
	# hand back a throwaway literal and every write would vanish with it.
	if not PlayerData.stats.has("dungeon_clears") or not (PlayerData.stats["dungeon_clears"] is Dictionary):
		PlayerData.stats["dungeon_clears"] = {}
	return PlayerData.stats["dungeon_clears"]

static func clear_count(dungeon_id: String) -> int:
	var record: Variant = clears().get(dungeon_id, {})
	if record is Dictionary:
		return int(record.get("count", 0))
	return 0

static func is_cleared(dungeon_id: String) -> bool:
	return clear_count(dungeon_id) > 0

static func mark_cleared(dungeon_id: String, rank_index: int) -> void:
	var store: Dictionary = clears()
	var record: Variant = store.get(dungeon_id, {})
	var entry: Dictionary = record.duplicate(true) if record is Dictionary else {}
	entry["count"] = int(entry.get("count", 0)) + 1
	entry["rank"] = rank_name(rank_index)
	entry["last_at"] = int(Time.get_unix_time_from_system())
	store[dungeon_id] = entry
	PlayerData.stats["dungeon_clears"] = store

## Grants the System's first-clear rewards once. Returns a report the world can
## turn into a System-style announcement. Further calls never double-pay.
static func grant_clear(spec: Dictionary, skills: Node) -> Dictionary:
	var dungeon_id: String = str(spec.get("id", ""))
	if dungeon_id == "":
		return {"first": false}
	var rank_index: int = int(spec.get("rank_index", 0))
	var rank_name_value: String = rank_name(rank_index)
	var first: bool = clear_count(dungeon_id) == 0
	if not first:
		return {"first": false, "rank": rank_name_value}
	mark_cleared(dungeon_id, rank_index)
	var insight: int = int(spec.get("insight", 1))
	var items: Dictionary = spec.get("reward_items", {})
	for item_id in items.keys():
		PlayerData.add_item(str(item_id), int(items[item_id]))
	PlayerData.add_gold(maxi(1, int(spec.get("reward_gold", 10))))
	var reported := {"first": true, "rank": rank_name_value, "insight": insight,
		"items": items, "gold": int(spec.get("reward_gold", 10)), "rare": "", "disciplines": {}}
	if skills != null and is_instance_valid(skills):
		if skills.has_method("grant_combat_insight"):
			skills.call("grant_combat_insight", insight, "Rank %s dungeon cleared: %s" % [rank_name_value, str(spec.get("name", dungeon_id))])
		if skills.has_method("train"):
			var delving_gain: float = skills.call("train", "dungeon_delving", 1.2 + float(rank_index) * 0.6, true)
			var lore_gain: float = skills.call("train", "monster_lore", 0.8 + float(rank_index) * 0.4, true)
			reported["disciplines"] = {"dungeon_delving": delving_gain, "monster_lore": lore_gain}
		var rare_id: String = str(spec.get("rare_technique", ""))
		if rare_id != "" and skills.has_method("seal_rare_technique"):
			if bool(skills.call("seal_rare_technique", rare_id, "the Rank %s core of %s" % [rank_name_value, str(spec.get("name", dungeon_id))])):
				reported["rare"] = rare_id
			else:
				# A player who already holds the core pattern can still draw a
				# second sealed form from the same rank, so clears stay meaningful.
				var alt_id: String = str(spec.get("rare_alt", ""))
				if alt_id != "" and bool(skills.call("seal_rare_technique", alt_id, "the Rank %s core of %s" % [rank_name_value, str(spec.get("name", dungeon_id))])):
					reported["rare"] = alt_id
					reported["rare_alt"] = alt_id
	return reported