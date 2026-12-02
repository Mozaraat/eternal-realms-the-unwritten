# Depths of Elyndor — multi-floor dungeon. Boss gate each floor. Spawns INSIDE rooms only.
extends Node3D
class_name DungeonSystem

const FLOORS: int = 100
const ROOM_SIZE: float = 20.0
# Each floor is a city-scale underground district, not a compact 9x9 maze.
const MAZE_GRID: int = 13
const MAZE_CELL: float = 16.0
const MAZE_CENTER: int = 6
const MAZE_HALF: float = float(MAZE_GRID) * MAZE_CELL * 0.5
const FLOOR_VERTICAL_SPACING: float = 36.0
const MAZE_START: Vector2i = Vector2i(MAZE_CENTER, 0)
const MAZE_GOAL: Vector2i = Vector2i(MAZE_CENTER, MAZE_GRID - 1)
const SUNKEN_VESTIBULE_FLOORS: int = 10
const SUNKEN_CAUSEWAY_CELL: Vector2i = Vector2i(MAZE_CENTER, 3)
## Every floor lands in a warded sanctuary: no damage lands inside and wounds mend.
const SAFE_ZONE_RADIUS: float = 7.0
var _maze_links: Dictionary = {}
var _maze_cells: Array[Vector2i] = []
const MONSTER_SCENE = preload("res://scenes/monster.tscn")
## Isolated pocket so overworld terrain/spawns never interfere
const DUNGEON_ORIGIN: Vector3 = Vector3(800.0, -500.0, 800.0)

# Chamber plan of every floor, in maze-cell coordinates. These blocks match the
# open plazas carved in the maze, so the city quarters, the forum and the raid
# sanctum each become a walled room with doors instead of open cave.
const CHAMBER_RECTS: Array = [
	Rect2i(1, 3, 2, 2),
	Rect2i(10, 3, 2, 2),
	Rect2i(1, 7, 2, 2),
	Rect2i(10, 7, 2, 2),
	Rect2i(5, 5, 3, 3),
	Rect2i(5, 10, 3, 3),
]
const CHAMBER_LABELS: Array = ["EXCHANGE", "RESIDENTIAL", "ARCHIVE", "TEMPLE", "FORUM", "SANCTUM"]

# Eight environmental story clues for the drowned first city. Each vestibule floor
# surfaces one clue (plus its own record) so floors one through ten together tell
# the whole collapse without adding save state or interactables.
const VESTIBULE_STORY_CLUES: Array[String] = [
	"FLOOD STRATA: four silt bands mark the old quay line.",
	"SURVEY CHAIN: lead-set links run out from the drowned gate.",
	"FOUNDER TABLET: the cracked oath-stone still holds a name.",
	"SURVEYOR LANTERN: a drowned lamp burns without fuel.",
	"BRONZE TIDE DIAL: the needle points below the waterline.",
	"CAMP MEMORIAL: a torn cloth lists the first survey dead.",
	"SEALED ARCHIVE: tool marks score the bronze lock from inside.",
	"TRIAL TALLY: notches count vows kept and vows broken.",
]

# Every ten-floor band adopts the open world's authored-place grammar: each
# civilization names its own trial ring, reliquary, vault, wayfont, memory and
# archive, so a floor can be read and remembered before it is explored.
const FLOOR_CHARTERS: Array[Dictionary] = [
	{"district": "The Concord Enclave", "camp": "Wayfarer's Rest", "trial": "The Seven-Vow Ring", "reliquary": "Charter Vault", "vault": "The Oathless Safe", "font": "The Bronze Ember Font", "vein": "The Concord's Last Ember", "stele": "Ledger of the Last Tax", "archive": "The First Charter"},
	{"district": "The Root Chorus", "camp": "Wayfarer's Rest", "trial": "The Root Chorus Ring", "reliquary": "Seed-Crypt", "vault": "The Overgrown Safe", "font": "Mycelial Wellspring", "vein": "The First Song", "stele": "The Gardener's Ledger", "archive": "The Growth Codex"},
	{"district": "The Facet Quarter", "camp": "Wayfarer's Rest", "trial": "The Facet Ring", "reliquary": "Refraction Vault", "vault": "The Hidden Spectrum", "font": "Lightwell of Nine Colours", "vein": "The Unbroken Beam", "stele": "The Unfinished Equation", "archive": "The Prism Index"},
	{"district": "The Bell Ward", "camp": "Wayfarer's Rest", "trial": "The Bell Procession Ring", "reliquary": "Ossuary Vault", "vault": "The Unmarked Crypt", "font": "Grave-Tide Font", "vein": "The Thirteenth Toll", "stele": "The Procession Roll", "archive": "The Court Chronicle"},
	{"district": "The Slag Quarter", "camp": "Wayfarer's Rest", "trial": "The Forge Ring", "reliquary": "Slagheart Vault", "vault": "The Quenched Safe", "font": "Ember Crucible", "vein": "The Last Quench", "stele": "The Smith-Priests' Ledger", "archive": "The Forge Ledger"},
	{"district": "The Mirror Cloister", "camp": "Wayfarer's Rest", "trial": "The Mirror Rite Ring", "reliquary": "Rime Vault", "vault": "The Unread Ice", "font": "Stillness Spring", "vein": "The Winter Psalm", "stele": "The Frozen Psalm", "archive": "The Icebound Scripture"},
	{"district": "The Sunken Ward", "camp": "Wayfarer's Rest", "trial": "The Tide Ring", "reliquary": "Saltbone Vault", "vault": "The Pressured Lock", "font": "Undertow Well", "vein": "The Spring Tide", "stele": "The Tidewarden's Log", "archive": "The Harbour Rolls"},
	{"district": "The Rootway", "camp": "Wayfarer's Rest", "trial": "The Rootmaze Ring", "reliquary": "Sapheart Vault", "vault": "The Hollow Safe", "font": "Heartwood Spring", "vein": "The Elder Sap", "stele": "The Gardener's Last Note", "archive": "The Ring-Wood Codex"},
	{"district": "The Unlit Ward", "camp": "Wayfarer's Rest", "trial": "The Eclipse Ring", "reliquary": "Unlit Vault", "vault": "The Nameless Safe", "font": "Well of No Stars", "vein": "The Dark Between", "stele": "The Erased Census", "archive": "The Index of Absences"},
	{"district": "The Orrery Court", "camp": "Wayfarer's Rest", "trial": "The Orrery Ring", "reliquary": "Codex Vault", "vault": "The Missing Shelf", "font": "Astral Well", "vein": "The Wander Star", "stele": "The Missing Index", "archive": "The Star Cartography"},
]
const LANDMARK_TAGS: Dictionary = {
	"camp": "CAMP", "trial": "TRIAL", "reliquary": "RELIQUARY", "vault": "VAULT",
	"font": "WAYFONT", "vein": "SPIRIT WELL", "stele": "MEMORY", "archive": "ARCHIVE",
}

# Each lost civilization changes how its defenders fight, not just how its halls look.
const CIVILIZATION_COMBAT: Array[Dictionary] = [
	{"faction":"Concord Remnant","resist":{"earth":0.18,"lightning":-0.22},"pattern":"bronze_lance","tactic":"shield_line"},
	{"faction":"Mycelium Choir","resist":{"water":0.16,"fire":-0.28},"pattern":"spore_cloud","tactic":"ambush_flank"},
	{"faction":"Prism Enclave","resist":{"lightning":0.24,"wind":-0.18},"pattern":"prism_split","tactic":"focus_fire"},
	{"faction":"Sepulchral Court","resist":{"dark":0.22,"fire":-0.18},"pattern":"grave_pulse","tactic":"guarded_advance"},
	{"faction":"Cinder Dominion","resist":{"fire":0.28,"water":-0.30},"pattern":"ash_cone","tactic":"aggressive_push"},
	{"faction":"Winter Monastery","resist":{"ice":0.30,"fire":-0.30},"pattern":"frost_ring","tactic":"kite_and_trap"},
	{"faction":"Thalassian Court","resist":{"water":0.28,"lightning":-0.25},"pattern":"tide_surge","tactic":"encircle"},
	{"faction":"Root Communion","resist":{"earth":0.25,"fire":-0.30},"pattern":"root_snare","tactic":"protect_leader"},
	{"faction":"Starless Court","resist":{"dark":0.32,"lightning":-0.24},"pattern":"void_fold","tactic":"shadow_flank"},
	{"faction":"Eternal Archive","resist":{"lightning":0.22,"wind":0.18},"pattern":"astral_orbit","tactic":"rotating_guard"}
]

var current_floor: int = 0
var deepest_cleared: int = 0
var inside: bool = false
var _rooms: Dictionary = {}
var _entrance: Area3D
var _noise: TerrainNoise
var _boss_alive: bool = false
var _floor_boss: Node = null
var _return_pos: Vector3 = Vector3.ZERO
var _discovered_floors: Array[int] = []
var _discovery_flags: Dictionary = {}
var _explored_cells: Dictionary = {}
var _exploration_timer := 0.0
var _farming_slots: Dictionary = {}
var _farming_timer := 0.0
var _cleared_floors: Dictionary = {}
var _floor_clear_revisions: Dictionary = {}
var _discovery_backend_revision: int = 0
var _discovery_save_busy: bool = false
var _discovery_save_queued: bool = false
var _discovery_retry_timer: float = 0.0
var _peer_floors: Dictionary = {}
var _travel_times: Dictionary = {}
var _progress_ready := false
## Launch flag `--dungeon`: skip the expedition-kit contract so floors can be tested directly.
var _test_access := false
var _world_event_timer: float = 65.0
var _active_world_event: String = ""
var _cave_materials: Dictionary = {}
var _event_count: int = 0
var _checkpoint_floor: int = 1
var _checkpoint_position: Vector3 = Vector3.ZERO
var _world_environment: Environment
var _world_sun_energy: float = -1.0
var _world_moon_energy: float = -1.0
var _dungeon_map_layer: CanvasLayer
var _loading_layer: CanvasLayer
var _teleport_panel = null
var _sanctuary_noticed: Dictionary = {}
var _landmark_plans: Dictionary = {}
var _landmark_announced: Dictionary = {}
var _active_trials: Dictionary = {}
var _floor_weather: String = "still air"
var _floor_affix: String = ""
## Per-floor detail stream: independent of the global RNG so re-entering a floor
## always reproduces the same masonry relief, crystal tilt, root drift and pools.
var _detail_rng := RandomNumberGenerator.new()
## Monotonic per-floor spawn serials keep deterministic populations individually
## identifiable without changing spawn counts or eligibility rules.
var _spawn_serials: Dictionary = {}
## Stage A batches only exist while a floors-one-through-ten shell is authored.
## Keeping the accumulator floor-scoped prevents later bands from inheriting it.
var _vestibule_batch_floor: int = -1
var _vestibule_batches: Dictionary = {}
## True only while a floors-one-through-ten shell is being authored. Stage A
## look and decoration changes key off this flag; the deeper bands keep the
## exact pre-Stage-A build, including its RNG stream and atmosphere values.
var _build_stage_a: bool = false
## Scratch parents used to consume the original decoration RNG draws for
## clutter the vestibule suppresses. Freed before the room joins the tree, so
## neither nodes nor colliders from the dry run reach the finished floor.
var _scratch_dress_parents: Array[Node3D] = []

const TRASH: Array = [
	{"id": "dungeon_rat", "name": "Depth Rat", "hp": 35.0, "dmg": 8.0, "color": Color(0.35, 0.28, 0.22)},
	{"id": "bone_skitter", "name": "Bone Skitter", "hp": 45.0, "dmg": 10.0, "color": Color(0.75, 0.72, 0.65)},
	{"id": "cave_slime", "name": "Cave Slime", "hp": 55.0, "dmg": 11.0, "color": Color(0.25, 0.55, 0.35)},
	{"id": "shadow_bat", "name": "Shadow Bat", "hp": 40.0, "dmg": 12.0, "color": Color(0.2, 0.15, 0.3)},
	{"id": "stone_crawler", "name": "Stone Crawler", "hp": 70.0, "dmg": 14.0, "color": Color(0.4, 0.38, 0.35)},
	{"id": "grey_wolf", "name": "Depth Wolf", "hp": 65.0, "dmg": 13.0, "color": Color(0.35, 0.35, 0.4)},
	{"id": "ash_imp", "name": "Ash Imp", "hp": 50.0, "dmg": 15.0, "color": Color(0.7, 0.25, 0.15)},
	{"id": "void_mite", "name": "Void Mite", "hp": 48.0, "dmg": 16.0, "color": Color(0.35, 0.2, 0.55)},
	{"id": "iron_golem_shard", "name": "Iron Shard", "hp": 90.0, "dmg": 18.0, "color": Color(0.5, 0.52, 0.55)},
	{"id": "night_wisp", "name": "Depth Wisp", "hp": 55.0, "dmg": 17.0, "color": Color(0.4, 0.6, 1.0)},
	{"id": "fungal_stalker", "name": "Fungal Stalker", "hp": 82.0, "dmg": 17.0, "color": Color(0.38, 0.62, 0.28)},
	{"id": "crystal_mimic", "name": "Crystal Mimic", "hp": 105.0, "dmg": 21.0, "color": Color(0.25, 0.75, 0.9)},
	{"id": "cinder_hound", "name": "Cinder Hound", "hp": 92.0, "dmg": 23.0, "color": Color(0.78, 0.25, 0.12)},
	{"id": "drowned_guard", "name": "Drowned Guard", "hp": 118.0, "dmg": 22.0, "color": Color(0.18, 0.42, 0.58)},
	{"id": "rune_stalker", "name": "Rune Stalker", "hp": 100.0, "dmg": 26.0, "color": Color(0.52, 0.32, 0.82)},
	{"id": "abyss_mantis", "name": "Abyss Mantis", "hp": 125.0, "dmg": 28.0, "color": Color(0.32, 0.58, 0.42)},
	{"id": "grave_knight", "name": "Grave Knight", "hp": 145.0, "dmg": 29.0, "color": Color(0.48, 0.48, 0.55)},
	{"id": "ember_shaman", "name": "Ember Shaman", "hp": 110.0, "dmg": 31.0, "color": Color(0.92, 0.38, 0.12)},
	{"id": "void_stalker", "name": "Void Stalker", "hp": 135.0, "dmg": 33.0, "color": Color(0.28, 0.16, 0.48)},
	{"id": "bronze_sentinel", "name": "Bronze Sentinel", "hp": 86.0, "dmg": 13.0, "color": Color(0.68, 0.43, 0.19)},
	{"id": "spore_moth", "name": "Spore Moth", "hp": 74.0, "dmg": 15.0, "color": Color(0.45, 0.72, 0.38)},
	{"id": "prism_stalker", "name": "Prism Stalker", "hp": 112.0, "dmg": 21.0, "color": Color(0.28, 0.78, 0.92)},
	{"id": "grave_hound", "name": "Grave Hound", "hp": 148.0, "dmg": 27.0, "color": Color(0.48, 0.45, 0.42)},
	{"id": "ember_wyrm", "name": "Ember Wyrm", "hp": 162.0, "dmg": 30.0, "color": Color(0.92, 0.29, 0.1)},
	{"id": "frost_lynx", "name": "Frost Lynx", "hp": 175.0, "dmg": 31.0, "color": Color(0.64, 0.82, 0.96)},
	{"id": "reef_crab", "name": "Reef Crab", "hp": 190.0, "dmg": 32.0, "color": Color(0.2, 0.64, 0.68)},
	{"id": "rootbound_guardian", "name": "Rootbound Guardian", "hp": 215.0, "dmg": 34.0, "color": Color(0.35, 0.58, 0.25)},
	{"id": "void_jelly", "name": "Void Jelly", "hp": 225.0, "dmg": 36.0, "color": Color(0.55, 0.32, 0.84)},
	{"id": "astral_scribe", "name": "Astral Scribe", "hp": 250.0, "dmg": 38.0, "color": Color(0.84, 0.66, 0.94)},
]

const BOSSES: Array = [
	{"id": "boss_gel_guardian", "name": "Gel Guardian", "hp": 160.0, "dmg": 16.0, "color": Color(0.3, 0.85, 0.4)},
	{"id": "boss_packlord", "name": "Packlord", "hp": 180.0, "dmg": 18.0, "color": Color(0.45, 0.4, 0.5)},
	{"id": "boss_depth_captain", "name": "Depth Captain", "hp": 200.0, "dmg": 20.0, "color": Color(0.5, 0.25, 0.2)},
	{"id": "boss_void_wisp", "name": "Void Wisp Queen", "hp": 170.0, "dmg": 22.0, "color": Color(0.4, 0.5, 1.0)},
	{"id": "boss_depth_serpent", "name": "Depth Serpent", "hp": 220.0, "dmg": 24.0, "color": Color(0.2, 0.45, 0.55)},
	{"id": "boss_bone_tyrant", "name": "Bone Tyrant", "hp": 240.0, "dmg": 25.0, "color": Color(0.9, 0.88, 0.8)},
	{"id": "boss_ash_duke", "name": "Ash Duke", "hp": 260.0, "dmg": 27.0, "color": Color(0.85, 0.3, 0.1)},
	{"id": "boss_iron_warden", "name": "Iron Warden", "hp": 300.0, "dmg": 28.0, "color": Color(0.55, 0.58, 0.62)},
	{"id": "boss_shadow_matron", "name": "Shadow Matron", "hp": 280.0, "dmg": 30.0, "color": Color(0.15, 0.1, 0.25)},
	{"id": "boss_void_herald", "name": "Void Herald", "hp": 320.0, "dmg": 32.0, "color": Color(0.5, 0.2, 0.7)},
	{"id": "boss_echo_king", "name": "Echo King", "hp": 360.0, "dmg": 34.0, "color": Color(0.7, 0.6, 0.9)},
	{"id": "boss_final_abyss", "name": "Abyssal Throne", "hp": 420.0, "dmg": 38.0, "color": Color(0.1, 0.05, 0.15)},
]

# Every floor has its own named raid guardian. Each ten-floor band belongs to a different civilization.
const RAID_BOSS_TITLES: Array = [
	["The Oathbreaker Regent", "Bell-Tower Devourer", "The Gilded Executioner", "Marble-Eater Colossus", "The Crownless Marshal", "The Vaultheart Behemoth", "Keeper of the Last Ledger", "The Seven-Vow Revenant", "The Sunken Chancellor", "The Concord's War Sovereign"],
	["The Mycelium Matriarch", "The Thorn-Crowned Stag", "The Spore Choir Incarnate", "The Hollowroot Behemoth", "The Verdant Devourer", "The Blooming Ruin", "The Sleepless Forager", "The Eldercap Titan", "The Heartwood Warden", "The Choir's World-Eater"],
	["The First Prism", "The Refraction Engine", "The Shardbound Oracle", "The Thousand-Facet Hydra", "The Luminous Inquisitor", "The Glass Cathedral's Heart", "The Spectrum Tyrant", "The Mirror-Split Sovereign", "The Unmaking Lens", "The Enclave's Final Equation"],
	["The Crown-Buried King", "The Sepulchral Marshal", "The Pallbearer General", "The Epitaph Colossus", "The Queen Beneath the Steps", "The Ossuary Devourer", "The Grave-Bell Abbot", "The Bone-Throne Regent", "The Last Royal Hound", "The Court's Deathless Monarch"],
	["The First Furnace", "The Ashen Foundry Lord", "The Magma-Crowned Tyrant", "The Chainbreaker Forgemaster", "The Cinder Basilica's Heart", "The Crucible Devourer", "The Emberstorm Colossus", "The Iron-Priest of Ruin", "The World-Anvil Behemoth", "The Dominion's Infernal King"],
	["The Whiteout Abbot", "The Mirror-Ice Sentinel", "The Rimebound Huntress", "The Glacier-Tomb Warden", "The Winterglass Colossus", "The Stillness That Hunts", "The Frostbound Hierophant", "The Shiver-Crowned Monarch", "The Ninth Winter", "The Monastery's Unmelting One"],
	["The Drowned Admiral", "The Coral-Crowned Leviathan", "The Pressure-King", "The Saltbone Oracle", "The Abyssal Harbormaster", "The Undertow Matron", "The Sunken Bell Titan", "The Black-Tide Devourer", "The Crown Beneath the Waves", "The Thalassian Sea Sovereign"],
	["The Root-Twined Shepherd", "The Elderbark Warden", "The Sapheart Colossus", "The Thornwake Matriarch", "The Hollow Trunk Devourer", "The Verdant Oathkeeper", "The Rootmaze Sovereign", "The Sleeper in the Heartwood", "The Worldroot's Last Gardener", "The Communion's Ancient Crown"],
	["The Name-Eater", "The Unlit Regent", "The Folded-Palace Warden", "The Starless Harrower", "The Eclipse Devourer", "The Hollow Between Worlds", "The Black Meridian", "The Court of One Shadow", "The Silence Beyond the Seal", "The Starless Sovereign"],
	["The First Astronomer", "The Orrery Breaker", "The Celestial Archivist", "The Unwritten Constellation", "The Keeper of Lost Hours", "The Parallax Behemoth", "The Codex Devourer", "The Astral Meridian", "The Last Recorded King", "The Eternal Archive's Final Sovereign"]
]

# Short environmental records make each floor tell a different part of its civilization's collapse.
const CIVILIZATION_FLOOR_RECORDS: Array = [
	["The market ledgers list three days of food, then stop mid-sentence.", "A bronze receipt records a crown sold to pay the city guard.", "The bell keeper scratched a warning into the underside of the clapper.", "A child's chalk map marks every safe doorway in the ward.", "The guild closed its vaults before the first tremor.", "A watch roster shows every soldier assigned to the same sealed gate.", "The final tax was paid in heirlooms rather than coin.", "A broken oath-stone bears seven names and one erased face.", "The chancellor ordered the roads cleared, but never named a destination.", "The last inscription declares the Concord unbroken, though its halls are empty."],
	["The Choir's first song is carved into a root that still pulses.", "A nursery of empty spore pods was arranged like sleeping children.", "The foragers marked a safe path with pale mushrooms.", "A root bridge was severed to keep something from following.", "The harvest calendar ends during the season of red pollen.", "A chorus score has one voice scratched out on every page.", "The old gardeners left their tools standing upright in the soil.", "A fungal wall has grown around a sealed family chamber.", "The migration songs point deeper, not toward the surface.", "The final verse asks the roots to remember the names of the lost."],
	["A prism log records the first light split into seven colours.", "The lenswrights left a warning against looking into the central facet.", "An unfinished chart maps a star that no longer exists.", "A crystal nursery contains memories but no names.", "The beam array was turned away from the evacuation route.", "A scholar's notes insist the reflections began moving first.", "The observatory shutters were sealed from the inside.", "A fractured mirror repeats the same final minute.", "The Enclave's last equation has no equal sign.", "The archive records a light beyond the world, then goes dark."],
	["A funeral list names a monarch who was never born.", "The royal hounds were ordered to guard empty apartments.", "A procession route ends at a throne facing the wall.", "The grave bells rang thirteen times before the court fell silent.", "A royal portrait has been cut from every family crypt.", "The tomb doors show claw marks on the inner side.", "A servant's ledger records meals for a king long after his death.", "The marshal's final order was to protect the living, not the throne.", "The last epitaph asks forgiveness from the city above.", "The Court buried its crown with no body beneath it."],
	["The furnace roster records a shift that never came back.", "A smith left a blade half-quenched in the cooling channel.", "The forge-priests chained the fire vents shut.", "A warning bell was melted down to reinforce the gate.", "The anvil bears a name struck into it from beneath.", "The foundry workers built shelters between the furnaces.", "A pressure gauge is pinned beyond its final mark.", "The last weapon order was for a lock, not an army.", "The crucible contains ash shaped like a handprint.", "The Dominion's final hammer blow cracked the mountain above."],
	["The monks recorded the first winter as a blessing.", "A novice's mirror was turned to face the wall.", "The ice archive preserves a voice calling from outside.", "The watch bell was wrapped in cloth to keep it from ringing.", "A prayer wheel froze while still turning.", "The monastery stores warmth in jars marked with names.", "The mirror hall shows a procession with one extra shadow.", "The abbot ordered every door left open for the refugees.", "A frozen scripture describes a spring that never arrived.", "The last monk carved a path toward the deepest silence."],
	["The dock ledger lists ships that could not fit through the locks.", "A pressure engineer marked a crack with a child's handprint.", "The coral market was abandoned during a falling tide.", "A bell buoy still rings though the water is motionless.", "A tide chart has been scratched into the floor in reverse.", "The admiral's orders direct the fleet toward dry stone.", "A nursery pool holds tiny shells arranged like a crown.", "The pressure gates were opened to let the beasts escape.", "A lighthouse lens points down into the black water.", "The Crown's final signal is answered from below the seabed."],
	["The first gardener planted a seed in bare rock.", "A root ledger records the growth of every district.", "A tree-house door was sealed with living bark.", "The healers left their water bowls beneath a wounded root.", "A migration trail is marked with sap and bone charms.", "The elder tree has grown around a broken oath-stone.", "A hollow trunk shelters a room full of abandoned tools.", "The Communion's song has become a warning pulse.", "A branch points toward a chamber that is not on the map.", "The oldest root remembers a world before the continents."],
	["The Court's first law forbids speaking a star's true name.", "A scribe removed every name from the census.", "The palace corridor folds back upon its own entrance.", "A shadow seal is broken from the side facing inward.", "The eclipse calendar shows a night that lasted years.", "A messenger's final note contains only a blank space.", "The archive shelves are chained shut from the outside.", "A black mirror reflects a room that was never built.", "The court's last door opens toward a starless sky.", "The final record warns that silence is not the same as safety."],
	["The astronomers charted the first continent before it rose.", "A brass model shows a tenth civilization missing from the map.", "A clockwork scribe stopped at the moment the stars shifted.", "The observatory floor contains footprints leading into the ceiling.", "A sealed codex lists every guardian by a name not yet spoken.", "The orrery's outer ring moves against the turning of the world.", "A star map marks the dungeon entrance as its centre.", "The archivists left their lamps burning for the next reader.", "A final index page has been torn out and hidden nearby.", "The Eternal Archive records that the hundredth floor is a beginning, not an end."]
]

func _ready() -> void:
	add_to_group("dungeon")
	_test_access = OS.get_cmdline_user_args().has("--dungeon")
	EventBus.player_died.connect(_on_player_died)
	position = DUNGEON_ORIGIN
	_noise = TerrainNoise.new(GameManager.world_seed)
	await get_tree().process_frame
	_build_entrance()
	await _load_shared_clears()
	print("[Dungeon] Depths ready — %d floors (isolated pocket)" % FLOORS)

func _on_player_died(_cause: String) -> void:
	# The survey map sits above the death overlay; close it so recovery stays readable.
	if _dungeon_map_layer and is_instance_valid(_dungeon_map_layer):
		_toggle_dungeon_map()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and OS.is_debug_build() \
			and event.ctrl_pressed and event.shift_pressed and event.keycode == KEY_D:
		# Debug builds only: Ctrl+Shift+D descends from anywhere, no contract needed.
		if not inside:
			_test_access = true
			print("[Dungeon] Debug hotkey — descending to Floor 1")
			enter_dungeon()
		get_viewport().set_input_as_handled()
		return
	if not inside or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_N:
		_toggle_dungeon_map()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and _dungeon_map_layer and is_instance_valid(_dungeon_map_layer):
		_toggle_dungeon_map()
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if _discovery_save_queued and not _discovery_save_busy and WorldDeploymentGuard.production_mode:
		_discovery_retry_timer -= delta
		if _discovery_retry_timer <= 0.0:
			_discovery_retry_timer = 10.0
			call_deferred("_persist_dungeon_discoveries")
	_farming_timer += delta
	if _farming_timer >= 2.0 and MMORPGNetwork.is_authority():
		_farming_timer = 0.0
		_tick_farming()
	if not inside:
		return
	_tick_safe_zone(delta)
	_exploration_timer += delta
	if _exploration_timer >= 0.25:
		_exploration_timer = 0.0
		_reveal_player_cell()
	_suppress_overworld_lights()
	_world_event_timer -= delta
	if _world_event_timer <= 0.0:
		_world_event_timer = randf_range(75.0, 115.0)
		_start_dungeon_event()

func _start_dungeon_event() -> void:
	if not MMORPGNetwork.is_authority():
		return
	var events: Array[String] = ["HUNTING_HORDE", "ARCANE_SURGE", "TREASURE_ECHO", "CAVE_IN", "ELITE_PATROL", "SUPPLY_STASH", "SPIRIT_TIDE", "ANCIENT_WARDEN"]
	_active_world_event = events[randi_range(0, events.size() - 1)]
	match _active_world_event:
		"HUNTING_HORDE":
			EventBus.toast.emit("Dungeon event: A hunting pack is moving through this floor!", "warning")
			var horde_room: Node3D = _rooms.get(current_floor)
			if horde_room:
				var data: Dictionary = _random_floor_monster(current_floor)
				for i in range(3):
					var cell: Vector2i = _maze_cells[randi_range(1, maxi(1, _maze_cells.size() - 2))]
					_spawn_in_room(horde_room, current_floor, str(data.id), false, "Horde " + str(data.name), float(data.hp) * 0.8, float(data.dmg), data.color, _difficulty(current_floor), cell)
		"ARCANE_SURGE":
			EventBus.toast.emit("Dungeon event: Arcane surge! Shrine discoveries are empowered.", "levelup")
		"TREASURE_ECHO":
			EventBus.toast.emit("Dungeon event: Treasure echo detected. A bonus cache has appeared!", "loot")
			var treasure_room: Node3D = _rooms.get(current_floor)
			if treasure_room and _maze_cells.size() > 5:
				var cell: Vector2i = _maze_cells[randi_range(2, _maze_cells.size() - 2)]
				_add_dungeon_cache(treasure_room, cell, current_floor)
		"CAVE_IN":
			EventBus.toast.emit("CAVE-IN! Dust and falling stone shake the passage. Find cover!", "warning")
			var cave_room: Node3D = _rooms.get(current_floor)
			if cave_room:
				var player: Node3D = GameManager.player
				if player and player.global_position.distance_to(cave_room.global_position) < 80.0:
					VFX.burst(cave_room, player.global_position + Vector3(0, 2.0, 0), Color(0.55, 0.48, 0.38), 34, 5.0, 0.08)
					if player.has_method("take_damage"):
						player.take_damage(12.0 + float(current_floor) * 0.8, self)
		"ELITE_PATROL":
			EventBus.toast.emit("An elite patrol has found your trail!", "warning")
			var patrol_room: Node3D = _rooms.get(current_floor)
			if patrol_room and _maze_cells.size() > 3:
				var patrol: Dictionary = _random_floor_monster(current_floor)
				for i in range(2):
					var patrol_cell: Vector2i = _maze_cells[randi_range(1, _maze_cells.size() - 2)]
					_spawn_in_room(patrol_room, current_floor, str(patrol.id), false, "Patrol " + str(patrol.name), float(patrol.hp) * 1.45, float(patrol.dmg) * 1.25, patrol.color, _difficulty(current_floor) * 1.1, patrol_cell)
		"SUPPLY_STASH":
			EventBus.toast.emit("A lost expedition's supply stash has been discovered!", "loot")
			var expedition: Node = get_node_or_null("/root/DungeonExpedition")
			if expedition:
				expedition.restore_supplies(2)
		"SPIRIT_TIDE":
			_floor_affix = "Spirit Tide"
			EventBus.toast.emit("Spirit Tide floods this civilization's ley-lines. Cultivation feels unusually potent, but hostile techniques are intensified.", "levelup")
			var player: Node3D = GameManager.player
			if player:
				var spirit_value: Variant = player.get("spiritual_energy")
				var spirit_max: Variant = player.get("max_spiritual_energy")
				if spirit_value != null and spirit_max != null:
					player.set("spiritual_energy", minf(float(spirit_max), float(spirit_value) + 18.0))
		"ANCIENT_WARDEN":
			_floor_affix = "Ancient Warden"
			EventBus.toast.emit("An ancient warden has awakened to defend the lost district!", "warning")
			var warden_room: Node3D = _rooms.get(current_floor)
			if warden_room and _maze_cells.size() > 4:
				var warden_data: Dictionary = _random_floor_monster(current_floor)
				var warden_cell: Vector2i = _maze_cells[randi_range(2, _maze_cells.size() - 2)]
				var warden: Node = _spawn_in_room(warden_room, current_floor, str(warden_data.id), false, "Ancient Warden: " + str(warden_data.name), float(warden_data.hp) * 3.2, float(warden_data.dmg) * 1.7, Color(0.82,0.62,1.0), _difficulty(current_floor) * 1.6, warden_cell)
				if warden:
					warden.set_meta("dungeon_warden", true)
					warden.set_meta("rare_encounter", true)

func _build_entrance() -> void:
	# Entrance stays in the REAL overworld (child offset compensates for DUNGEON_ORIGIN).
	# Clear of the Elyndor stable yard (west edge x=-29) and the 34-unit wall
	# ring, so the portal stands on open ground instead of inside a pen or wall.
	var c: Vector2 = Constants.SPAWN_XZ + Vector2(-10.0, 6.0)
	var h: float = _noise.get_height(c.x, c.y)
	_entrance = Area3D.new()
	_entrance.name = "DungeonEntrance"
	_entrance.collision_layer = Constants.LAYER_WORLD
	_entrance.collision_mask = 0
	# World position desired: (c.x, h, c.y). Our node is at DUNGEON_ORIGIN, so local = world - origin
	_entrance.position = Vector3(c.x, h, c.y)
	_entrance.add_to_group("interactable")
	_entrance.set_meta("interact_range", 3.8)
	# Weathered stone portal embedded into the ground, not a floating doorway.
	var stone_mat := StandardMaterial3D.new()
	stone_mat.albedo_color = Color(0.19, 0.18, 0.21)
	stone_mat.roughness = 1.0
	for x in [-1.75, 1.75]:
		var jamb := MeshInstance3D.new()
		var jm := BoxMesh.new()
		jm.size = Vector3(0.65, 3.1, 0.8)
		jamb.mesh = jm
		jamb.material_override = stone_mat
		jamb.position = Vector3(x, 1.55, 0)
		_entrance.add_child(jamb)
	var lintel := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(4.2, 0.75, 1.0)
	lintel.mesh = lm
	lintel.material_override = stone_mat
	lintel.position = Vector3(0, 3.05, 0)
	_entrance.add_child(lintel)
	var portal := MeshInstance3D.new()
	var portal_mesh := QuadMesh.new()
	portal_mesh.size = Vector2(2.75, 2.45)
	portal.mesh = portal_mesh
	var portal_mat := StandardMaterial3D.new()
	portal_mat.albedo_color = Color(0.025, 0.015, 0.045)
	portal_mat.emission_enabled = true
	portal_mat.emission = Color(0.22, 0.08, 0.38)
	portal_mat.emission_energy_multiplier = 1.4
	portal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	portal.material_override = portal_mat
	portal.position = Vector3(0, 1.45, -0.12)
	_entrance.add_child(portal)
	var portal_light := OmniLight3D.new()
	portal_light.light_color = Color(0.42, 0.18, 0.8)
	portal_light.light_energy = 1.6
	portal_light.omni_range = 6.0
	portal_light.position = Vector3(0, 1.7, 1.0)
	_entrance.add_child(portal_light)
	var label := Label3D.new()
	label.text = "Depths of Elyndor (%d Floors)" % FLOORS
	label.font_size = 42
	label.position.y = 3.6
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	# The sign is read against bright sky, so it needs its own dark backing.
	label.modulate = Color(0.97, 0.90, 0.74)
	label.outline_size = 16
	label.outline_modulate = Color(0.015, 0.012, 0.04, 0.95)
	_entrance.add_child(label)
	_entrance.set_script(load("res://entities/dungeon_entrance.gd"))
	var world_root: Node = get_tree().current_scene
	if world_root == null:
		world_root = get_parent()
	world_root.add_child(_entrance)
	
	# A soft column and ground ring make the entrance easy to spot. The column is
	# additive and fades to nothing at the tip, so it reads as a magical updraft
	# rather than a solid purple blade in the landscape.
	var beacon := MeshInstance3D.new()
	var beacon_mesh := CylinderMesh.new()
	beacon_mesh.top_radius = 0.16
	beacon_mesh.bottom_radius = 0.62
	beacon_mesh.height = 10.5
	beacon_mesh.radial_segments = 14
	beacon.mesh = beacon_mesh
	var beacon_mat := ShaderMaterial.new()
	beacon_mat.shader = load("res://shaders/beacon.gdshader")
	beacon_mat.set_shader_parameter("beam_color", Color(0.50, 0.30, 0.95))
	beacon_mat.set_shader_parameter("strength", 0.78)
	beacon.material_override = beacon_mat
	beacon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beacon.position = Vector3(0, 5.4, 0.65)
	_entrance.add_child(beacon)
	# A faint inner core gives the column depth without another light source.
	var core := MeshInstance3D.new()
	var core_mesh := CylinderMesh.new()
	core_mesh.top_radius = 0.05
	core_mesh.bottom_radius = 0.19
	core_mesh.height = 8.5
	core_mesh.radial_segments = 10
	core.mesh = core_mesh
	core.material_override = beacon_mat
	core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	core.position = Vector3(0, 4.6, 0.65)
	_entrance.add_child(core)
	var ring := MeshInstance3D.new()
	var ring_mesh := TorusMesh.new()
	ring_mesh.inner_radius = 2.25
	ring_mesh.outer_radius = 2.55
	ring_mesh.rings = 32
	ring.mesh = ring_mesh
	var ring_mat := StandardMaterial3D.new()
	ring_mat.albedo_color = Color(0.58, 0.36, 0.92, 0.75)
	ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.emission_enabled = true
	ring_mat.emission = Color(0.34, 0.14, 0.70)
	ring_mat.emission_energy_multiplier = 0.8
	ring.material_override = ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.12
	_entrance.add_child(ring)
	var trigger_shape := CollisionShape3D.new()
	var trigger := SphereShape3D.new()
	trigger.radius = 3.8
	trigger_shape.shape = trigger
	_entrance.add_child(trigger_shape)
	_entrance.set_meta("interact_range", 5.0)
	print("[Dungeon] Entrance placed at %s, near the starting path" % str(_entrance.global_position))

func _difficulty(f: int) -> float:
	return 1.0 + float(f) * 0.12 + pow(float(f) / float(maxi(FLOORS - 1, 1)), 1.6) * 4.0

func _central_hall_center() -> Vector3:
	return _maze_cell_position(Vector2i(MAZE_CENTER, MAZE_CENTER))

func _boss_arena_center() -> Vector3:
	return _maze_cell_position(Vector2i(MAZE_CENTER, MAZE_GRID - 2))

func _ensure_room(f: int) -> Node3D:
	assert(f >= 0 and f < FLOORS, "dungeon floor index out of range")
	if _rooms.has(f):
		_generate_maze(f)
		return _rooms[f]
	var room := Node3D.new()
	room.name = "Floor_%d" % (f + 1)
	room.set_meta("dungeon_floor", f)
	room.visible = false
	room.process_mode = Node.PROCESS_MODE_DISABLED
	# Local to dungeon root (already at DUNGEON_ORIGIN)
	room.position = Vector3(0, -float(f) * FLOOR_VERTICAL_SPACING, 0)
	_build_room_mesh(room, f)
	add_child(room)
	_rooms[f] = room
	return room

func _is_sunken_vestibule(floor_i: int) -> bool:
	return floor_i >= 0 and floor_i < SUNKEN_VESTIBULE_FLOORS

func _spawn_clear_radius(floor_i: int) -> float:
	return 42.0 if floor_i == SUNKEN_VESTIBULE_FLOORS - 1 else SAFE_ZONE_RADIUS + 0.5

func _floor_palette(floor_i: int) -> Dictionary:
	var band: int = int(floor_i / 10)
	var palettes: Array = [
		{"stone": Color(0.15, 0.19, 0.20), "trim": Color(0.38, 0.36, 0.27), "glow": Color(0.52, 0.86, 0.78), "accent": Color(0.21, 0.34, 0.31), "name": "The Sunken Vestibule", "civilization": "The Gilded Concord", "history": "The Concord's first halls sank with the old river. Bronze gates now stand half-drowned beneath black water, and the wardens' roots hold the broken stones together.", "puzzle_hint": "The crown's four vows were spoken in sequence", "hazard": "Black-water surge", "hazard_text": "The black water swells and drags at your boots.", "relic": "bronze_charter", "inhabitant": "bronze_sentinel"},
		{"stone": Color(0.15, 0.22, 0.17), "trim": Color(0.29, 0.38, 0.28), "glow": Color(0.52, 0.92, 0.43), "accent": Color(0.24, 0.48, 0.29), "name": "The Living Caverns", "civilization": "The Verdant Choir", "history": "The Choir learned to cultivate living stone and fungal memory. Their halls grew instead of being built, and their songs guided migrating beasts.", "puzzle_hint": "The roots remember the four notes of the first growth-song", "hazard": "Spore bloom", "hazard_text": "A luminous puff of spores bursts from a dormant pod.", "relic": "choir_seed", "inhabitant": "spore_moth"},
		{"stone": Color(0.15, 0.20, 0.25), "trim": Color(0.32, 0.43, 0.51), "glow": Color(0.28, 0.78, 1.0), "accent": Color(0.18, 0.48, 0.62), "name": "The Crystal Depths", "civilization": "The Prism Enclave", "history": "Prism scholars mapped the world's hidden light and stored memories inside resonant crystal. Their observatories could bend beams around corners.", "puzzle_hint": "Trace the four facets in the order their light was split", "hazard": "Prism backlash", "hazard_text": "A charged crystal refracts a beam through the chamber.", "relic": "prism_heart", "inhabitant": "prism_stalker"},
		{"stone": Color(0.27, 0.23, 0.19), "trim": Color(0.48, 0.40, 0.30), "glow": Color(0.88, 0.67, 0.36), "accent": Color(0.53, 0.38, 0.24), "name": "The Forgotten Kingdom", "civilization": "The Sepulchral Court", "history": "The Court buried its monarchs standing, each facing the throne they swore to protect. Their oath-bound hounds still patrol the royal roads.", "puzzle_hint": "Repeat the funeral procession's four bell-signals", "hazard": "Cursed epitaph", "hazard_text": "A royal epitaph flares and releases a pulse of grave energy.", "relic": "king_signet", "inhabitant": "grave_hound"},
		{"stone": Color(0.25, 0.13, 0.10), "trim": Color(0.48, 0.24, 0.16), "glow": Color(1.0, 0.32, 0.08), "accent": Color(0.64, 0.18, 0.07), "name": "The Ember Depths", "civilization": "The Cinder Dominion", "history": "The Dominion forged weapons in volcanic vents and cooled them in subterranean rivers. Its smith-priests bound fire spirits into their great engines.", "puzzle_hint": "Follow the four stages of the forge: spark, flame, white heat, quench", "hazard": "Magma vent", "hazard_text": "A pressure vent erupts after a deep metallic hiss.", "relic": "ember_insignia", "inhabitant": "ember_wyrm"},
		{"stone": Color(0.20, 0.24, 0.29), "trim": Color(0.42, 0.50, 0.58), "glow": Color(0.62, 0.84, 1.0), "accent": Color(0.35, 0.50, 0.65), "name": "The Frozen Hollow", "civilization": "The Glacial Monastery", "history": "Monks of the Hollow preserved memories in clear ice, believing a calm mind could outlast empires. Their mirror halls trained guardians to read movement before it began.", "puzzle_hint": "Recall the four reflections from the monastery's winter rite", "hazard": "Rime slick", "hazard_text": "A thin sheet of frost spreads across the flagstones.", "relic": "glacier_scripture", "inhabitant": "frost_lynx"},
		{"stone": Color(0.13, 0.19, 0.23), "trim": Color(0.28, 0.37, 0.43), "glow": Color(0.30, 0.72, 0.88), "accent": Color(0.16, 0.40, 0.52), "name": "The Drowned City", "civilization": "The Thalassian Crown", "history": "The Thalassian Crown ruled a chain of sunken ports. Tide engineers built pressure locks and coral towers, sharing the deep with great sea-beasts.", "puzzle_hint": "Turn the four tide markers from slack water to spring tide", "hazard": "Undertow channel", "hazard_text": "A sudden current surges through a cracked pressure conduit.", "relic": "drowned_signet", "inhabitant": "reef_crab"},
		{"stone": Color(0.17, 0.21, 0.15), "trim": Color(0.32, 0.40, 0.27), "glow": Color(0.65, 0.90, 0.42), "accent": Color(0.26, 0.45, 0.20), "name": "The Worldroot", "civilization": "The Worldroot Communion", "history": "The Communion tended the roots of the elder world-tree. They carved no stone; every hall was coaxed from living wood and protected by rootbound keepers.", "puzzle_hint": "Repeat the four seasons of the root's awakening", "hazard": "Thorn snare", "hazard_text": "A buried root tightens and snaps upward through the soil.", "relic": "worldroot_sapling", "inhabitant": "rootbound_guardian"},
		{"stone": Color(0.10, 0.09, 0.14), "trim": Color(0.24, 0.22, 0.31), "glow": Color(0.47, 0.36, 0.85), "accent": Color(0.27, 0.18, 0.46), "name": "The Abyss", "civilization": "The Starless Court", "history": "The Starless Court studied the spaces between stars and learned to hide entire palaces in folded shadow. Its chroniclers feared that names could attract the things beyond.", "puzzle_hint": "Remember the four phases of the eclipse that sealed the court", "hazard": "Void pulse", "hazard_text": "The darkness contracts, then releases a concussive wave.", "relic": "starless_crown", "inhabitant": "void_jelly"},
		{"stone": Color(0.16, 0.12, 0.19), "trim": Color(0.37, 0.26, 0.45), "glow": Color(0.95, 0.58, 0.92), "accent": Color(0.52, 0.30, 0.62), "name": "The Ancient Realm", "civilization": "The Astral Archive", "history": "The Archive gathered the knowledge of all nine earlier peoples. Its astronomer-kings recorded a map of the world before the continents settled.", "puzzle_hint": "Reconstruct the four constellations of the Archive's founding", "hazard": "Astral convergence", "hazard_text": "A star-marked seal collapses its orbit in a brief burst of energy.", "relic": "celestial_codex", "inhabitant": "astral_scribe"}
	]
	return palettes[mini(band, palettes.size() - 1)]

func _make_box(parent: Node, node_name: String, pos: Vector3, size: Vector3, color: Color, emission: bool = false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88
	if emission:
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 1.8
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _solid_box(parent: Node3D, node_name: String, pos: Vector3, size: Vector3, color: Color) -> StaticBody3D:
	# Props the player can see must also stop the player; visuals alone made the
	# furniture and ruins feel like painted scenery.
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mi.material_override = mat
	body.add_child(mi)
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)
	return body

func _solid_cylinder(parent: Node3D, node_name: String, pos: Vector3, top_radius: float, bottom_radius: float, height: float, color: Color, segments: int = 10) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	var mi := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = segments
	mi.mesh = mesh
	mi.material_override = _cave_material(color)
	body.add_child(mi)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = maxf(top_radius, bottom_radius) * 0.92
	cyl.height = height
	shape.shape = cyl
	body.add_child(shape)
	parent.add_child(body)
	return body

func _add_torch(parent: Node3D, pos: Vector3, glow: Color) -> void:
	# Standing iron torch: the bracketed flame alone floated in open passages,
	# so the light now carries a pole and foot down to the flagstones.
	var iron := Color(0.12, 0.11, 0.10)
	_make_cylinder(parent, "IronTorchFoot", Vector3(pos.x, 0.16, pos.z), 0.30, 0.40, 0.32, iron, false, 10)
	_make_cylinder(parent, "IronTorchPole", Vector3(pos.x, pos.y * 0.5, pos.z), 0.05, 0.08, pos.y, iron, false, 8)
	_make_box(parent, "IronTorchBracket", pos, Vector3(0.18, 0.55, 0.18), iron)
	var body := StaticBody3D.new()
	body.name = "IronTorchCollision"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = Vector3(pos.x, pos.y * 0.5, pos.z)
	var pole_shape := CollisionShape3D.new()
	var pole_cyl := CylinderShape3D.new()
	pole_cyl.radius = 0.2
	pole_cyl.height = pos.y
	pole_shape.shape = pole_cyl
	body.add_child(pole_shape)
	parent.add_child(body)
	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.22
	fm.height = 0.48
	flame.mesh = fm
	var fire := _warm_firelight(glow) if _build_stage_a else glow
	var mat := StandardMaterial3D.new()
	mat.albedo_color = fire
	mat.emission_enabled = true
	mat.emission = fire
	mat.emission_energy_multiplier = 1.8 if _build_stage_a else 3.0
	flame.material_override = mat
	flame.position = pos + Vector3(0, 0.38, 0)
	parent.add_child(flame)
	var light := OmniLight3D.new()
	light.light_color = fire
	light.position = pos + Vector3(0, 0.55, 0)
	parent.add_child(light)
	_configure_dungeon_light(light, 2.0 if _build_stage_a else 2.6, 11.0 if _build_stage_a else 12.0, false)

func _configure_dungeon_light(light: OmniLight3D, base_energy: float, base_range: float, cinematic_shadow: bool = false) -> void:
	light.add_to_group("dungeon_quality_light")
	light.set_meta("quality_base_energy", base_energy)
	light.set_meta("quality_base_range", base_range)
	light.set_meta("quality_cinematic_shadow", cinematic_shadow)
	var cycle: Node = get_tree().get_first_node_in_group("day_night")
	var quality_level: int = clampi(int(cycle.get("quality")) if cycle else 2, 0, 3)
	var range_scales: Array[float] = [0.78, 0.90, 1.0, 1.0]
	light.light_energy = base_energy
	light.omni_range = base_range * range_scales[quality_level]
	light.shadow_enabled = cinematic_shadow and quality_level >= 3

func _warm_firelight(_glow: Color) -> Color:
	# Torches and campfires are warm against cold stone on every band. Letting
	# the district glow tint them produced green fire on teal floors, which
	# broke the one colour anchor the dungeon relies on.
	return Color(1.0, 0.66, 0.34)

func _decoration_randf() -> float:
	# Decorative jitter draws from the seeded per-floor stream inside the
	# vestibule. Deeper bands replay the original global draws so their rebuild
	# is byte-identical to the pre-Stage-A baseline.
	return _detail_rng.randf() if _build_stage_a else randf()

func _decoration_randf_range(from_value: float, to_value: float) -> float:
	return _detail_rng.randf_range(from_value, to_value) if _build_stage_a else randf_range(from_value, to_value)

func _roll_int(rng: RandomNumberGenerator, from_value: int, to_value: int) -> int:
	# Floor population streams are Stage A only; the global generator keeps the
	# deeper bands identical to the original build.
	return rng.randi_range(from_value, to_value) if rng != null else randi_range(from_value, to_value)

func _roll_range(rng: RandomNumberGenerator, from_value: float, to_value: float) -> float:
	return rng.randf_range(from_value, to_value) if rng != null else randf_range(from_value, to_value)

func _roll_float(rng: RandomNumberGenerator) -> float:
	return rng.randf() if rng != null else randf()

func _dress_parent(room: Node3D, suppress: bool) -> Node3D:
	# Stage A keeps chamber floors free of organic corridor clutter, but the
	# shared corridor stream decides where sconces (and therefore lights) go on
	# every later cell. Run the suppressed dressing into a throwaway parent so
	# the original pre-Stage-A draws are spent exactly once.
	if not suppress:
		return room
	var scratch := Node3D.new()
	_scratch_dress_parents.append(scratch)
	return scratch

func _add_corridor_fill_light(parent: Node3D, pos: Vector3, glow: Color) -> void:
	var light := OmniLight3D.new()
	light.name = "SoftCorridorFill"
	light.light_color = glow.lerp(Color(0.82, 0.88, 1.0), 0.18)
	light.position = pos
	parent.add_child(light)
	light.add_to_group("dungeon_corridor_fill_light")
	if _build_stage_a:
		_configure_dungeon_light(light, 1.5, 17.0, false)
	else:
		# Deeper bands keep the original fill-light tuning and the Low-quality
		# visibility cut that Stage A removed for the vestibule.
		_configure_dungeon_light(light, 1.3, 15.0, false)
		var cycle: Node = get_tree().get_first_node_in_group("day_night")
		if cycle and int(cycle.get("quality")) == 0:
			light.visible = false

func _make_cylinder(parent: Node, node_name: String, pos: Vector3, top_radius: float, bottom_radius: float, height: float, color: Color, emission: bool = false, segments: int = 12) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = top_radius
	cylinder.bottom_radius = bottom_radius
	cylinder.height = height
	cylinder.radial_segments = segments
	instance.mesh = cylinder
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.78
	material.metallic = 0.18 if emission else 0.06
	if emission:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 1.15
	instance.material_override = material
	instance.position = pos
	parent.add_child(instance)
	return instance

func _add_dungeon_ring(parent: Node, node_name: String, pos: Vector3, inner_radius: float, outer_radius: float, color: Color, emission: bool = false) -> MeshInstance3D:
	var ring := MeshInstance3D.new()
	ring.name = node_name
	var torus := TorusMesh.new()
	torus.inner_radius = inner_radius
	torus.outer_radius = outer_radius
	# Large ritual bands were visibly faceted at close range; more rings along
	# the circumference smooths the silhouette for a modest triangle cost.
	# The vestibule keeps the smoother band; deeper bands keep their old mesh.
	torus.rings = 64 if _build_stage_a else 36
	torus.ring_segments = 6 if _build_stage_a else 10
	ring.mesh = torus
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = 0.5 if _build_stage_a else 0.38
	material.metallic = 0.55 if _build_stage_a else 0.42
	if emission:
		material.emission_enabled = true
		material.emission = color.darkened(0.15) if _build_stage_a else color
		material.emission_energy_multiplier = 0.20 if _build_stage_a else 1.2
	ring.material_override = material
	ring.position = pos
	parent.add_child(ring)
	return ring

func _add_pillar(parent: Node3D, pos: Vector3, stone: Color, trim: Color) -> void:
	# Octagonal, tapered column with separate mouldings instead of a stack of cubes.
	_make_cylinder(parent, "PillarFoot", pos + Vector3(0, 0.28, 0), 0.62, 0.78, 0.56, trim, false, 8)
	_make_cylinder(parent, "PillarPlinth", pos + Vector3(0, 0.72, 0), 0.52, 0.62, 0.32, stone.lightened(0.06), false, 8)
	_make_cylinder(parent, "CarvedPillarShaft", pos + Vector3(0, 2.16, 0), 0.37, 0.52, 2.62, stone, false, 8)
	_make_cylinder(parent, "PillarNeck", pos + Vector3(0, 3.55, 0), 0.53, 0.42, 0.24, trim, false, 8)
	_make_cylinder(parent, "PillarCapital", pos + Vector3(0, 3.82, 0), 0.76, 0.53, 0.34, trim.lightened(0.05), false, 8)
	_make_cylinder(parent, "PillarAbacus", pos + Vector3(0, 4.08, 0), 0.78, 0.78, 0.18, stone.lightened(0.08), false, 8)
	var body := StaticBody3D.new()
	body.name = "PillarCollision"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos + Vector3(0, 1.7, 0)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.52
	cyl.height = 3.4
	shape.shape = cyl
	body.add_child(shape)
	parent.add_child(body)

func _add_crystal(parent: Node3D, pos: Vector3, glow: Color, scale_value: float) -> void:
	var crystal := MeshInstance3D.new()
	var mesh := PrismMesh.new()
	mesh.size = Vector3(0.55, 1.8, 0.55) * scale_value
	crystal.mesh = mesh
	var mat := StandardMaterial3D.new()
	# Crystal seams are mineral, not neon: at 2.2 emission a thigh-high shard
	# outshone every sconce in the room and clashed with the warm fires.
	if _build_stage_a:
		mat.albedo_color = glow.darkened(0.35)
		mat.roughness = 0.42
		mat.emission_enabled = true
		mat.emission = glow.darkened(0.1)
		mat.emission_energy_multiplier = 0.9
	else:
		mat.albedo_color = glow.darkened(0.2)
		mat.emission_enabled = true
		mat.emission = glow
		mat.emission_energy_multiplier = 2.2
	crystal.material_override = mat
	crystal.position = pos + Vector3(0, 0.9 * scale_value, 0)
	crystal.rotation.z = _decoration_randf_range(-0.18, 0.18)
	parent.add_child(crystal)

func _maze_key(a: Vector2i, b: Vector2i) -> String:
	if a.x < b.x or (a.x == b.x and a.y < b.y):
		return "%d,%d:%d,%d" % [a.x, a.y, b.x, b.y]
	return "%d,%d:%d,%d" % [b.x, b.y, a.x, a.y]

func _maze_has_link(a: Vector2i, b: Vector2i) -> bool:
	return _maze_links.has(_maze_key(a, b))

func _open_maze_block(x_min: int, x_max: int, y_min: int, y_max: int) -> void:
	# Remove internal walls inside a civic plaza/district while retaining its perimeter.
	for y in range(y_min, y_max + 1):
		for x in range(x_min, x_max + 1):
			var cell := Vector2i(x, y)
			if x < x_max:
				_maze_links[_maze_key(cell, cell + Vector2i.RIGHT)] = true
			if y < y_max:
				_maze_links[_maze_key(cell, cell + Vector2i.DOWN)] = true

func _generate_maze(floor_i: int) -> void:
	_maze_links.clear()
	_maze_cells.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 7919
	var owners: Dictionary = {}
	var groups: Dictionary = {}
	for y in range(MAZE_GRID):
		for x in range(MAZE_GRID):
			var cell := Vector2i(x, y)
			var owner := cell
			for rect: Rect2i in CHAMBER_RECTS:
				if rect.has_point(cell):
					owner = rect.position
			owners[cell] = owner
			if not groups.has(owner):
				groups[owner] = []
			groups[owner].append(cell)
			_maze_cells.append(cell)
	for rect: Rect2i in CHAMBER_RECTS:
		_open_maze_block(rect.position.x, rect.end.x - 1, rect.position.y, rect.end.y - 1)
	var boss_rect: Rect2i = CHAMBER_RECTS.back()
	var visited: Dictionary = {owners[MAZE_START]: true}
	var stack: Array[Vector2i] = [owners[MAZE_START]]
	var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
	# Chambers are single graph vertices, so dressing cannot disconnect a generated route.
	while not stack.is_empty():
		var choices: Array = []
		for cell: Vector2i in groups[stack.back()]:
			for direction in dirs:
				var next := cell + direction
				if not owners.has(next) or boss_rect.has_point(next) or visited.has(owners[next]):
					continue
				choices.append([cell, next])
		if choices.is_empty():
			stack.pop_back()
		else:
			var edge: Array = choices[rng.randi_range(0, choices.size() - 1)]
			_maze_links[_maze_key(edge[0], edge[1])] = true
			visited[owners[edge[1]]] = true
			stack.append(owners[edge[1]])
	for i in range(8):
		var cell: Vector2i = _maze_cells[rng.randi_range(0, _maze_cells.size() - 1)]
		var next := cell + dirs[rng.randi_range(0, 3)]
		if owners.has(next) and not boss_rect.has_point(cell) and not boss_rect.has_point(next):
			_maze_links[_maze_key(cell, next)] = true
	# The trial forum and raid sanctum are arenas, so they share a deliberate
	# processional hallway instead of a random maze turn or a gate in their center.
	var forum_rect: Rect2i = CHAMBER_RECTS[CHAMBER_RECTS.size() - 2]
	var hall_x: int = forum_rect.get_center().x
	var previous := Vector2i(hall_x, forum_rect.end.y - 1)
	for y in range(forum_rect.end.y, boss_rect.position.y + 1):
		var cell := Vector2i(hall_x, y)
		_maze_links[_maze_key(previous, cell)] = true
		previous = cell

func _maze_distances(start: Vector2i) -> Dictionary:
	var distances: Dictionary = {start: 0}
	var queue: Array[Vector2i] = [start]
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = cell + direction
			if not distances.has(next) and _maze_has_link(cell, next):
				distances[next] = int(distances[cell]) + 1
				queue.append(next)
	return distances

func _maze_cell_position(cell: Vector2i) -> Vector3:
	var half_grid: float = float(MAZE_GRID - 1) * 0.5
	return Vector3((float(cell.x) - half_grid) * MAZE_CELL, 0.0, (float(cell.y) - half_grid) * MAZE_CELL)

func _is_trial_forum_cell(cell: Vector2i) -> bool:
	# The center cell is the open trial forum: no built furniture, hazards or
	# encounters may crowd it, or the arena stops reading as a clear duelling floor.
	return cell == Vector2i(MAZE_CENTER, MAZE_CENTER)

func _shuffle_cells(cells: Array[Vector2i], rng: RandomNumberGenerator) -> void:
	# Deterministic Fisher-Yates. Array.shuffle() draws from the global RNG, which
	# made floor layouts differ between runs of the same world seed.
	for i in range(cells.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2i = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp

func _add_maze_wall(parent: Node3D, pos: Vector3, size: Vector3, stone: Color, trim: Color) -> void:
	# Purpose-built masonry replaces the old natural boulder blobs: continuous
	# collision core, dressed ashlar blocks, mortar seams and heavy stone piers.
	var body := StaticBody3D.new()
	body.name = "MasonryDungeonWall"
	body.set_meta("maze_wall", true)
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	var vestibule: bool = _vestibule_batch_floor >= 0
	if vestibule:
		# The collision core is also the mortar field. Batching its visual keeps the
		# collider exact while removing hundreds of per-block nodes per floor.
		_queue_vestibule_box("mortar", pos, size)
	else:
		var core := MeshInstance3D.new()
		core.name = "SolidMasonryCore"
		var core_mesh := BoxMesh.new()
		core_mesh.size = size
		core.mesh = core_mesh
		core.material_override = _cave_material(stone.darkened(0.20))
		body.add_child(core)
	var along_x: bool = size.x > size.z
	var length: float = maxf(size.x, size.z) - 0.18
	var thickness: float = minf(size.x, size.z)
	var brick_len: float = 4.8
	var columns: int = maxi(1, int(ceil(length / brick_len)))
	var rows: int = 4 if size.y > 6.0 else 2
	for side in [-1.0, 1.0]:
		for row in range(rows):
			var y: float = -size.y * 0.5 + (float(row) + 0.5) * size.y / float(rows)
			var offset: float = brick_len * 0.5 if row % 2 == 1 else 0.0
			for col in range(columns):
				var along: float = -length * 0.5 + (float(col) + 0.5) * length / float(columns) + offset
				if absf(along) > length * 0.5:
					continue
				var block_length: float = length / float(columns) - 0.045
				var relief: float = 0.12 + _decoration_randf_range(0.0, 0.08)
				var block_size := Vector3(block_length, size.y / float(rows) - 0.045, relief) if along_x else Vector3(relief, size.y / float(rows) - 0.045, block_length)
				var tint: Color = stone.lightened(_decoration_randf_range(0.015, 0.09)) if _decoration_randf() < 0.58 else stone.darkened(_decoration_randf_range(0.02, 0.08))
				var block_pos := Vector3(along, y, side * (thickness * 0.5 + relief * 0.5 - 0.025)) if along_x else Vector3(side * (thickness * 0.5 + relief * 0.5 - 0.025), y, along)
				if vestibule:
					var kind: String = "wet_basalt" if (row + col) % 3 == 0 else "dry_basalt"
					var wear: float = 0.82 + _decoration_randf_range(0.0, 0.22)
					_queue_vestibule_box(kind, pos + block_pos, block_size, Vector3.ZERO, Color(wear, wear, wear))
				else:
					var block := MeshInstance3D.new()
					var bm := BoxMesh.new()
					bm.size = block_size
					block.mesh = bm
					block.material_override = _cave_material(tint)
					block.position = block_pos
					body.add_child(block)
	# Raised stone pilasters break up long corridor walls and frame the masonry.
	for side in [-1.0, 1.0]:
		for pier_i in range(0, columns + 1, 4):
			var along: float = -length * 0.5 + float(pier_i) * length / float(columns)
			var pier_size := Vector3(0.34, size.y + 0.12, 0.24) if along_x else Vector3(0.24, size.y + 0.12, 0.34)
			var pier_pos := Vector3(along, 0, side * (thickness * 0.5 + 0.09)) if along_x else Vector3(side * (thickness * 0.5 + 0.09), 0, along)
			if vestibule:
				_queue_vestibule_box("limestone", pos + pier_pos, pier_size)
			else:
				var pier := MeshInstance3D.new()
				var pm := BoxMesh.new()
				pm.size = pier_size
				pier.mesh = pm
				pier.material_override = _cave_material(trim.darkened(0.06))
				pier.position = pier_pos
				body.add_child(pier)
	# A dark plinth and a pale cornice band give the wall a base and a roofline, so
	# the ashlar field no longer runs floor-to-ceiling as one flat slab.
	var plinth_size := Vector3(size.x + 0.16, 0.62, size.z + 0.16)
	var plinth_pos := Vector3(0, -size.y * 0.5 + 0.31, 0)
	if vestibule:
		_queue_vestibule_box("mortar", pos + plinth_pos, plinth_size)
	else:
		var plinth := MeshInstance3D.new()
		plinth.name = "WallBaseCourse"
		var plinth_mesh := BoxMesh.new()
		plinth_mesh.size = plinth_size
		plinth.mesh = plinth_mesh
		plinth.material_override = _cave_material(stone.darkened(0.34))
		plinth.position = plinth_pos
		body.add_child(plinth)
	var cornice_size := Vector3(size.x + 0.22, 0.36, size.z + 0.22)
	var cornice_pos := Vector3(0, size.y * 0.5 - 0.30, 0)
	if vestibule:
		_queue_vestibule_box("limestone", pos + cornice_pos, cornice_size)
	else:
		var cornice := MeshInstance3D.new()
		cornice.name = "WallCornice"
		var cornice_mesh := BoxMesh.new()
		cornice_mesh.size = cornice_size
		cornice.mesh = cornice_mesh
		cornice.material_override = _cave_material(trim.darkened(0.08))
		cornice.position = cornice_pos
		body.add_child(cornice)
	var shape := CollisionShape3D.new()
	var collision := BoxShape3D.new()
	collision.size = size
	shape.shape = collision
	body.add_child(shape)
	parent.add_child(body)

func _cave_material(color: Color) -> ShaderMaterial:
	var key: String = color.to_html(false)
	if _cave_materials.has(key):
		return _cave_materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/cave_rock.gdshader")
	mat.set_shader_parameter("base_tint", color)
	_cave_materials[key] = mat
	return mat

func _begin_vestibule_surfaces(floor_i: int) -> void:
	_vestibule_batch_floor = floor_i if _is_sunken_vestibule(floor_i) else -1
	_vestibule_batches.clear()

func _queue_vestibule_box(kind: String, pos: Vector3, size: Vector3, rotation: Vector3 = Vector3.ZERO, tint: Color = Color.WHITE) -> void:
	if _vestibule_batch_floor < 0:
		return
	if not _vestibule_batches.has(kind):
		_vestibule_batches[kind] = {"transforms": [], "colors": []}
	var batch: Dictionary = _vestibule_batches[kind]
	batch.transforms.append(Transform3D(Basis.from_euler(rotation).scaled(size), pos))
	batch.colors.append(tint)

func _flush_vestibule_batches(parent: Node3D) -> void:
	if _vestibule_batch_floor < 0:
		return
	for kind: String in _vestibule_batches.keys():
		var batch: Dictionary = _vestibule_batches[kind]
		var transforms: Array = batch["transforms"]
		if transforms.is_empty():
			continue
		var multi := MultiMeshInstance3D.new()
		multi.name = "VestibuleBatch_%s" % kind
		var mesh := BoxMesh.new()
		mesh.size = Vector3.ONE
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = transforms.size()
		for i in range(transforms.size()):
			mm.set_instance_transform(i, transforms[i])
			mm.set_instance_color(i, batch.colors[i])
		multi.multimesh = mm
		multi.material_override = DungeonFloorDressing.vestibule_surface_material(kind)
		multi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		parent.add_child(multi)
	_vestibule_batches.clear()
	_vestibule_batch_floor = -1

func _add_vestibule_part_batch(parent: Node3D, batch_name: String, kind: String, transforms: Array, mesh: Mesh) -> void:
	# Repeated clue sub-parts (strata bands, chain links, tally notches) render
	# from one MultiMeshInstance3D per metal. The batch stays a child of its own
	# story prop, so the clue keeps a single identifiable node and still costs a
	# single draw call instead of four.
	if transforms.is_empty():
		return
	var multi := MultiMeshInstance3D.new()
	multi.name = batch_name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	multi.multimesh = mm
	multi.material_override = DungeonFloorDressing.vestibule_surface_material(kind)
	multi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	parent.add_child(multi)

func _vestibule_part_box() -> BoxMesh:
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	return mesh

func _vestibule_part_torus() -> TorusMesh:
	var mesh := TorusMesh.new()
	mesh.inner_radius = 0.10
	mesh.outer_radius = 0.19
	mesh.rings = 16
	mesh.ring_segments = 6
	return mesh

func _add_cave_rock(parent: Node3D, pos: Vector3, scale_v: Vector3, color: Color) -> void:
	var rock := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radial_segments = 10
	mesh.rings = 7
	rock.mesh = mesh
	rock.scale = scale_v
	rock.position = pos
	rock.rotation = Vector3(_decoration_randf_range(-0.25, 0.25), _decoration_randf_range(0.0, TAU), _decoration_randf_range(-0.25, 0.25))
	rock.material_override = _cave_material(color)
	parent.add_child(rock)

func _add_stalagmite(parent: Node3D, pos: Vector3, height: float, color: Color, hanging: bool = false) -> void:
	var spike := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.025
	mesh.bottom_radius = 0.35 * height
	mesh.height = height
	mesh.radial_segments = 7
	spike.mesh = mesh
	spike.material_override = _cave_material(color)
	if hanging:
		spike.position = pos + Vector3(0, -height * 0.5, 0)
		spike.rotation.z = PI
		parent.add_child(spike)
		return
	var body := StaticBody3D.new()
	body.name = "StalagmiteBody"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	spike.position = Vector3(0, height * 0.5, 0)
	body.add_child(spike)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = clampf(0.35 * height, 0.25, 0.6)
	cyl.height = height * 0.9
	shape.shape = cyl
	shape.position.y = height * 0.45
	body.add_child(shape)
	parent.add_child(body)

func _add_cave_mushroom(parent: Node3D, pos: Vector3, glow: Color, size_v: float) -> void:
	var stem := MeshInstance3D.new()
	var stem_mesh := CylinderMesh.new()
	stem_mesh.top_radius = 0.075 * size_v
	stem_mesh.bottom_radius = 0.11 * size_v
	stem_mesh.height = 0.48 * size_v
	stem.mesh = stem_mesh
	var stem_mat := StandardMaterial3D.new()
	stem_mat.albedo_color = Color(0.48, 0.43, 0.32)
	stem_mat.roughness = 0.95
	stem.material_override = stem_mat
	stem.position = pos + Vector3(0, 0.24 * size_v, 0)
	parent.add_child(stem)
	var cap := MeshInstance3D.new()
	var cap_mesh := SphereMesh.new()
	cap_mesh.radial_segments = 14
	cap_mesh.rings = 8
	cap.mesh = cap_mesh
	cap.scale = Vector3(0.34, 0.18, 0.34) * size_v
	cap.position = pos + Vector3(0, 0.48 * size_v, 0)
	var cap_mat := StandardMaterial3D.new()
	cap_mat.albedo_color = glow.darkened(0.18)
	cap_mat.roughness = 0.7
	cap_mat.emission_enabled = true
	cap_mat.emission = glow
	cap_mat.emission_energy_multiplier = 0.55
	cap.material_override = cap_mat
	parent.add_child(cap)

func _add_broken_column(parent: Node3D, pos: Vector3, stone: Color, height: float) -> void:
	var shaft := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.34
	mesh.bottom_radius = 0.48
	mesh.height = height
	mesh.radial_segments = 10
	shaft.mesh = mesh
	shaft.material_override = _cave_material(stone)
	shaft.position = pos + Vector3(0, height * 0.5, 0)
	shaft.rotation.z = _decoration_randf_range(-0.12, 0.12)
	parent.add_child(shaft)
	var body := StaticBody3D.new()
	body.name = "BrokenColumnCollision"
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos + Vector3(0, height * 0.5, 0)
	var shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.42
	cyl.height = height
	shape.shape = cyl
	body.add_child(shape)
	parent.add_child(body)
	_add_cave_rock(parent, pos + Vector3(_decoration_randf_range(-0.3, 0.3), height + 0.1, _decoration_randf_range(-0.3, 0.3)), Vector3(0.65, 0.28, 0.62), stone.lightened(0.08))

func _add_root_cluster(parent: Node3D, pos: Vector3, color: Color) -> void:
	for i in range(3):
		var root := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.045
		mesh.bottom_radius = 0.20 + float(i) * 0.035
		mesh.height = _decoration_randf_range(3.0, 5.0)
		mesh.radial_segments = 8
		root.mesh = mesh
		root.material_override = _cave_material(color)
		root.position = pos + Vector3(_decoration_randf_range(-0.8, 0.8), 1.0, _decoration_randf_range(-0.8, 0.8))
		root.rotation = Vector3(_decoration_randf_range(-0.18, 0.18), _decoration_randf_range(0.0, TAU), _decoration_randf_range(-0.65, 0.65))
		parent.add_child(root)

func _add_water_pool(parent: Node3D, pos: Vector3, tint: Color) -> void:
	var water := MeshInstance3D.new()
	var mesh := PlaneMesh.new()
	mesh.size = Vector2(3.8, 2.7)
	water.mesh = mesh
	water.position = pos + Vector3(0, 0.38, 0)
	water.rotation.y = _decoration_randf_range(-0.4, 0.4)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.68)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.metallic = 0.18
	mat.roughness = 0.16
	mat.emission_enabled = true
	mat.emission = tint.darkened(0.45)
	mat.emission_energy_multiplier = 0.18
	water.material_override = DungeonFloorDressing.vestibule_surface_material("depth_water") if _vestibule_batch_floor >= 0 else mat
	parent.add_child(water)

func _add_biome_detail(room: Node3D, floor_i: int, cells: Array[Vector2i], glow: Color, stone: Color, accent: Color) -> void:
	var band: int = int(floor_i / 10)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 32771
	for cell in cells:
		if cell == MAZE_START or cell == MAZE_GOAL or (_is_sunken_vestibule(floor_i) and cell == SUNKEN_CAUSEWAY_CELL) or (_build_stage_a and _cell_is_open(cell)) or rng.randf() > 0.85:
			continue
		var center := _maze_cell_position(cell)
		for cluster_i in range(2 if rng.randf() < 0.45 else 1):
			var side_pos := center
			var edge: int = rng.randi_range(0, 3)
			if edge == 0:
				side_pos += Vector3(-3.7, 0.0, rng.randf_range(-3.0, 3.0))
			elif edge == 1:
				side_pos += Vector3(3.7, 0.0, rng.randf_range(-3.0, 3.0))
			elif edge == 2:
				side_pos += Vector3(rng.randf_range(-3.0, 3.0), 0.0, -3.7)
			else:
				side_pos += Vector3(rng.randf_range(-3.0, 3.0), 0.0, 3.7)
			match band:
				0:
					if rng.randf() < 0.52:
						_add_root_cluster(room, side_pos, accent.darkened(0.08))
						if rng.randf() < 0.62:
							_add_water_pool(room, side_pos + Vector3(0.65, 0.0, 0.35), glow)
					else:
						_add_cave_rock(room, side_pos, Vector3(rng.randf_range(0.5, 1.2), rng.randf_range(0.25, 0.65), rng.randf_range(0.45, 1.0)), stone.darkened(0.08))
						if rng.randf() < 0.35:
							_add_cave_mushroom(room, side_pos + Vector3(0.5, 0.0, 0.4), glow, rng.randf_range(0.5, 0.9))
				1:
					for i in range(rng.randi_range(2, 4)):
						_add_cave_mushroom(room, side_pos + Vector3(rng.randf_range(-1.2, 1.2), 0.0, rng.randf_range(-1.2, 1.2)), glow, rng.randf_range(0.65, 1.25))
					_add_cave_rock(room, side_pos + Vector3(0, 0.15, 0), Vector3(1.0, 0.22, 0.8), accent.darkened(0.2))
				7:
					_add_root_cluster(room, side_pos + Vector3(0, 0.0, 0), accent)
					_add_cave_mushroom(room, side_pos + Vector3(0.8, 0.0, 0.4), glow, rng.randf_range(0.8, 1.3))
				2, 4, 8:
					for i in range(rng.randi_range(1, 3)):
						_add_stalagmite(room, side_pos + Vector3(rng.randf_range(-1.1, 1.1), 0.0, rng.randf_range(-1.1, 1.1)), rng.randf_range(1.0, 2.6), glow.darkened(0.25))
				3:
					_add_broken_column(room, side_pos, stone.darkened(0.12), rng.randf_range(1.8, 3.2))
					_add_cave_rock(room, side_pos + Vector3(0, 0.15, 0), Vector3(1.1, 0.7, 0.9), stone.darkened(0.12))
				6:
					if rng.randf() < 0.82:
						_add_water_pool(room, side_pos, glow)
					_add_cave_rock(room, side_pos + Vector3(0, 0.12, 0), Vector3(1.0, 0.35, 0.8), stone)
				5:
					for i in range(rng.randi_range(1, 2)):
						_add_stalagmite(room, side_pos + Vector3(rng.randf_range(-1.0, 1.0), 0.0, rng.randf_range(-1.0, 1.0)), rng.randf_range(1.1, 2.2), Color(0.65, 0.8, 0.9), false)
					_add_cave_rock(room, side_pos, Vector3(0.8, 0.35, 0.8), stone)
				9:
					_add_broken_column(room, side_pos, accent.darkened(0.22), rng.randf_range(2.6, 4.0))
					_add_cave_rock(room, side_pos, Vector3(1.2, 0.5, 1.0), accent.darkened(0.25))
					if rng.randf() < 0.4:
						_add_stalagmite(room, side_pos + Vector3(0, 0.0, 0), rng.randf_range(1.5, 3.0), glow.darkened(0.2))

func _build_broken_causeway(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	var causeway := Node3D.new()
	causeway.name = "BrokenCauseway"
	causeway.position = _maze_cell_position(SUNKEN_CAUSEWAY_CELL)
	causeway.set_meta("signature_room", "sunken_vestibule")
	causeway.set_meta("water_rule", "wading")
	causeway.set_meta("floor", floor_i)
	causeway.add_to_group("dungeon_signature")
	room.add_child(causeway)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 61549
	var water_y: float = 0.42
	var west_water := _add_black_water(causeway, Vector3(-4.45, water_y, 0.0), Vector2(5.9, 14.6), glow)
	west_water.name = "BlackWaterBankWest"
	_add_water_zone(causeway, Vector3(-4.45, 0.95, 0.0), Vector2(5.9, 14.6), floor_i)
	var east_water := _add_black_water(causeway, Vector3(4.45, water_y, 0.0), Vector2(5.9, 14.6), glow)
	east_water.name = "BlackWaterBankEast"
	_add_water_zone(causeway, Vector3(4.45, 0.95, 0.0), Vector2(5.9, 14.6), floor_i)
	var deck := Node3D.new()
	deck.name = "CausewayDeck"
	causeway.add_child(deck)
	var broken_spans: Array[int] = [1, 5]
	for slab_i in range(8):
		var slab_z: float = -6.3 + float(slab_i) * 1.8
		if slab_i in broken_spans:
			var gap_surface := _add_black_water(causeway, Vector3(0.0, water_y, slab_z), Vector2(2.6, 1.8), glow)
			gap_surface.name = "BlackWaterGap_%02d" % slab_i
			_add_water_zone(causeway, Vector3(0.0, 0.95, slab_z), Vector2(2.6, 1.8), floor_i)
			continue
		var slab_length: float = rng.randf_range(1.45, 1.7)
		var slab := _make_box(deck, "CausewaySlab_%02d" % slab_i, Vector3(rng.randf_range(-0.08, 0.08), 0.43, slab_z), Vector3(2.5, 0.12, slab_length), trim.lightened(rng.randf_range(0.02, 0.12)))
		slab.rotation.y = rng.randf_range(-0.045, 0.045)
		if rng.randf() < 0.62:
			_make_box(deck, "CausewayMoss_%02d" % slab_i, Vector3(rng.randf_range(0.72, 1.0), 0.51, slab_z + rng.randf_range(-0.25, 0.25)), Vector3(0.5, 0.045, slab_length * 0.82), accent.lightened(rng.randf_range(0.0, 0.08)))
	for side in [-1.0, 1.0]:
		for pier_i in range(4):
			var pier_z: float = -5.4 + float(pier_i) * 3.6
			if rng.randf() < 0.72:
				_add_broken_column(causeway, Vector3(side * 6.55, 0.35, pier_z), stone.darkened(0.12), rng.randf_range(1.35, 2.75))
			else:
				_add_cave_rock(causeway, Vector3(side * 6.55, 0.52, pier_z), Vector3(1.0, 0.55, 0.9), stone.darkened(0.1))
		_add_root_cluster(causeway, Vector3(side * 6.3, 0.0, -6.7), accent.darkened(0.12))
		_add_root_cluster(causeway, Vector3(side * 6.4, 0.0, 6.5), trim.darkened(0.22))
		_add_crystal(causeway, Vector3(side * 7.05, 0.36, -6.4), glow, 0.62)
		_add_crystal(causeway, Vector3(side * 7.05, 0.36, 6.4), glow, 0.62)
		var sheen := OmniLight3D.new()
		sheen.name = "CausewaySheen"
		sheen.light_color = glow.lerp(Color(0.34, 0.68, 0.72), 0.55)
		sheen.position = Vector3(side * 5.4, 1.25, 0.0)
		causeway.add_child(sheen)
		_configure_dungeon_light(sheen, 0.72, 9.5, false)
	var fill := OmniLight3D.new()
	fill.name = "CausewayGlow"
	fill.light_color = glow.lerp(Color(0.42, 0.72, 0.76), 0.35)
	fill.position = Vector3(0.0, 3.2, 0.0)
	causeway.add_child(fill)
	_configure_dungeon_light(fill, 0.9, 11.5, false)
	var label := Label3D.new()
	label.name = "CausewayTitle"
	label.text = "THE BROKEN CAUSEWAY\nKEEP TO THE STONES"
	label.font_size = 24
	label.position = Vector3(0.0, 6.7, -7.0)
	label.modulate = glow.lightened(0.24)
	label.outline_size = 6
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	causeway.add_child(label)
	var critter_script: Script = load("res://entities/dungeon_critter.gd")
	for mote_i in range(6):
		var angle: float = TAU * float(mote_i) / 6.0 + rng.randf_range(-0.2, 0.2)
		_spawn_critter(causeway, critter_script, "moth", floor_i, Vector3(cos(angle) * rng.randf_range(2.8, 5.6), rng.randf_range(1.1, 2.4), sin(angle) * rng.randf_range(2.8, 5.6)), 1.7, stone.darkened(0.2), glow)

func _add_black_water(parent: Node3D, pos: Vector3, size: Vector2, glow: Color) -> MeshInstance3D:
	var water := MeshInstance3D.new()
	water.name = "BlackWaterSurface"
	var mesh := PlaneMesh.new()
	mesh.size = size
	water.mesh = mesh
	var material := ShaderMaterial.new()
	material.shader = load("res://shaders/dungeon_pool.gdshader")
	material.set_shader_parameter("sheen_color", Color(0.055, 0.11, 0.12).lerp(glow, 0.2))
	water.material_override = material
	water.position = pos
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(water)
	return water

func _add_water_zone(parent: Node3D, pos: Vector3, size: Vector2, floor_i: int) -> void:
	var zone := Area3D.new()
	zone.name = "BlackWaterPool"
	zone.position = pos
	zone.set_script(load("res://entities/dungeon_water_zone.gd"))
	zone.set("zone_name", "Black water")
	zone.set("slow_factor", 0.58)
	zone.set("damage", 3.5 + float(floor_i) * 0.12)
	zone.set("cooldown", 3.0)
	var collision := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(size.x, 1.8, size.y)
	collision.shape = shape
	zone.add_child(collision)
	parent.add_child(zone)

func _add_civilization_monument(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	# A distinct focal artifact in every ten-floor civilization band. The geometry
	# is deliberately placed beside the central route, leaving maze navigation clear.
	var band := clampi(int(floor_i / 10), 0, 9)
	var center := _maze_cell_position(Vector2i(MAZE_CENTER, MAZE_CENTER)) + Vector3(-5.2, 0.0, -4.6)
	match band:
		0: # Gilded Concord: oath pillar and bronze foundation.
			_add_pillar(room, center, stone, trim)
			_make_box(room, "ConcordOathPlaque", center + Vector3(0, 2.0, -0.58), Vector3(0.72, 1.15, 0.10), accent.lightened(0.2), true)
		1: # Verdant Choir: living roots and fungal memory.
			_add_root_cluster(room, center, accent)
			_add_cave_mushroom(room, center + Vector3(1.0, 0.0, 0.8), glow, 1.4)
		2: # Prism Enclave: refractive crystal altar.
			_add_crystal(room, center, glow, 1.9)
			_add_crystal(room, center + Vector3(0.9, 0.0, 0.4), accent, 0.85)
		3: # Sepulchral Court: royal memorial slab.
			_make_box(room, "SepulchralMemorial", center + Vector3(0, 1.25, 0), Vector3(1.35, 2.5, 0.48), stone.lightened(0.12))
			_make_box(room, "CourtCrest", center + Vector3(0, 2.0, -0.27), Vector3(0.52, 0.52, 0.08), trim, true)
		4: # Cinder Dominion: broken forge column with ember core.
			_add_broken_column(room, center, stone, 3.6)
			_add_crystal(room, center + Vector3(0.0, 0.0, 0.7), glow, 0.8)
		5: # Glacial Monastery: hanging ice teeth and a frost marker.
			_add_stalagmite(room, center + Vector3(0, 5.0, 0), 2.7, glow, true)
			_add_crystal(room, center, accent, 1.15)
		6: # Thalassian Crown: tidal pool and coral marker.
			_add_water_pool(room, center, glow)
			_add_cave_mushroom(room, center + Vector3(1.1, 0.0, 0.5), accent, 1.0)
		7: # Worldroot Communion: grown rather than quarried architecture.
			_add_root_cluster(room, center, trim)
			_add_root_cluster(room, center + Vector3(1.4, 0.0, 0.4), accent)
		8: # Starless Court: dark monolith with a void-lit seal.
			_make_box(room, "StarlessObelisk", center + Vector3(0, 2.0, 0), Vector3(0.8, 4.0, 0.8), stone.darkened(0.35))
			_make_box(room, "VoidSeal", center + Vector3(0, 2.1, -0.43), Vector3(0.34, 1.2, 0.06), glow, true)
		9: # Astral Archive: small orrery and star markers.
			var orrery := MeshInstance3D.new()
			var ring := TorusMesh.new()
			ring.inner_radius = 0.72
			ring.outer_radius = 0.82
			orrery.mesh = ring
			var ring_mat := StandardMaterial3D.new()
			ring_mat.albedo_color = trim
			ring_mat.metallic = 0.78
			ring_mat.roughness = 0.24
			orrery.material_override = ring_mat
			orrery.position = center + Vector3(0, 2.0, 0)
			orrery.rotation.x = PI * 0.5
			room.add_child(orrery)
			_add_crystal(room, center, glow, 0.7)

func _build_room_mesh(room: Node3D, floor_i: int) -> void:
	var palette: Dictionary = _floor_palette(floor_i)
	var stone: Color = palette["stone"]
	var trim: Color = palette["trim"]
	var glow: Color = palette["glow"]
	var accent: Color = palette["accent"]
	# One seeded detail stream per floor. Every decorative jitter below (masonry
	# relief, crystal tilt, root drift, rubble yaw) draws from here instead of the
	# global RNG, so a rebuilt floor is identical while live world events stay free.
	_build_stage_a = _is_sunken_vestibule(floor_i)
	if _build_stage_a:
		_detail_rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 187711
	_spawn_serials[floor_i] = 0
	_generate_maze(floor_i)
	_begin_vestibule_surfaces(floor_i)
	var span: float = MAZE_GRID * MAZE_CELL
	# One continuous stone foundation beneath the sprawling 13x13 underground city.
	var floor_body := StaticBody3D.new()
	floor_body.name = "LabyrinthFloorCollision"
	floor_body.collision_layer = Constants.LAYER_WORLD
	floor_body.collision_mask = 0
	var floor_mesh := MeshInstance3D.new()
	var floor_box := BoxMesh.new()
	floor_box.size = Vector3(span, 0.6, span)
	floor_mesh.mesh = floor_box
	var floor_mat := StandardMaterial3D.new()
	floor_mat.albedo_color = stone.darkened(0.16)
	floor_mat.roughness = 1.0
	floor_mesh.material_override = DungeonFloorDressing.vestibule_surface_material("mortar") if _is_sunken_vestibule(floor_i) else floor_mat
	floor_body.add_child(floor_mesh)
	var floor_shape := CollisionShape3D.new()
	var floor_collision := BoxShape3D.new()
	floor_collision.size = Vector3(span, 0.6, span)
	floor_shape.shape = floor_collision
	floor_body.add_child(floor_shape)
	room.add_child(floor_body)
	# Uneven worn slabs sit in the natural stone floor; slight overlaps hide a
	# checkerboard grid and make the floor read as carved bedrock and old paving.
	var floor_rng := RandomNumberGenerator.new()
	floor_rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 19391
	for x in range(MAZE_GRID):
		for z in range(MAZE_GRID):
			var center := _maze_cell_position(Vector2i(x, z))
			# Four cut-stone pavers per cell, with visible joints and worn edges.
			for px in range(2):
				for pz in range(2):
					var slab_size := Vector3(MAZE_CELL * 0.48, 0.10, MAZE_CELL * 0.48)
					var slab_tint: Color = stone.lightened(floor_rng.randf_range(0.015, 0.07)) if floor_rng.randf() < 0.55 else stone.darkened(floor_rng.randf_range(0.015, 0.06))
					var slab_pos := center + Vector3((float(px) - 0.5) * MAZE_CELL * 0.5, 0.30, (float(pz) - 0.5) * MAZE_CELL * 0.5)
					var slab_yaw: float = floor_rng.randf_range(-0.015, 0.015)
					if _is_sunken_vestibule(floor_i):
						var wet: bool = (x * 5 + z * 3 + px * 7 + pz) % 4 == 0
						var wear: float = 0.86 + floor_rng.randf_range(0.0, 0.18)
						_queue_vestibule_box("wet_basalt" if wet else "dry_basalt", slab_pos, slab_size, Vector3(0, slab_yaw, 0), Color(wear, wear, wear))
					else:
						var slab := MeshInstance3D.new()
						var slab_mesh := BoxMesh.new()
						slab_mesh.size = slab_size
						slab.mesh = slab_mesh
						slab.material_override = _cave_material(slab_tint)
						slab.position = slab_pos
						slab.rotation.y = slab_yaw
						room.add_child(slab)
	# Build outer perimeter and every closed internal edge. Open DFS links become doorways.
	for z in range(MAZE_GRID):
		for x in range(MAZE_GRID):
			var c := Vector2i(x, z)
			var center := _maze_cell_position(c)
			# Emit each shared wall exactly once. The previous left/right and up/down
			# checks duplicated every sealed internal edge and stacked collision bodies.
			# Walls run tall enough to meet the sealed ceiling overhead.
			if x == 0:
				_add_maze_wall(room, center + Vector3(-MAZE_CELL * 0.5, 4.2, 0), Vector3(0.8, 8.4, MAZE_CELL + 0.8), stone, trim)
			if z == 0:
				_add_maze_wall(room, center + Vector3(0, 4.2, -MAZE_CELL * 0.5), Vector3(MAZE_CELL + 0.8, 8.4, 0.8), stone, trim)
			if x == MAZE_GRID - 1 or not _maze_has_link(c, c + Vector2i.RIGHT):
				_add_maze_wall(room, center + Vector3(MAZE_CELL * 0.5, 4.2, 0), Vector3(0.8, 8.4, MAZE_CELL + 0.8), stone, trim)
			if z == MAZE_GRID - 1 or not _maze_has_link(c, c + Vector2i.DOWN):
				_add_maze_wall(room, center + Vector3(0, 4.2, MAZE_CELL * 0.5), Vector3(MAZE_CELL + 0.8, 8.4, 0.8), stone, trim)
	# Portal frames turn the open cell links into doorways instead of screens.
	_add_passage_doors(room, floor_i, stone, trim)
	_build_arena_hallway(room, stone, trim, glow)
	# The floor is a slab of architecture suspended in open air: a lattice of
	# light seals it overhead, a curtain of light closes its rim, and a slow
	# cloud sea hides the drop below.
	DungeonFloorDressing.build_floor_envelope(room, span, stone, trim, glow)
	DungeonFloorDressing.build_cloud_sea(room, span, glow)
	# Walled chambers with working doors turn the open maze into a city.
	_build_chamber_doors(room, floor_i, stone, trim, glow)
	# Low tunnelled ceiling over every corridor: the maze now alternates between
	# cramped passage and tall plaza instead of reading as one empty box.
	_add_corridor_ceilings(room, floor_i, stone, trim, glow)
	# Landmark chambers, columns, torches and crystals make navigation readable.
	for c in _maze_cells:
		var center := _maze_cell_position(c)
		if (c.x * 3 + c.y * 5 + floor_i) % 3 == 0:
			_add_torch(room, center + Vector3(-4.25, 2.0, 0), glow)
		# A small deterministic number of shadowless fill sources lift the outer
		# passages without turning the entire 13x13 floor into flat ambient light.
		if (c.x * 11 + c.y * 7 + floor_i * 3) % 6 == 0 and c != MAZE_START and c != MAZE_GOAL:
			_add_corridor_fill_light(room, center + Vector3(0, 2.6, 0), glow)
		if (c.x + c.y * 2 + floor_i) % 7 == 0 and c != MAZE_START and c != MAZE_GOAL:
			_add_crystal(room, center + Vector3(3.5, 0.3, 3.5), glow, 0.75)
	# Entrance and boss chamber receive distinctive stonework.
	for side in [-1.0, 1.0]:
		_add_pillar(room, _maze_cell_position(MAZE_START) + Vector3(side * 3.6, 0, 3.4), trim.darkened(0.15), trim)
		_add_pillar(room, _maze_cell_position(MAZE_GOAL) + Vector3(side * 4.4, 0, -6.2), trim.darkened(0.15), trim)
	_add_dungeon_archway(room, _maze_cell_position(MAZE_START) + Vector3(0, 0, 3.6), stone, trim, glow, "DESCENT")
	_add_dungeon_archway(room, _boss_arena_center() + Vector3(0, 0, -MAZE_CELL * 1.5), stone, trim, glow, "WARDEN GATE")
	_add_civilization_monument(room, floor_i, stone, trim, glow, accent)
	# Every floor is lit by its own underground sources, never by the overworld sun.
	var ambient := OmniLight3D.new()
	ambient.name = "FloorAmbientGlow"
	ambient.light_color = glow
	ambient.position = Vector3(0, 3.8, 0)
	room.add_child(ambient)
	# Stage A brightens only the vestibule; deeper bands keep the original
	# wide, shadow-casting ambient rig.
	_configure_dungeon_light(ambient, 0.55 if _build_stage_a else 0.30, 72.0 if _build_stage_a else 24.0, not _build_stage_a)
	_add_floor_weather(room, floor_i, glow, stone)
	# Natural formations and biome-specific life turn each ten-floor region into
	# a distinct underground ecosystem rather than a recoloured stone box.
	_add_biome_detail(room, floor_i, _maze_cells, glow, stone, accent)
	_add_corridor_dressing(room, floor_i, stone, trim, glow, accent)
	_add_civilization_architecture(room, floor_i, stone, trim, glow, accent)
	_add_civilization_remnants(room, floor_i, stone, trim, glow, accent)
	_add_vestibule_inscriptions(room, floor_i, stone, trim, glow, accent)
	var central_hall := _central_hall_center()
	_add_boss_arena_dressing(room, floor_i, stone, trim, glow)
	# Vault ribs spring from the piers and meet the coffered ceiling overhead.
	for rib_i in range(3):
		var rib_offset: float = (float(rib_i) - 1.0) * 15.0
		_add_vault_arch(room, central_hall + Vector3(0, 0, rib_offset), 44.0, 4.4, 3.95, trim.lightened(0.08))
		_add_vault_arch(room, _boss_arena_center() + Vector3(0, 0, rib_offset), 44.0, 4.4, 3.95, trim.lightened(0.08))
	# A few deliberately placed civic frames punctuate longer corridors.
	var framed_passages: int = 0
	for cell in _maze_cells:
		if framed_passages >= 14:
			break
		for direction in [Vector2i.RIGHT, Vector2i.DOWN]:
			if not _maze_has_link(cell, cell + direction):
				continue
			if cell.x >= MAZE_CENTER - 2 and cell.x <= MAZE_CENTER + 2 and cell.y >= MAZE_CENTER - 2 and cell.y <= MAZE_CENTER + 2:
				continue
			if (cell.x * 13 + cell.y * 7 + floor_i) % 3 != 0:
				continue
			var passage_center: Vector3 = (_maze_cell_position(cell) + _maze_cell_position(cell + direction)) * 0.5
			_add_passage_frame(room, passage_center, PI * 0.5 if direction == Vector2i.RIGHT else 0.0, stone, trim, glow)
			framed_passages += 1
	# The floor is sealed by light overhead, so nothing hangs from a cavern roof
	# any more; the ceiling is the lattice itself.
	_add_ceiling_dressing(room, floor_i, trim, glow)
	# Add engraved-looking borders and inset rune markers to selected flagstones.
	for c in _maze_cells:
		var center: Vector3 = _maze_cell_position(c)
		if (c.x * 7 + c.y * 3 + floor_i) % 6 == 0 and c != MAZE_START and c != MAZE_GOAL:
			if _build_stage_a:
				var rune_mat := StandardMaterial3D.new()
				rune_mat.albedo_color = glow.darkened(0.45)
				rune_mat.roughness = 0.88
				rune_mat.emission_enabled = true
				rune_mat.emission = glow.darkened(0.2)
				# Engraved seams catch a little light; they are not lane markings.
				rune_mat.emission_energy_multiplier = 0.16
				var rune_bar := _make_box(room, "FloorRune", center + Vector3(0, 0.326, 0), Vector3(1.0, 0.018, 0.09), glow.darkened(0.45), false)
				rune_bar.material_override = rune_mat
				var rune_cross := _make_box(room, "FloorRuneCross", center + Vector3(0, 0.327, 0), Vector3(0.09, 0.02, 1.0), glow.darkened(0.45), false)
				rune_cross.material_override = rune_mat
			else:
				_make_box(room, "FloorRune", center + Vector3(0, 0.326, 0), Vector3(1.0, 0.018, 0.12), glow.darkened(0.2), true)
				_make_box(room, "FloorRuneCross", center + Vector3(0, 0.327, 0), Vector3(0.12, 0.02, 1.0), glow.darkened(0.2), true)
		if (c.x * 11 + c.y * 5 + floor_i) % 3 == 0:
			# Low rubble clusters sit against the walls, outside the main walking line.
			for r in range(3):
				var debris := MeshInstance3D.new()
				var rock := SphereMesh.new()
				rock.radius = 0.22 + 0.08 * float(r)
				rock.height = rock.radius * 1.4
				debris.mesh = rock
				var rubble_mat := StandardMaterial3D.new()
				rubble_mat.albedo_color = stone.darkened(0.05 + 0.06 * float(r))
				rubble_mat.roughness = 1.0
				debris.material_override = rubble_mat
				debris.position = center + Vector3(4.05 + float(r) * 0.18, 0.48, -3.8 + float(r) * 0.2)
				debris.scale = Vector3(1.2, 0.65, 0.9)
				debris.rotation.y = _decoration_randf_range(-0.8, 0.8)
				room.add_child(debris)
	# Floor-specific atmospheric fog is local to the chamber, not the overworld.
	var dust := GPUParticles3D.new()
	dust.name = "FloatingDungeonDust"
	dust.amount = 90
	dust.lifetime = 8.0
	dust.position = Vector3(0, 2.4, 0)
	var particle_mesh := SphereMesh.new()
	particle_mesh.radius = 0.025
	particle_mesh.height = 0.05
	var particle_mat := StandardMaterial3D.new()
	particle_mat.albedo_color = glow.lightened(0.35)
	particle_mat.emission_enabled = true
	particle_mat.emission = glow
	particle_mat.emission_energy_multiplier = 0.35
	dust.draw_pass_1 = particle_mesh
	dust.material_override = particle_mat
	var process_mat := ParticleProcessMaterial.new()
	process_mat.direction = Vector3(0.1, 0.3, 0.0)
	process_mat.spread = 180.0
	process_mat.initial_velocity_min = 0.03
	process_mat.initial_velocity_max = 0.16
	process_mat.gravity = Vector3(0, 0.015, 0)
	process_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process_mat.emission_box_extents = Vector3(span * 0.47, 2.0, span * 0.47)
	dust.process_material = process_mat
	room.add_child(dust)
	# Floor title and descent gate are at the end of the maze, beside the boss.
	var sign := Label3D.new()
	sign.text = "FLOOR %03d  |  %s" % [floor_i + 1, str(palette["name"])]
	sign.font_size = 30
	sign.position = _maze_cell_position(MAZE_GOAL) + Vector3(0, 7.6, -8.0)
	sign.modulate = glow
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	room.add_child(sign)
	# The way down: a ramp climbs to a landing in front of the lit descent gate.
	var stair := DungeonFloorDressing.build_stair_chamber(room, _maze_cell_position(MAZE_GOAL) + Vector3(3.5, 0, 0.5), stone, trim, glow, "DESCENT  ·  FLOOR %03d" % (floor_i + 2))
	stair.rotation.y = PI * 0.5
	var pad := Area3D.new()
	pad.name = "FloorExit"
	pad.position = _maze_cell_position(MAZE_GOAL) + Vector3(-1.2, 2.92, 0.5)
	pad.add_to_group("interactable")
	pad.set_meta("interact_range", 3.4)
	pad.set_meta("floor", floor_i)
	var pm := MeshInstance3D.new()
	var pmesh := CylinderMesh.new()
	pmesh.top_radius = 1.35
	pmesh.bottom_radius = 1.35
	pmesh.height = 0.18
	pm.mesh = pmesh
	var pmat := StandardMaterial3D.new()
	pmat.albedo_color = glow
	pmat.emission_enabled = true
	pmat.emission = glow
	pmat.emission_energy_multiplier = 1.8
	pm.material_override = pmat
	pad.add_child(pm)
	var pl := Label3D.new()
	pl.text = "TELEPORT GATE"
	pl.font_size = 28
	pl.position.y = 0.9
	pl.modulate = glow
	pl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pad.add_child(pl)
	pad.set_script(load("res://entities/dungeon_pad.gd"))
	pad.set("interact_range", 3.4)
	room.add_child(pad)
	# The guardian's core hangs over the raid arena and tracks the boss.
	DungeonFloorDressing.build_guardian_crystal(room, _boss_arena_center(), glow)
	_build_safe_zone(room, floor_i, stone, trim, glow)
	# The landing plaza doubles as the expedition camp, and the forum ring hosts
	# the floor's opt-in party trial: both are the fixed social anchors of a floor.
	_build_wayfarer_camp(room, floor_i, stone, trim, glow, accent)
	_build_trial_ring(room, floor_i, stone, trim, glow)
	_build_camp_people(room, floor_i)
	_build_ambient_life(room, floor_i)
	if _is_sunken_vestibule(floor_i):
		_build_broken_causeway(room, floor_i, stone, trim, glow, accent)
	if floor_i == SUNKEN_VESTIBULE_FLOORS - 1:
		_build_wayfarers_rest(room, floor_i, stone, trim, glow, accent)
	_flush_vestibule_batches(room)
	for scratch in _scratch_dress_parents:
		if is_instance_valid(scratch):
			scratch.free()
	_scratch_dress_parents.clear()
	_build_stage_a = false

func _ward_inlay_material(color: Color) -> StandardMaterial3D:
	# The floor ward is enamel set into the paving. Unlike the gate veil it is
	# lit like stone, so it darkens with distance instead of reading as neon.
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, 0.62)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.34
	mat.metallic = 0.12
	mat.emission_enabled = true
	mat.emission = color.darkened(0.22)
	mat.emission_energy_multiplier = 0.06
	return mat

func _ward_material(color: Color, alpha: float, energy: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	return mat

func _build_safe_zone(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color) -> void:
	# An Aincrad-style sanctuary on the arrival cell: pale ward ring, a gate that
	# offers leave-or-descend, and a quiet pocket monsters never spawn into.
	var center: Vector3 = _maze_cell_position(MAZE_START)
	var safe := Node3D.new()
	safe.name = "SafeZone"
	room.add_child(safe)
	# Sea-glass, not signal green: the ward is a marker, not a light show.
	var ward := Color(0.52, 0.82, 0.70) if _build_stage_a else Color(0.42, 0.93, 0.78)
	var ring := MeshInstance3D.new()
	ring.name = "SafeWardRing"
	var ring_mesh := TorusMesh.new()
	# A 0.28 m torus spanning fourteen metres read as a glowing racetrack. The
	# sanctuary edge is an inlaid line: thin, quiet, still legible from the gate.
	ring_mesh.inner_radius = SAFE_ZONE_RADIUS - 0.10 if _build_stage_a else SAFE_ZONE_RADIUS - 0.34
	ring_mesh.outer_radius = SAFE_ZONE_RADIUS - 0.02 if _build_stage_a else SAFE_ZONE_RADIUS - 0.06
	ring.mesh = ring_mesh
	ring.material_override = _ward_inlay_material(ward) if _build_stage_a else _ward_material(ward, 0.55, 1.1)
	ring.position = center + Vector3(0, 0.46, 0)
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	safe.add_child(ring)
	# The arrival cell already carries a gold floor medallion; a second ward line
	# hugs its rim so the sanctuary edge reads clearly on every floor band.
	var inner_ring := MeshInstance3D.new()
	inner_ring.name = "SafeWardInnerRing"
	var inner_mesh := TorusMesh.new()
	inner_mesh.inner_radius = 4.86 if _build_stage_a else 4.72
	inner_mesh.outer_radius = 4.92 if _build_stage_a else 4.96
	inner_ring.mesh = inner_mesh
	inner_ring.material_override = _ward_inlay_material(ward) if _build_stage_a else _ward_material(ward, 0.7, 1.4)
	inner_ring.position = center + Vector3(0, 0.45, 0)
	inner_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	safe.add_child(inner_ring)
	# The arch faces the arrival point so every descent lands in view of the gate.
	var gate_pos: Vector3 = center + Vector3(0, 0, -5.2)
	for side in [-1.0, 1.0]:
		_make_box(safe, "TeleportPier", gate_pos + Vector3(side * 2.4, 2.3, 0), Vector3(0.85, 4.6, 0.85), stone.lightened(0.06))
		_make_box(safe, "TeleportPierCollar", gate_pos + Vector3(side * 2.4, 0.45, 0), Vector3(1.15, 0.9, 1.15), trim)
		var edge := _make_box(safe, "TeleportVeilEdge", gate_pos + Vector3(side * 2.0, 2.45, 0), Vector3(0.12, 4.1, 0.12), ward, true)
		edge.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_make_box(safe, "TeleportLintel", gate_pos + Vector3(0, 4.85, 0), Vector3(5.65, 0.85, 0.95), trim)
	var veil := MeshInstance3D.new()
	veil.name = "TeleportVeil"
	var veil_mesh := QuadMesh.new()
	veil_mesh.size = Vector2(3.95, 4.1)
	veil.mesh = veil_mesh
	veil.material_override = _ward_material(ward, 0.26, 0.9)
	veil.position = gate_pos + Vector3(0, 2.45, 0)
	veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	safe.add_child(veil)
	var light := OmniLight3D.new()
	light.light_color = ward
	light.light_energy = 1.2 if _build_stage_a else 1.8
	light.omni_range = 11.0 if _build_stage_a else 12.0
	light.position = gate_pos + Vector3(0, 2.7, 1.2)
	safe.add_child(light)
	var label := Label3D.new()
	label.text = "SAFE ZONE  ·  TELEPORT GATE"
	label.font_size = 34
	label.position = gate_pos + Vector3(0, 5.9, 0)
	label.modulate = ward
	label.outline_size = 8
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	safe.add_child(label)
	# Flanking torches and wall banners dress the arrival room itself; this cell is
	# skipped by the corridor pass, so without them the gate backdrop stays blank.
	for side in [-1.0, 1.0]:
		_add_torch(safe, gate_pos + Vector3(side * 3.7, 2.2, 0.9), glow)
		DungeonFloorDressing.build_banner(safe, center + Vector3(side * 3.2, 3.55, -7.45), Vector3(0, 0, -1), trim.darkened(0.2), glow)
		DungeonFloorDressing.build_sconce(safe, center + Vector3(side * 6.1, 2.45, -7.4), Vector3(0, 0, -1), glow)
	var back_inlay := _make_box(safe, "GateBackInlay", center + Vector3(0, 4.1, -7.52), Vector3(6.4, 2.6, 0.12), trim.darkened(0.16))
	back_inlay.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pad := Area3D.new()
	pad.name = "TeleportGate"
	pad.position = gate_pos + Vector3(0, 0.42, 0)
	pad.add_to_group("interactable")
	pad.set_meta("interact_range", 3.8)
	pad.set_meta("floor", floor_i)
	pad.set_script(load("res://entities/dungeon_pad.gd"))
	safe.add_child(pad)

# --- Chamber doors ---------------------------------------------------------

func _build_chamber_doors(room: Node3D, _floor_i: int, stone: Color, trim: Color, glow: Color) -> void:
	var framed: Dictionary = {}
	for chamber_i in range(CHAMBER_RECTS.size()):
		var rect: Rect2i = CHAMBER_RECTS[chamber_i]
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var cell := Vector2i(x, y)
				for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
					var neighbour: Vector2i = cell + direction
					if chamber_i == CHAMBER_RECTS.size() - 1 and direction == Vector2i.UP and cell.x == rect.get_center().x:
						continue
					var key := _maze_key(cell, neighbour)
					if rect.has_point(neighbour) or not _maze_has_link(cell, neighbour) or framed.has(key):
						continue
					framed[key] = true
					var center := (_maze_cell_position(cell) + _maze_cell_position(neighbour)) * 0.5
					_add_passage_frame(room, center, PI * 0.5 if direction.x != 0 else 0.0, stone, trim, glow)
		var label := Label3D.new()
		label.name = "ChamberLabel"
		label.text = str(CHAMBER_LABELS[chamber_i])
		label.font_size = 24
		label.position = (_maze_cell_position(rect.position) + _maze_cell_position(rect.end - Vector2i.ONE)) * 0.5 + Vector3(0, 7.4, 0)
		label.modulate = glow.lightened(0.25)
		label.outline_size = 6
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		room.add_child(label)

# --- Corridor dressing -----------------------------------------------------

func _cell_is_open(cell: Vector2i) -> bool:
	# The arrival hall, the warden gate and every civic chamber keep the tall
	# luminous ceiling; everywhere else is tunnelled under low vaulted stone.
	if cell == MAZE_START or cell == MAZE_GOAL:
		return true
	for rect: Rect2i in CHAMBER_RECTS:
		if rect.has_point(cell):
			return true
	return false

func _corridor_ceiling_height(cell: Vector2i, floor_i: int) -> float:
	return 5.35 + 0.18 * float(absi(cell.x * 31 + cell.y * 17 + floor_i * 7) % 4)

func _add_passage_doors(room: Node3D, floor_i: int, stone: Color, trim: Color) -> void:
	# Every linked corridor boundary gets a thick stone portal: jamb walls close
	# the 16 m bay down to a 7 m opening and a lintel spans it. Without this the
	# maze read as a grid of open screens rather than a run of doorways.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 61927
	for cell in _maze_cells:
		if _cell_is_open(cell):
			continue
		for direction in [Vector2i.RIGHT, Vector2i.DOWN]:
			var neighbour: Vector2i = cell + direction
			if neighbour.x >= MAZE_GRID or neighbour.y >= MAZE_GRID:
				continue
			if not _maze_has_link(cell, neighbour) or _cell_is_open(neighbour):
				continue
			var center: Vector3 = _maze_cell_position(cell)
			var edge: Vector3 = center + Vector3(float(direction.x) * MAZE_CELL * 0.5, 0.0, float(direction.y) * MAZE_CELL * 0.5)
			var along_x: bool = direction.x != 0
			var jamb_tone: Color = stone.lightened(rng.randf_range(0.0, 0.04))
			for side in [-1.0, 1.0]:
				var jamb_center: Vector3 = edge + (Vector3(0.0, 4.2, side * 5.95) if along_x else Vector3(side * 5.95, 4.2, 0.0))
				var jamb_size := Vector3(1.4, 8.4, 4.9) if along_x else Vector3(4.9, 8.4, 1.4)
				_solid_box(room, "PassageJamb", jamb_center, jamb_size, jamb_tone)
				# Dressed impost where the lintel lands on the jamb.
				_make_box(room, "PassageImpost", edge + (Vector3(0.0, 3.76, side * 3.5) if along_x else Vector3(side * 3.5, 3.76, 0.0)), Vector3(1.7, 0.28, 0.6) if along_x else Vector3(0.6, 0.28, 1.7), trim.darkened(0.14))
			_solid_box(room, "PassageLintel", edge + Vector3(0, 4.14, 0), Vector3(1.5, 0.62, 7.4) if along_x else Vector3(7.4, 0.62, 1.5), trim.darkened(0.1))

func _add_corridor_ceilings(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color) -> void:
	var slab_mat := _cave_material(stone.darkened(0.3))
	var rib_mat := _cave_material(trim.darkened(0.18))
	for cell in _maze_cells:
		if _cell_is_open(cell):
			continue
		var center: Vector3 = _maze_cell_position(cell)
		var ceil_h: float = _corridor_ceiling_height(cell, floor_i)
		var slab := MeshInstance3D.new()
		slab.name = "CorridorVaultCeiling"
		var slab_mesh := BoxMesh.new()
		slab_mesh.size = Vector3(MAZE_CELL + 0.7, 0.4, MAZE_CELL + 0.7)
		slab.mesh = slab_mesh
		slab.material_override = slab_mat
		slab.position = center + Vector3(0, ceil_h + 0.2, 0)
		room.add_child(slab)
		# Cross ribs on the north and west edges give each bay a coffered spine.
		var rib_x := _make_box(room, "VaultRibX", center + Vector3(0, ceil_h - 0.2, -MAZE_CELL * 0.5), Vector3(MAZE_CELL + 0.7, 0.42, 0.62), trim.darkened(0.18))
		rib_x.material_override = rib_mat
		var rib_z := _make_box(room, "VaultRibZ", center + Vector3(-MAZE_CELL * 0.5, ceil_h - 0.2, 0), Vector3(0.62, 0.42, MAZE_CELL + 0.7), trim.darkened(0.18))
		rib_z.material_override = rib_mat
		# A centre cross splits each bay into four coffers so the vault reads as
		# carved stonework rather than a lid dropped over the maze.
		var cross_x := _make_box(room, "VaultCrossRibX", center + Vector3(0, ceil_h - 0.16, 0), Vector3(MAZE_CELL + 0.7, 0.34, 0.5), trim.darkened(0.18))
		cross_x.material_override = rib_mat
		var cross_z := _make_box(room, "VaultCrossRibZ", center + Vector3(0, ceil_h - 0.16, 0), Vector3(0.5, 0.34, MAZE_CELL + 0.7), trim.darkened(0.18))
		cross_z.material_override = rib_mat
		# Every third bay carries a carved boss ringed by a dim rune halo, giving
		# the vault a lit focal point without washing out the whole ceiling.
		if (cell.x * 3 + cell.y + floor_i) % 3 == 0:
			_add_dungeon_ring(room, "VaultRuneHalo", center + Vector3(0, ceil_h - 0.04, 0), 0.92, 1.05, glow.darkened(0.3), true)
			_make_cylinder(room, "VaultBoss", center + Vector3(0, ceil_h - 0.3, 0), 0.62, 0.74, 0.26, trim.lightened(0.04), false, 12)
		# A carved fascia terminates the tunnel where it opens into a tall hall.
		for direction in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var neighbour: Vector2i = cell + direction
			if neighbour.x < 0 or neighbour.y < 0 or neighbour.x >= MAZE_GRID or neighbour.y >= MAZE_GRID:
				continue
			if not _maze_has_link(cell, neighbour) or not _cell_is_open(neighbour):
				continue
			var header_pos: Vector3 = center + Vector3(float(direction.x) * MAZE_CELL * 0.5, ceil_h - 0.22, float(direction.y) * MAZE_CELL * 0.5)
			var header_size := Vector3(0.65, 0.6, MAZE_CELL + 0.7) if direction.x != 0 else Vector3(MAZE_CELL + 0.7, 0.6, 0.65)
			var header := _make_box(room, "TunnelMouthHeader", header_pos, header_size, trim.darkened(0.12))
			header.material_override = rib_mat

func _cell_theme(cell: Vector2i, floor_i: int) -> int:
	# Stable hash per cell so a corridor keeps its character but no two
	# stretches of the maze dress the same way.
	return absi((cell.x * 73856093) ^ (cell.y * 19349663) ^ ((floor_i + 1) * 83492791)) % 5

func _add_corridor_dressing(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	# Wall brackets, banners, supply crates and floor medallions give the
	# corridors a lived-in, built feel instead of bare stone corridors.
	# Each cell also draws a theme (dry ruin, overgrown, flooded, fungal,
	# collapsed) so walking the maze keeps changing.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 77261
	for cell in _maze_cells:
		var center: Vector3 = _maze_cell_position(cell)
		if cell == MAZE_START or cell == MAZE_GOAL or (_is_sunken_vestibule(floor_i) and cell == SUNKEN_CAUSEWAY_CELL):
			continue
		var theme: int = _cell_theme(cell, floor_i)
		var open_cell: bool = _cell_is_open(cell)
		# Chamber floors are composed around authored medallions and emblems.
		# Organic clutter is a corridor consequence and must not bury them. The
		# suppressions below still spend every roll the baseline stream spent, so
		# sconce (light) selection stays on the original pre-Stage-A sequence.
		var suppress_organic: bool = _build_stage_a and open_cell
		var dress_target: Node3D = _dress_parent(room, suppress_organic)
		# Wet margins and floor carpets belong to corridors. Keeping them out of
		# the arrival hall, forum and civic chambers stops random pools from
		# covering the authored medallions and emblems.
		var wet_roll: bool = false
		if _is_sunken_vestibule(floor_i) and theme != 2:
			wet_roll = rng.randf() < 0.34
		var wet_margin: bool = wet_roll and not suppress_organic
		var margin_dir: Vector2i = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP][rng.randi_range(0, 3)]
		for direction in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var neighbour: Vector2i = cell + direction
			if neighbour.x >= 0 and neighbour.y >= 0 and neighbour.x < MAZE_GRID and neighbour.y < MAZE_GRID and _maze_has_link(cell, neighbour):
				continue
			var wall_point: Vector3 = center
			var inward: Vector3 = Vector3.ZERO
			var along_x: bool = false
			match direction:
				Vector2i.RIGHT:
					wall_point += Vector3(MAZE_CELL * 0.5, 0, 0)
					inward = Vector3(-1, 0, 0)
				Vector2i.LEFT:
					wall_point += Vector3(-MAZE_CELL * 0.5, 0, 0)
					inward = Vector3(1, 0, 0)
				Vector2i.DOWN:
					wall_point += Vector3(0, 0, MAZE_CELL * 0.5)
					inward = Vector3(0, 0, -1)
					along_x = true
				_:
					wall_point += Vector3(0, 0, -MAZE_CELL * 0.5)
					inward = Vector3(0, 0, 1)
					along_x = true
			if wet_roll and direction == margin_dir:
				var margin_size := Vector2(rng.randf_range(2.0, 4.2), 0.85) if along_x else Vector2(0.85, rng.randf_range(2.0, 4.2))
				_add_black_water(dress_target, wall_point + inward * 0.75 + Vector3(0, 0.42, 0), margin_size, glow)
			var face_decor: bool = false
			if rng.randf() < 0.62:
				var slide: float = rng.randf_range(-3.4, 3.4)
				var sconce_pos: Vector3 = wall_point + inward * 0.5
				sconce_pos += Vector3(slide, 2.35, 0) if along_x else Vector3(0, 2.35, slide)
				DungeonFloorDressing.build_sconce(room, sconce_pos, -inward, glow)
				face_decor = true
			if rng.randf() < 0.18:
				var banner_pos: Vector3 = wall_point + inward * 0.5
				DungeonFloorDressing.build_banner(room, banner_pos, -inward, accent, glow)
				face_decor = true
			if theme == 1 and rng.randf() < 0.5:
				# Damp growth creeps up from the floor and down the masonry.
				var moss_slide: float = rng.randf_range(-4.0, 4.0)
				var moss_color := Color(0.17, 0.26, 0.12).lightened(rng.randf_range(0.0, 0.08))
				if along_x:
					_make_box(room, "MossSkirt", wall_point + inward * 0.1 + Vector3(moss_slide, 0.34, 0), Vector3(rng.randf_range(2.0, 4.6), rng.randf_range(0.5, 0.9), 0.08), moss_color)
				else:
					_make_box(room, "MossSkirt", wall_point + inward * 0.1 + Vector3(0, 0.34, moss_slide), Vector3(0.08, rng.randf_range(0.5, 0.9), rng.randf_range(2.0, 4.6)), moss_color)
				if rng.randf() < 0.6:
					var moss_height: float = rng.randf_range(1.4, 3.6)
					var moss_y: float = 5.2 - rng.randf_range(0.9, 3.0)
					if along_x:
						_make_box(room, "MossCurtain", wall_point + inward * 0.16 + Vector3(moss_slide, moss_y, 0), Vector3(rng.randf_range(0.5, 1.3), moss_height, 0.06), moss_color)
					else:
						_make_box(room, "MossCurtain", wall_point + inward * 0.16 + Vector3(0, moss_y, moss_slide), Vector3(0.06, moss_height, rng.randf_range(0.5, 1.3)), moss_color)
				face_decor = true
			if not face_decor and not _cell_is_open(cell) and rng.randf() < 0.26:
				# Stone buttresses divide the corridor wall into bays and make the
				# tunnel feel built rather than extruded.
				var ceil_h: float = _corridor_ceiling_height(cell, floor_i)
				var shaft_h: float = ceil_h - 0.32
				var butt_center: Vector3 = wall_point + inward * 0.55 + Vector3(0, 0.32 + shaft_h * 0.5, 0)
				var butt_size := Vector3(1.0, shaft_h, 0.74) if along_x else Vector3(0.74, shaft_h, 1.0)
				_solid_box(room, "CorridorButtress", butt_center, butt_size, stone.lightened(0.03))
				var cap_size := Vector3(1.3, 0.4, 0.98) if along_x else Vector3(0.98, 0.4, 1.3)
				_make_box(room, "ButtressCapital", wall_point + inward * 0.55 + Vector3(0, ceil_h - 0.36, 0), cap_size, trim.darkened(0.06))
				var foot_size := Vector3(1.24, 0.62, 0.98) if along_x else Vector3(0.98, 0.62, 1.24)
				_make_box(room, "ButtressFoot", wall_point + inward * 0.55 + Vector3(0, 0.63, 0), foot_size, trim.darkened(0.16))
			if (theme == 0 or theme == 4) and rng.randf() < 0.16:
				# A snapped column drum and its toppled twin read as ruins, not empty floor.
				var slab: Vector3 = wall_point + inward * 1.3
				if along_x:
					slab += Vector3(rng.randf_range(-2.4, 2.4), 0.0, 0.0)
				else:
					slab += Vector3(0.0, 0.0, rng.randf_range(-2.4, 2.4))
				_solid_cylinder(room, "BrokenColumnStub", slab + Vector3(0, 0.68, 0), 0.42, 0.52, 1.35, stone.lightened(0.03), 12)
				var fallen := _solid_cylinder(room, "ToppledColumnDrum", slab + inward * 1.25 + Vector3(rng.randf_range(-0.6, 0.6), 0.52, rng.randf_range(-0.6, 0.6)), 0.42, 0.52, 1.35, stone.lightened(0.01), 12)
				fallen.rotation = Vector3(0, rng.randf_range(-PI, PI), PI * 0.5)
		# Chamber floors are composed around authored medallions and emblems.
		# Organic clutter is a corridor consequence and must not bury them; the
		# suppressed cases below run against the throwaway parent so the shared
		# stream spends the same rolls as the pre-Stage-A build.
		if theme == 1:
			_dress_moss_patch(dress_target, center, rng)
		elif theme == 2:
			_dress_water_pool(dress_target, center, stone, glow, rng)
		elif theme == 3:
			_dress_fungal_grove(dress_target, center, glow, rng)
		elif theme == 0 and rng.randf() < 0.45:
			# Weeping stone spikes keep the dry stretches from reading flat.
			for i in range(rng.randi_range(2, 4)):
				_add_stalagmite(dress_target, center + Vector3(rng.randf_range(-5.5, 5.5), 0.0, rng.randf_range(-5.5, 5.5)), rng.randf_range(0.8, 2.2), stone.darkened(0.05))
			var drop_y: float = 8.35 if _cell_is_open(cell) else _corridor_ceiling_height(cell, floor_i) - 0.05
			for i in range(rng.randi_range(1, 2)):
				_add_stalagmite(dress_target, center + Vector3(rng.randf_range(-4.5, 4.5), drop_y, rng.randf_range(-4.5, 4.5)), rng.randf_range(1.2, 2.4), stone.darkened(0.1), true)
		elif theme == 4 and rng.randf() < 0.5:
			# A wall of fallen slabs blocks sightlines and hints at a cave-in.
			var slab_dir: Vector3 = Vector3.RIGHT
			match rng.randi_range(0, 3):
				1:
					slab_dir = Vector3.LEFT
				2:
					slab_dir = Vector3.FORWARD
				3:
					slab_dir = Vector3.BACK
			var slab_center: Vector3 = center + slab_dir * 5.2 + Vector3(rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-3.0, 3.0))
			for i in range(rng.randi_range(2, 3)):
				var slab := _solid_box(dress_target, "CollapsedSlab", slab_center + Vector3(rng.randf_range(-1.2, 1.2), 0.22 + float(i) * 0.34, rng.randf_range(-1.2, 1.2)), Vector3(rng.randf_range(1.1, 2.0), rng.randf_range(0.3, 0.5), rng.randf_range(0.9, 1.6)), stone.darkened(rng.randf_range(0.02, 0.14)))
				slab.rotation = Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(-PI, PI), rng.randf_range(-0.3, 0.3))
		if theme != 2 and rng.randf() < 0.3:
			var crate_pos: Vector3 = center + Vector3(rng.randf_range(-4.4, 4.4), 0.0, rng.randf_range(-4.4, 4.4))
			DungeonFloorDressing.build_supply_crate(dress_target, crate_pos, rng.randf_range(-PI, PI), trim.darkened(0.25))
			if rng.randf() < 0.5:
				var barrel_pos: Vector3 = crate_pos + Vector3(rng.randf_range(-1.6, 1.6), 0.0, rng.randf_range(-1.6, 1.6))
				DungeonFloorDressing.build_barrel(dress_target, barrel_pos, rng.randf_range(-PI, PI), trim.darkened(0.3))
		if theme != 2 and rng.randf() < (0.5 if theme == 4 else 0.36):
			# Fallen masonry breaks up the long bare floor planes.
			var rubble_center: Vector3 = center + Vector3(rng.randf_range(-5.4, 5.4), 0.0, rng.randf_range(-5.4, 5.4))
			for stone_i in range(rng.randi_range(2, 4)):
				var chunk := _solid_box(dress_target, "CorridorRubble", rubble_center + Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(0.09, 0.24), rng.randf_range(-0.9, 0.9)), Vector3(rng.randf_range(0.3, 0.9), rng.randf_range(0.16, 0.5), rng.randf_range(0.3, 0.8)), stone.darkened(rng.randf_range(0.0, 0.12)))
				chunk.rotation = Vector3(rng.randf_range(-0.25, 0.25), rng.randf_range(-PI, PI), rng.randf_range(-0.25, 0.25))
	# Paving inlays must lie on the paver surface. The vestibule uses planar
	# rings; later bands keep their glazed torus medallions.
	var planar_inlay: bool = _is_sunken_vestibule(floor_i)
	DungeonFloorDressing.build_floor_medallion(room, _central_hall_center(), glow, 7.6, planar_inlay)
	DungeonFloorDressing.build_floor_medallion(room, _boss_arena_center(), glow, 6.4, planar_inlay)
	DungeonFloorDressing.build_floor_medallion(room, _maze_cell_position(MAZE_START), glow, 4.2, planar_inlay)

func _dress_moss_patch(room: Node3D, center: Vector3, rng: RandomNumberGenerator) -> void:
	# Wet moss carpets and damp boulders soften the paving.
	for i in range(rng.randi_range(7, 11)):
		var moss_tone := Color(0.18, 0.28, 0.13).lerp(Color(0.30, 0.34, 0.14), rng.randf())
		var pad := _make_box(room, "MossPad", center + Vector3(rng.randf_range(-6.2, 6.2), 0.365, rng.randf_range(-6.2, 6.2)), Vector3(rng.randf_range(1.2, 3.2), 0.05, rng.randf_range(1.0, 2.8)), moss_tone)
		pad.rotation.y = rng.randf_range(-PI, PI)
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in range(rng.randi_range(2, 4)):
		var boulder := _solid_box(room, "MossyBoulder", center + Vector3(rng.randf_range(-5.0, 5.0), 0.40, rng.randf_range(-5.0, 5.0)), Vector3(rng.randf_range(0.6, 1.1), rng.randf_range(0.35, 0.6), rng.randf_range(0.5, 1.0)), Color(0.19, 0.25, 0.16))
		boulder.rotation = Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-PI, PI), rng.randf_range(-0.2, 0.2))

func _dress_water_pool(room: Node3D, center: Vector3, stone: Color, glow: Color, rng: RandomNumberGenerator) -> void:
	# A still black-water pool with a stone rim gives the floor depth.
	var pool_center: Vector3 = center + Vector3(rng.randf_range(-1.6, 1.6), 0.0, rng.randf_range(-1.6, 1.6))
	var radius: float = rng.randf_range(2.6, 3.8)
	var water := MeshInstance3D.new()
	water.name = "StillPool"
	var disc := CylinderMesh.new()
	disc.top_radius = radius
	disc.bottom_radius = radius * 0.96
	disc.height = 0.06
	disc.radial_segments = 28
	water.mesh = disc
	var water_mat := ShaderMaterial.new()
	water_mat.shader = load("res://shaders/dungeon_pool.gdshader")
	water_mat.set_shader_parameter("sheen_color", glow.lerp(Color(0.32, 0.66, 0.72), 0.62))
	water.material_override = water_mat
	water.position = pool_center + Vector3(0, 0.375, 0)
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	room.add_child(water)
	for i in range(rng.randi_range(5, 8)):
		var ang: float = TAU * float(i) / 7.0 + rng.randf_range(-0.22, 0.22)
		var rim := _solid_box(room, "PoolRimStone", pool_center + Vector3(cos(ang) * (radius + 0.3), 0.40, sin(ang) * (radius + 0.3)), Vector3(rng.randf_range(0.5, 0.9), rng.randf_range(0.22, 0.4), rng.randf_range(0.45, 0.8)), stone.darkened(rng.randf_range(0.02, 0.14)))
		rim.rotation.y = -ang
	var pool_light := OmniLight3D.new()
	pool_light.name = "PoolSheen"
	pool_light.light_color = Color(0.45, 0.8, 0.85)
	pool_light.position = pool_center + Vector3(0, 1.2, 0)
	room.add_child(pool_light)
	_configure_dungeon_light(pool_light, 0.9, 9.0, false)

func _dress_fungal_grove(room: Node3D, center: Vector3, glow: Color, rng: RandomNumberGenerator) -> void:
	# Glowing fungi grow in tight clusters so the pocket reads as a grove.
	var spore_tint: Color = glow.lerp(Color(0.45, 0.9, 0.75), 0.5)
	var grove_center: Vector3 = center + Vector3(rng.randf_range(-3.0, 3.0), 0.0, rng.randf_range(-3.0, 3.0))
	for cluster_i in range(2):
		var cluster_center: Vector3 = grove_center + Vector3(rng.randf_range(-1.8, 1.8), 0.0, rng.randf_range(-1.8, 1.8))
		for i in range(rng.randi_range(4, 6)):
			_add_cave_mushroom(room, cluster_center + Vector3(rng.randf_range(-1.8, 1.8), 0.0, rng.randf_range(-1.8, 1.8)), spore_tint, rng.randf_range(0.8, 1.9))
	var spore_light := OmniLight3D.new()
	spore_light.name = "SporeGlow"
	spore_light.light_color = spore_tint
	spore_light.position = grove_center + Vector3(0, 0.9, 0)
	room.add_child(spore_light)
	_configure_dungeon_light(spore_light, 0.8, 6.5, false)

func _add_ceiling_dressing(room: Node3D, floor_i: int, trim: Color, glow: Color) -> void:
	var span: float = float(MAZE_GRID) * MAZE_CELL
	# Ribbed coffers break up the flat seal overhead so the hall has a roofline.
	for rib_i in range(1, MAZE_GRID, 2):
		var offset: float = _maze_cell_position(Vector2i(rib_i, MAZE_CENTER)).x
		_make_box(room, "CeilingRibX", Vector3(0, 8.16, offset), Vector3(span, 0.44, 0.66), trim.darkened(0.14))
		_make_box(room, "CeilingRibZ", Vector3(offset, 8.16, 0), Vector3(0.66, 0.44, span), trim.darkened(0.14))
	# Iron chandeliers hang above crossroads and pool warm light over the paving;
	# the arrival sanctuary and the warden gate always get one so neither view
	# ends in an unlit wall.
	var chandelier_cells: Array[Vector2i] = [MAZE_START, MAZE_GOAL]
	for cell in _maze_cells:
		if cell == MAZE_START or cell == MAZE_GOAL:
			continue
		if (cell.x * 5 + cell.y * 3 + floor_i) % 6 == 0:
			chandelier_cells.append(cell)
	for cell in chandelier_cells:
		var center: Vector3 = _maze_cell_position(cell)
		# Corridor chandeliers hang from the low tunnel vault; chamber ones keep
		# the tall drop under the luminous ceiling.
		var open_cell: bool = _cell_is_open(cell)
		var ceil_y: float = 8.45 if open_cell else _corridor_ceiling_height(cell, floor_i)
		var chain_len: float = 1.9 if open_cell else 0.95
		var chandelier := Node3D.new()
		chandelier.name = "HangingChandelier"
		chandelier.position = center + Vector3(0, ceil_y - (1.62 if open_cell else 1.12), 0)
		if not open_cell:
			# The tunnel is half the height of a hall; the hall-sized fixture would
			# fill the whole frame from inside the corridor.
			chandelier.scale = Vector3(0.6, 1.0, 0.6)
		room.add_child(chandelier)
		_make_cylinder(chandelier, "ChandelierChain", Vector3(0, chain_len * 0.5, 0), 0.035, 0.035, chain_len, Color(0.13, 0.12, 0.11), false, 6)
		if _build_stage_a:
			# An open iron ring with spokes. A solid 2.7 m cylinder band seen from
			# below read as a flying saucer, not a fixture.
			var band := MeshInstance3D.new()
			band.name = "ChandelierBand"
			var band_mesh := TorusMesh.new()
			band_mesh.inner_radius = 1.16
			band_mesh.outer_radius = 1.34
			band_mesh.rings = 36
			band_mesh.ring_segments = 6
			band.mesh = band_mesh
			var band_mat := StandardMaterial3D.new()
			band_mat.albedo_color = trim.darkened(0.24)
			band_mat.roughness = 0.58
			band_mat.metallic = 0.55
			band.material_override = band_mat
			chandelier.add_child(band)
			for spoke_i in range(3):
				var spoke_angle: float = TAU * float(spoke_i) / 3.0
				var spoke := _make_box(chandelier, "ChandelierSpoke", Vector3(cos(spoke_angle) * 0.6, 0.0, sin(spoke_angle) * 0.6), Vector3(1.2, 0.06, 0.07), trim.darkened(0.2), false)
				spoke.rotation.y = -spoke_angle
		else:
			_make_cylinder(chandelier, "ChandelierBand", Vector3(0, 0, 0), 1.35, 1.35, 0.16, trim.darkened(0.24), false, 16)
		var candle_color := Color(0.94, 0.78, 0.54) if _build_stage_a else glow
		for candle_i in range(6):
			var angle: float = TAU * float(candle_i) / 6.0
			_make_box(chandelier, "ChandelierCandle", Vector3(cos(angle) * 1.12, 0.24, sin(angle) * 1.12), Vector3(0.16, 0.42, 0.16), candle_color, true)
		var light := OmniLight3D.new()
		light.name = "ChandelierLight"
		# Candles are the only chandelier light source, and candlelight is warm.
		light.light_color = _warm_firelight(glow) if _build_stage_a else glow
		light.position = Vector3(0, -0.5, 0)
		chandelier.add_child(light)
		_configure_dungeon_light(light, 1.9, 18.0, false)

func _add_civilization_remnants(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	# Small human-scale traces make the ruined districts feel inhabited before
	# their collapse: benches, archive cases, standards and devotional objects.
	var band: int = int(floor_i / 10)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 94727
	var candidates: Array[Vector2i] = []
	for cell in _maze_cells:
		if cell != MAZE_START and cell != MAZE_GOAL and cell.distance_to(MAZE_START) >= 2.0 and cell.distance_to(MAZE_GOAL) >= 2.0 and not _is_trial_forum_cell(cell):
			candidates.append(cell)
	_shuffle_cells(candidates, rng)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.25, 0.17, 0.12) if band not in [2, 5, 8, 9] else trim.darkened(0.22)
	wood.roughness = 0.93
	for detail_i in range(mini(7, candidates.size())):
		var center: Vector3 = _maze_cell_position(candidates[detail_i])
		var side: float = -1.0 if detail_i % 2 == 0 else 1.0
		var pos: Vector3 = center + Vector3(side * rng.randf_range(3.2, 3.75), 0.0, rng.randf_range(-3.0, 3.0))
		match (band + detail_i) % 7:
			0:
				# Collapsed records desk and its scattered drawers.
				var desk := _make_box(room, "CollapsedScribeDesk", pos + Vector3(0, 0.48, 0), Vector3(1.7, 0.14, 0.86), wood.albedo_color)
				desk.rotation.y = rng.randf_range(-0.2, 0.2)
				for leg_side in [-1.0, 1.0]:
					_make_box(room, "ScribeDeskLeg", pos + Vector3(leg_side * 0.68, 0.22, 0.28), Vector3(0.12, 0.48, 0.12), wood.albedo_color.darkened(0.12))
				_make_box(room, "ScatteredLedgerStone", pos + Vector3(-0.45, 0.61, -0.2), Vector3(0.46, 0.035, 0.32), trim, true)
			1:
				# Broken standard with a hanging, culture-coloured cloth panel.
				var pole := _make_cylinder(room, "BrokenCivicStandard", pos + Vector3(0, 1.35, 0), 0.055, 0.075, 2.7, trim, false, 8)
				pole.rotation.z = rng.randf_range(-0.14, 0.14)
				var cloth := _make_box(room, "TatteredCultureBanner", pos + Vector3(0.34, 2.0, 0.02), Vector3(0.68, 1.0, 0.06), accent.darkened(0.18), false)
				cloth.rotation.z = rng.randf_range(-0.25, 0.25)
				_make_box(room, "BannerSigil", pos + Vector3(0.34, 2.05, -0.04), Vector3(0.20, 0.20, 0.08), glow, true)
			2:
				# A small votive bowl and a ring of offerings.
				_make_cylinder(room, "CivicOfferingBowl", pos + Vector3(0, 0.42, 0), 0.48, 0.62, 0.82, trim, false, 12)
				_add_dungeon_ring(room, "OfferingInlay", pos + Vector3(0, 0.05, 0), 0.72, 0.82, glow, true)
				for offering_i in range(3):
					var angle: float = float(offering_i) * TAU / 3.0
					_make_box(room, "StoneOffering", pos + Vector3(cos(angle) * 0.82, 0.12, sin(angle) * 0.82), Vector3(0.22, 0.18, 0.28), stone.lightened(0.18))
			3:
				# A toppled archive cabinet with intact shelves and a few sealed scrolls.
				var cabinet := _make_box(room, "FallenArchiveCabinet", pos + Vector3(0, 0.42, 0), Vector3(1.1, 0.72, 0.7), stone.darkened(0.12))
				cabinet.rotation.z = rng.randf_range(-0.16, 0.16)
				for shelf_i in range(2):
					_make_box(room, "ArchiveShelfLip", pos + Vector3(0, 0.25 + float(shelf_i) * 0.25, -0.37), Vector3(1.0, 0.055, 0.08), trim)
				for scroll_i in range(3):
					var scroll := _make_cylinder(room, "SealedStoneScroll", pos + Vector3(-0.3 + float(scroll_i) * 0.28, 0.86, -0.18), 0.055, 0.055, 0.36, glow.darkened(0.18), false, 8)
					scroll.rotation.z = PI * 0.5
			4:
				# A cracked relief panel, small enough to read as an artifact not a wall.
				var relief := _make_box(room, "BrokenAncestorRelief", pos + Vector3(0, 1.0, 0), Vector3(1.25, 1.8, 0.22), stone.lightened(0.12))
				relief.rotation.y = rng.randf_range(-0.35, 0.35)
				_make_box(room, "ReliefCentralGlyph", pos + Vector3(0, 1.1, -0.14), Vector3(0.34, 0.62, 0.08), glow, true)
			5:
				# Ancient mechanism: a broken gear housing and exposed turning rings.
				var housing := _make_box(room, "AncientGearHousing", pos + Vector3(0, 0.62, 0), Vector3(1.45, 1.15, 0.48), stone.darkened(0.18))
				housing.rotation.y = rng.randf_range(-0.3, 0.3)
				for gear_i in range(2):
					var gear := _make_cylinder(room, "ExposedClockworkGear", pos + Vector3(-0.38 + float(gear_i) * 0.76, 0.72, -0.29), 0.38, 0.38, 0.10, trim, false, 12)
					gear.rotation.x = PI * 0.5
					for tooth_i in range(6):
						var angle := float(tooth_i) * TAU / 6.0
						_make_box(room, "GearTooth", pos + Vector3(-0.38 + float(gear_i) * 0.76 + cos(angle) * 0.42, 0.72 + sin(angle) * 0.42, -0.30), Vector3(0.12, 0.12, 0.12), glow.darkened(0.12), true)
			6:
				# Fallen lintel stones and a snapped column suggest a real structural collapse.
				for rubble_i in range(5):
					var rubble := _make_box(room, "CollapsedMasonryBlock", pos + Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(0.12, 0.42), rng.randf_range(-0.55, 0.55)), Vector3(rng.randf_range(0.25, 0.62), rng.randf_range(0.18, 0.55), rng.randf_range(0.25, 0.62)), stone.lightened(rng.randf_range(-0.04, 0.08)))
					rubble.rotation = Vector3(rng.randf_range(-0.3, 0.3), rng.randf_range(-0.8, 0.8), rng.randf_range(-0.25, 0.25))

func _chamber_world_center(chamber_rect: Rect2i) -> Vector3:
	var first := _maze_cell_position(chamber_rect.position)
	var last := _maze_cell_position(chamber_rect.end - Vector2i.ONE)
	return (first + last) * 0.5

func _add_vestibule_ring(parent: Node3D, ring_name: String, pos: Vector3, inner_radius: float, outer_radius: float, material: Material) -> void:
	# Planar annulus instead of a torus tube: no buried half, no floor z-fighting.
	var ring := MeshInstance3D.new()
	ring.name = ring_name
	ring.mesh = DungeonFloorDressing.flat_ring_mesh(inner_radius, outer_radius)
	ring.material_override = material
	ring.position = pos
	parent.add_child(ring)

func vestibule_inscription_plan(floor_i: int) -> Dictionary:
	# Pure description of the vestibule decoration pass, so tests can verify all
	# ten floors without rebuilding them.
	if not _is_sunken_vestibule(floor_i):
		return {"emblems": 0, "labels": 0, "clue_indices": [], "record": ""}
	var safe_floor: int = clampi(floor_i, 0, 9)
	var clue_indices: Array[int] = [
		safe_floor % VESTIBULE_STORY_CLUES.size(),
		(safe_floor + 3) % VESTIBULE_STORY_CLUES.size(),
	]
	return {
		"emblems": CHAMBER_RECTS.size(),
		"labels": 3,
		"clue_indices": clue_indices,
		"record": str(CIVILIZATION_FLOOR_RECORDS[0][safe_floor % 10]),
	}

func _wrap_vestibule_inscription(text: String, line_width: int) -> String:
	var colon: int = text.find(":")
	if colon < 0:
		return text
	var heading: String = text.substr(0, colon + 1)
	var body: String = text.substr(colon + 1).strip_edges()
	var lines: PackedStringArray = PackedStringArray()
	var line := ""
	for word in body.split(" "):
		var candidate: String = word if line.is_empty() else line + " " + word
		if not line.is_empty() and candidate.length() > line_width:
			lines.append(line)
			line = word
		else:
			line = candidate
	if not line.is_empty():
		lines.append(line)
	return heading + "\n" + "\n".join(lines)

func _add_vestibule_plaque(room: Node3D, plaque_name: String, label_name: String, text: String, pos: Vector3, facing: Vector3, face: Material, bronze: Material, stone: Material, wide: bool = false) -> void:
	# Text belongs to the physical mount, not to a floating billboard. Two posts,
	# a bronze back and a dressed stone face give every clue a readable silhouette.
	var plaque := Node3D.new()
	plaque.name = plaque_name
	plaque.position = pos + Vector3(0, 0.36, 0)
	plaque.rotation.y = atan2(facing.x, facing.z)
	room.add_child(plaque)
	var plaque_width: float = 5.0 if wide else 4.3
	var plaque_height: float = 1.58 if wide else 1.36
	var center_y: float = 1.72 if wide else 1.58
	DungeonFloorDressing.box(plaque, "PlaqueBronzeBack", Vector3(0, center_y, -0.015), Vector3(plaque_width + 0.16, plaque_height + 0.16, 0.10), bronze)
	DungeonFloorDressing.box(plaque, "PlaqueStoneFace", Vector3(0, center_y, 0.045), Vector3(plaque_width, plaque_height, 0.08), stone)
	for side in [-1.0, 1.0]:
		var post_x: float = side * (plaque_width * 0.5 - 0.24)
		DungeonFloorDressing.box(plaque, "PlaquePost", Vector3(post_x, center_y * 0.5, -0.06), Vector3(0.20, center_y, 0.22), stone)
		DungeonFloorDressing.box(plaque, "PlaqueFoot", Vector3(post_x, 0.07, -0.02), Vector3(0.48, 0.14, 0.58), stone)
	var label := Label3D.new()
	label.name = label_name
	label.text = _wrap_vestibule_inscription(text, 46 if wide else 40)
	label.font_size = 24
	label.width = 560 if wide else 500
	label.pixel_size = 0.0075
	label.position = Vector3(0, center_y, 0.16)
	# Label3D's readable front points along +Z. Keep it coplanar with the
	# stone face and facing the chamber entrance so the lettering is not mirrored.
	label.rotation.y = 0.0
	label.modulate = Color(0.82, 0.76, 0.62)
	label.outline_modulate = Color(0.07, 0.065, 0.055)
	label.outline_size = 4
	# The project font is MSDF; alpha-cut mode turns its glyph distance data
	# into solid quads. Standard blending preserves the actual letter shapes.
	label.alpha_cut = Label3D.ALPHA_CUT_DISABLED
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	label.double_sided = true
	label.shaded = false
	plaque.add_child(label)

func _add_vestibule_furniture(room: Node3D, centers: Array[Vector3]) -> void:
	if not _is_sunken_vestibule(0):
		return
	var stone := DungeonFloorDressing.vestibule_surface_material("limestone")
	var dry := DungeonFloorDressing.vestibule_surface_material("dry_basalt")
	var bronze := DungeonFloorDressing.vestibule_surface_material("aged_bronze")
	var cloth := DungeonFloorDressing.vestibule_surface_material("restrained_accent")
	# Exchange: two canvas-covered counters on the far side of the chamber.
	for stall_i in range(2):
		DungeonFloorDressing.build_market_stall(room, centers[0] + Vector3(-4.8 + float(stall_i) * 9.6, 0.0, -10.0), 0.0, dry, cloth, bronze)
		var stall := room.get_child(room.get_child_count() - 1)
		stall.name = "VestibuleMarketStall_%d" % stall_i
	# Residential: camp beds against the side walls, clear of the central route.
	for bed_i in range(2):
		var side: float = -1.0 if bed_i == 0 else 1.0
		DungeonFloorDressing.build_camp_bed(room, centers[1] + Vector3(side * 11.2, 0.0, 3.8), side * PI * 0.5, dry, stone, cloth)
		var bed := room.get_child(room.get_child_count() - 1)
		bed.name = "VestibuleCampBed_%d" % bed_i
	# Archive: shallow shelves preserve the aisle while filling the far wall.
	for shelf_i in range(2):
		DungeonFloorDressing.build_archive_shelf(room, centers[2] + Vector3(-5.0 + float(shelf_i) * 10.0, 0.0, -10.8), 0.0, dry, stone, bronze)
		var shelf := room.get_child(room.get_child_count() - 1)
		shelf.name = "VestibuleArchiveShelf_%d" % shelf_i
	# Temple: split stone benches leave a broad central processional aisle.
	for row in range(4):
		for half in range(2):
			var side: float = -1.0 if half == 0 else 1.0
			DungeonFloorDressing.build_temple_bench(room, centers[3] + Vector3(side * 1.92, 0.0, -7.2 + float(row) * 3.5), 0.0, stone)
			var bench := room.get_child(room.get_child_count() - 1)
			bench.name = "VestibuleTempleBench_%d_%d" % [row, half]

func _add_vestibule_inscriptions(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	if not _is_sunken_vestibule(floor_i):
		return
	# Six chamber emblems (one mesh each) and two story props surface the drowned
	# city's archaeology. Plaques sit inside chamber interiors, well clear of cell
	# boundaries: decoration only, no lights, no collision and no save state.
	# Every surface here belongs to the closed vestibule set, so six chamber
	# emblems and two multi-part clues reuse eight cached materials instead of
	# spawning a new material per chip, band or link.
	var basalt_mat := DungeonFloorDressing.vestibule_surface_material("wet_basalt")
	var dry_mat := DungeonFloorDressing.vestibule_surface_material("dry_basalt")
	var limestone_mat := DungeonFloorDressing.vestibule_surface_material("limestone")
	var mortar_mat := DungeonFloorDressing.vestibule_surface_material("mortar")
	var bronze_mat := DungeonFloorDressing.vestibule_surface_material("aged_bronze")
	var verdigris_mat := DungeonFloorDressing.vestibule_surface_material("oxidized_bronze")
	var accent_mat := DungeonFloorDressing.vestibule_surface_material("restrained_accent")
	var offsets: Array[Vector3] = [
		Vector3(-7.0, 0.0, 0.0), Vector3(7.0, 0.0, 0.0),
		Vector3(-7.0, 0.0, 0.0), Vector3(7.0, 0.0, 0.0),
		Vector3(0.0, 0.0, 11.0), Vector3(0.0, 0.0, -11.0),
	]
	var centers: Array[Vector3] = []
	for chamber_i in range(CHAMBER_RECTS.size()):
		var center: Vector3 = _chamber_world_center(CHAMBER_RECTS[chamber_i])
		centers.append(center)
		var emblem := Node3D.new()
		emblem.name = "VestibuleEmblem_%d" % chamber_i
		emblem.position = center + offsets[chamber_i] + Vector3(0, 0.36, 0)
		# A one-metre motif vanished into a sixteen-metre cell. The emblems are
		# civic seals, so they read at walking distance without becoming monuments.
		emblem.scale = Vector3(1.7, 1.4, 1.7)
		room.add_child(emblem)
		# Nothing floats. Dungeon lights cast no shadows at Low, so a thin mortar
		# skirt is the only contact line the player will see under a seal.
		DungeonFloorDressing.cylinder(emblem, "EmblemGroundGrime", Vector3(0, 0.002, 0), 1.55, 1.55, 0.012, mortar_mat, 24)
		# Six chamber silhouettes: coin, hearth, lectern, temple seal, forum
		# rings and sanctum crown. Every profile is built from floor-resting
		# geometry so nothing intersects the paving at Low or High quality.
		match chamber_i:
			0:
				DungeonFloorDressing.cylinder(emblem, "EmblemCoin", Vector3(0, 0.045, 0), 0.56, 0.64, 0.10, bronze_mat, 18)
				DungeonFloorDressing.cylinder(emblem, "EmblemCoinInset", Vector3(0, 0.112, 0), 0.30, 0.32, 0.035, verdigris_mat, 16)
			1:
				DungeonFloorDressing.box(emblem, "EmblemHearth", Vector3(0, 0.04, 0), Vector3(1.30, 0.10, 1.30), dry_mat)
				DungeonFloorDressing.box(emblem, "EmblemHearthStone", Vector3(0.18, 0.13, 0.14), Vector3(0.66, 0.08, 0.66), limestone_mat)
			2:
				DungeonFloorDressing.box(emblem, "EmblemLectern", Vector3(0, 0.10, 0), Vector3(0.92, 0.20, 0.62), dry_mat)
				var tablet := DungeonFloorDressing.box(emblem, "EmblemTablet", Vector3(0, 0.58, -0.06), Vector3(0.80, 0.92, 0.08), limestone_mat)
				tablet.rotation.x = -0.30
			3:
				_add_vestibule_ring(emblem, "EmblemTempleSeal", Vector3(0, 0.047, 0), 1.02, 1.16, accent_mat)
				DungeonFloorDressing.cylinder(emblem, "EmblemTempleDisc", Vector3(0, 0.045, 0), 0.40, 0.42, 0.07, limestone_mat, 16)
			4:
				_add_vestibule_ring(emblem, "EmblemForumOuter", Vector3(0, 0.047, 0), 1.30, 1.42, accent_mat)
				_add_vestibule_ring(emblem, "EmblemForumInner", Vector3(0, 0.049, 0), 0.62, 0.70, bronze_mat)
				DungeonFloorDressing.cylinder(emblem, "EmblemForumDisc", Vector3(0, 0.042, 0), 0.42, 0.44, 0.06, dry_mat, 16)
			_:
				DungeonFloorDressing.box(emblem, "EmblemSanctumPlinth", Vector3(0, 0.08, 0), Vector3(1.12, 0.16, 1.12), limestone_mat)
				# A civic crown, not a crystal: a low ring of bronze and stone
				# points, two of them snapped sideways and one missing, so the
				# seal reads as broken jewellery rather than a mobile-game gem.
				var crown := Node3D.new()
				crown.name = "EmblemSanctumCrown"
				emblem.add_child(crown)
				var prong_angles: Array[float] = [-1.05, -0.63, -0.21, 0.21, 0.63, 1.05]
				for prong_i in range(prong_angles.size()):
					if prong_i == 4:
						continue
					var prong := MeshInstance3D.new()
					prong.name = "SanctumProng_%d" % prong_i
					var prong_mesh := PrismMesh.new()
					var prong_height: float = 0.26 if prong_i % 2 == 0 else 0.34
					prong_mesh.size = Vector3(0.15, prong_height, 0.15)
					prong.mesh = prong_mesh
					prong.material_override = bronze_mat if prong_i % 2 == 0 else limestone_mat
					var prong_angle: float = prong_angles[prong_i]
					prong.position = Vector3(cos(prong_angle) * 0.40, 0.16 + prong_height * 0.5, sin(prong_angle) * 0.40)
					if prong_i == 2:
						prong.rotation.z = 0.30
					elif prong_i == 1:
						prong.rotation.x = -0.22
					crown.add_child(prong)
	_add_vestibule_furniture(room, centers)
	var plan: Dictionary = vestibule_inscription_plan(floor_i)
	var clue_indices: Array = plan["clue_indices"]
	for slot in range(clue_indices.size()):
		var clue_index: int = int(clue_indices[slot])
		var chamber_index: int = (floor_i + slot * 3) % CHAMBER_RECTS.size()
		var center: Vector3 = centers[chamber_index]
		var emblem_spot: Vector3 = center + offsets[chamber_index]
		var toward_center: Vector3 = (center - emblem_spot).normalized()
		var prop_pos: Vector3 = emblem_spot + toward_center * 3.0
		var prop := Node3D.new()
		prop.name = "VestibuleStoryProp_%d" % clue_index
		prop.position = prop_pos + Vector3(0, 0.36, 0)
		room.add_child(prop)
		# Each clue is a small piece of readable archaeology rather than one
		# primitive card: silt bands, chain links, a leaning oath-stone, a
		# fuelless lamp, a tide dial, a torn memorial, a sealed chest and a tally.
		var label_height: float = 2.60
		match clue_index:
			0:
				DungeonFloorDressing.box(prop, "StrataBase", Vector3(0, 0.04, 0), Vector3(1.70, 0.10, 0.78), dry_mat)
				var strata_wet: Array = []
				var strata_dry: Array = []
				for band in range(4):
					var band_size := Vector3(1.92 - float(band) * 0.10, 0.14, 0.11)
					var band_xform := Transform3D(Basis.from_euler(Vector3.ZERO).scaled(band_size), Vector3(0, 0.16 + float(band) * 0.17, 0))
					if band % 2 == 0:
						strata_wet.append(band_xform)
					else:
						strata_dry.append(band_xform)
				var strata_box := _vestibule_part_box()
				_add_vestibule_part_batch(prop, "StrataBandsWet", "wet_basalt", strata_wet, strata_box)
				_add_vestibule_part_batch(prop, "StrataBandsDry", "dry_basalt", strata_dry, strata_box)
			1:
				DungeonFloorDressing.cylinder(prop, "ChainPin", Vector3(0, 0.14, 0), 0.11, 0.13, 0.26, verdigris_mat, 10)
				var links_bronze: Array = []
				var links_patina: Array = []
				for link_i in range(4):
					var link_xform := Transform3D(
						Basis.from_euler(Vector3(PI * 0.5, 0.0, 0.22 * float(link_i % 2))),
						Vector3(-0.62 + float(link_i) * 0.42, 0.07, 0.04 * float(link_i % 2))
					)
					if link_i % 2 == 0:
						links_bronze.append(link_xform)
					else:
						links_patina.append(link_xform)
				var link_torus := _vestibule_part_torus()
				_add_vestibule_part_batch(prop, "ChainLinksBronze", "aged_bronze", links_bronze, link_torus)
				_add_vestibule_part_batch(prop, "ChainLinksPatina", "oxidized_bronze", links_patina, link_torus)
				label_height = 1.50
			2:
				DungeonFloorDressing.box(prop, "TabletBase", Vector3(0, 0.09, 0), Vector3(1.26, 0.18, 0.58), dry_mat)
				var founder_tablet := DungeonFloorDressing.box(prop, "TabletStone", Vector3(0, 0.80, 0), Vector3(0.96, 1.22, 0.14), limestone_mat)
				founder_tablet.rotation.x = -0.05
				DungeonFloorDressing.box(prop, "TabletNamePlate", Vector3(0, 0.90, 0.085), Vector3(0.54, 0.22, 0.04), bronze_mat)
				var shard := DungeonFloorDressing.box(prop, "TabletFallenCorner", Vector3(0.62, 0.10, 0.18), Vector3(0.28, 0.18, 0.44), limestone_mat)
				shard.rotation = Vector3(0.0, 0.5, 0.3)
				label_height = 2.25
			3:
				DungeonFloorDressing.cylinder(prop, "LanternBase", Vector3(0, 0.05, 0), 0.34, 0.44, 0.10, verdigris_mat, 12)
				DungeonFloorDressing.cylinder(prop, "LanternPost", Vector3(0, 0.62, 0), 0.05, 0.06, 1.18, bronze_mat, 8)
				DungeonFloorDressing.cylinder(prop, "LanternBowl", Vector3(0, 1.20, 0), 0.24, 0.15, 0.12, bronze_mat, 10)
				var flame := MeshInstance3D.new()
				flame.name = "LanternFuellessFlame"
				var flame_mesh := SphereMesh.new()
				flame_mesh.radius = 0.16
				flame_mesh.height = 0.32
				flame.mesh = flame_mesh
				flame.material_override = accent_mat
				flame.position = Vector3(0, 1.31, 0)
				prop.add_child(flame)
				DungeonFloorDressing.cylinder(prop, "LanternCap", Vector3(0, 1.52, 0), 0.26, 0.09, 0.12, bronze_mat, 10)
				label_height = 2.05
			4:
				DungeonFloorDressing.cylinder(prop, "TideDialBase", Vector3(0, 0.05, 0), 0.46, 0.56, 0.10, verdigris_mat, 16)
				DungeonFloorDressing.cylinder(prop, "TideDialPedestal", Vector3(0, 0.44, 0), 0.24, 0.30, 0.70, verdigris_mat, 12)
				DungeonFloorDressing.cylinder(prop, "TideDialFace", Vector3(0, 0.83, 0), 0.56, 0.58, 0.08, bronze_mat, 24)
				var needle := DungeonFloorDressing.box(prop, "TideDialNeedle", Vector3(0, 0.885, 0), Vector3(0.78, 0.035, 0.07), accent_mat)
				needle.rotation.y = 0.65
				label_height = 1.55
			5:
				DungeonFloorDressing.box(prop, "MemorialBase", Vector3(0, 0.07, 0), Vector3(0.78, 0.14, 0.78), dry_mat)
				DungeonFloorDressing.cylinder(prop, "MemorialPole", Vector3(0, 1.05, 0), 0.055, 0.07, 1.96, verdigris_mat, 8)
				DungeonFloorDressing.box(prop, "MemorialCrossbar", Vector3(0, 1.98, 0), Vector3(1.12, 0.08, 0.08), verdigris_mat)
				var cloth_left := DungeonFloorDressing.box(prop, "MemorialClothMain", Vector3(-0.22, 1.42, 0.02), Vector3(0.76, 0.98, 0.035), limestone_mat)
				cloth_left.rotation.z = -0.03
				DungeonFloorDressing.box(prop, "MemorialClothTorn", Vector3(0.38, 1.52, 0.02), Vector3(0.28, 0.68, 0.03), limestone_mat)
				label_height = 2.55
			6:
				DungeonFloorDressing.box(prop, "ArchiveChestBody", Vector3(0, 0.36, 0), Vector3(1.18, 0.72, 0.74), verdigris_mat)
				DungeonFloorDressing.box(prop, "ArchiveChestLid", Vector3(0, 0.78, 0), Vector3(1.24, 0.18, 0.80), bronze_mat)
				DungeonFloorDressing.box(prop, "ArchiveChestLock", Vector3(0, 0.55, 0.39), Vector3(0.28, 0.30, 0.06), bronze_mat)
				label_height = 1.60
			_:
				DungeonFloorDressing.cylinder(prop, "TallyBase", Vector3(0, 0.06, 0), 0.42, 0.50, 0.12, dry_mat, 12)
				DungeonFloorDressing.cylinder(prop, "TallyPost", Vector3(0, 0.95, 0), 0.23, 0.29, 1.66, limestone_mat, 12)
				for notch in range(4):
					DungeonFloorDressing.box(prop, "TallyNotch_%d" % notch, Vector3(0, 0.55 + float(notch) * 0.30, 0.26), Vector3(0.12, 0.08, 0.10), mortar_mat)
				label_height = 2.30
		# The prop's own contact skirt, same rule as the emblems.
		DungeonFloorDressing.cylinder(prop, "StoryPropGroundGrime", Vector3(0, 0.002, 0), 1.05, 1.05, 0.012, mortar_mat, 20)
		prop.set_meta("surface_height", 0.36)
		prop.set_meta("label_height", label_height)
		# Mount the clue beside its artifact, facing back into the chamber. The
		# old billboard text floated through walls and read like a debug marker.
		var plaque_side := Vector3(toward_center.z, 0.0, -toward_center.x)
		var plaque_pos: Vector3 = prop_pos + plaque_side * 2.45
		_add_vestibule_plaque(
			room,
			"VestibuleStoryPlaque_%d" % clue_index,
			"VestibuleStoryLabel_%d" % clue_index,
			VESTIBULE_STORY_CLUES[clue_index],
			plaque_pos,
			Vector3.BACK,
			limestone_mat,
			bronze_mat,
			dry_mat
		)
	# The archive record is fixed to its own stone mount between the shelves.
	_add_vestibule_plaque(
		room,
		"VestibuleRecordPlaque",
		"VestibuleRecordLabel",
		"ARCHIVE RECORD: " + str(plan["record"]),
		centers[2] + offsets[2] + Vector3(0, 0, -8.7),
		Vector3.BACK,
		limestone_mat,
		bronze_mat,
		dry_mat,
		true
	)

func layout_signature(floor_i: int) -> String:
	# Stable fingerprint of a floor's maze and landmark placement, used by the
	# validation harness to prove same-seed rebuilds are identical.
	_generate_maze(floor_i)
	var links: Array[String] = []
	for link_key in _maze_links.keys():
		links.append(str(link_key))
	links.sort()
	var landmarks: Array[String] = []
	for entry_value in get_floor_landmarks(floor_i):
		var entry: Dictionary = entry_value
		var cell: Vector2i = entry["cell"]
		landmarks.append("%s@%d,%d" % [str(entry["kind"]), cell.x, cell.y])
	landmarks.sort()
	var links_text := ""
	for link in links:
		links_text += link + ";"
	var landmark_text := ""
	for landmark in landmarks:
		landmark_text += landmark + ";"
	return links_text + "|" + landmark_text

func get_floor_story(floor_i: int) -> Dictionary:
	var safe_floor: int = clampi(floor_i, 0, FLOORS - 1)
	var band: int = int(safe_floor / 10)
	var palette: Dictionary = _floor_palette(safe_floor)
	return {
		"culture":str(palette.get("civilization", "Forgotten Civilization")),
		"record":str(CIVILIZATION_FLOOR_RECORDS[band][safe_floor % 10])
	}

func _add_civilization_architecture(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	# Distinct civic landmarks give each ten-floor culture its own architectural language.
	var band: int = int(floor_i / 10)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 61193
	var candidates: Array[Vector2i] = []
	for cell in _maze_cells:
		if cell != MAZE_START and cell != MAZE_GOAL and not _is_trial_forum_cell(cell):
			candidates.append(cell)
	_shuffle_cells(candidates, rng)
	var culture_mat := StandardMaterial3D.new()
	culture_mat.albedo_color = trim.lightened(0.12)
	culture_mat.roughness = 0.48
	culture_mat.metallic = 0.48 if band in [0, 2, 4, 8, 9] else 0.18
	var glow_mat := StandardMaterial3D.new()
	glow_mat.albedo_color = glow
	glow_mat.emission_enabled = true
	glow_mat.emission = glow
	glow_mat.emission_energy_multiplier = 1.1
	glow_mat.roughness = 0.28
	for i in range(mini(5, candidates.size())):
		var cell: Vector2i = candidates[i]
		var center: Vector3 = _maze_cell_position(cell)
		var side: float = -1.0 if i % 2 == 0 else 1.0
		var pos: Vector3 = center + Vector3(side * rng.randf_range(3.0, 3.65), 0.0, rng.randf_range(-3.0, 3.0))
		match band:
			0: # Bronze civic pylons and oath plaques.
				for flank in [-1.0, 1.0]:
					var p := MeshInstance3D.new()
					var m := CylinderMesh.new(); m.top_radius = 0.22; m.bottom_radius = 0.34; m.height = 3.0
					p.mesh = m; p.material_override = culture_mat; p.position = pos + Vector3(flank * 0.65, 1.5, 0); room.add_child(p)
				_make_box(room, "ConcordOathPlaque", pos + Vector3(0, 2.85, 0), Vector3(1.9, 0.38, 0.3), glow, true)
			1: # Living roots arch around fungal lanterns.
				for root_i in range(3):
					var root := MeshInstance3D.new()
					var m := CylinderMesh.new(); m.top_radius = 0.06; m.bottom_radius = 0.32; m.height = 3.4 + float(root_i) * 0.3
					root.mesh = m; root.material_override = _cave_material(accent); root.position = pos + Vector3((float(root_i) - 1.0) * 0.48, 1.55, 0); root.rotation.z = (float(root_i) - 1.0) * 0.28; room.add_child(root)
				_add_cave_mushroom(room, pos + Vector3(0, 0.0, 0.45), glow, 1.3)
			2: # Six-sided crystal pylons and a rotating halo.
				var pylon := MeshInstance3D.new(); var prism := PrismMesh.new(); prism.size = Vector3(1.0, 3.1, 0.9); pylon.mesh = prism; pylon.material_override = glow_mat; pylon.position = pos + Vector3(0, 1.55, 0); pylon.rotation.y = rng.randf_range(0.0, TAU); room.add_child(pylon)
				var halo_root := Node3D.new(); halo_root.position = pos + Vector3(0, 1.5, 0); halo_root.set_script(load("res://entities/animated_dungeon_prop.gd")); halo_root.set("spin_speed", 0.42); halo_root.set("bob_height", 0.025); room.add_child(halo_root)
				var halo := MeshInstance3D.new(); var ring := TorusMesh.new(); ring.inner_radius = 0.7; ring.outer_radius = 0.76; halo.mesh = ring; halo.material_override = glow_mat; halo.rotation.x = PI * 0.5; halo_root.add_child(halo)
			3: # Royal sarcophagi and grave seals.
				var tomb := _make_box(room, "CourtSarcophagus", pos + Vector3(0, 0.55, 0), Vector3(1.7, 0.8, 2.1), stone.lightened(0.1)); tomb.rotation.y = rng.randf_range(-0.25, 0.25)
				_make_box(room, "RoyalSeal", pos + Vector3(0, 1.02, 0), Vector3(0.75, 0.10, 0.3), glow, true)
			4: # Foundry chimneys and slag channels.
				var vent := MeshInstance3D.new(); var m := CylinderMesh.new(); m.top_radius = 0.32; m.bottom_radius = 0.5; m.height = 2.1; vent.mesh = m; vent.material_override = culture_mat; vent.position = pos + Vector3(0, 1.05, 0); room.add_child(vent)
				_make_box(room, "ForgeSlagRun", pos + Vector3(0, 0.38, 0.72), Vector3(1.3, 0.08, 0.25), glow, true)
				for flank in [-1.0, 1.0]:
					_make_box(room, "ForgeRivet", pos + Vector3(flank * 0.38, 1.1, 0.25), Vector3(0.16, 1.5, 0.2), trim)
			5: # Frost monastery mirror obelisks.
				var mirror := _make_box(room, "FrostMirror", pos + Vector3(0, 1.5, 0), Vector3(0.22, 3.0, 1.5), glow, true); mirror.rotation.y = 0.25 * side
				_make_box(room, "MirrorPedestal", pos + Vector3(0, 0.38, 0), Vector3(1.4, 0.7, 1.2), stone.lightened(0.14))
			6: # Tide columns and branching coral crowns.
				for flank in [-1.0, 1.0]:
					var column := MeshInstance3D.new(); var m := CylinderMesh.new(); m.top_radius = 0.26; m.bottom_radius = 0.42; m.height = 2.7; column.mesh = m; column.material_override = culture_mat; column.position = pos + Vector3(flank * 0.5, 1.35, 0); room.add_child(column)
				_add_cave_mushroom(room, pos + Vector3(0, 0.0, 0.5), glow, 1.1)
			7: # Great roots form a living canopy.
				_add_root_cluster(room, pos, accent)
				_make_box(room, "RootMemoryPlate", pos + Vector3(0, 1.5, 0.6), Vector3(1.2, 0.16, 0.55), glow, true)
			8: # Starless black-glass menhirs and orbiting shards.
				var monolith := _make_box(room, "VoidMenhir", pos + Vector3(0, 1.7, 0), Vector3(0.72, 3.4, 0.55), stone.darkened(0.5)); monolith.rotation.z = side * 0.08
				var orbit := Node3D.new(); orbit.position = pos + Vector3(0, 1.8, 0); orbit.set_script(load("res://entities/animated_dungeon_prop.gd")); orbit.set("spin_speed", 0.55); room.add_child(orbit)
				for shard_i in range(3):
					_make_box(orbit, "VoidShard", Vector3(cos(float(shard_i) * TAU / 3.0) * 0.8, 0, sin(float(shard_i) * TAU / 3.0) * 0.8), Vector3(0.16, 0.45, 0.16), glow, true)
			9: # Astral archive orreries and star-map pillars.
				_make_box(room, "ArchiveOrreryBase", pos + Vector3(0, 0.45, 0), Vector3(1.9, 0.8, 1.9), trim)
				var orrery := Node3D.new(); orrery.position = pos + Vector3(0, 1.65, 0); orrery.set_script(load("res://entities/animated_dungeon_prop.gd")); orrery.set("spin_speed", 0.24); orrery.set("bob_height", 0.04); room.add_child(orrery)
				for ring_i in range(3):
					var ring_node := MeshInstance3D.new(); var ring_mesh := TorusMesh.new(); ring_mesh.inner_radius = 0.65 + float(ring_i) * 0.18; ring_mesh.outer_radius = ring_mesh.inner_radius + 0.05; ring_node.mesh = ring_mesh; ring_node.material_override = glow_mat; ring_node.rotation = Vector3(0.5 + float(ring_i) * 0.6, float(ring_i) * 0.45, 0); orrery.add_child(ring_node)
				var star := MeshInstance3D.new(); var star_mesh := SphereMesh.new(); star_mesh.radius = 0.18; star_mesh.height = 0.36; star.mesh = star_mesh; star.material_override = glow_mat; star.position.y = 0.95; orrery.add_child(star)


func _add_district_label(room: Node3D, text_value: String, position_value: Vector3, glow: Color) -> void:
	var label_node := Label3D.new()
	label_node.name = "CivilizationDistrictSign"
	label_node.text = text_value.to_upper()
	label_node.font_size = 24
	label_node.position = position_value
	label_node.modulate = glow.lightened(0.25)
	label_node.outline_size = 6
	label_node.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	room.add_child(label_node)

func _add_civic_building(room: Node3D, center: Vector3, stone: Color, trim: Color, glow: Color, variation: int) -> void:
	# Ruined but legible civic shell: foundation, back/side walls, pitched roof and lit door.
	var base := _make_box(room, "CivicBuildingFoundation", center + Vector3(0, 0.28, 0), Vector3(7.2, 0.56, 6.6), trim)
	base.rotation.y = float(variation % 4) * PI * 0.5
	_make_box(room, "CivicBuildingRearWall", center + Vector3(0, 2.0, -2.9), Vector3(7.0, 3.5, 0.5), stone)
	_make_box(room, "CivicBuildingSideWall", center + Vector3(-3.25, 1.8, 0), Vector3(0.5, 3.0, 5.8), stone.darkened(0.08))
	_make_box(room, "CivicBuildingSideWall", center + Vector3(3.25, 1.8, 0), Vector3(0.5, 3.0, 5.8), stone.darkened(0.08))
	var roof_left := _make_box(room, "CivicBuildingRoofSlope", center + Vector3(-1.72, 3.78, 0), Vector3(3.8, 0.38, 7.1), trim)
	roof_left.rotation.z = -0.48
	var roof_right := _make_box(room, "CivicBuildingRoofSlope", center + Vector3(1.72, 3.78, 0), Vector3(3.8, 0.38, 7.1), trim)
	roof_right.rotation.z = 0.48
	for side in [-1.0, 1.0]:
		_make_box(room, "CivicDoorJamb", center + Vector3(side * 1.05, 1.35, 3.0), Vector3(0.25, 2.7, 0.35), trim)
	_make_box(room, "CivicDoorLintel", center + Vector3(0, 2.7, 3.0), Vector3(2.4, 0.3, 0.4), trim)
	_make_box(room, "CivicDoorLight", center + Vector3(0, 1.25, 3.08), Vector3(1.25, 1.9, 0.08), glow.darkened(0.15), true)
	if variation % 2 == 0:
		_make_box(room, "CivicWindowGlow", center + Vector3(-2.2, 2.0, 0.28), Vector3(0.9, 0.8, 0.1), glow, true)
		_make_box(room, "CivicWindowGlow", center + Vector3(2.2, 2.0, 0.28), Vector3(0.9, 0.8, 0.1), glow, true)

func _add_market_stall(room: Node3D, center: Vector3, stone: Color, trim: Color, glow: Color, variation: int) -> void:
	_make_box(room, "CivicMarketCounter_%d" % variation, center + Vector3(0, 0.68, 0), Vector3(5.4, 1.1, 2.1), stone.lightened(0.08))
	_make_box(room, "MarketCounterTrim", center + Vector3(0, 1.22, 1.08), Vector3(5.5, 0.14, 0.16), trim)
	for side in [-1.0, 1.0]:
		_make_cylinder(room, "MarketCanopyPost", center + Vector3(side * 2.45, 2.0, -0.65), 0.12, 0.16, 3.0, trim, false, 8)
	var canopy := _make_box(room, "MarketCanopy", center + Vector3(0, 3.35, -0.65), Vector3(5.8, 0.28, 3.0), glow.darkened(0.22 if variation % 2 == 0 else 0.08), true)
	canopy.rotation.z = 0.025 * float(variation % 3 - 1)
	for crate_i in range(2):
		_make_box(room, "MarketCargoCrate", center + Vector3(-1.35 + float(crate_i) * 2.7, 0.55, 1.7), Vector3(1.0, 1.0, 0.9), trim.darkened(0.18))

func _add_abandoned_civic_ruin(room: Node3D, center: Vector3, stone: Color, trim: Color, glow: Color, variation: int) -> void:
	# Broken roofline and collapsed masonry communicate an abandoned quarter.
	_make_box(room, "RuinFoundation", center + Vector3(0, 0.22, 0), Vector3(8.0, 0.44, 7.0), stone.darkened(0.12))
	for side in [-1.0, 1.0]:
		var remnant := _make_box(room, "RuinWallRemnant", center + Vector3(side * 3.3, 1.4, -2.2), Vector3(0.55, 2.8 + float(variation % 3) * 0.55, 5.2), trim.darkened(0.1))
		remnant.rotation.z = side * 0.05
	for i in range(5):
		var rubble := _make_box(room, "CollapsedCivicMasonry", center + Vector3(-2.5 + float(i) * 1.15, 0.42, 2.1 + float(i % 2) * 0.45), Vector3(1.3, 0.72, 1.0), stone.lightened(0.04 * float(i % 2)))
		rubble.rotation.y = float(i) * 0.27
	_make_box(room, "RuinMemorySeal", center + Vector3(0, 1.2, -2.45), Vector3(1.8, 0.16, 0.18), glow, true)

func _add_civilization_districts(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	# Four named city quarters plus a transit ward surround the central forum and raid sanctum.
	var band: int = int(floor_i / 10)
	var west_exchange := _maze_cell_position(Vector2i(2, 4))
	var east_residential := _maze_cell_position(Vector2i(10, 4))
	var west_archive := _maze_cell_position(Vector2i(2, 8))
	var east_temple := _maze_cell_position(Vector2i(10, 8))
	var entrance_ward := _maze_cell_position(Vector2i(MAZE_CENTER, 1))
	_add_district_label(room, "The Transit Ward", entrance_ward + Vector3(0, 6.8, -4.5), glow)
	_add_district_label(room, "The Exchange Quarter", west_exchange + Vector3(0, 6.4, -8.0), glow)
	_add_district_label(room, "The Residential Ward", east_residential + Vector3(0, 6.4, -8.0), glow)
	_add_district_label(room, "The Abandoned Archive", west_archive + Vector3(0, 6.4, -8.0), glow)
	_add_district_label(room, "The Sacred Precinct", east_temple + Vector3(0, 6.4, -8.0), glow)
	# Entrance ward: broad gate markers and expedition waystones.
	for side in [-1.0, 1.0]:
		_add_pillar(room, entrance_ward + Vector3(side * 11.0, 0, -3.0), stone.lightened(0.08), trim)
		_add_dungeon_ring(room, "TransitWardSeal", entrance_ward + Vector3(side * 11.0, 0.42, 4.0), 1.0, 1.25, glow, true)
	# Exchange quarter: two market rows flank an open trading square.
	_add_market_stall(room, west_exchange + Vector3(-8.0, 0, -8.0), stone, trim, glow, 0)
	_add_market_stall(room, west_exchange + Vector3(8.0, 0, -8.0), stone, trim, accent, 1)
	_add_civic_building(room, west_exchange + Vector3(-8.0, 0, 8.0), stone, trim, glow, 2)
	# Residential quarter: recognisable house fronts face onto a shared street.
	_add_civic_building(room, east_residential + Vector3(-8.0, 0, -8.0), stone, trim, glow, 3)
	_add_civic_building(room, east_residential + Vector3(8.0, 0, -8.0), stone, trim, glow, 4)
	_add_civic_building(room, east_residential + Vector3(-8.0, 0, 8.0), stone.darkened(0.08), trim, glow, 5)
	# Archive quarter is visibly abandoned, with collapsed facades and memory seals.
	_add_abandoned_civic_ruin(room, west_archive + Vector3(-8.0, 0, -8.0), stone, trim, glow, 1)
	_add_abandoned_civic_ruin(room, west_archive + Vector3(8.0, 0, -8.0), stone.darkened(0.05), trim, glow, 2)
	_add_broken_column(room, west_archive + Vector3(8.0, 0, 8.0), stone, 2.4)
	# Sacred precinct: four altar pylons and a culture-specific centrepiece.
	for side in [-1.0, 1.0]:
		for depth in [-1.0, 1.0]:
			var p := east_temple + Vector3(side * 10.0, 0.0, depth * 9.0)
			_add_pillar(room, p, stone, trim)
			_add_dungeon_ring(room, "PrecinctPylonSeal", p + Vector3(0, 0.40, 0), 1.1, 1.3, glow, true)
	match band:
		1, 7:
			_add_root_cluster(room, east_temple, accent)
			_add_cave_mushroom(room, east_temple + Vector3(0, 0, 5), glow, 1.8)
		2, 9:
			_add_crystal(room, east_temple + Vector3(0, 0.4, 0), glow, 2.0)
		4:
			_add_make_shifted_brazier(room, east_temple, glow, trim)
		6:
			_add_water_pool(room, east_temple + Vector3(0, 0, 0), glow)
		8:
			var void_marker := _make_box(room, "StarlessPrecinctMenhir", east_temple + Vector3(0, 2.6, 0), Vector3(1.4, 5.2, 1.0), stone.darkened(0.55))
			void_marker.rotation.z = -0.07
		_:
			_make_cylinder(room, "PrecinctAltar", east_temple + Vector3(0, 1.15, 0), 1.1, 1.55, 1.8, trim, false, 12)
	# Each floor records a short piece of the district's fate in-world.
	var memorial := Label3D.new()
	memorial.name = "CivilizationEnvironmentalStory"
	memorial.text = "FLOOR %03d  •  %s\n%s" % [floor_i + 1, str(_floor_palette(floor_i).get("civilization", "Forgotten Civilization")), str(CIVILIZATION_FLOOR_RECORDS[band][floor_i % 10])]
	memorial.font_size = 15
	memorial.position = west_archive + Vector3(0, 2.1, 5.4)
	memorial.modulate = trim.lightened(0.25)
	memorial.outline_size = 4
	memorial.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	room.add_child(memorial)

func _add_make_shifted_brazier(room: Node3D, center: Vector3, glow: Color, trim: Color) -> void:
	_make_box(room, "CinderPrecinctForge", center + Vector3(0, 0.9, 0), Vector3(4.0, 1.8, 4.0), trim.darkened(0.28))
	_add_torch(room, center + Vector3(0, 1.7, 0), glow)

func _add_arch_beam(parent: Node3D, start: Vector3, finish: Vector3, radius: float, material_color: Color) -> void:
	var direction := finish - start
	if direction.length_squared() < 0.0001:
		return
	var beam := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius * 0.88
	mesh.bottom_radius = radius
	mesh.height = direction.length() + 0.08
	mesh.radial_segments = 8
	beam.mesh = mesh
	beam.material_override = _cave_material(material_color)
	beam.position = (start + finish) * 0.5
	beam.quaternion = Quaternion(Vector3.UP, direction.normalized())
	parent.add_child(beam)

func _add_vault_arch(room: Node3D, center: Vector3, width: float, spring_height: float, rise: float, color: Color) -> void:
	# Segmented stone ribs frame the overhead space without narrowing the playable floor.
	var segments: int = 12
	for i in range(segments):
		var a0: float = PI - PI * float(i) / float(segments)
		var a1: float = PI - PI * float(i + 1) / float(segments)
		var p0 := center + Vector3(cos(a0) * width * 0.5, spring_height + sin(a0) * rise, 0)
		var p1 := center + Vector3(cos(a1) * width * 0.5, spring_height + sin(a1) * rise, 0)
		_add_arch_beam(room, p0, p1, 0.26, color)
	_make_box(room, "VaultCrownKeystone", center + Vector3(0, spring_height + rise + 0.12, 0), Vector3(0.72, 0.38, 0.52), color.lightened(0.12))

func _add_passage_frame(room: Node3D, center: Vector3, rotate_y: float, stone: Color, trim: Color, glow: Color) -> void:
	var frame := Node3D.new()
	frame.name = "CivilizationPassageFrame"
	frame.position = center
	frame.rotation.y = rotate_y
	room.add_child(frame)
	for side in [-1.0, 1.0]:
		_make_box(frame, "PassagePier", Vector3(side * 3.65, 2.05, 0), Vector3(0.68, 4.1, 0.92), stone)
		_make_box(frame, "PassageFoot", Vector3(side * 3.65, 0.36, 0), Vector3(1.02, 0.72, 1.28), trim)
		_make_box(frame, "PassageCapital", Vector3(side * 3.65, 4.02, 0), Vector3(1.0, 0.36, 1.24), trim)
	_make_box(frame, "PassageLintel", Vector3(0, 4.12, 0), Vector3(8.0, 0.64, 1.05), trim)
	_make_box(frame, "PassageKeystone", Vector3(0, 4.55, 0), Vector3(0.82, 0.22, 1.12), glow, true)
	var light := OmniLight3D.new()
	light.name = "PassageAccentLight"
	light.light_color = glow
	light.position = Vector3(0, 3.45, -0.35)
	frame.add_child(light)
	if _build_stage_a:
		_configure_dungeon_light(light, 0.34, 7.0, false)
	else:
		light.light_energy = 0.34
		light.omni_range = 7.0

func _add_civilization_heart(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	# One memorable monument in the shared central hall gives each ten-floor culture a strong identity.
	var band: int = int(floor_i / 10)
	var hub := _central_hall_center()
	_add_dungeon_ring(room, "MemoryHallOuterInlay", hub + Vector3(0, 0.365, 0), 18.8, 19.2, trim, false)
	_add_dungeon_ring(room, "MemoryHallInnerInlay", hub + Vector3(0, 0.372, 0), 13.0, 13.4, glow, true)
	for i in range(8):
		var angle: float = TAU * float(i) / 8.0
		var marker := _make_box(room, "MemoryHallRadialMark", hub + Vector3(cos(angle) * 16.0, 0.39, sin(angle) * 16.0), Vector3(2.8, 0.055, 0.28), trim.lightened(0.08))
		marker.rotation.y = -angle
	var center_plinth := _make_cylinder(room, "CivilizationMemoryPlinth", hub + Vector3(0, 0.72, 0), 3.6, 4.2, 0.62, stone.lightened(0.12), false, 10)
	center_plinth.rotation.y = 0.2
	match band:
		0: # Gilded Concord: oath obelisk and bronze crown.
			_make_cylinder(room, "ConcordOathObelisk", hub + Vector3(0, 4.0, 0), 0.9, 1.25, 6.4, trim.lightened(0.18), false, 8)
			_add_dungeon_ring(room, "ConcordCrownRing", hub + Vector3(0, 5.9, 0), 1.7, 1.9, glow, true)
			for side in [-1.0, 1.0]:
				_make_box(room, "ConcordOathWing", hub + Vector3(side * 2.0, 2.5, 0), Vector3(0.3, 3.2, 0.9), trim)
		1: # Verdant Choir: living root heart and luminous caps.
			_add_root_cluster(room, hub + Vector3(0, 0.2, 0), accent)
			for i in range(5):
				var angle: float = TAU * float(i) / 5.0
				_add_cave_mushroom(room, hub + Vector3(cos(angle) * 1.9, 0.0, sin(angle) * 1.9), glow, 1.0 + 0.15 * float(i % 2))
		2: # Prism Enclave: crystal spires and a suspended halo.
			for i in range(5):
				var angle: float = TAU * float(i) / 5.0
				_add_crystal(room, hub + Vector3(cos(angle) * 1.45, 0.38, sin(angle) * 1.45), glow.lightened(0.08), 0.78 if i % 2 == 0 else 1.08)
			_add_dungeon_ring(room, "PrismMemoryHalo", hub + Vector3(0, 4.0, 0), 3.0, 3.2, glow, true)
		3: # Sepulchral Court: a royal sarcophagus and four grave seals.
			var tomb := _make_box(room, "SepulchralRoyalTomb", hub + Vector3(0, 0.95, 0), Vector3(2.5, 1.0, 3.4), stone.lightened(0.12))
			tomb.rotation.y = 0.18
			_make_box(room, "SepulchralTombSeal", hub + Vector3(0, 1.52, 0), Vector3(1.3, 0.12, 0.35), glow, true)
			for side in [-1.0, 1.0]:
				for depth in [-1.0, 1.0]:
					_make_box(room, "GraveVowMarker", hub + Vector3(side * 2.25, 0.72, depth * 2.25), Vector3(0.42, 1.15, 0.42), trim)
		4: # Cinder Dominion: forge core, vent stacks and slag channels.
			_make_cylinder(room, "CinderForgeCore", hub + Vector3(0, 1.28, 0), 1.0, 1.34, 1.8, stone.darkened(0.28), false, 10)
			_add_dungeon_ring(room, "CinderForgeRunicRing", hub + Vector3(0, 0.42, 0), 1.55, 1.72, glow, true)
			for i in range(4):
				var angle: float = TAU * float(i) / 4.0
				_make_cylinder(room, "ForgeExhaustStack", hub + Vector3(cos(angle) * 2.6, 1.15, sin(angle) * 2.6), 0.24, 0.42, 1.7, trim, false, 8)
		5: # Glacial Monastery: a mirror shrine with ice-like blades.
			for i in range(4):
				var angle: float = TAU * float(i) / 4.0
				var mirror := _make_box(room, "GlacialMemoryMirror", hub + Vector3(cos(angle) * 2.0, 1.65, sin(angle) * 2.0), Vector3(0.2, 2.9, 1.25), glow, true)
				mirror.rotation.y = -angle
			_add_dungeon_ring(room, "GlacialMirrorSeal", hub + Vector3(0, 0.4, 0), 1.35, 1.48, Color(0.62, 0.84, 1.0), true)
		6: # Thalassian Crown: tidal basin and coral pylons.
			for i in range(4):
				var angle: float = TAU * float(i) / 4.0
				_add_water_pool(room, hub + Vector3(cos(angle) * 2.6, 0.0, sin(angle) * 2.6), glow)
				_make_cylinder(room, "TideMemoryColumn", hub + Vector3(cos(angle) * 1.35, 1.25, sin(angle) * 1.35), 0.22, 0.4, 1.8, trim, false, 9)
		7: # Worldroot Communion: an elder root rising from the deep.
			_add_root_cluster(room, hub + Vector3(0, 0.1, 0), accent.lightened(0.1))
			_add_cave_mushroom(room, hub + Vector3(-1.6, 0, 1.2), glow, 1.35)
			_add_cave_mushroom(room, hub + Vector3(1.7, 0, -1.0), glow, 1.15)
		8: # Starless Court: black menhir and orbiting void shards.
			var menhir := _make_box(room, "StarlessMemoryMenhir", hub + Vector3(0, 1.8, 0), Vector3(0.82, 3.6, 0.68), stone.darkened(0.48))
			menhir.rotation.z = -0.08
			var orbit := Node3D.new()
			orbit.name = "StarlessOrbitingMemory"
			orbit.position = hub + Vector3(0, 1.8, 0)
			orbit.set_script(load("res://entities/animated_dungeon_prop.gd"))
			orbit.set("spin_speed", 0.32)
			room.add_child(orbit)
			for i in range(4):
				var angle: float = TAU * float(i) / 4.0
				var shard := _make_box(orbit, "VoidMemoryShard", Vector3(cos(angle) * 2.0, sin(angle * 2.0) * 0.38, sin(angle) * 2.0), Vector3(0.18, 0.8, 0.22), glow, true)
				shard.rotation.z = angle * 0.3
		9: # Astral Archive: a layered orrery above a star map.
			var orrery := Node3D.new()
			orrery.name = "AstralMemoryOrrery"
			orrery.position = hub + Vector3(0, 1.75, 0)
			orrery.set_script(load("res://entities/animated_dungeon_prop.gd"))
			orrery.set("spin_speed", 0.18)
			orrery.set("bob_height", 0.035)
			room.add_child(orrery)
			for i in range(3):
				var orbit_ring := _add_dungeon_ring(orrery, "AstralMemoryOrbit", Vector3.ZERO, 1.1 + float(i) * 0.48, 1.17 + float(i) * 0.48, glow.lightened(0.08), true)
				orbit_ring.rotation = Vector3(0.35 + float(i) * 0.42, float(i) * 0.52, 0.2)
			_make_cylinder(room, "AstralStarMapPedestal", hub + Vector3(0, 0.46, 0), 1.45, 1.62, 0.28, trim, false, 12)
	var culture_label := Label3D.new()
	culture_label.name = "CivilizationHeartTitle"
	culture_label.text = str(_floor_palette(floor_i).get("civilization", "Forgotten Civilization")).to_upper()
	culture_label.font_size = 17
	culture_label.position = hub + Vector3(0, 7.4, 0)
	culture_label.modulate = glow.lightened(0.2)
	culture_label.outline_size = 5
	culture_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	room.add_child(culture_label)

func _build_arena_hallway(room: Node3D, stone: Color, trim: Color, glow: Color) -> void:
	var start_z: float = _central_hall_center().z + MAZE_CELL * 1.5
	var end_z: float = _boss_arena_center().z - MAZE_CELL * 1.5
	var center_z: float = (start_z + end_z) * 0.5
	var length: float = end_z - start_z
	var hallway := Node3D.new()
	hallway.name = "ArenaHallway"
	hallway.set_meta("connects", "forum_trial_to_boss_sanctum")
	room.add_child(hallway)
	_make_box(hallway, "ArenaHallRunner", Vector3(0, 0.365, center_z), Vector3(5.2, 0.045, length - 1.2), trim.darkened(0.16))
	for side in [-1.0, 1.0]:
		_make_box(hallway, "ArenaHallBorder", Vector3(side * 2.68, 0.392, center_z), Vector3(0.16, 0.055, length - 1.4), glow.darkened(0.22), true)
	for rib_index in range(3):
		var rib_z: float = lerpf(start_z, end_z, float(rib_index) / 2.0)
		_make_box(hallway, "ArenaHallVaultRib", Vector3(0, 5.12, rib_z), Vector3(11.8, 0.28, 0.5), stone.lightened(0.04))
	for mark_index in range(5):
		var mark_z: float = lerpf(start_z + 4.0, end_z - 4.0, float(mark_index) / 4.0)
		_make_box(hallway, "ArenaHallRune", Vector3(0, 0.402, mark_z), Vector3(0.72, 0.025, 0.12), glow.darkened(0.18), true)
	for light_z in [start_z + 8.0, end_z - 8.0]:
		var light := OmniLight3D.new()
		light.name = "ArenaHallLight"
		light.light_color = glow
		light.position = Vector3(0, 3.5, light_z)
		hallway.add_child(light)
		_configure_dungeon_light(light, 0.42, 11.0, false)
	var label := Label3D.new()
	label.name = "ArenaHallLabel"
	label.text = "TRIAL HALL"
	label.font_size = 20
	label.position = Vector3(0, 3.35, start_z + 3.0)
	label.modulate = glow.lightened(0.30)
	label.outline_size = 4
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hallway.add_child(label)

func _add_boss_arena_dressing(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color) -> void:
	var center := _boss_arena_center()
	_add_dungeon_ring(room, "BossArenaOuterSeal", center + Vector3(0, 0.375, 0), 18.8, 19.3, trim, false)
	# Arena seals are bronze and patina set into the paving, not glowing tubes.
	# The guardian core overhead is the only light the floor is allowed to answer.
	if _build_stage_a:
		_add_vestibule_ring(room, "BossArenaInnerSeal", center + Vector3(0, 0.372, 0), 11.8, 12.2, DungeonFloorDressing.vestibule_surface_material("aged_bronze"))
		_add_vestibule_ring(room, "BossArenaCoreTrace", center + Vector3(0, 0.373, 0), 5.0, 5.25, DungeonFloorDressing.vestibule_surface_material("restrained_accent"))
	else:
		_add_dungeon_ring(room, "BossArenaInnerSeal", center + Vector3(0, 0.385, 0), 11.8, 12.2, glow, true)
		_add_dungeon_ring(room, "BossArenaCoreTrace", center + Vector3(0, 0.395, 0), 5.0, 5.25, glow.lightened(0.15), true)
	var sigil_mat := StandardMaterial3D.new()
	sigil_mat.albedo_color = trim.darkened(0.24)
	sigil_mat.roughness = 0.52
	sigil_mat.metallic = 0.58
	for i in range(16):
		var angle: float = TAU * float(i) / 16.0
		# Radial sigils are inlaid bronze compass marks, not runway lights.
		if _build_stage_a:
			var mark := _make_box(room, "BossArenaRadialSigil", center + Vector3(cos(angle) * 15.0, 0.40, sin(angle) * 15.0), Vector3(2.0, 0.055, 0.22), trim, false)
			mark.material_override = sigil_mat
			mark.rotation.y = -angle
		else:
			var sigil := _make_box(room, "BossArenaRadialSigil", center + Vector3(cos(angle) * 15.0, 0.40, sin(angle) * 15.0), Vector3(2.0, 0.055, 0.22), glow.darkened(0.12), true)
			sigil.rotation.y = -angle
	for side in [-1.0, 1.0]:
		for depth in [-1.0, 1.0]:
			var p := center + Vector3(side * 20.0, 0.0, depth * 20.0)
			_add_pillar(room, p, stone.lightened(0.04), trim)
			var plinth := _make_box(room, "RaidSanctumPylonBase", p + Vector3(0, 0.35, 0), Vector3(4.0, 0.7, 4.0), trim)
			plinth.rotation.y = PI * 0.25
			var light := OmniLight3D.new()
			light.name = "BossArenaPylonLight"
			light.light_color = glow
			light.position = p + Vector3(0, 5.0, 0)
			room.add_child(light)
			if _build_stage_a:
				_configure_dungeon_light(light, 0.82, 18.0, false)
			else:
				light.light_energy = 0.82
				light.omni_range = 18.0
	var center_light := OmniLight3D.new()
	center_light.name = "BossArenaKeyLight"
	center_light.light_color = glow.lightened(0.18)
	center_light.position = center + Vector3(0, 7.0, 0)
	room.add_child(center_light)
	if _build_stage_a:
		_configure_dungeon_light(center_light, 1.05, 34.0, true)
	else:
		center_light.light_energy = 1.05
		center_light.omni_range = 34.0
	# Monumental rear dais makes the guardian chamber read as a sanctum, not an oversized corridor.
	var dais := _make_box(room, "RaidBossDais", center + Vector3(0, 0.28, 20.0), Vector3(27.0, 0.55, 5.0), stone.lightened(0.08))
	dais.rotation.y = 0.0
	_add_dungeon_ring(room, "RaidBossDaisSeal", center + Vector3(0, 0.64, 15.0), 7.2, 7.6, glow, true)

func _add_dungeon_archway(room: Node3D, center: Vector3, stone: Color, trim: Color, glow: Color, inscription: String) -> void:
	# Heavy lintel-and-pier construction gives each passage a readable monumental scale.
	for side in [-1.0, 1.0]:
		_make_box(room, "ArchPier", center + Vector3(side * 3.5, 2.25, 0), Vector3(0.9, 4.5, 1.25), stone)
		_make_box(room, "ArchFoot", center + Vector3(side * 3.5, 0.35, 0), Vector3(1.35, 0.7, 1.65), trim)
		_make_box(room, "ArchCapital", center + Vector3(side * 3.5, 4.25, 0), Vector3(1.4, 0.45, 1.7), trim)
	_make_box(room, "ArchLintel", center + Vector3(0, 4.35, 0), Vector3(7.8, 0.8, 1.6), trim)
	# A carved keystone, not an unlit UI lightbox: the emissive plate was the
	# brightest object in rooms that had no warm floor pool beneath it.
	if _build_stage_a:
		_make_box(room, "ArchKeystone", center + Vector3(0, 4.85, 0), Vector3(1.1, 0.35, 1.72), trim.lightened(0.04), false)
	else:
		_make_box(room, "ArchKeystone", center + Vector3(0, 4.85, 0), Vector3(1.1, 0.35, 1.72), glow.darkened(0.28), true)
	var glyph := Label3D.new()
	glyph.text = inscription
	glyph.font_size = 22
	glyph.position = center + Vector3(0, 3.2, -0.84)
	glyph.modulate = glow.lightened(0.25)
	glyph.outline_size = 4
	glyph.billboard = BaseMaterial3D.BILLBOARD_DISABLED
	room.add_child(glyph)

func _add_floor_weather(room: Node3D, floor_i: int, glow: Color, stone: Color) -> void:
	var band: int = int(floor_i / 10)
	var weather_names: Array[String] = ["water drips", "spore drift", "crystal mist", "forgotten ash", "emberfall", "frost haze", "underground rain", "root pollen", "void vapour", "star-like motes"]
	_floor_weather = weather_names[mini(band, weather_names.size() - 1)]
	var particles := CPUParticles3D.new()
	particles.name = "FloorAtmosphere_" + _floor_weather.replace(" ", "_")
	particles.amount = 110 if band in [1, 4, 5, 8] else 65
	particles.lifetime = 5.0
	particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	particles.emission_box_extents = Vector3(43, 5, 43)
	particles.direction = Vector3(0.12, -0.18 if band in [0, 4, 5, 7] else 0.03, 0.08)
	particles.spread = 38.0
	particles.initial_velocity_min = 0.08
	particles.initial_velocity_max = 0.42 if band not in [0, 4, 6] else 0.85
	particles.gravity = Vector3(0, -0.06 if band != 4 else -0.3, 0)
	particles.emitting = true
	var speck := SphereMesh.new()
	speck.radius = 0.035 if band not in [2, 8] else 0.055
	speck.height = speck.radius * 2.0
	particles.mesh = speck
	var particle_mat := StandardMaterial3D.new()
	particle_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	particle_mat.albedo_color = glow.lightened(0.18)
	particle_mat.emission_enabled = true
	particle_mat.emission = glow
	particle_mat.emission_energy_multiplier = 0.75
	particle_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	particles.material_override = particle_mat
	particles.position.y = 3.0
	room.add_child(particles)
	# Additional architectural light anchors make the space readable without a sky.
	var brazier_fire := _warm_firelight(glow) if _build_stage_a else glow
	for side in [-1.0, 1.0]:
		var brazier := _make_box(room, "AncientBrazier", Vector3(side * MAZE_GRID * MAZE_CELL * 0.36, 0.85, 0), Vector3(1.5, 2.1, 1.5), stone.lightened(0.12))
		var flame := OmniLight3D.new()
		flame.light_color = brazier_fire
		flame.position = brazier.position + Vector3(0, 1.6, 0)
		room.add_child(flame)
		# Cinematic shadows only at the top quality tier: boot/Low keeps these
		# braziers shadowless instead of paying for two shadow maps on every floor.
		if _build_stage_a:
			_configure_dungeon_light(flame, 1.15 if band in [0, 3, 4, 9] else 0.7, 18.0, true)
		else:
			flame.light_energy = 1.15 if band in [0, 3, 4, 9] else 0.7
			flame.omni_range = 18.0
			flame.shadow_enabled = true

func _resolve_world_environment() -> WorldEnvironment:
	var main_scene: Node = get_tree().current_scene
	if main_scene:
		var we: WorldEnvironment = main_scene.get_node_or_null("WorldEnvironment") as WorldEnvironment
		if we:
			return we
	if get_parent():
		var parent_we: WorldEnvironment = get_parent().get_node_or_null("WorldEnvironment") as WorldEnvironment
		if parent_we:
			return parent_we
	# The dungeon may be hosted under a different scene root (review harness,
	# hosted builds); fall back to any environment already in the tree.
	for candidate in get_tree().root.find_children("*", "WorldEnvironment", true, false):
		if candidate is WorldEnvironment:
			return candidate
	return null

func _resolve_day_night_cycle() -> Node:
	var main_scene: Node = get_tree().current_scene
	if main_scene:
		var cycle: Node = main_scene.get_node_or_null("DayNightCycle")
		if cycle:
			return cycle
	if get_parent():
		var parent_cycle: Node = get_parent().get_node_or_null("DayNightCycle")
		if parent_cycle:
			return parent_cycle
	for candidate in get_tree().root.find_children("*", "DayNightCycle", true, false):
		return candidate
	return null

func _apply_dungeon_environment(floor_i: int) -> void:
	var world_env_node: WorldEnvironment = _resolve_world_environment()
	if world_env_node == null:
		return
	if _world_environment == null:
		_world_environment = world_env_node.environment
	var palette: Dictionary = _floor_palette(floor_i)
	var band: int = int(floor_i / 10)
	# The brightened Stage A look belongs to floors one through ten only; the
	# deeper bands keep the pre-Stage-A ambient, fog and density values.
	var stage_look: bool = _is_sunken_vestibule(floor_i)
	var dungeon_env := Environment.new()
	dungeon_env.background_mode = Environment.BG_COLOR
	dungeon_env.background_color = Color(0.012, 0.016, 0.024) if band >= 8 else Color(0.025, 0.028, 0.032)
	# Shadowed stone reads cool blue; every torch, sconce and chandelier then has a
	# warm hue to stand against instead of drowning in a uniform amber bath.
	dungeon_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	dungeon_env.ambient_light_color = palette.stone.lightened(0.16).lerp(Color(0.30, 0.37, 0.50), 0.55)
	dungeon_env.ambient_light_energy = (1.02 if band in [0, 8, 9] else 1.10) if stage_look else (0.95 if band in [0, 8, 9] else 1.05)
	dungeon_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	dungeon_env.adjustment_enabled = true
	dungeon_env.adjustment_contrast = 1.07
	dungeon_env.adjustment_saturation = 1.10
	var cycle: Node = _resolve_day_night_cycle()
	var quality_level: int = clampi(int(cycle.get("quality")) if cycle else 1, 0, 3)
	dungeon_env.glow_enabled = quality_level >= 1
	dungeon_env.glow_intensity = 0.65 if quality_level < 3 else 0.82
	dungeon_env.fog_enabled = true
	if stage_look:
		dungeon_env.fog_light_color = Color(0.075, 0.090, 0.108).lerp(palette.glow, 0.16)
		dungeon_env.fog_density = 0.012 if band in [0, 1, 5, 6, 8] else 0.008
	else:
		dungeon_env.fog_light_color = Color(0.055, 0.070, 0.095).lerp(palette.glow, 0.16)
		dungeon_env.fog_density = 0.016 if band in [0, 1, 5, 6, 8] else 0.009
	dungeon_env.fog_depth_begin = 12.0
	dungeon_env.fog_depth_end = 92.0 if band in [6, 8] else 125.0
	dungeon_env.volumetric_fog_enabled = quality_level >= 2
	dungeon_env.volumetric_fog_density = (0.012 if band in [0, 1, 4, 6, 8] else 0.006) * (1.0 if quality_level >= 3 else 0.7)
	dungeon_env.volumetric_fog_length = 65.0
	world_env_node.environment = dungeon_env
	var sun: DirectionalLight3D = cycle.get_node_or_null("Sun") if cycle else null
	var moon: DirectionalLight3D = cycle.get_node_or_null("Moon") if cycle else null
	if sun and _world_sun_energy < 0.0:
		_world_sun_energy = sun.light_energy
	if moon and _world_moon_energy < 0.0:
		_world_moon_energy = moon.light_energy
	_suppress_overworld_lights()

func _suppress_overworld_lights() -> void:
	var cycle: Node = _resolve_day_night_cycle()
	if cycle == null:
		return
	var sun: DirectionalLight3D = cycle.get_node_or_null("Sun")
	var moon: DirectionalLight3D = cycle.get_node_or_null("Moon")
	if sun:
		sun.light_energy = 0.0
		sun.visible = false
	if moon:
		moon.light_energy = 0.0
		moon.visible = false

func _restore_overworld_environment() -> void:
	var world_env_node: WorldEnvironment = _resolve_world_environment()
	if world_env_node and _world_environment:
		world_env_node.environment = _world_environment
	var cycle: Node = _resolve_day_night_cycle()
	var sun: DirectionalLight3D = cycle.get_node_or_null("Sun") if cycle else null
	var moon: DirectionalLight3D = cycle.get_node_or_null("Moon") if cycle else null
	if sun and _world_sun_energy >= 0.0:
		sun.light_energy = _world_sun_energy
		sun.visible = true
	if moon and _world_moon_energy >= 0.0:
		moon.light_energy = _world_moon_energy
		moon.visible = true
	_world_sun_energy = -1.0
	_world_moon_energy = -1.0
	_world_environment = null

func _show_loading_screen(title: String, detail: String) -> void:
	if _loading_layer and is_instance_valid(_loading_layer):
		_loading_layer.queue_free()
	_loading_layer = CanvasLayer.new()
	_loading_layer.layer = 90
	var root := ColorRect.new()
	root.color = Color(0.008, 0.012, 0.02, 1.0)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_layer.add_child(root)
	var panel := VBoxContainer.new()
	panel.anchor_left = 0.5; panel.anchor_right = 0.5
	panel.anchor_top = 0.5; panel.anchor_bottom = 0.5
	panel.offset_left = -280; panel.offset_right = 280
	panel.offset_top = -70; panel.offset_bottom = 70
	panel.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(panel)
	var heading := Label.new()
	heading.text = title
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 30)
	heading.add_theme_color_override("font_color", Color(0.82, 0.72, 0.48))
	panel.add_child(heading)
	var sub := Label.new()
	sub.text = detail
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 16)
	sub.add_theme_color_override("font_color", Color(0.68, 0.72, 0.78))
	panel.add_child(sub)
	var hint := Label.new()
	hint.text = "The depths remember every traveller."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 13)
	hint.add_theme_color_override("font_color", Color(0.42, 0.48, 0.56))
	panel.add_child(hint)
	get_tree().current_scene.add_child(_loading_layer)
	await get_tree().create_timer(0.65).timeout
	if _loading_layer and is_instance_valid(_loading_layer):
		_loading_layer.queue_free()
		_loading_layer = null

func _toggle_dungeon_map() -> void:
	if _dungeon_map_layer and is_instance_valid(_dungeon_map_layer):
		_dungeon_map_layer.queue_free()
		_dungeon_map_layer = null
		GameManager.pop_ui_lock()
		return
	_dungeon_map_layer = CanvasLayer.new()
	_dungeon_map_layer.layer = 45
	GameManager.push_ui_lock()
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dungeon_map_layer.add_child(shade)
	var map_panel := PanelContainer.new()
	map_panel.anchor_left = 0.5; map_panel.anchor_right = 0.5
	map_panel.anchor_top = 0.5; map_panel.anchor_bottom = 0.5
	map_panel.offset_left = -350; map_panel.offset_right = 350
	map_panel.offset_top = -350; map_panel.offset_bottom = 350
	_dungeon_map_layer.add_child(map_panel)
	map_panel.add_theme_stylebox_override("panel", UIKit.style(Color(0.035, 0.043, 0.06, 0.97), UIKit.GOLD, 16, 2, 18, 14))
	var box := VBoxContainer.new(); box.add_theme_constant_override("separation", 6); map_panel.add_child(box)
	var heading := Label.new(); heading.text = "DEPTHS OF ELYNDOR  ·  FLOOR %d / %d  ·  %s" % [current_floor + 1, FLOORS, _floor_weather.capitalize()]
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", UIKit.GOLD_BRIGHT)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	heading.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	box.add_child(heading)
	var map_view := Control.new(); map_view.custom_minimum_size = Vector2(650, 620); box.add_child(map_view)
	map_view.set_script(load("res://ui/dungeon_map_view.gd"))
	map_view.set("maze_cells", _maze_cells.duplicate())
	map_view.set("maze_links", _maze_links.duplicate(true))
	map_view.set("player_cell", _player_maze_cell())
	map_view.set("maze_grid", MAZE_GRID)
	map_view.set("maze_start", MAZE_START)
	map_view.set("maze_goal", MAZE_GOAL)
	map_view.set("maze_floor", current_floor)
	var markers: Array = get_landmark_markers(current_floor)
	map_view.set("landmarks", markers)
	var known_landmarks := 0
	for marker_value in markers:
		var marker_entry: Dictionary = marker_value
		if bool(marker_entry.get("known", false)):
			known_landmarks += 1
	var band: int = clampi(int(current_floor / 10), 0, FLOOR_CHARTERS.size() - 1)
	var charter: Dictionary = FLOOR_CHARTERS[band]
	var foot := Label.new()
	foot.text = "N / ESC — close    ·    Blue: you    ·    Amber: unexplored passage    ·    ◆ %d / %d landmarks mapped" % [known_landmarks, markers.size()]
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_theme_font_size_override("font_size", 13)
	foot.add_theme_color_override("font_color", UIKit.DIM)
	box.add_child(foot)
	var district := Label.new()
	district.text = "%s  ·  %s  ·  WARDEN: %s" % [str(charter["district"]).to_upper(), str(charter["camp"]).to_upper(), _floor_boss_title(current_floor).to_upper()]
	district.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	district.add_theme_font_size_override("font_size", 12)
	district.add_theme_color_override("font_color", Color(0.60, 0.55, 0.40))
	district.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(district)
	get_tree().current_scene.add_child(_dungeon_map_layer)

func get_explored_cells() -> Dictionary:
	return _explored_cells.get(str(current_floor), {})

func _reveal_player_cell() -> void:
	var cell := _player_maze_cell()
	var key := str(current_floor)
	if not _explored_cells.has(key):
		_explored_cells[key] = {}
	_explored_cells[key]["%d,%d" % [cell.x, cell.y]] = true
	var sanctum: Rect2i = CHAMBER_RECTS.back()
	if sanctum.has_point(cell) and not has_discovery(current_floor, "boss_chamber"):
		mark_discovery(current_floor, "boss_chamber")
		EventBus.toast.emit("Boss chamber discovered! Rally a raid before challenging the guardian.", "discovery")
	# Named landmarks announce themselves the first time their cell is entered,
	# the way the overworld reveals its authored places as they come into view.
	for entry_value in get_floor_landmarks(current_floor):
		var entry: Dictionary = entry_value
		var landmark_cell: Vector2i = entry["cell"]
		if landmark_cell != cell:
			continue
		var announce_key := "%d:%s" % [current_floor, str(entry["kind"])]
		if _landmark_announced.has(announce_key):
			continue
		_landmark_announced[announce_key] = true
		if str(entry["kind"]) == "camp":
			continue
		EventBus.toast.emit("Landmark found: %s — %s." % [str(entry["name"]), str(entry["tag"])], "discovery")
		EventBus.activity.emit("Discovered %s on floor %d" % [str(entry["name"]), current_floor + 1], "exploration")

func _player_maze_cell() -> Vector2i:
	var player: Node3D = GameManager.player
	var room: Node3D = _rooms.get(current_floor)
	if player == null or room == null:
		return MAZE_START
	var local: Vector3 = player.global_position - room.global_position
	var best: Vector2i = MAZE_START
	var best_distance: float = INF
	for cell in _maze_cells:
		var distance: float = local.distance_to(_maze_cell_position(cell))
		if distance < best_distance:
			best_distance = distance
			best = cell
	return best

func _load_shared_clears() -> void:
	if not MMORPGNetwork.is_authority():
		return
	if WorldDeploymentGuard.production_mode:
		var result: Dictionary = await CentralBackend.server_load_bosses()
		if not bool(result.get("ok", false)):
			push_error("Dungeon progression unavailable; admission remains closed.")
			return
		for row: Dictionary in result.get("body", {}).get("bosses", []):
			if str(row.get("boss_definition_id", "")).begins_with("labyrinth_floor_"):
				var record: Dictionary = row.get("encounter_state", {})
				var f := int(record.get("floor", -1))
				if f >= 0 and f < FLOORS and record.has("cleared_at"):
					_cleared_floors[str(f)] = record
					_floor_clear_revisions[str(f)] = int(row.get("revision", 0))
		var discovery_result: Dictionary = await CentralBackend.server_load_region_entities("dungeon-progression")
		if bool(discovery_result.get("ok", false)):
			var expected_discovery_id := MMORPGNetwork._stable_world_uuid("%s:dungeon-discoveries:%d" % [MMORPGNetwork.SINGLE_WORLD_ID, GameManager.world_seed])
			for row_variant in discovery_result.get("body", {}).get("entities", []):
				if not row_variant is Dictionary or str(row_variant.get("entity_id", "")) != expected_discovery_id:
					continue
				var saved: Variant = row_variant.get("entity_state", {})
				if saved is Dictionary:
					_discovery_flags = saved.get("discovery_flags", {}).duplicate(true) if saved.get("discovery_flags", {}) is Dictionary else {}
					_discovery_backend_revision = int(row_variant.get("revision", 0))
	else:
		_cleared_floors = MMORPGWorldState.world_state.get("dungeon_clears", {}).duplicate(true)
	_progress_ready = true
	if MMORPGNetwork.is_online() and multiplayer.is_server():
		for peer in MMORPGNetwork.peer_characters:
			synchronize_peer(int(peer))

func synchronize_peer(peer: int) -> void:
	if not _progress_ready or peer == 1:
		return
	rpc_id(peer, "receive_floor_clears", _cleared_floors)
	rpc_id(peer, "receive_dungeon_discoveries", _discovery_flags)
	_server_travel(peer, "resume")

@rpc("authority", "reliable")
func receive_dungeon_discoveries(records: Dictionary) -> void:
	if MMORPGNetwork.is_authority():
		return
	_discovery_flags = records.duplicate(true)

@rpc("authority", "reliable")
func receive_floor_clears(records: Dictionary) -> void:
	_cleared_floors = records.duplicate(true)
	_progress_ready = true
	for key in records:
		deepest_cleared = maxi(deepest_cleared, int(key) + 1)

func _request_travel(action: String) -> void:
	if multiplayer.is_server():
		_server_travel(1, action)
	else:
		rpc_id(1, "request_dungeon_travel", action)

@rpc("any_peer", "reliable")
func request_dungeon_travel(action: String) -> void:
	if multiplayer.is_server():
		_server_travel(multiplayer.get_remote_sender_id(), action)

func _server_travel(peer: int, action: String) -> void:
	if not _progress_ready or (peer != 1 and not MMORPGNetwork.peer_characters.has(peer)):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_travel_times.get(peer, -10.0)) < 1.0:
		return
	_travel_times[peer] = now
	var position_value: Vector3 = MMORPGNetwork.accepted_positions.get(peer, Vector3.INF)
	if peer == 1 and is_instance_valid(GameManager.player):
		position_value = GameManager.player.global_position
	var from_floor := int(_peer_floors.get(peer, current_floor if peer == 1 and inside else -1))
	var target_floor := -1
	if action not in ["leave", "resume"]:
		var hp := float(MMORPGNetwork.peer_health.get(peer, {}).get("current", 0.0))
		if peer == 1 and is_instance_valid(GameManager.player):
			hp = GameManager.player.health.current_health
		if hp <= 0.0:
			return
	match action:
		"resume":
			var local_position := position_value - global_position
			var saved_floor := int(round(-local_position.y / FLOOR_VERTICAL_SPACING))
			if absf(local_position.x) > MAZE_HALF or absf(local_position.z) > MAZE_HALF or saved_floor < 0 or saved_floor >= FLOORS:
				return
			if absf(local_position.y + saved_floor * FLOOR_VERTICAL_SPACING) > 10.0:
				return
			if saved_floor > 0 and not _cleared_floors.has(str(saved_floor - 1)):
				return
			target_floor = saved_floor
		"enter":
			if from_floor >= 0 or not is_instance_valid(_entrance) or position_value.distance_to(_entrance.global_position) > 8.0:
				return
			target_floor = 0
			# Co-op party join: if a party member is already deeper in the dungeon,
			# drop entering party members directly onto their active floor.
			var party_id := str(MMORPGNetwork.peer_party.get(peer, ""))
			if not party_id.is_empty() and MMORPGNetwork.party_records.has(party_id):
				for member_v in MMORPGNetwork.party_records[party_id].get("members", []):
					var member_peer := int(member_v)
					if member_peer != peer and _peer_floors.has(member_peer):
						var member_floor := int(_peer_floors[member_peer])
						if member_floor >= 0 and member_floor < FLOORS:
							target_floor = member_floor
							break
		"advance":
			if from_floor < 0 or not _cleared_floors.has(str(from_floor)) or not _rooms.has(from_floor):
				return
			var gate: Vector3 = _rooms[from_floor].global_position + _maze_cell_position(MAZE_GOAL) + Vector3(-1.2, 2.92, 0.5)
			if position_value.distance_to(gate) > 6.0:
				return
			target_floor = from_floor + 1 if from_floor + 1 < FLOORS else -1
		"leave":
			if from_floor < 0:
				return
		_:
			return
	var destination := _entrance.global_position + Vector3(0, 0.4, 3)
	if target_floor >= 0:
		var previous_floor := current_floor
		var room := _ensure_room(target_floor)
		_spawn_floor_content(target_floor)
		if inside:
			_generate_maze(previous_floor)
		destination = room.global_position + _maze_cell_position(MAZE_START) + Vector3(0, 0.4, 0)
		_peer_floors[peer] = target_floor
	else:
		_peer_floors.erase(peer)
	MMORPGNetwork.accepted_positions[peer] = destination
	MMORPGNetwork.accepted_times[peer] = now
	if peer == 1:
		receive_dungeon_travel(target_floor, destination, _cleared_floors)
	else:
		rpc_id(peer, "receive_dungeon_travel", target_floor, destination, _cleared_floors)
		MMORPGNetwork.send_world_monsters_to_peer(peer)

@rpc("authority", "reliable")
func receive_dungeon_travel(f: int, destination: Vector3, records: Dictionary) -> void:
	receive_floor_clears(records)
	if _dungeon_map_layer and is_instance_valid(_dungeon_map_layer):
		_toggle_dungeon_map()
	inside = f >= 0
	if inside:
		_ensure_room(f)
		_show_floor(f)
		_apply_dungeon_environment(f)
		add_to_group("dungeon_active")
		var party_ids: Array = [multiplayer.get_unique_id()]
		if MMORPGNetwork.is_online() and PartySystem.active and not PartySystem.members.is_empty():
			party_ids.clear()
			for m in PartySystem.members:
				party_ids.append(int(m.get("id", 0)))
		DungeonExpedition.start_expedition(party_ids)
		DungeonExpedition.on_floor_entered(f + 1)
	else:
		_restore_overworld_environment()
		remove_from_group("dungeon_active")
		for room: Node3D in _rooms.values():
			_set_room_active(room, false)
		DungeonExpedition.finish_expedition(false)
	if is_instance_valid(GameManager.player):
		GameManager.player.global_position = destination
		GameManager.player.velocity = Vector3.ZERO
	MMORPGNetwork.refresh_dungeon_replica_visibility()
	if inside:
		_reveal_player_cell()

func enter_dungeon() -> void:
	if MMORPGNetwork.is_online():
		_request_travel("enter")
		return
	if not _progress_ready:
		EventBus.toast.emit("Dungeon progression is unavailable. Try again after reconnecting.", "warning")
		return
	var player = GameManager.player
	if player == null:
		return
	# The first descent is the capstone of the Heartlands preparation chain.
	# Existing saves that have already completed the contract remain unaffected.
	var expedition_contract: Dictionary = PlayerData.quests.get("q_expedition_supplies", {})
	if not _test_access and str(expedition_contract.get("state", "")) != "done":
		EventBus.toast.emit("Gorrim must approve your expedition kit first. Complete 'Supplies for the Descent'.", "warning")
		return
	await _show_loading_screen("DESCENDING INTO THE DEPTHS", "Preparing the labyrinth • Floor 1")
	_return_pos = player.global_position
	inside = true
	var expedition: Node = get_node_or_null("/root/DungeonExpedition")
	if expedition:
		expedition.start_expedition([multiplayer.get_unique_id()])
		expedition.on_floor_entered(1)
		if ElyndorRegionLife and ElyndorRegionLife.has_method("record_dungeon_floor"):
			ElyndorRegionLife.record_dungeon_floor(1)
	_world_event_timer = randf_range(65.0, 95.0)
	_active_world_event = ""
	current_floor = 0
	_boss_alive = true
	_floor_boss = null
	add_to_group("dungeon_active")
	var room: Node3D = _ensure_room(0)
	_apply_dungeon_environment(0)
	_show_floor(0)
	# Place player on the room floor (world space)
	player.global_position = room.global_position + _maze_cell_position(MAZE_START) + Vector3(0, 0.34, 0)
	player.velocity = Vector3.ZERO
	EventBus.toast.emit("Depths of Elyndor — Floor 1/%d: %s" % [FLOORS, _floor_palette(0)["name"]], "scene")
	EventBus.toast.emit("Underground conditions: %s. The overworld's day and night cannot reach this deep." % _floor_weather.capitalize(), "info")
	EventBus.activity.emit("Dungeon entered", "world")
	if is_instance_valid(GuildContracts):
		GuildContracts.record_progress("dungeon", 1)
	_spawn_floor_content(0)
	if player.get("skills") != null:
		player.skills.train("dungeon_delving", 1.0)
		player.skills.train("exploration", 0.45)
		player.skills.train("observation", 0.25)
		player.skills.train("knowledge", 0.12)
	var sg = get_tree().get_first_node_in_group("settlement_growth")
	if sg:
		sg.add_progress("elyndor", 2.0, "dungeon")

func secure_expedition_checkpoint(floor_number: int) -> void:
	_checkpoint_floor = clampi(floor_number, 1, FLOORS)
	var player: Node3D = GameManager.player
	if player:
		_checkpoint_position = player.global_position
	var expedition: Node = get_node_or_null("/root/DungeonExpedition")
	if expedition:
		expedition.secure_checkpoint(_checkpoint_floor)

## Floors that are not the visitor's current floor stop rendering and stop
## simulating, so a hundred cached depths never cost frame time at once.
func _set_room_active(room: Node3D, active: bool) -> void:
	if room == null or not is_instance_valid(room):
		return
	room.visible = active
	room.process_mode = Node.PROCESS_MODE_INHERIT if active else Node.PROCESS_MODE_DISABLED

func _show_floor(f: int) -> void:
	_floor_affix = ""
	var player = GameManager.player
	if player:
		player.set("dungeon_water_factor", 1.0)
	var floor_identity: Dictionary = _floor_palette(f)
	EventBus.activity.emit("You enter %s — Floor %d. The district's architecture and inhabitants reflect its lost civilization." % [str(floor_identity.get("name", "Forgotten District")), f + 1], "discovery")
	PlayerData.stats["deepest_dungeon_floor"] = maxi(int(PlayerData.stats.get("deepest_dungeon_floor", 0)), f + 1)
	for k in _rooms.keys():
		_set_room_active(_rooms[k], int(k) == f)
	current_floor = f
	if not _discovered_floors.has(f):
		_discovered_floors.append(f)
	AncientInheritanceSystem.record_floor_entered(f + 1)
	MMORPGNetwork.refresh_dungeon_replica_visibility()
	_prune_distant_rooms(f)

func _prune_distant_rooms(keep_floor: int) -> void:
	# The floor geometry is deterministic, so old floor meshes can be rebuilt when revisited.
	# Keeping only the current and adjacent floor avoids retaining hundreds of thousands of nodes.
	for raw_key in _rooms.keys():
		var floor_key: int = int(raw_key)
		if abs(floor_key - keep_floor) > 1 and _floor_player_positions(floor_key).is_empty():
			_farming_slots.erase(floor_key)
			var stale_room: Node3D = _rooms[raw_key]
			if is_instance_valid(stale_room):
				for child in stale_room.get_children():
					if child.is_in_group("enemy"):
						MMORPGNetwork.broadcast_world_monster_despawn(child)
				stale_room.queue_free()
			_rooms.erase(raw_key)

func _clear_enemies_on_floor(f: int) -> void:
	var room: Node3D = _rooms.get(f)
	if room:
		for c in room.get_children():
			if c.is_in_group("enemy"):
				c.queue_free()
	for c in get_tree().get_nodes_in_group("enemy"):
		if c is Node3D and int(c.get_meta("dungeon_floor", -1)) == f:
			c.queue_free()

func _add_checkpoint(room: Node3D, floor_i: int) -> void:
	var checkpoint := Area3D.new()
	checkpoint.name = "ExpeditionSanctuary_Floor_%d" % (floor_i + 1)
	checkpoint.position = _maze_cell_position(MAZE_START) + Vector3(3.2, 0.6, 2.8)
	checkpoint.add_to_group("interactable")
	checkpoint.add_to_group("dungeon_discovery")
	checkpoint.set_meta("interact_range", 3.8)
	checkpoint.set_meta("floor_number", floor_i + 1)
	checkpoint.set_script(load("res://entities/dungeon_checkpoint.gd"))
	var shape := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 2.5
	shape.shape = sphere
	checkpoint.add_child(shape)
	var base := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 1.35
	cylinder.bottom_radius = 1.65
	cylinder.height = 0.28
	base.mesh = cylinder
	var stone := StandardMaterial3D.new()
	stone.albedo_color = Color(0.27, 0.29, 0.32)
	stone.roughness = 0.9
	base.material_override = stone
	checkpoint.add_child(base)
	var crystal := MeshInstance3D.new()
	var crystal_mesh := PrismMesh.new()
	crystal_mesh.size = Vector3(0.5, 1.5, 0.5)
	crystal.mesh = crystal_mesh
	crystal.position.y = 0.95
	var crystal_mat := StandardMaterial3D.new()
	crystal_mat.albedo_color = Color(0.18, 0.55, 0.85)
	crystal_mat.emission_enabled = true
	crystal_mat.emission = Color(0.12, 0.48, 1.0)
	crystal_mat.emission_energy_multiplier = 2.0
	crystal.material_override = crystal_mat
	checkpoint.add_child(crystal)
	var light := OmniLight3D.new()
	light.name = "SanctuaryLight"
	light.light_color = Color(0.22, 0.55, 1.0)
	light.light_energy = 1.7
	light.omni_range = 8.0
	light.position.y = 1.2
	checkpoint.add_child(light)
	var label := Label3D.new()
	label.text = "EXPEDITION SANCTUARY"
	label.position.y = 2.1
	label.font_size = 22
	label.modulate = Color(0.55, 0.78, 1.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	checkpoint.add_child(label)
	room.add_child(checkpoint)

func _add_trap(room: Node3D, floor_i: int, cell: Vector2i, trap_index: int) -> void:
	var trap := Area3D.new()
	trap.name = "DungeonTrap_%d_%d" % [floor_i + 1, trap_index]
	trap.position = _maze_cell_position(cell) + Vector3(0, 0.38, 0)
	trap.add_to_group("dungeon_discovery")
	trap.add_to_group("interactable")
	trap.set_meta("interact_range", 2.8)
	trap.collision_layer = 0
	trap.collision_mask = 2
	trap.set_script(load("res://entities/dungeon_trap.gd"))
	trap.damage = 12.0 + float(floor_i) * 1.25
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(3.8, 1.4, 3.8)
	shape.shape = box_shape
	trap.add_child(shape)
	var plate := MeshInstance3D.new()
	plate.name = "Plate"
	var plate_mesh := BoxMesh.new()
	plate_mesh.size = Vector3(3.5, 0.12, 3.5)
	plate.mesh = plate_mesh
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color(0.16, 0.17, 0.19)
	metal.metallic = 0.75
	metal.roughness = 0.6
	plate.material_override = metal
	trap.add_child(plate)
	var lamp := OmniLight3D.new()
	lamp.name = "TrapLight"
	lamp.light_color = Color(0.95, 0.38, 0.12)
	lamp.light_energy = 0.18
	lamp.omni_range = 2.8
	lamp.position.y = 0.5
	trap.add_child(lamp)
	room.add_child(trap)

# --- Floor charter: named landmarks, party trial and expedition camp ---------

func _floor_charter(floor_i: int) -> Dictionary:
	return FLOOR_CHARTERS[clampi(int(floor_i / 10), 0, FLOOR_CHARTERS.size() - 1)]

func _floor_boss_title(floor_i: int) -> String:
	if floor_i == 0:
		return "Hearthroot Warden"
	if floor_i >= FLOORS - 1:
		return "The Eternal Archive's Final Sovereign"
	return str(RAID_BOSS_TITLES[clampi(int(floor_i / 10), 0, RAID_BOSS_TITLES.size() - 1)][floor_i % 10])

func get_floor_landmarks(floor_i: int) -> Array:
	if _landmark_plans.has(floor_i):
		return _landmark_plans[floor_i]
	var charter: Dictionary = _floor_charter(floor_i)
	var palette: Dictionary = _floor_palette(floor_i)
	var glow: Color = palette["glow"]
	var accent: Color = palette["accent"]
	var trim: Color = palette["trim"]
	_generate_maze(floor_i)
	# Dead ends make the best discoveries: they are deliberate detours rather
	# than cells a player crosses on the way to the sanctum.
	var pool: Array[Vector2i] = []
	for cell in _maze_cells:
		if cell == MAZE_START or cell == MAZE_GOAL or _cell_is_open(cell) or (_is_sunken_vestibule(floor_i) and cell == SUNKEN_CAUSEWAY_CELL):
			continue
		var links := 0
		for direction in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			if _maze_has_link(cell, cell + direction):
				links += 1
		if links <= 1:
			pool.append(cell)
	if pool.size() < 6:
		for cell in _maze_cells:
			if cell == MAZE_START or cell == MAZE_GOAL or _cell_is_open(cell) or pool.has(cell) or (_is_sunken_vestibule(floor_i) and cell == SUNKEN_CAUSEWAY_CELL):
				continue
			pool.append(cell)
	pool.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.distance_to(MAZE_START) > b.distance_to(MAZE_START)
	)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 45013
	var plan: Array = [
		{"kind": "camp", "tag": "CAMP", "cell": MAZE_START, "name": str(charter["camp"]), "color": Color(0.50, 0.94, 0.72)},
		{"kind": "trial", "tag": "TRIAL", "cell": Vector2i(MAZE_CENTER, MAZE_CENTER), "name": str(charter["trial"]), "color": glow},
	]
	var picks: Array = [
		["reliquary", "RELIQUARY", str(charter["reliquary"]), Color(1.0, 0.74, 0.26)],
		["vault", "VAULT", str(charter["vault"]), Color(0.68, 0.47, 1.0)],
	]
	if floor_i % 2 == 0:
		picks.append(["font", "WAYFONT", str(charter["font"]), glow.lightened(0.12)])
	if (floor_i + 1) % 5 == 0:
		picks.append(["vein", "SPIRIT WELL", str(charter["vein"]), accent.lightened(0.32)])
	picks.append(["stele", "MEMORY", str(charter["stele"]), trim.lightened(0.3)])
	if (floor_i + 1) % 10 == 5 or (floor_i + 1) == FLOORS:
		picks.append(["archive", "ARCHIVE", str(charter["archive"]), Color(0.90, 0.86, 0.68)])
	for pick_value in picks:
		var pick: Array = pick_value
		if pool.is_empty():
			break
		var pick_index: int = rng.randi_range(0, mini(pool.size() - 1, 5))
		var pick_cell: Vector2i = pool.pop_at(pick_index)
		plan.append({"kind": str(pick[0]), "tag": str(pick[1]), "name": str(pick[2]), "color": pick[3], "cell": pick_cell})
	_landmark_plans[floor_i] = plan
	return plan

func _landmark_claimed(floor_i: int, kind: String) -> bool:
	match kind:
		"reliquary":
			return has_discovery(floor_i, "cache")
		"vault":
			return has_discovery(floor_i, "secret")
		"font":
			return has_discovery(floor_i, "shrine")
		"vein":
			return has_discovery(floor_i, "spirit_vein")
		"stele":
			return has_discovery(floor_i, "memory")
		"trial":
			return has_discovery(floor_i, "trial")
		"archive":
			if has_discovery(floor_i, "legacy_archive"):
				return true
			var found_archives: Dictionary = PlayerData.stats.get("ancient_archive_discoveries", {})
			return found_archives.has("archive_%03d" % (floor_i + 1))
	return false

func get_landmark_markers(floor_i: int) -> Array:
	var explored: Dictionary = _explored_cells.get(str(floor_i), {})
	var markers: Array = []
	for entry_value in get_floor_landmarks(floor_i):
		var entry: Dictionary = entry_value
		var cell: Vector2i = entry["cell"]
		var known: bool = str(entry["kind"]) == "camp" or explored.has("%d,%d" % [cell.x, cell.y])
		markers.append({
			"kind": str(entry["kind"]),
			"tag": str(entry["tag"]),
			"name": str(entry["name"]),
			"cell": cell,
			"color": entry["color"],
			"known": known,
			"claimed": _landmark_claimed(floor_i, str(entry["kind"])),
		})
	return markers

func start_floor_trial(f: int, trial: Node3D) -> bool:
	if not MMORPGNetwork.is_authority():
		return false
	if has_discovery(f, "trial"):
		return false
	if _active_trials.has(f) and is_instance_valid(_active_trials[f]) and _active_trials[f] != trial:
		return false
	_active_trials[f] = trial
	_ensure_room(f)
	EventBus.activity.emit("A party challenged the floor %d trial ring" % [f + 1], "dungeon")
	return true

func spawn_trial_wave(f: int, trial: Node3D, wave_index: int) -> Array:
	var room: Node3D = _rooms.get(f)
	if room == null or not is_instance_valid(trial):
		return []
	var cells: Array[Vector2i] = [
		Vector2i(MAZE_CENTER - 1, MAZE_CENTER - 1), Vector2i(MAZE_CENTER + 1, MAZE_CENTER - 1),
		Vector2i(MAZE_CENTER - 1, MAZE_CENTER + 1), Vector2i(MAZE_CENTER + 1, MAZE_CENTER + 1),
		Vector2i(MAZE_CENTER, MAZE_CENTER - 1), Vector2i(MAZE_CENTER, MAZE_CENTER + 1),
		Vector2i(MAZE_CENTER - 1, MAZE_CENTER), Vector2i(MAZE_CENTER + 1, MAZE_CENTER),
	]
	var glow: Color = _floor_palette(f)["glow"]
	var diff: float = _difficulty(f) * 1.08
	var count: int = mini(wave_index + 1, cells.size())
	var spawned: Array = []
	for i in range(count):
		var data: Dictionary = _random_floor_monster(f)
		var champion: Node = _spawn_in_room(room, f, str(data.id), false, "Vowbound " + str(data.name), float(data.hp) * 1.35, float(data.dmg) * 1.2, glow.lightened(0.1), diff, cells[i])
		if champion:
			champion.set_meta("pack_id", "trial_%d" % f)
			champion.set_meta("trial_wave", wave_index)
			spawned.append(champion)
	if wave_index == 3:
		var data: Dictionary = _random_floor_monster(f)
		var champion: Node = _spawn_in_room(room, f, str(data.id), false, "Vowbound Champion", float(data.hp) * 2.6, float(data.dmg) * 1.4, Color(1.0, 0.82, 0.36), diff * 1.2, Vector2i(MAZE_CENTER, MAZE_CENTER - 2))
		if champion:
			champion.scale = Vector3.ONE * 1.3
			champion.set_meta("pack_id", "trial_%d" % f)
			champion.set_meta("trial_wave", wave_index)
			spawned.append(champion)
	return spawned

func finish_floor_trial(f: int, _trial: Node3D) -> void:
	_active_trials.erase(f)
	if has_discovery(f, "trial"):
		return
	mark_discovery(f, "trial")
	var charter: Dictionary = _floor_charter(f)
	var palette: Dictionary = _floor_palette(f)
	EventBus.toast.emit("%s conquered! The vowbound yield and the reliquary answers." % str(charter["trial"]), "discovery")
	EventBus.activity.emit("Party conquered %s on floor %d" % [str(charter["trial"]), f + 1], "dungeon")
	var room: Node3D = _rooms.get(f)
	if room == null:
		return
	var trial_center: Vector3 = room.to_global(_central_hall_center())
	var recipients: Array[Node3D] = []
	var local_player: Node3D = GameManager.player
	if local_player:
		recipients.append(local_player)
	for node in get_tree().get_nodes_in_group("player"):
		if node is Node3D and not recipients.has(node):
			recipients.append(node)
	for player_node in recipients:
		if player_node.global_position.distance_to(trial_center) > 32.0:
			continue
		PlayerData.add_gold(45 + f * 6)
		var relic := str(palette.get("relic", ""))
		if relic != "" and ItemDB.has_item(relic):
			PlayerData.add_item(relic, 1, clampi(int(f / 25), 0, 5))
		if player_node.get("skills") != null:
			player_node.skills.train("dungeon_delving", 2.2)
			player_node.skills.train("exploration", 1.1)
			player_node.skills.train("ancient_lore", 0.9)
			player_node.skills.train("wisdom", 0.7)

func _add_prop_collision(parent: Node3D, pos: Vector3, size: Vector3, node_name: String) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = Constants.LAYER_WORLD
	body.collision_mask = 0
	body.position = pos
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	parent.add_child(body)

func _add_landmark_waypoint(room: Node3D, cell: Vector2i, title: String, color: Color, tag: String, claimed: bool) -> void:
	# A floating rune shard and halo make every named landmark legible from a
	# junction down the corridor, without a light beam that washes out the room.
	var marker := Node3D.new()
	marker.name = "LandmarkWaypoint_%s_%d_%d" % [tag.capitalize().replace(" ", ""), cell.x, cell.y]
	marker.position = _maze_cell_position(cell)
	marker.set_script(load("res://entities/animated_dungeon_prop.gd"))
	marker.set("spin_speed", 0.45)
	marker.set("bob_height", 0.05)
	marker.add_to_group("dungeon_discovery")
	room.add_child(marker)
	var open_cell: bool = _cell_is_open(cell)
	var shard_y: float = 5.9 if open_cell else 4.0
	var label_y: float = 7.0 if open_cell else 5.05
	var marker_color: Color = color if not claimed else color.darkened(0.45)
	_add_dungeon_ring(marker, "LandmarkSeal", Vector3(0, 0.345, 0), 1.55, 1.72, marker_color, true)
	var shard := MeshInstance3D.new()
	var shard_mesh := BoxMesh.new()
	shard_mesh.size = Vector3(0.42, 0.42, 0.42)
	shard.mesh = shard_mesh
	var shard_mat := StandardMaterial3D.new()
	shard_mat.albedo_color = marker_color
	shard_mat.emission_enabled = true
	shard_mat.emission = marker_color
	shard_mat.emission_energy_multiplier = 2.2 if not claimed else 0.7
	shard.material_override = shard_mat
	shard.position = Vector3(0, shard_y, 0)
	shard.rotation = Vector3(0.62, 0.0, 0.72)
	marker.add_child(shard)
	_add_dungeon_ring(marker, "LandmarkHalo", Vector3(0, shard_y, 0), 0.62, 0.70, marker_color, true)
	var label := Label3D.new()
	label.name = "LandmarkLabel"
	label.text = "%s%s\n%s" % [tag, " · CLAIMED" if claimed else "", title.to_upper()]
	label.font_size = 15 if open_cell else 13
	label.position = Vector3(0, label_y, 0)
	label.modulate = marker_color.lightened(0.25)
	label.outline_size = 5
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	marker.add_child(label)
	var lamp := OmniLight3D.new()
	lamp.light_color = marker_color
	lamp.position = Vector3(0, shard_y - 0.9, 0)
	marker.add_child(lamp)
	_configure_dungeon_light(lamp, 0.5, 6.0, false)

func _build_wayfarer_camp(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	# The arrival plaza is the server-wide rest stop: fire, benches, tents, an
	# outfitter's counter and the charter board that lists what waits on the floor.
	var charter: Dictionary = _floor_charter(floor_i)
	var start := _maze_cell_position(MAZE_START)
	var camp := Node3D.new()
	camp.name = "WayfarersCamp"
	room.add_child(camp)
	var fire_pos := start + Vector3(1.6, 0.0, 5.3)
	for i in range(9):
		var angle := TAU * float(i) / 9.0
		var fire_stone := _make_box(camp, "CampFireStone", fire_pos + Vector3(cos(angle) * 1.02, 0.17, sin(angle) * 1.02), Vector3(0.5, 0.34, 0.42), stone.lightened(0.05 + 0.03 * float(i % 3)))
		fire_stone.rotation.y = -angle
	_make_cylinder(camp, "CampFireAsh", fire_pos + Vector3(0, 0.1, 0), 0.78, 0.9, 0.12, stone.darkened(0.35), false, 10)
	var embers := MeshInstance3D.new()
	embers.name = "CampFireEmbers"
	var ember_mesh := CylinderMesh.new()
	ember_mesh.top_radius = 0.62
	ember_mesh.bottom_radius = 0.7
	ember_mesh.height = 0.05
	embers.mesh = ember_mesh
	var ember_mat := StandardMaterial3D.new()
	ember_mat.albedo_color = Color(0.55, 0.2, 0.06)
	ember_mat.emission_enabled = true
	ember_mat.emission = Color(1.0, 0.38, 0.1)
	ember_mat.emission_energy_multiplier = 1.0 if _build_stage_a else 1.4
	embers.material_override = ember_mat
	embers.position = fire_pos + Vector3(0, 0.19, 0)
	embers.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camp.add_child(embers)
	for i in range(3):
		var angle := TAU * float(i) / 3.0
		var camp_log := _make_cylinder(camp, "CampFireLog", fire_pos + Vector3(cos(angle) * 0.34, 0.26, sin(angle) * 0.34), 0.14, 0.16, 1.15, trim.darkened(0.4), false, 7)
		camp_log.rotation = Vector3(PI * 0.5, angle, 0.0)
	var flame := MeshInstance3D.new()
	var flame_mesh := PrismMesh.new()
	# A knee-high flame over the logs, not a metre-tall yellow cone. The old
	# prism read as a traffic cone from across the hall.
	flame_mesh.size = Vector3(0.52, 0.92, 0.52) if _build_stage_a else Vector3(0.66, 1.35, 0.66)
	flame.mesh = flame_mesh
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color(0.95, 0.46, 0.16) if _build_stage_a else Color(1.0, 0.62, 0.26)
	flame_mat.emission_enabled = true
	flame_mat.emission = Color(1.0, 0.46, 0.14) if _build_stage_a else Color(1.0, 0.55, 0.22)
	flame_mat.emission_energy_multiplier = 1.4 if _build_stage_a else 3.4
	flame.material_override = flame_mat
	flame.position = fire_pos + (Vector3(0, 0.56, 0) if _build_stage_a else Vector3(0, 0.78, 0))
	flame.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	camp.add_child(flame)
	var camp_light := OmniLight3D.new()
	camp_light.name = "CampFireLight"
	camp_light.light_color = Color(1.0, 0.6, 0.28)
	camp_light.position = fire_pos + Vector3(0, 1.3, 0)
	camp.add_child(camp_light)
	_configure_dungeon_light(camp_light, 1.6 if _build_stage_a else 2.1, 11.5 if _build_stage_a else 12.5, false)
	var flicker := Node.new()
	flicker.name = "CampFireFlicker"
	flicker.set_script(load("res://entities/flicker_light.gd"))
	camp_light.add_child(flicker)
	_add_prop_collision(camp, fire_pos + Vector3(0, 0.35, 0), Vector3(1.7, 0.7, 1.7), "CampFireCollision")
	# Two benches face the fire; the ring stays open toward the descent arch.
	for angle_deg in [32.0, 148.0]:
		var angle := deg_to_rad(float(angle_deg))
		var bench := Node3D.new()
		bench.name = "CampBench"
		bench.position = fire_pos + Vector3(cos(angle) * 2.75, 0.0, sin(angle) * 2.75)
		bench.rotation.y = PI * 0.5 - angle
		camp.add_child(bench)
		_make_box(bench, "CampBenchSeat", Vector3(0, 0.46, 0), Vector3(2.4, 0.16, 0.62), trim.darkened(0.22))
		_make_box(bench, "CampBenchBack", Vector3(0, 0.82, 0.3), Vector3(2.4, 0.5, 0.1), trim.darkened(0.3))
		for side in [-1.0, 1.0]:
			_make_box(bench, "CampBenchLeg", Vector3(side * 0.95, 0.24, 0), Vector3(0.18, 0.48, 0.5), trim.darkened(0.4))
		_add_prop_collision(bench, Vector3(0, 0.5, 0.1), Vector3(2.5, 1.0, 0.8), "CampBenchCollision")
	# Two expedition tents flank the plaza; canvas cones read at a glance.
	# Weathered canvas, not gilded silk: the gold trim belongs to the city, the
	# tents are field gear that has been down here a while.
	# Firelit canvas is still canvas: the old value rendered cream under torchlight.
	var canvas := trim.lerp(Color(0.40, 0.37, 0.31), 0.62).darkened(0.18) if _build_stage_a else trim.lightened(0.16)
	for tent_i in range(2):
		var tent_x: float = -5.7 if tent_i == 0 else 5.7
		var tent := Node3D.new()
		tent.name = "CampTent_%d" % tent_i if _build_stage_a else "CampTent"
		tent.position = start + Vector3(tent_x, 0.0, 0.9)
		tent.rotation.y = 0.18 if tent_x < 0.0 else -0.18
		camp.add_child(tent)
		if _build_stage_a:
			# A ridge tent, not a cone: two canvas slopes meeting at a ridge pole with
			# triangular gable ends. The cone read as a party hat from every angle.
			_make_cylinder(tent, "CampTentGroundGrime", Vector3(0, 0.002, 0), 1.95, 1.95, 0.012, Color(0.065, 0.08, 0.082), false, 20)
			for slope in [-1.0, 1.0]:
				var panel := _make_box(tent, "CampTentCanvas", Vector3(slope * 0.778, 0.842, 0.0), Vector3(2.2, 0.07, 3.2), canvas, false)
				panel.rotation.z = slope * PI * 0.25
			var ridge := _make_box(tent, "CampTentPole", Vector3(0, 1.66, 0), Vector3(0.07, 0.07, 3.35), trim.darkened(0.32), false)
			ridge.rotation.y = 0.0
			for gable in [-1.0, 1.0]:
				var end := MeshInstance3D.new()
				end.name = "CampTentGable"
				var prism := PrismMesh.new()
				prism.size = Vector3(1.42, 1.58, 0.06)
				end.mesh = prism
				end.material_override = _cave_material(canvas.darkened(0.10))
				end.position = Vector3(0, 0.79, gable * 1.58)
				tent.add_child(end)
			_make_box(tent, "CampTentDoor", Vector3(0, 0.56, 1.62), Vector3(0.62, 1.12, 0.05), Color(0.08, 0.07, 0.06))
			_add_prop_collision(tent, Vector3(0, 0.9, 0), Vector3(2.1, 1.8, 3.4), "CampTentCollision")
		else:
			_make_cylinder(tent, "CampTentCanvas", Vector3(0, 1.15, 0), 0.06, 1.55, 2.3, canvas, false, 9)
			_make_box(tent, "CampTentDoor", Vector3(0, 0.72, 1.18), Vector3(0.72, 1.44, 0.08), Color(0.08, 0.07, 0.06))
			_make_cylinder(tent, "CampTentPole", Vector3(0, 2.42, 0), 0.03, 0.04, 0.5, trim.darkened(0.3), false, 6)
			_add_prop_collision(tent, Vector3(0, 1.0, 0), Vector3(2.7, 2.0, 2.7), "CampTentCollision")
	# Outfitter's counter on the west side; the canopy posts keep it readable.
	var stall := Node3D.new()
	stall.name = "CampOutfitter"
	stall.position = start + Vector3(-5.9, 0.0, 4.6)
	stall.rotation.y = 0.22
	camp.add_child(stall)
	_make_box(stall, "OutfitterCounter", Vector3(0, 0.55, 0), Vector3(3.0, 0.9, 1.1), trim.darkened(0.12))
	_make_box(stall, "OutfitterAwning", Vector3(0, 3.25, 0), Vector3(3.4, 0.14, 1.75), accent.darkened(0.18))
	for post_side in [-1.0, 1.0]:
		_make_box(stall, "OutfitterPost", Vector3(post_side * 1.35, 1.6, 0.62), Vector3(0.14, 3.2, 0.14), trim.darkened(0.3))
	_make_box(stall, "OutfitterCrate", Vector3(2.05, 0.4, 0.4), Vector3(0.8, 0.8, 0.8), trim.darkened(0.2))
	_add_prop_collision(stall, Vector3(0, 0.5, 0), Vector3(3.1, 1.0, 1.2), "OutfitterCollision")
	var outfitter_sign := Label3D.new()
	outfitter_sign.name = "OutfitterSign"
	outfitter_sign.text = "OUTFITTER  ·  SUPPLIES"
	outfitter_sign.font_size = 12
	outfitter_sign.position = Vector3(0, 2.75, 0.3)
	outfitter_sign.modulate = accent.lightened(0.4)
	outfitter_sign.outline_size = 4
	outfitter_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	stall.add_child(outfitter_sign)
	# The charter board turns the camp into a place of intent, not just a rest stop.
	var stele := Node3D.new()
	stele.name = "FloorCharterBoard"
	stele.position = start + Vector3(-3.4, 0.0, 6.9)
	stele.rotation.y = 0.5
	camp.add_child(stele)
	_make_box(stele, "CharterStelePlinth", Vector3(0, 0.25, 0), Vector3(1.9, 0.5, 0.8), stone.lightened(0.08))
	_make_box(stele, "CharterSteleSlab", Vector3(0, 1.55, 0), Vector3(1.7, 2.3, 0.3), stone.darkened(0.1))
	_make_box(stele, "CharterSteleCrest", Vector3(0, 2.76, 0), Vector3(1.9, 0.22, 0.42), trim)
	_make_box(stele, "CharterSteleRune", Vector3(0, 1.75, 0.17), Vector3(0.9, 0.9, 0.05), glow, true)
	_add_prop_collision(stele, Vector3(0, 1.4, 0), Vector3(1.9, 2.7, 0.6), "CharterSteleCollision")
	var charter_lines: Array[String] = [
		"%s  ·  FLOOR %03d" % [str(charter["camp"]).to_upper(), floor_i + 1],
		str(_floor_palette(floor_i).get("civilization", "Forgotten Civilization")).to_upper(),
	]
	for entry_value in get_floor_landmarks(floor_i):
		var entry: Dictionary = entry_value
		var kind := str(entry["kind"])
		if kind == "camp":
			continue
		var claimed_mark := " · CLAIMED" if _landmark_claimed(floor_i, kind) else ""
		charter_lines.append("◆ %s  %s%s" % [str(LANDMARK_TAGS.get(kind, "SITE")), str(entry["name"]), claimed_mark])
	charter_lines.append("WARDEN  " + _floor_boss_title(floor_i))
	var charter_label := Label3D.new()
	charter_label.name = "CharterBoardText"
	charter_label.text = "\n".join(charter_lines)
	charter_label.font_size = 12
	charter_label.position = Vector3(0, 3.15, 0)
	charter_label.modulate = trim.lightened(0.42)
	charter_label.outline_size = 4
	charter_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	stele.add_child(charter_label)

func _build_wayfarers_rest(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color, accent: Color) -> void:
	var rest := Node3D.new()
	rest.name = "WayfarersRest"
	rest.position = _maze_cell_position(MAZE_START)
	rest.set_meta("floor", floor_i)
	rest.set_meta("spawn_clear_radius", _spawn_clear_radius(floor_i))
	rest.add_to_group("dungeon_hub")
	room.add_child(rest)
	var ward := Color(0.50, 0.94, 0.72)
	_add_dungeon_ring(rest, "RestHearthSeal", Vector3(1.6, 0.43, 5.3), 1.32, 1.48, ward, true)
	_add_market_stall(rest, Vector3(-3.55, 0.0, -2.45), stone, trim, glow, 0)
	_add_market_stall(rest, Vector3(3.55, 0.0, -2.9), stone, trim, glow, 1)
	for market_side in [-1.0, 1.0]:
		var stall_label := Label3D.new()
		stall_label.name = "RestMarketLabel"
		stall_label.text = "WAYFARER PROVISIONS" if market_side < 0.0 else "ROOTS · TONICS · CHARTS"
		stall_label.font_size = 12
		stall_label.position = Vector3(market_side * 3.55, 3.65, -2.65 if market_side < 0.0 else -3.1)
		stall_label.modulate = accent.lightened(0.42)
		stall_label.outline_size = 4
		stall_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		rest.add_child(stall_label)
	var register := Node3D.new()
	register.name = "ClearersRegister"
	register.position = Vector3(5.55, 0.0, 5.75)
	register.rotation.y = -0.32
	rest.add_child(register)
	_make_box(register, "ClearersPlinth", Vector3(0, 0.25, 0), Vector3(2.15, 0.5, 0.85), stone.lightened(0.08))
	_make_box(register, "ClearersBoard", Vector3(0, 1.75, 0), Vector3(2.0, 2.6, 0.28), trim.darkened(0.14))
	_make_box(register, "ClearersCrest", Vector3(0, 3.1, 0), Vector3(2.2, 0.22, 0.45), ward, true)
	_add_prop_collision(register, Vector3(0, 1.6, 0), Vector3(2.1, 3.0, 0.65), "ClearersRegisterCollision")
	var register_text := Label3D.new()
	register_text.name = "ClearersRegisterText"
	register_text.text = "CLEARERS' REGISTER\nFLOOR 10 · SUNKEN VESTIBULE\nNEXT: THE LIVING CAVERNS\nREST · RESUPPLY · DESCEND"
	register_text.font_size = 12
	register_text.position = Vector3(0, 3.55, 0)
	register_text.modulate = ward.lightened(0.28)
	register_text.outline_size = 5
	register_text.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	register.add_child(register_text)
	for side in [-1.0, 1.0]:
		_make_box(rest, "RestBannerPost", Vector3(side * 2.7, 2.1, 7.55), Vector3(0.42, 4.2, 0.42), stone.lightened(0.06))
		_make_box(rest, "RestBannerFoot", Vector3(side * 2.7, 0.3, 7.55), Vector3(0.85, 0.6, 0.85), trim)
		_make_box(rest, "RestBannerCap", Vector3(side * 2.7, 4.25, 7.55), Vector3(0.7, 0.28, 0.7), ward, true)
	_make_box(rest, "RestBannerLintel", Vector3(0, 4.2, 7.55), Vector3(5.85, 0.55, 0.62), trim.darkened(0.08))
	var rest_label := Label3D.new()
	rest_label.name = "WayfarersRestTitle"
	rest_label.text = "WAYFARERS' REST  ·  FLOOR 10"
	rest_label.font_size = 24
	rest_label.position = Vector3(0, 5.05, 7.55)
	rest_label.modulate = ward.lightened(0.3)
	rest_label.outline_size = 7
	rest_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	rest.add_child(rest_label)
	for crate_i in range(4):
		DungeonFloorDressing.build_supply_crate(rest, Vector3(-6.7, 0.36, -1.65 + float(crate_i) * 0.88), 0.12 * float(crate_i), trim.darkened(0.18 + 0.03 * float(crate_i % 2)))
	for side in [-1.0, 1.0]:
		_make_cylinder(rest, "RestLanternFoot", Vector3(side * 7.0, 0.28, 5.8), 0.32, 0.45, 0.56, stone, false, 8)
		_make_cylinder(rest, "RestLanternStem", Vector3(side * 7.0, 1.0, 5.8), 0.08, 0.12, 1.1, trim.darkened(0.25), false, 8)
		_add_crystal(rest, Vector3(side * 7.0, 1.5, 5.8), glow, 0.34)
		var lamp := OmniLight3D.new()
		lamp.name = "RestLanternLight"
		lamp.light_color = ward
		lamp.position = Vector3(side * 7.0, 2.1, 5.8)
		rest.add_child(lamp)
		_configure_dungeon_light(lamp, 0.65, 6.5, false)

func _build_trial_ring(room: Node3D, floor_i: int, stone: Color, trim: Color, glow: Color) -> void:
	# An open ring in the forum: braziers mark the arena, the ring inlay hints at
	# the vowbound seal, and the trial entity waits for a party to opt in.
	var charter: Dictionary = _floor_charter(floor_i)
	var center := _central_hall_center()
	_add_dungeon_ring(room, "TrialRingOuterInlay", center + Vector3(0, 0.365, 0), 6.1, 6.35, trim.lightened(0.06))
	_add_dungeon_ring(room, "TrialRingInlay", center + Vector3(0, 0.37, 0), 5.55, 5.75, trim)
	_add_dungeon_ring(room, "TrialRingSeal", center + Vector3(0, 0.375, 0), 4.85, 4.98, glow, true)
	for i in range(4):
		var angle := TAU * float(i) / 4.0
		var brazier_pos := center + Vector3(cos(angle) * 6.0, 0.0, sin(angle) * 6.0)
		_make_cylinder(room, "TrialBrazierFoot", brazier_pos + Vector3(0, 0.22, 0), 0.62, 0.86, 0.44, stone.lightened(0.1), false, 8)
		_make_cylinder(room, "TrialBrazierBowl", brazier_pos + Vector3(0, 0.72, 0), 0.72, 0.4, 0.6, trim, false, 8)
		var coal := MeshInstance3D.new()
		var coal_mesh := PrismMesh.new()
		coal_mesh.size = Vector3(0.56, 0.7, 0.56)
		coal.mesh = coal_mesh
		var coal_mat := StandardMaterial3D.new()
		var trial_fire := _warm_firelight(glow) if _build_stage_a else glow
		coal_mat.albedo_color = trial_fire
		coal_mat.emission_enabled = true
		coal_mat.emission = trial_fire
		coal_mat.emission_energy_multiplier = 2.4
		coal.material_override = coal_mat
		coal.position = brazier_pos + Vector3(0, 1.18, 0)
		coal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		room.add_child(coal)
		var brazier_light := OmniLight3D.new()
		brazier_light.light_color = trial_fire
		brazier_light.position = brazier_pos + Vector3(0, 1.7, 0)
		room.add_child(brazier_light)
		_configure_dungeon_light(brazier_light, 1.0, 8.0, false)
		var brazier_flicker := Node.new()
		brazier_flicker.name = "BrazierFlicker"
		brazier_flicker.set_script(load("res://entities/flicker_light.gd"))
		brazier_light.add_child(brazier_flicker)
	var trial := Area3D.new()
	trial.name = "FloorTrialRing"
	trial.position = center + Vector3(0, 0.35, 0)
	trial.add_to_group("interactable")
	trial.set_meta("interact_range", 4.8)
	trial.set_meta("floor", floor_i)
	trial.set_script(load("res://entities/dungeon_trial.gd"))
	trial.set("floor_index", floor_i)
	trial.set("trial_name", str(charter["trial"]))
	trial.set("glow_color", glow)
	trial.set("wave_count", 3)
	var shape := CollisionShape3D.new()
	var cylinder_shape := CylinderShape3D.new()
	cylinder_shape.radius = 3.2
	cylinder_shape.height = 1.8
	shape.shape = cylinder_shape
	trial.add_child(shape)
	var label := Label3D.new()
	label.name = "TrialRingLabel"
	label.text = "%s\nPARTY TRIAL · INTERACT" % str(charter["trial"]).to_upper()
	label.font_size = 21
	label.position = Vector3(0, 3.1, 0)
	label.modulate = glow
	label.outline_size = 6
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	trial.add_child(label)
	room.add_child(trial)

func _build_camp_people(room: Node3D, floor_i: int) -> void:
	# The camp runs on the same NPC actor as the surface villages: schedules, free
	# will, barks, equipment reactions and the shared dialogue box. realm_actor
	# keeps them off the terrain streaming rig, and transient_npc keeps per-floor
	# wayfarers out of the persistent society registry.
	var npc_scene: PackedScene = load("res://scenes/npc.tscn")
	if npc_scene == null:
		return
	var band: int = clampi(int(floor_i / 10), 0, 9)
	var keepers: Array[String] = ["Vessa", "Orin", "Halda", "Perrin", "Sable", "Tamsin", "Brann", "Ilsa", "Garrick", "Yena"]
	var scouts: Array[String] = ["Rell", "Maud", "Kip", "Anse", "Dova", "Fen", "Lirae", "Osric", "Tova", "Wren"]
	var start: Vector3 = _maze_cell_position(MAZE_START)
	var brief: Array = _camp_brief_lines(floor_i)
	var quartermaster: NPC = npc_scene.instantiate()
	quartermaster.name = "CampQuartermaster"
	quartermaster.npc_name = "Quartermaster %s" % keepers[band]
	quartermaster.role = "quartermaster"
	quartermaster.realm_actor = true
	quartermaster.set_meta("transient_npc", true)
	quartermaster.set_meta("camp_rest", true)
	quartermaster.set_meta("camp_barks", [
		"The fire is warm and the packs are weighed.",
		"Mark the walls as you go. The maze remembers.",
		"Bring back a full satchel and I will see it counted."])
	var keeper_lines: Array[String] = ["The camp holds while you delve. Rest by the fire and hear what this floor keeps."]
	for line in brief:
		keeper_lines.append(str(line))
	keeper_lines.append("Everything the wayfarers mapped is written on the charter board behind me.")
	quartermaster.dialogue_lines = PackedStringArray(keeper_lines)
	quartermaster.wander_radius = 2.2
	quartermaster.schedule = _camp_schedule(room, start, [Vector3(-5.9, 0, 3.15), Vector3(-4.8, 0, 4.1), Vector3(-5.1, 0, 2.9)])
	quartermaster.position = start + Vector3(-5.9, 0.0, 3.15)
	room.add_child(quartermaster)
	var scout: NPC = npc_scene.instantiate()
	scout.name = "CampScout"
	scout.npc_name = "Scout %s" % scouts[band]
	scout.role = "scout"
	scout.realm_actor = true
	scout.set_meta("transient_npc", true)
	scout.set_meta("camp_barks", [
		"Shh. Listen. The maze is breathing again.",
		"I chalked the dead ends this morning. Some are still unclaimed.",
		"Light a torch before the far gate. It gets dark down there."])
	var scout_lines: Array[String] = [
		"Shh. Listen: the maze above is breathing again.",
		"I marked the dead ends this morning. Some of the old places are still unclaimed."]
	for line in brief:
		scout_lines.append(str(line))
	scout.dialogue_lines = PackedStringArray(scout_lines)
	scout.wander_radius = 2.6
	scout.schedule = _camp_schedule(room, start, [Vector3(-1.7, 0, 3.3), Vector3(-0.9, 0, 4.2), Vector3(-2.3, 0, 4.4)])
	scout.position = start + Vector3(-1.7, 0.0, 3.3)
	room.add_child(scout)
	if floor_i == SUNKEN_VESTIBULE_FLOORS - 1:
		var registrar: NPC = npc_scene.instantiate()
		registrar.name = "CampRegistrar"
		registrar.npc_name = "Registrar Miren"
		registrar.role = "registrar"
		registrar.realm_actor = true
		registrar.set_meta("transient_npc", true)
		registrar.set_meta("camp_barks", [
			"Sign the register before you descend. Every clear party is remembered.",
			"The market stays quiet. No hunter follows you onto this floor.",
			"The Living Caverns are next. Bring more light than you think you need."])
		registrar.dialogue_lines = PackedStringArray([
			"This is the last rest before the Living Caverns. The ward keeps the market quiet.",
			"Every party that reaches the tenth floor signs the clearers' register.",
			"The next band grows instead of crumbling. Listen for roots beneath the paving."])
		registrar.wander_radius = 1.4
		registrar.schedule = _camp_schedule(room, start, [Vector3(3.4, 0, 5.0), Vector3(3.9, 0, 4.5), Vector3(2.8, 0, 5.3)])
		registrar.position = start + Vector3(3.4, 0.0, 5.0)
		room.add_child(registrar)
		var porter: NPC = npc_scene.instantiate()
		porter.name = "CampPorter"
		porter.npc_name = "Porter Odo"
		porter.role = "merchant"
		porter.realm_actor = true
		porter.set_meta("transient_npc", true)
		porter.set_meta("camp_barks", [
			"Fresh wraps, dry cord and bitter root tonic.",
			"The west stall has charts. The east one keeps the moths out.",
			"Leave your spare packs here. The porter's shelf remembers every name."])
		porter.dialogue_lines = PackedStringArray([
			"The tenth-floor market opens to every returning party.",
			"Take dry cord and root tonic. The lower halls are less forgiving.",
			"Beyond the rest, the black water gives way to growing stone."])
		porter.wander_radius = 1.7
		porter.schedule = _camp_schedule(room, start, [Vector3(3.7, 0, -1.25), Vector3(3.2, 0, -1.9), Vector3(4.2, 0, -1.0)])
		porter.position = start + Vector3(3.7, 0.0, -1.25)
		room.add_child(porter)

func _camp_schedule(room: Node3D, start: Vector3, spots: Array) -> Array:
	var schedule: Array = []
	var hours: Array[float] = [6.0, 11.0, 16.0, 20.0]
	var origin: Vector3 = DUNGEON_ORIGIN + room.position
	for i in range(spots.size()):
		var spot: Vector3 = spots[i]
		var world: Vector3 = origin + start + spot
		schedule.append({"h": hours[i % hours.size()], "pos": Vector2(world.x, world.z)})
	return schedule

func _camp_brief_lines(floor_i: int) -> Array:
	var lines: Array = []
	for marker_value in get_landmark_markers(floor_i):
		var marker: Dictionary = marker_value
		if str(marker["kind"]) == "camp" or str(marker["kind"]) == "trial":
			continue
		var state := "taken" if bool(marker.get("claimed", false)) else "still unclaimed"
		lines.append("◆ %s — %s, %s." % [str(marker["name"]), str(marker["tag"]), state])
		if lines.size() >= 2:
			break
	lines.append("The warden holds the far gate: %s." % _floor_boss_title(floor_i))
	return lines

func _build_ambient_life(room: Node3D, floor_i: int) -> void:
	# Fauna follows the floor's dressing: bats in the tall halls, rats in dry and
	# collapsed runs, glowmoths over fungus, moss and the wet corridors.
	var rng := RandomNumberGenerator.new()
	rng.seed = int(GameManager.world_seed) + (floor_i + 1) * 9137
	var palette: Dictionary = _floor_palette(floor_i)
	var glow: Color = palette["glow"]
	var stone: Color = palette["stone"]
	var critter_script: Script = load("res://entities/dungeon_critter.gd")
	var life := Node3D.new()
	life.name = "DungeonAmbientLife"
	room.add_child(life)
	var start: Vector3 = _maze_cell_position(MAZE_START)
	var bat_spots: Array = [
		[start, 3.2, 4.7],
		[_maze_cell_position(Vector2i(MAZE_CENTER, MAZE_CENTER)), 3.8, 5.1],
		[_maze_cell_position(MAZE_GOAL), 2.6, 4.5],
	]
	for spot in bat_spots:
		_spawn_critter(life, critter_script, "bat", floor_i, spot[0] + Vector3(0, float(spot[2]), 0), float(spot[1]), Color(0.15, 0.11, 0.19), glow)
	_spawn_critter(life, critter_script, "moth", floor_i, start + Vector3(1.6, 1.6, 5.3), 1.1, stone, glow)
	var stride: int = maxi(1, int(float(_maze_cells.size()) / 8.0))
	var placed: int = 0
	for cell_index in range(2, _maze_cells.size(), stride):
		if placed >= 8:
			break
		var cell: Vector2i = _maze_cells[cell_index]
		if _cell_is_open(cell):
			continue
		var anchor: Vector3 = _maze_cell_position(cell)
		var theme: int = _cell_theme(cell, floor_i)
		match theme:
			1:
				_spawn_critter(life, critter_script, "moth", floor_i, anchor + Vector3(rng.randf_range(-2.0, 2.0), 1.3 + rng.randf() * 0.7, rng.randf_range(-2.0, 2.0)), 1.4, stone, glow)
				_spawn_critter(life, critter_script, "moth", floor_i, anchor + Vector3(rng.randf_range(-2.0, 2.0), 1.6 + rng.randf() * 0.6, rng.randf_range(-2.0, 2.0)), 1.1, stone, glow)
				_spawn_critter(life, critter_script, "rat", floor_i, anchor, 2.2, stone.darkened(0.42), glow)
			2:
				_spawn_critter(life, critter_script, "rat", floor_i, anchor, 2.4, stone.darkened(0.5), glow)
				_spawn_critter(life, critter_script, "moth", floor_i, anchor + Vector3(0, 1.5, 0), 1.0, stone, glow)
			3:
				_spawn_critter(life, critter_script, "moth", floor_i, anchor + Vector3(rng.randf_range(-2.0, 2.0), 1.2 + rng.randf(), rng.randf_range(-2.0, 2.0)), 1.5, stone, glow)
				_spawn_critter(life, critter_script, "rat", floor_i, anchor + Vector3(1.5, 0, 1.0), 2.0, stone.darkened(0.4), glow)
			4:
				_spawn_critter(life, critter_script, "rat", floor_i, anchor, 2.6, stone.darkened(0.45), glow)
				_spawn_critter(life, critter_script, "rat", floor_i, anchor + Vector3(-1.6, 0, 1.2), 2.0, stone.darkened(0.55), glow)
			_:
				if rng.randf() < 0.65:
					_spawn_critter(life, critter_script, "rat", floor_i, anchor, 2.2, stone.darkened(0.5), glow)
		placed += 1

func _spawn_critter(parent: Node3D, critter_script: Script, kind: String, floor_i: int, pos: Vector3, roam_radius: float, body_color: Color, glow_color: Color) -> void:
	var critter := Node3D.new()
	critter.name = "DungeonCritter"
	critter.set_script(critter_script)
	critter.set("kind", kind)
	critter.set("floor_index", floor_i)
	critter.set("anchor", pos)
	critter.set("roam_radius", roam_radius)
	critter.set("body_color", body_color)
	critter.set("glow_color", glow_color)
	parent.add_child(critter)

func _spawn_floor_content(f: int) -> void:
	if not MMORPGNetwork.is_authority():
		return
	if _farming_slots.has(f):
		return
	_clear_enemies_on_floor(f)
	# Rebuild dynamic encounters cleanly when restoring a save; do not duplicate caches/shrines.
	var old_room: Node3D = _rooms.get(f)
	if old_room:
		for child in old_room.get_children():
			if child.is_in_group("dungeon_discovery"):
				child.queue_free()
	_boss_alive = true
	_floor_boss = null
	var room: Node3D = _ensure_room(f)
	var diff: float = _difficulty(f)
	# Deterministic population stream: the same world seed always fields the same
	# patrol routes, variant rolls and encounter cells on this floor. Only the
	# Stage A vestibule opts in; deeper bands keep the original global stream.
	var content_rng: RandomNumberGenerator = null
	if _is_sunken_vestibule(f):
		content_rng = RandomNumberGenerator.new()
		content_rng.seed = int(GameManager.world_seed) + (f + 1) * 149143
	var hub_floor: bool = f == SUNKEN_VESTIBULE_FLOORS - 1
	var start_clear_cells: float = 3.0 if hub_floor else 2.0
	var candidates: Array[Vector2i] = []
	for cell in _maze_cells:
		if cell.distance_to(MAZE_START) >= start_clear_cells and not CHAMBER_RECTS.back().has_point(cell):
			candidates.append(cell)
	var slots: Array[Dictionary] = []
	# Living maze: lone stalkers are spread through the corridors so travel always
	# carries the risk of an encounter, while tight hunting packs hold a few rooms.
	var solo_target: int = mini(48 + int(f / 10), int(float(candidates.size()) / 2.0))
	if hub_floor:
		solo_target = mini(solo_target, 40)
	for solo_index in range(solo_target):
		var solo_cell: Vector2i = candidates[int((float(solo_index) + 0.5) * candidates.size() / solo_target)]
		var solo_slot := {"cell": solo_cell, "monster": _random_floor_monster(f, content_rng), "node": null, "ready_at": 0.0}
		_spawn_farming_slot(room, f, solo_slot, content_rng)
		slots.append(solo_slot)
	var pack_count := mini(10 + int(f / 20), candidates.size())
	if hub_floor:
		pack_count = mini(pack_count, 6)
	for pack in range(pack_count):
		var cell := candidates[int(float(pack) * candidates.size() / pack_count)]
		for member in range(3):
			var slot := {"cell": cell, "monster": _random_floor_monster(f, content_rng), "node": null, "ready_at": 0.0}
			_spawn_farming_slot(room, f, slot, content_rng)
			slots.append(slot)
	_farming_slots[f] = slots
	# A faction patrol protects the district's routes. Its veteran captain rallies a small squad.
	var patrol_data: Dictionary = _random_floor_monster(f, content_rng)
	var patrol_cell: Vector2i = _maze_cells[_roll_int(content_rng, 2, maxi(2, _maze_cells.size() - 3))]
	var faction_profile: Dictionary = CIVILIZATION_COMBAT[clampi(int(f / 10), 0, 9)]
	var patrol_captain: Node = _spawn_in_room(room, f, str(patrol_data.id), false, str(faction_profile.faction) + " Vanguard", float(patrol_data.hp) * 1.7, float(patrol_data.dmg) * 1.25, patrol_data.color.lightened(0.18), diff * 1.12, patrol_cell, content_rng)
	var patrol_pack_id: String = "faction_%d_%d" % [f, patrol_cell.x * 13 + patrol_cell.y]
	if patrol_captain:
		patrol_captain.set_meta("pack_role", "captain")
		patrol_captain.set_meta("pack_id", patrol_pack_id)
		patrol_captain.set_meta("faction_patrol", true)
		var route_cells: Array[Vector2i] = [patrol_cell, Vector2i(clampi(patrol_cell.x + 1, 1, MAZE_GRID - 2), patrol_cell.y), Vector2i(patrol_cell.x, clampi(patrol_cell.y + 1, 1, MAZE_GRID - 2))]
		var route_points: Array[Vector3] = []
		for route_cell in route_cells:
			route_points.append(room.to_global(_maze_cell_position(route_cell) + Vector3(0, 0.36, 0)))
		patrol_captain.set_meta("faction_patrol_route", route_points)
	for guard_i in range(2):
		var guard_data: Dictionary = _random_floor_monster(f, content_rng)
		var guard_cell: Vector2i = _maze_cells[_roll_int(content_rng, 1, maxi(1, _maze_cells.size() - 2))]
		var guard: Node = _spawn_in_room(room, f, str(guard_data.id), false, "Faction Guard", float(guard_data.hp) * 0.82, float(guard_data.dmg), guard_data.color, diff, guard_cell, content_rng)
		if guard and patrol_captain:
			guard.set_meta("pack_id", patrol_pack_id)
			guard.set_meta("pack_leader_path", patrol_captain.get_path())
	# A rival civilization patrol creates real autonomous skirmishes on this floor.
	var rival_profile: Dictionary = CIVILIZATION_COMBAT[(int(f / 10) + 3) % CIVILIZATION_COMBAT.size()]
	var rival_pack_id := "rival_%d_%d" % [f, patrol_cell.x * 13 + patrol_cell.y]
	for rival_i in range(2):
		var rival_data: Dictionary = _random_floor_monster(f, content_rng)
		var rival_cell: Vector2i = _maze_cells[_roll_int(content_rng, 2, maxi(2, _maze_cells.size() - 3))]
		var rival: Node = _spawn_in_room(room, f, str(rival_data.id), false, str(rival_profile.faction) + " Rival", float(rival_data.hp) * 0.92, float(rival_data.dmg) * 1.05, rival_data.color.darkened(0.12), diff, rival_cell, content_rng)
		if rival:
			rival.set_meta("dungeon_faction", str(rival_profile.faction))
			rival.set_meta("dungeon_faction_id", str(CivilizationSocieties.CULTURES[(int(f / 10) + 3) % CivilizationSocieties.CULTURES.size()].get("id", "kingdom")))
			rival.set_meta("dungeon_tactic", str(rival_profile.tactic))
			rival.set_meta("dungeon_resistances", rival_profile.resist)
			rival.set_meta("pack_id", rival_pack_id)
			rival.set_meta("pack_role", "guard")
	if patrol_captain:
		patrol_captain.set_meta("faction_commander", true)
	# Denizen packs walk linked corridors, so monsters cross your path instead of
	# waiting in one room. Two squads per floor keeps the maze visibly inhabited.
	for squad_index in range(2):
		_spawn_denizen_patrol(room, f, diff, squad_index, content_rng)
	if f >= 5 and _roll_float(content_rng) < 0.35:
		var t2: Dictionary = _random_floor_monster(f, content_rng)
		_spawn_in_room(room, f, str(t2["id"]), false, "Elite " + str(t2["name"]), float(t2["hp"]) * 1.8, float(t2["dmg"]) * 1.35, Color(1.0, 0.75, 0.2), diff, Vector2i(-1, -1), content_rng)
	_spawn_floor_boss(f, room, diff)
	_spawn_exploration_content(f, room, diff, content_rng)
	_spawn_civilization_content(f, room)
	# One fully occupied headquarters anchors each ten-floor civilization band.
	# The outpost is rebuilt from persistent ownership whenever this floor is revisited.
	if f % 10 == 0:
		var stronghold_cells: Array[Vector2i] = []
		for stronghold_cell in _maze_cells:
			if stronghold_cell != MAZE_START and stronghold_cell != MAZE_GOAL and stronghold_cell.distance_to(MAZE_START) >= 4.0 and stronghold_cell.distance_to(MAZE_GOAL) >= 3.0:
				stronghold_cells.append(stronghold_cell)
		if not stronghold_cells.is_empty():
			var stronghold_script: Script = load("res://entities/dungeon_campaign_stronghold.gd")
			if stronghold_script:
				var stronghold := Node3D.new()
				stronghold.set_script(stronghold_script)
				var band := clampi(int(f / 10), 0, 9)
				var culture: Dictionary = CivilizationSocieties.CULTURES[band]
				var profile: Dictionary = CIVILIZATION_COMBAT[band]
				stronghold.set("faction_name", str(profile.get("faction", culture.get("name", "Forgotten Faction"))))
				stronghold.set("faction_id", str(culture.get("id", "labyrinth")))
				stronghold.set("floor_number", f + 1)
				stronghold.set("faction_color", _floor_palette(f).get("glow", Color(0.55, 0.65, 0.82)))
				var stronghold_cell: Vector2i = stronghold_cells[int(stronghold_cells.size() / 2)]
				stronghold.position = _maze_cell_position(stronghold_cell)
				stronghold.name = "CampaignStronghold_Floor_%d" % (f + 1)
				room.add_child(stronghold)
				# The existing autonomous patrol squad now runs a route between its
				# district post and this headquarters, making faction movement visible.
				if patrol_captain and patrol_captain.has_meta("faction_patrol_route"):
					var army_route: Array = patrol_captain.get_meta("faction_patrol_route", []).duplicate()
					army_route.append(room.to_global(_maze_cell_position(stronghold_cell) + Vector3(0, 0.36, 0)))
					patrol_captain.set_meta("faction_patrol_route", army_route)
	if (f + 1) % 5 == 0:
		_add_checkpoint(room, f)
	# A few hidden pressure plates are placed off the direct route, never at spawn or boss cells.
	var trap_rng := RandomNumberGenerator.new()
	trap_rng.seed = int(GameManager.world_seed) + (f + 1) * 104729
	var trap_candidates: Array[Vector2i] = []
	for trap_cell in _maze_cells:
		if trap_cell != MAZE_START and trap_cell != MAZE_GOAL and trap_cell.distance_to(MAZE_START) >= 2.5 and trap_cell.distance_to(MAZE_GOAL) >= 2.0 and not _is_trial_forum_cell(trap_cell):
			trap_candidates.append(trap_cell)
	_shuffle_cells(trap_candidates, trap_rng)
	var trap_count: int = mini(1 + int(f / 25), 4)
	for trap_i in range(mini(trap_count, trap_candidates.size())):
		_add_trap(room, f, trap_candidates[trap_i], trap_i)
	# Rare encounters are tied to depth and world seed; not every visit guarantees one.
	if f >= 4 and (f + int(GameManager.world_seed)) % 7 == 0 and content_rng.randf() < 0.42:
		var rare_cell: Vector2i = _maze_cells[content_rng.randi_range(2, maxi(2, _maze_cells.size() - 3))]
		var rare_data: Dictionary = _random_floor_monster(f, content_rng)
		var rare: Node = _spawn_in_room(room, f, str(rare_data.id), false, "Rare: " + str(rare_data.name), float(rare_data.hp) * 2.4, float(rare_data.dmg) * 1.65, Color(0.95, 0.72, 1.0), diff * 1.35, rare_cell, content_rng)
		if rare:
			var rare_variants: Array[Dictionary] = [
				{"name": "Elder Moonfang", "tint": Color(0.55, 0.78, 1.0), "drop": "moonstone_ore"},
				{"name": "Abyss-Weaver", "tint": Color(0.68, 0.38, 0.82), "drop": "voidsilk"},
				{"name": "Gravebound Colossus", "tint": Color(0.72, 0.68, 0.55), "drop": "dragonbone"},
				{"name": "Prismback Stalker", "tint": Color(0.35, 0.88, 0.9), "drop": "ancient_scale"},
				{"name": "Abyssal Heartkeeper", "tint": Color(0.95, 0.35, 0.55), "drop": "heart_of_depths"}
			]
			var variant: Dictionary = rare_variants[mini(int(f / 20), rare_variants.size() - 1)]
			if rare.has_method("apply_rare_variant"):
				rare.apply_rare_variant(str(variant.name), variant.tint, str(variant.drop))
			else:
				rare.set_meta("rare_encounter", true)
				rare.set_meta("rare_variant_drop", str(variant.drop))
			EventBus.toast.emit("A rare %s stalks this floor..." % str(variant.name), "warning")

func _spawn_farming_slot(room: Node3D, f: int, slot: Dictionary, rng: RandomNumberGenerator = null) -> void:
	var data: Dictionary = slot.monster
	var monster := _spawn_in_room(room, f, str(data.id), false, str(data.name), float(data.hp), float(data.dmg), data.color, _difficulty(f), slot.cell, rng)
	slot.node = monster
	slot.ready_at = 0.0
	monster.health.died.connect(func(_source: Node) -> void:
		slot.node = null
		slot.ready_at = Time.get_ticks_msec() / 1000.0 + 90.0
	, CONNECT_ONE_SHOT)

func _spawn_denizen_patrol(room: Node3D, f: int, diff: float, squad_index: int, rng: RandomNumberGenerator) -> void:
	# Route follows actual open edges so the squad never grinds against a wall.
	var boss_rect: Rect2i = CHAMBER_RECTS.back()
	var start_options: Array[Vector2i] = []
	for cell in _maze_cells:
		if cell.distance_to(MAZE_START) >= 3.0 and not boss_rect.has_point(cell) and cell.distance_to(MAZE_GOAL) >= 2.0:
			start_options.append(cell)
	if start_options.is_empty():
		return
	var cell: Vector2i = start_options[_roll_int(rng, 0, start_options.size() - 1)]
	var route_cells: Array[Vector2i] = [cell]
	var dirs: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]
	for step in range(5):
		var next_options: Array[Vector2i] = []
		for dir in dirs:
			var adj: Vector2i = cell + dir
			if adj.x < 0 or adj.y < 0 or adj.x >= MAZE_GRID or adj.y >= MAZE_GRID:
				continue
			if not _maze_has_link(cell, adj) or boss_rect.has_point(adj):
				continue
			if adj.distance_to(MAZE_START) < 3.0:
				continue
			next_options.append(adj)
		if next_options.is_empty():
			break
		cell = next_options[_roll_int(rng, 0, next_options.size() - 1)]
		route_cells.append(cell)
	if route_cells.size() < 3:
		return
	var route_points: Array[Vector3] = []
	for route_cell in route_cells:
		route_points.append(room.to_global(_maze_cell_position(route_cell) + Vector3(0, 0.36, 0)))
	var pack_id := "denizens_%d_%d" % [f, squad_index]
	var leader_data: Dictionary = _random_floor_monster(f, rng)
	var leader: Node = _spawn_in_room(room, f, str(leader_data.id), false, "Labyrinth Stalker", float(leader_data.hp) * 1.15, float(leader_data.dmg) * 1.05, leader_data.color.lightened(0.1), diff, route_cells[0], rng)
	if leader == null:
		return
	leader.set_meta("pack_id", pack_id)
	leader.set_meta("pack_role", "captain")
	leader.set_meta("faction_patrol_route", route_points)
	var follower_data: Dictionary = _random_floor_monster(f, rng)
	var follower: Node = _spawn_in_room(room, f, str(follower_data.id), false, "Labyrinth Stalker", float(follower_data.hp) * 0.9, float(follower_data.dmg), follower_data.color, diff, route_cells[1], rng)
	if follower:
		follower.set_meta("pack_id", pack_id)
		follower.set_meta("pack_role", "guard")
		follower.set_meta("pack_leader_path", leader.get_path())

func _floor_player_positions(f: int) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	if inside and current_floor == f and is_instance_valid(GameManager.player):
		positions.append(GameManager.player.global_position)
	for peer in _peer_floors:
		if int(_peer_floors[peer]) == f and MMORPGNetwork.accepted_positions.has(peer):
			positions.append(MMORPGNetwork.accepted_positions[peer])
	return positions

func _tick_farming() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	for f in _farming_slots:
		var positions := _floor_player_positions(int(f))
		if positions.is_empty() or not _rooms.has(f):
			continue
		var room: Node3D = _rooms[f]
		var spawned := 0
		for slot: Dictionary in _farming_slots[f]:
			if is_instance_valid(slot.node) or now < float(slot.ready_at):
				continue
			var spawn_position := room.global_position + _maze_cell_position(slot.cell)
			var occupied := false
			for player_position in positions:
				if spawn_position.distance_to(player_position) < 24.0:
					occupied = true
					break
			if not occupied:
				_spawn_farming_slot(room, int(f), slot)
				spawned += 1
			if spawned >= 6:
				break

func _monster_data(monster_id: String) -> Dictionary:
	for entry in TRASH:
		if str(entry["id"]) == monster_id:
			return entry
	return TRASH[0]

func _random_floor_monster(floor_i: int, rng: RandomNumberGenerator = null) -> Dictionary:
	# Legacy/common species unlock gradually with depth. The ten civilization
	# inhabitants are selected from the current region only, never from a later
	# culture at random on an early floor. Deterministic floor populations pass a
	# per-floor stream; live world events leave rng null and keep the global RNG.
	var band := clampi(int(floor_i / 10), 0, 9)
	var inhabitant_roll: float = rng.randf() if rng else randf()
	if inhabitant_roll < 0.32:
		return _monster_data(str(_floor_palette(floor_i).get("inhabitant", "dungeon_rat")))
	var highest_common_index: int = mini(18, 4 + band * 2)
	if rng:
		return TRASH[rng.randi_range(0, highest_common_index)]
	return TRASH[randi_range(0, highest_common_index)]

func _spawn_civilization_content(f: int, room: Node3D) -> void:
	var content_rng := RandomNumberGenerator.new()
	content_rng.seed = int(GameManager.world_seed) + (f + 1) * 130363
	var candidates: Array[Vector2i] = []
	for cell in _maze_cells:
		if cell != MAZE_START and cell != MAZE_GOAL and cell.distance_to(MAZE_START) >= 3.0 and cell.distance_to(MAZE_GOAL) >= 2.0 and not _is_trial_forum_cell(cell):
			candidates.append(cell)
	_shuffle_cells(candidates, content_rng)
	if not candidates.is_empty():
		_add_dungeon_hazard(room, candidates[0], f)
	if (f + 1) % 10 == 0 and not has_discovery(f, "civilization") and candidates.size() > 1:
		_add_civilization_trial(room, candidates[1], f)
	# Every district contains a claimable faction heart; side branches may hold
	# prisoners, quartermasters, concealed leaders, or active border skirmishes.
	if candidates.size() > 2 and not has_discovery(f, "faction_control"):
		_add_faction_encounter(room, f, candidates.pop_back(), "control")
	if candidates.size() > 2:
		var encounter_roll: int = content_rng.randi_range(0, 99)
		var encounter_type: String = "prisoner" if encounter_roll < 30 else ("merchant" if encounter_roll < 55 else ("skirmish" if encounter_roll < 82 else "leader"))
		var discovery_key: String = "faction_" + encounter_type
		if not has_discovery(f, discovery_key):
			_add_faction_encounter(room, f, candidates.pop_back(), encounter_type)

func _add_faction_encounter(room: Node3D, floor_i: int, cell: Vector2i, encounter_type: String) -> void:
	var encounter_script: Script = load("res://entities/dungeon_faction_encounter.gd")
	if encounter_script == null:
		return
	var encounter: Area3D = Area3D.new()
	encounter.set_script(encounter_script)
	var profile: Dictionary = CIVILIZATION_COMBAT[clampi(int(floor_i / 10), 0, 9)]
	encounter.set("encounter_type", encounter_type)
	encounter.set("faction_name", str(profile.get("faction", "Forgotten Faction")))
	encounter.set("floor_number", floor_i + 1)
	encounter.set("faction_id", str(CivilizationSocieties.culture_for_floor(floor_i + 1).get("id", "labyrinth")))
	encounter.position = _maze_cell_position(cell) + Vector3(0, 0.1, 0)
	room.add_child(encounter)

func _spawn_exploration_content(f: int, room: Node3D, diff: float, rng: RandomNumberGenerator) -> void:
	# The charter plan decides where each named discovery stands, so the waypoint
	# markers, the wayfarer board and the survey map all agree with the world.
	for entry_value in get_floor_landmarks(f):
		var entry: Dictionary = entry_value
		var cell: Vector2i = entry["cell"]
		var kind := str(entry["kind"])
		var landmark_name := str(entry["name"])
		var landmark_color: Color = entry["color"]
		var tag := str(entry["tag"])
		var claimed := true
		match kind:
			"reliquary":
				claimed = has_discovery(f, "cache")
				if not claimed:
					_add_dungeon_cache(room, cell, f)
			"vault":
				claimed = has_discovery(f, "secret")
				if not claimed:
					_add_secret_puzzle(room, cell, f)
			"font":
				claimed = has_discovery(f, "shrine")
				if not claimed:
					_add_dungeon_shrine(room, cell, f)
			"vein":
				claimed = has_discovery(f, "spirit_vein")
				if not claimed:
					_add_dungeon_spirit_vein(room, cell, f)
			"stele":
				claimed = has_discovery(f, "memory")
				if not claimed:
					_add_dungeon_memory_tablet(room, cell, f)
			"archive":
				claimed = _landmark_claimed(f, "archive")
				if not claimed:
					var archive_id: String = "archive_%03d" % (f + 1)
					var found_archives: Dictionary = PlayerData.stats.get("ancient_archive_discoveries", {})
					claimed = found_archives.has(archive_id)
				if not claimed:
					_add_dungeon_library_archive(room, cell, f)
			_:
				continue
		_add_landmark_waypoint(room, cell, landmark_name, landmark_color, tag, claimed)
	# A roaming elite guards a different branch on deeper floors.
	if f >= 3 and _roll_float(rng) < 0.7:
		var elite: Dictionary = _random_floor_monster(f, rng)
		_spawn_in_room(room, f, str(elite.id), false, "Wandering Elite " + str(elite.name), float(elite.hp) * 1.65, float(elite.dmg) * 1.3, Color(1.0, 0.72, 0.25), diff * 1.15, Vector2i(-1, -1), rng)


func _add_dungeon_library_archive(room: Node3D, cell: Vector2i, floor_i: int) -> void:
	var archive_script: Script = load("res://entities/dungeon_library_archive.gd")
	if archive_script == null:
		return
	var archive := Area3D.new()
	archive.set_script(archive_script)
	var floor_number: int = floor_i + 1
	var palette: Dictionary = _floor_palette(floor_i)
	archive.name = "AncientLibraryArchive_Floor_%d" % floor_number
	archive.set("floor_number", floor_number)
	archive.set("archive_id", "archive_%03d" % floor_number)
	archive.set("civilization_name", str(palette.get("civilization", "Forgotten Civilization")))
	archive.set("fragment_lore", "The archive preserves a broken account of %s. Its records describe lost cultivation practices, territorial oaths and the downfall of this civilization." % str(palette.get("civilization", "the forgotten people")))
	archive.position = _maze_cell_position(cell) + Vector3(0.0, 0.05, 0.0)
	archive.set_meta("dungeon_floor", floor_i)
	room.add_child(archive)


func _add_dungeon_spirit_vein(room: Node3D, cell: Vector2i, floor_i: int) -> void:
	var palette: Dictionary = _floor_palette(floor_i)
	var band: int = clampi(int(floor_i / 10), 0, 9)
	var elements: Array[String] = ["fire", "water", "lightning", "earth", "ice", "wind", "fire", "water", "lightning", "earth"]
	var element: String = elements[band]
	var rare_forms: Array[String] = ["eclipse_counter", "starfall_burst", "dragon_piercer", "void_step", "eclipse_counter", "dragon_piercer", "starfall_burst", "void_step", "eclipse_counter", "starfall_burst"]
	var colors: Dictionary = {
		"fire":Color(1.0, 0.34, 0.12), "water":Color(0.18, 0.62, 1.0),
		"wind":Color(0.44, 0.92, 0.74), "earth":Color(0.72, 0.52, 0.3),
		"lightning":Color(1.0, 0.88, 0.25), "ice":Color(0.62, 0.88, 1.0)
	}
	var landmark := SpiritualLandmark.new()
	landmark.name = "DungeonSpiritVein_Floor_%d" % (floor_i + 1)
	landmark.landmark_id = "dungeon_floor_%03d_spirit_vein" % (floor_i + 1)
	landmark.landmark_name = "%s Spirit Vein" % str(palette.get("civilization", "Ancient"))
	landmark.element = element
	landmark.rare_technique = rare_forms[band]
	landmark.glow_color = colors.get(element, palette.get("glow", Color(0.65, 0.55, 1.0)))
	landmark.lore = "A vein of %s energy runs beneath the floor. Its pulse carries a fragment of %s history." % [element, str(palette.get("civilization", "the lost civilization"))]
	landmark.position = _maze_cell_position(cell) + Vector3(0.0, 0.12, 0.0)
	landmark.set_meta("dungeon_floor", floor_i)
	room.add_child(landmark)

func _persist_dungeon_discoveries() -> void:
	if not WorldDeploymentGuard.production_mode or not MMORPGNetwork.is_authority() or not CentralBackend.is_configured():
		return
	if _discovery_save_busy:
		_discovery_save_queued = true
		return
	_discovery_save_busy = true
	while true:
		_discovery_save_queued = false
		var entity_id := MMORPGNetwork._stable_world_uuid("%s:dungeon-discoveries:%d" % [MMORPGNetwork.SINGLE_WORLD_ID, GameManager.world_seed])
		var payload := {"schema_version": 1, "discovery_flags": _discovery_flags.duplicate(true)}
		var result: Dictionary = await CentralBackend.server_save_world_entity(entity_id, "dungeon_discoveries", "dungeon-progression", _discovery_backend_revision, payload)
		if bool(result.get("ok", false)):
			_discovery_backend_revision = int(result.get("body", {}).get("revision", _discovery_backend_revision))
			if MMORPGNetwork.is_online():
				rpc("receive_dungeon_discoveries", _discovery_flags.duplicate(true))
		else:
			push_warning("Dungeon discovery persistence failed; local progress remains queued for retry: %s" % str(result.get("error", result.get("status", "unknown"))))
			_discovery_save_queued = true
			_discovery_retry_timer = 10.0
			break
		if not _discovery_save_queued:
			break
	_discovery_save_busy = false

func has_discovery(floor_i: int, kind: String) -> bool:
	return bool(_discovery_flags.get("%d:%s" % [floor_i, kind], false))

func mark_discovery(floor_i: int, kind: String) -> void:
	_discovery_flags["%d:%s" % [floor_i, kind]] = true
	if is_instance_valid(ElyndorRegionLife):
		var name := "Floor %d %s" % [floor_i + 1, kind.replace("_", " ").capitalize()]
		var clue := "The archive route suggests returning to the overworld map and tracing the next marked passage."
		if floor_i == 0:
			clue = "The Hearthroot seal points toward an unopened wild passage beyond the old road."
		ElyndorRegionLife.record_discovery("dungeon_%d_%s" % [floor_i + 1, kind], name, kind, clue)
	if MMORPGNetwork.is_authority() and WorldDeploymentGuard.production_mode:
		call_deferred("_persist_dungeon_discoveries")
	var player: Node3D = GameManager.player
	if player and player.get("skills") != null:
		player.skills.train("knowledge", 0.65 if kind == "secret" else 0.28)
		player.skills.train("wisdom", 0.32 if kind == "secret" else 0.12)
		player.skills.train("observation", 0.4)
		if kind == "secret":
			player.skills.train("ancient_lore", 0.7)

func is_arcane_surge_active() -> bool:
	return inside and _active_world_event == "ARCANE_SURGE"

func _add_secret_puzzle(room: Node3D, cell: Vector2i, floor_i: int) -> void:
	var secret := Area3D.new()
	secret.name = "RunicSecretDoor_Floor_%d" % (floor_i + 1)
	secret.position = _maze_cell_position(cell) + Vector3(0, 1.1, 0)
	secret.add_to_group("interactable")
	secret.add_to_group("dungeon_discovery")
	secret.set_meta("interact_range", 3.0)
	secret.set_meta("floor", floor_i)
	secret.set_script(load("res://entities/dungeon_secret.gd"))
	var slab := MeshInstance3D.new()
	var bm := BoxMesh.new(); bm.size = Vector3(2.4, 2.2, 0.35); slab.mesh = bm
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.16, 0.13, 0.24); mat.emission_enabled = true; mat.emission = Color(0.24, 0.12, 0.5); mat.emission_energy_multiplier = 0.65
	slab.material_override = mat
	secret.add_child(slab)
	var glyph := Label3D.new(); glyph.text = "ᚱ ᚨ ᚾ"; glyph.position.y = 0.15; glyph.font_size = 42; glyph.modulate = Color(0.65, 0.45, 1.0); secret.add_child(glyph)
	# A sealed side-chamber is physically built behind the rune slab; solving the lock
	# reveals the chamber's relic plinth and a second, floor-scaled cache reward.
	var alcove := Node3D.new()
	alcove.name = "HiddenCivilizationAlcove"
	alcove.position = Vector3(0, -0.8, -5.0)
	alcove.visible = false
	secret.add_child(alcove)
	var alcove_floor := MeshInstance3D.new()
	var alcove_mesh := BoxMesh.new(); alcove_mesh.size = Vector3(5.5, 0.35, 5.0)
	alcove_floor.mesh = alcove_mesh
	var alcove_mat := StandardMaterial3D.new(); alcove_mat.albedo_color = Color(0.17, 0.16, 0.22); alcove_mat.roughness = 0.92
	alcove_floor.material_override = alcove_mat; alcove_floor.position = Vector3(0, -0.7, 0); alcove.add_child(alcove_floor)
	var relic := MeshInstance3D.new(); var relic_mesh := PrismMesh.new(); relic_mesh.size = Vector3(1.0, 1.5, 1.0); relic.mesh = relic_mesh
	var relic_mat := StandardMaterial3D.new(); relic_mat.albedo_color = Color(0.48, 0.32, 0.78); relic_mat.emission_enabled = true; relic_mat.emission = Color(0.34, 0.18, 0.8); relic_mat.emission_energy_multiplier = 1.5
	relic.material_override = relic_mat; relic.position.y = 0.45; alcove.add_child(relic)
	var relic_label := Label3D.new(); relic_label.text = "LOST RELIQUARY"; relic_label.position = Vector3(0, 1.5, 0); relic_label.font_size = 24; relic_label.modulate = Color(0.8, 0.68, 1.0); alcove.add_child(relic_label)
	secret.set_meta("hidden_alcove_node", alcove)
	room.add_child(secret)

func _add_dungeon_memory_tablet(room: Node3D, cell: Vector2i, floor_i: int) -> void:
	var tablet := Area3D.new()
	tablet.name = "CivilizationMemoryTablet_Floor_%03d" % (floor_i + 1)
	tablet.position = _maze_cell_position(cell) + Vector3(0, 0.85, 0)
	tablet.add_to_group("interactable")
	tablet.add_to_group("dungeon_discovery")
	tablet.set_meta("floor", floor_i)
	tablet.set_meta("interact_range", 3.2)
	tablet.set_script(load("res://entities/dungeon_memory_tablet.gd"))
	var palette: Dictionary = _floor_palette(floor_i)
	var stone: Color = palette.get("stone", Color(0.3, 0.3, 0.34))
	var glow: Color = palette.get("glow", Color(0.5, 0.7, 1.0))
	var pedestal := MeshInstance3D.new()
	var base_mesh := CylinderMesh.new()
	base_mesh.top_radius = 0.72
	base_mesh.bottom_radius = 0.9
	base_mesh.height = 0.72
	pedestal.mesh = base_mesh
	var base_mat := StandardMaterial3D.new()
	base_mat.albedo_color = stone.lightened(0.12)
	base_mat.roughness = 0.9
	pedestal.material_override = base_mat
	pedestal.position.y = -0.32
	tablet.add_child(pedestal)
	var slab := MeshInstance3D.new()
	var slab_mesh := BoxMesh.new()
	slab_mesh.size = Vector3(1.12, 1.42, 0.18)
	slab.mesh = slab_mesh
	var slab_mat := StandardMaterial3D.new()
	slab_mat.albedo_color = stone.darkened(0.08)
	slab_mat.roughness = 0.82
	slab.material_override = slab_mat
	slab.position = Vector3(0, 0.95, 0)
	tablet.add_child(slab)
	var glyph := MeshInstance3D.new()
	var glyph_mesh := BoxMesh.new()
	glyph_mesh.size = Vector3(0.36, 0.62, 0.06)
	glyph.mesh = glyph_mesh
	var glyph_mat := StandardMaterial3D.new()
	glyph_mat.albedo_color = glow
	glyph_mat.emission_enabled = true
	glyph_mat.emission = glow
	glyph_mat.emission_energy_multiplier = 1.35
	glyph.material_override = glyph_mat
	glyph.position = Vector3(0, 0.96, -0.13)
	tablet.add_child(glyph)
	var light := OmniLight3D.new()
	light.light_color = glow
	light.light_energy = 0.35
	light.omni_range = 3.4
	light.position = Vector3(0, 1.35, 0.1)
	tablet.add_child(light)
	room.add_child(tablet)

func _add_dungeon_cache(room: Node3D, cell: Vector2i, floor_i: int) -> void:
	var cache := Area3D.new()
	cache.name = "ForgottenCache_Floor_%d" % (floor_i + 1)
	cache.position = _maze_cell_position(cell) + Vector3(0, 0.8, 0)
	cache.add_to_group("interactable")
	cache.add_to_group("dungeon_discovery")
	cache.set_meta("dungeon_floor", floor_i)
	cache.set_meta("interact_range", 3.2)
	cache.set_script(load("res://entities/dungeon_cache.gd"))
	cache.set_meta("floor", floor_i)
	var body := StaticBody3D.new()
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new(); box.size = Vector3(1.5, 1.0, 1.0); mesh.mesh = box
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.32, 0.19, 0.08); mat.metallic = 0.55; mat.roughness = 0.45
	mesh.material_override = mat; body.add_child(mesh); cache.add_child(body)
	var lid := MeshInstance3D.new(); var lm := BoxMesh.new(); lm.size = Vector3(1.6, 0.18, 1.08); lid.mesh = lm; lid.position.y = 0.58
	var gold := StandardMaterial3D.new(); gold.albedo_color = Color(0.78, 0.53, 0.16); gold.metallic = 0.75; lid.material_override = gold; cache.add_child(lid)
	var light := OmniLight3D.new(); light.light_color = Color(1.0, 0.68, 0.24); light.light_energy = 0.7; light.omni_range = 4.5; light.position.y = 1.3; cache.add_child(light)
	room.add_child(cache)

func _add_dungeon_shrine(room: Node3D, cell: Vector2i, floor_i: int) -> void:
	var shrine := Area3D.new(); shrine.name = "AncientSkillShrine"; shrine.position = _maze_cell_position(cell) + Vector3(0, 0.4, 0)
	shrine.add_to_group("interactable"); shrine.add_to_group("dungeon_discovery"); shrine.set_meta("dungeon_floor", floor_i); shrine.set_meta("interact_range", 3.2); shrine.set_meta("floor", floor_i)
	shrine.set_script(load("res://entities/dungeon_shrine.gd"))
	var pillar := MeshInstance3D.new(); var pm := CylinderMesh.new(); pm.top_radius = 0.45; pm.bottom_radius = 0.7; pm.height = 1.5; pillar.mesh = pm
	var mat := StandardMaterial3D.new(); mat.albedo_color = Color(0.25, 0.34, 0.48); mat.emission_enabled = true; mat.emission = Color(0.16, 0.42, 0.9); mat.emission_energy_multiplier = 0.8; pillar.material_override = mat; shrine.add_child(pillar)
	var light := OmniLight3D.new(); light.light_color = Color(0.2, 0.55, 1.0); light.light_energy = 1.0; light.omni_range = 6.0; light.position.y = 1.4; shrine.add_child(light)
	room.add_child(shrine)

func _add_dungeon_hazard(room: Node3D, cell: Vector2i, floor_i: int) -> void:
	var palette: Dictionary = _floor_palette(floor_i)
	var hazard := Area3D.new()
	hazard.name = "FloorHazard_%d" % (floor_i + 1)
	hazard.position = _maze_cell_position(cell) + Vector3(0, 0.18, 0)
	hazard.add_to_group("dungeon_discovery")
	hazard.set_script(load("res://entities/dungeon_hazard.gd"))
	hazard.set("hazard_name", str(palette.get("hazard", "Unstable floor")))
	hazard.set("warning_text", str(palette.get("hazard_text", "An ancient danger flares.")))
	hazard.set("hazard_color", palette["glow"])
	hazard.set("damage", 5.5 + float(floor_i) * 0.24)
	hazard.set("cooldown", 4.5)
	var plate := MeshInstance3D.new(); plate.name = "HazardPlate"
	var disc := CylinderMesh.new(); disc.top_radius = 1.25; disc.bottom_radius = 1.45; disc.height = 0.12; disc.radial_segments = 12; plate.mesh = disc
	var mat := StandardMaterial3D.new(); mat.albedo_color = palette["glow"].darkened(0.25); mat.emission_enabled = true; mat.emission = palette["glow"]; mat.emission_energy_multiplier = 0.55; mat.roughness = 0.4
	plate.material_override = mat; hazard.add_child(plate)
	var ring := MeshInstance3D.new(); ring.name = "WarningRing"; var torus := TorusMesh.new(); torus.inner_radius = 1.05; torus.outer_radius = 1.15; ring.mesh = torus; ring.material_override = mat; ring.position.y = 0.22; ring.rotation.x = PI * 0.5; hazard.add_child(ring)
	var lamp := OmniLight3D.new(); lamp.name = "WarningLight"; lamp.light_color = palette["glow"]; lamp.light_energy = 0.55; lamp.omni_range = 3.5; lamp.position.y = 0.4; hazard.add_child(lamp)
	var collision := CollisionShape3D.new(); var shape := CylinderShape3D.new(); shape.radius = 1.55; shape.height = 1.1; collision.shape = shape; collision.position.y = 0.42; hazard.add_child(collision)
	room.add_child(hazard)

func _add_civilization_trial(room: Node3D, cell: Vector2i, floor_i: int) -> void:
	var palette: Dictionary = _floor_palette(floor_i)
	var trial := Area3D.new(); trial.name = "CivilizationMemory_%s" % str(palette["civilization"]).replace(" ", "")
	trial.position = _maze_cell_position(cell) + Vector3(0, 0.2, 0)
	trial.set_script(load("res://entities/dungeon_civilization_trial.gd"))
	trial.set("civilization_name", str(palette["civilization"])); trial.set("history", str(palette["history"])); trial.set("puzzle_hint", str(palette["puzzle_hint"])); trial.set("relic_id", str(palette["relic"])); trial.set("floor_index", floor_i); trial.set("glow_color", palette["glow"])
	var plinth := MeshInstance3D.new(); var plinth_mesh := BoxMesh.new(); plinth_mesh.size = Vector3(2.4, 0.8, 1.5); plinth.mesh = plinth_mesh; plinth.position.y = 0.42
	var stone_mat := StandardMaterial3D.new(); stone_mat.albedo_color = palette["stone"].lightened(0.12); stone_mat.roughness = 0.82; plinth.material_override = stone_mat; trial.add_child(plinth)
	var tablet := MeshInstance3D.new(); var tablet_mesh := BoxMesh.new(); tablet_mesh.size = Vector3(1.55, 1.75, 0.22); tablet.mesh = tablet_mesh; tablet.position = Vector3(0, 1.55, -0.45)
	var tablet_mat := StandardMaterial3D.new(); tablet_mat.albedo_color = palette["trim"]; tablet_mat.metallic = 0.3; tablet_mat.roughness = 0.55; tablet.material_override = tablet_mat; trial.add_child(tablet)
	var inscription := Label3D.new(); inscription.text = str(palette["civilization"]).to_upper() + "\nMEMORY SEAL"; inscription.font_size = 20; inscription.position = Vector3(0, 1.55, -0.59); inscription.modulate = palette["glow"]; inscription.outline_size = 4; trial.add_child(inscription)
	for rune_i in range(4):
		var rune := MeshInstance3D.new(); rune.name = "MemoryRune_%d" % (rune_i + 1); var rune_mesh := SphereMesh.new(); rune_mesh.radius = 0.13; rune_mesh.height = 0.26; rune.mesh = rune_mesh
		var rune_mat := StandardMaterial3D.new(); rune_mat.albedo_color = palette["glow"]; rune_mat.emission_enabled = true; rune_mat.emission = palette["glow"]; rune_mat.emission_energy_multiplier = 1.2; rune.material_override = rune_mat; rune.position = Vector3(-0.52 + float(rune_i) * 0.35, 1.2, -0.6); trial.add_child(rune)
	var light := OmniLight3D.new(); light.light_color = palette["glow"]; light.light_energy = 0.8; light.omni_range = 5.0; light.position.y = 1.9; trial.add_child(light)
	room.add_child(trial)

func _spawn_in_room(room: Node3D, f: int, id: String, boss: bool, display: String, base_hp: float, base_dmg: float, color: Color, diff: float, forced_cell: Vector2i = Vector2i(-1, -1), rng: RandomNumberGenerator = null) -> Node:
	var m: Monster = MONSTER_SCENE.instantiate()
	m.monster_id = id
	m.is_boss = boss
	m.display_name = ("Floor %d: %s" % [f + 1, display]) if boss else display
	var raid_hp_scale: float = 2.6 + float(f) * 0.032 if boss else 1.0
	var raid_damage_scale: float = 1.12 + float(f) * 0.004 if boss else 1.0
	m.max_hp = base_hp * diff * raid_hp_scale
	m.damage = base_dmg * (0.85 + diff * 0.15) * raid_damage_scale
	m.body_color = color
	m.move_speed = (3.4 + mini(float(f) * 0.018, 1.0)) if boss else (3.2 + mini(float(f) * 0.02, 1.2))
	m.xp_train = 0.65 + float(f) * 0.035
	m.gold_min = int(12 + f * 1.1) if boss else int(3 + f * 0.8)
	m.gold_max = int(35 + f * 2.2) if boss else int(10 + f * 1.5)
	m.aggro_range = 22.0 if boss else 14.0
	m.attack_range = 3.5 if boss else 2.2
	m.leash_range = 22.0 if boss else 28.0
	# Local position inside room. Raid guardians occupy the centre of the wide sanctum.
	if boss:
		m.position = _boss_arena_center() + Vector3(0, 0.36, 0)
		m.scale = Vector3.ONE * (1.55 + minf(float(f) * 0.006, 0.55))
		m.set_meta("raid_boss", true)
		m.set_meta("raid_floor", f + 1)
		m.set_meta("raid_pattern_index", f % 4)
		m.set_meta("raid_civilization", str(_floor_palette(f).get("civilization", "Unknown")))
	else:
		var spawn_cell: Vector2i = forced_cell
		if spawn_cell.x < 0:
			var spawn_candidates: Array[Vector2i] = []
			for candidate in _maze_cells:
				if candidate == MAZE_START or candidate == MAZE_GOAL:
					continue
				if candidate.distance_to(MAZE_GOAL) < 3.5 or candidate.distance_to(MAZE_START) < 1.4:
					continue
				spawn_candidates.append(candidate)
			if spawn_candidates.is_empty():
				spawn_cell = MAZE_START
			else:
				var spawn_pick: int = rng.randi_range(0, spawn_candidates.size() - 1) if rng else randi_range(0, spawn_candidates.size() - 1)
				spawn_cell = spawn_candidates[spawn_pick]
		var jitter_x: float = rng.randf_range(-3.0, 3.0) if rng else randf_range(-3.0, 3.0)
		var jitter_z: float = rng.randf_range(-3.0, 3.0) if rng else randf_range(-3.0, 3.0)
		m.position = _maze_cell_position(spawn_cell) + Vector3(jitter_x, 0.36, jitter_z)
		# The arrival sanctuary is a protected pocket: dungeon events pick cells
		# without a distance guard, so every spawn is pushed clear of the ward.
		var ward_center: Vector3 = _maze_cell_position(MAZE_START)
		var from_ward: Vector3 = Vector3(m.position.x - ward_center.x, 0.0, m.position.z - ward_center.z)
		var spawn_clear_radius: float = _spawn_clear_radius(f)
		if from_ward.length() < spawn_clear_radius:
			var push_dir: Vector3 = from_ward.normalized() if from_ward.length() > 0.05 else Vector3(0, 0, 1)
			m.position = ward_center + push_dir * spawn_clear_radius + Vector3(0, 0.36, 0)
	m.set_meta("dungeon_floor", f)
	var spawn_serial: int = int(_spawn_serials.get(f, 0)) + 1
	_spawn_serials[f] = spawn_serial
	m.set_meta("dungeon_spawn_serial", spawn_serial)
	m.set_meta("floor_boss", boss)
	var combat_profile: Dictionary = CIVILIZATION_COMBAT[clampi(int(f / 10), 0, 9)]
	m.set_meta("dungeon_faction", str(combat_profile.get("faction", "Depthless")))
	m.set_meta("dungeon_faction_id", str(CivilizationSocieties.culture_for_floor(f + 1).get("id", "labyrinth")))
	m.set_meta("dungeon_tactic", str(combat_profile.get("tactic", "hunt")))
	m.set_meta("dungeon_resistances", combat_profile.get("resist", {}))
	if boss:
		if f == 0:
			m.set_meta("boss_identity", "Hearthroot Warden")
			m.set_meta("boss_reward", "Hearthroot Survey Seal")
			m.set_meta("boss_hidden_route", true)
		m.set_meta("dungeon_signature_pattern", str(combat_profile.get("pattern", "ring_slam")))
	else:
		var pack_number: int = int((m.position.x + MAZE_HALF) / 36.0) + int((m.position.z + MAZE_HALF) / 36.0) * 4
		m.set_meta("pack_id", "floor_%d_faction_%d" % [f, pack_number])
		m.set_meta("pack_role", "captain" if display.begins_with("Elite") or display.begins_with("Patrol") else ("flanker" if id in ["grey_wolf", "grave_hound", "frost_lynx", "fungal_stalker", "prism_stalker"] else "guard"))
	room.add_child(m)
	# After _ready, lock home to dungeon position so raid guardians cannot be dragged out of their sanctum.
	m.home = m.global_position
	MMORPGNetwork.broadcast_world_monster_spawn(m)
	if boss:
		_floor_boss = m
		_boss_alive = true
		if m.health:
			m.health.died.connect(_on_floor_boss_died.bind(f), CONNECT_ONE_SHOT)
	return m

func _spawn_floor_boss(f: int, room: Node3D, diff: float) -> void:
	var band: int = clampi(int(f / 10), 0, 9)
	var title: String = str(RAID_BOSS_TITLES[band][f % 10])
	if f == 0:
		title = "Hearthroot Warden — Keeper of the Broken Gate"
	var archetype_index: int = (f * 7 + band * 3) % (BOSSES.size() - 1)
	var b: Dictionary = BOSSES[archetype_index]
	# The tenth floor of every civilization is its greater raid guardian.
	if (f + 1) % 10 == 0:
		b = BOSSES[9 + (band % 3)]
	if f >= FLOORS - 1:
		b = BOSSES[BOSSES.size() - 1]
		title = "The Eternal Archive's Final Sovereign"
	if _cleared_floors.has(str(f)):
		return
	var milestone_scale: float = 1.22 if (f + 1) % 10 == 0 else 1.0
	if f >= FLOORS - 1:
		milestone_scale = 1.45
	var palette: Dictionary = _floor_palette(f)
	var base_boss_color: Color = b["color"]
	var culture_glow: Color = palette["glow"]
	var themed_boss_color: Color = base_boss_color.lerp(culture_glow, 0.28)
	_spawn_in_room(room, f, str(b["id"]), true, title, float(b["hp"]), float(b["dmg"]), themed_boss_color, diff * milestone_scale)

func _on_floor_boss_died(_source: Node, f: int) -> void:
	if not MMORPGNetwork.is_authority() or _cleared_floors.has(str(f)):
		return
	var record := {"floor": f, "cleared_at": Time.get_unix_time_from_system()}
	var committed := false
	if WorldDeploymentGuard.production_mode:
		var boss_id := "labyrinth_floor_%d" % f
		var stable_id := MMORPGNetwork._stable_world_uuid("%s:boss:%s" % [MMORPGNetwork.SINGLE_WORLD_ID, boss_id])
		var current_revision := int(_floor_clear_revisions.get(str(f), 0))
		var result: Dictionary = await CentralBackend.server_save_boss_encounter(stable_id, "elyndor", boss_id, current_revision, record)
		committed = bool(result.get("ok", false))
		if committed:
			_floor_clear_revisions[str(f)] = int(result.get("body", {}).get("revision", current_revision))
	else:
		committed = MMORPGWorldState.set_world_value("dungeon_clears", str(f), record)
	if not committed:
		EventBus.toast.emit("Floor victory could not be saved. The gate remains sealed; the guardian will return.", "warning")
		if _rooms.has(f):
			_spawn_floor_boss(f, _rooms[f], _difficulty(f))
		return
	_cleared_floors[str(f)] = record
	deepest_cleared = maxi(deepest_cleared, f + 1)
	if MMORPGNetwork.is_online():
		rpc("receive_floor_clears", _cleared_floors)
		MMORPGNetwork._broadcast_network_notice("Floor %d conquered! Floor %d is now open to the server." % [f + 1, mini(f + 2, FLOORS)], "levelup")
	if not inside or f != current_floor:
		return
	AncientInheritanceSystem.record_floor_boss_defeated(f + 1)
	_boss_alive = false
	_floor_boss = null
	if f == 0:
		PlayerData.notify("dungeon", "elyndor_floor_1")
		MMORPGNetwork.server_record_quest_event_for_active_peer("dungeon", "elyndor_floor_1")
		PlayerData.stats["hearthroot_survey_seal"] = true
		PlayerData.add_item("hearthroot_survey_seal", 1)
		PlayerData.stats["unlocked_hidden_route"] = "Hearthroot old road"
		WorldLifeSimulation.apply_commission_consequence("elyndor", {"source_signal":"event", "title":"Hearthroot Warden defeated", "commodity":"food"})
		if is_instance_valid(ElyndorRegionLife):
			ElyndorRegionLife.record_discovery("hearthroot_survey_seal", "Hearthroot Survey Seal", "boss_reward", "The seal opens the hidden old-road route; follow the eastern caravan trail for a useful find.")
		EventBus.toast.emit("New capability: Hearthroot Survey Seal — opens the hidden old-road route", "levelup")
	if f == FLOORS - 1:
		# The hundredth floor is the campaign's optional deep landmark. The
		# story's Margin confrontation is reachable through the Chronicle, so
		# clearing this floor is a triumph rather than a gate.
		PlayerData.notify("dungeon", "elyndor_floor_100")
		MMORPGNetwork.server_record_quest_event_for_active_peer("dungeon", "elyndor_floor_100")
		ChronicleSystem.record_archive_descent()
		EventBus.toast.emit("The hundredth floor is clear. Somewhere below, the Archive notices you.", "story")
	var expedition: Node = get_node_or_null("/root/DungeonExpedition")
	if expedition:
		expedition.floors_cleared = maxi(expedition.floors_cleared, f + 1)
		expedition.deepest_floor = maxi(expedition.deepest_floor, f + 1)
		expedition._emit_changed()
	if f + 1 > deepest_cleared:
		deepest_cleared = f + 1
	EventBus.toast.emit("Floor %d guardian defeated — teleport gate open. Descend or return to Elyndor." % (f + 1), "levelup")
	PlayerData.add_gold(15 + f * 4)
	var boss_materials: Array = [
		["slime_core", "chitin", "ectoplasm"],
		["spore_sac", "moonpetal", "mana_crystal"],
		["prism_shard", "moonstone_ore", "rune_fragment"],
		["rune_fragment", "forgotten_essence", "runebound_core"],
		["cinder_core", "dragonbone", "forgotten_essence"],
		["moonstone_ore", "ancient_scale", "runebound_core"],
		["drowned_sigil", "serpent_scale", "pearl"],
		["voidsilk", "abyssal_chitin", "heart_of_depths"],
		["abyssal_relic", "runebound_core", "heart_of_depths"],
		["heart_of_depths", "ancient_scale", "abyssal_relic"]
	]
	var boss_band: int = mini(int(f / 10), boss_materials.size() - 1)
	var boss_drop: Array = boss_materials[boss_band]
	PlayerData.add_item(str(boss_drop[randi_range(0, boss_drop.size() - 1)]), 1)
	var boss_player: Node3D = GameManager.player
	if boss_player and boss_player.get("skills") != null:
		boss_player.skills.train("knowledge", 0.55)
		boss_player.skills.train("wisdom", 0.35)
		boss_player.skills.train("monster_lore", 0.8)
	var sg = get_tree().get_first_node_in_group("settlement_growth")
	if sg:
		sg.add_progress("elyndor", 3.0 + float(f) * 0.35, "floor boss")
	if (f + 1) % 10 == 0:
		PlayerData.add_item("mana_crystal", 1 + int((f + 1) / 20))
		EventBus.toast.emit("Milestone reward: mana crystal!", "levelup")

func is_boss_defeated() -> bool:
	return _cleared_floors.has(str(current_floor))

func is_in_safe_zone(pos: Vector3) -> bool:
	if not inside:
		return false
	var room: Node3D = _rooms.get(current_floor)
	if room == null or not is_instance_valid(room):
		return false
	var center: Vector3 = room.global_position + _maze_cell_position(MAZE_START)
	if absf(pos.y - center.y) > 8.0:
		return false
	return Vector2(pos.x - center.x, pos.z - center.z).length() <= SAFE_ZONE_RADIUS

func _tick_safe_zone(delta: float) -> void:
	var player = GameManager.player
	if player == null or not is_instance_valid(player):
		return
	if not is_in_safe_zone(player.global_position):
		return
	if not _sanctuary_noticed.has(current_floor):
		_sanctuary_noticed[current_floor] = true
		var sanctuary_message: String = "Wayfarers' Rest — the market ward holds. Nothing hunts this plaza, and resting mends wounds and guard." if current_floor == SUNKEN_VESTIBULE_FLOORS - 1 else "Sanctuary — the ward holds. Nothing can wound you here, and resting mends wounds and guard."
		EventBus.toast.emit(sanctuary_message, "info")
	var health = player.get("health")
	if health != null and not health.is_dead and health.current_health < health.max_health:
		health.heal(health.max_health * 0.012 * delta)
	if player.get("guard_stamina") != null and player.has_method("guard_stamina_max"):
		player.set("guard_stamina", minf(player.guard_stamina_max(), float(player.get("guard_stamina")) + 6.0 * delta))

func open_teleport_panel() -> void:
	if not inside:
		return
	if not is_boss_defeated():
		EventBus.toast.emit("The floor guardian still anchors the gate. Defeat it to travel.", "warning")
		return
	if is_instance_valid(_teleport_panel):
		return
	_teleport_panel = load("res://ui/dungeon_teleport_panel.gd").new()
	_teleport_panel.dungeon = self
	_teleport_panel.tree_exiting.connect(func() -> void: _teleport_panel = null)
	add_child(_teleport_panel)

func _close_teleport_panel() -> void:
	if is_instance_valid(_teleport_panel) and _teleport_panel.has_method("_close"):
		_teleport_panel._close()

func try_advance_or_exit() -> void:
	if MMORPGNetwork.is_online():
		_request_travel("advance")
		return
	if not inside:
		return
	if not is_boss_defeated():
		EventBus.toast.emit("Defeat this floor's boss to open the gate!", "warning")
		return
	if current_floor >= FLOORS - 1:
		exit_dungeon(true)
		return
	var next_f: int = current_floor + 1
	await _show_loading_screen("DESCENDING TO FLOOR %d" % (next_f + 1), str(_floor_palette(next_f).name) + " • " + str(_floor_weather))
	# Create the room before switching visibility. A newly created room starts
	# hidden, so the old order made every first visit to a floor look empty.
	var room: Node3D = _ensure_room(next_f)
	_apply_dungeon_environment(next_f)
	_show_floor(next_f)
	var expedition: Node = get_node_or_null("/root/DungeonExpedition")
	if expedition:
		expedition.on_floor_entered(next_f + 1)
		if ElyndorRegionLife and ElyndorRegionLife.has_method("record_dungeon_floor"):
			ElyndorRegionLife.record_dungeon_floor(next_f + 1)
	var player = GameManager.player
	if player:
		player.global_position = room.global_position + _maze_cell_position(MAZE_START) + Vector3(0, 0.34, 0)
		player.velocity = Vector3.ZERO
	EventBus.toast.emit("Floor %d / %d — %s" % [next_f + 1, FLOORS, _floor_palette(next_f)["name"]], "scene")
	EventBus.toast.emit("Floor conditions: %s" % _floor_weather.capitalize(), "info")
	_spawn_floor_content(next_f)
	if player and player.get("skills") != null:
		player.skills.train("dungeon_delving", 0.7 + float(next_f) * 0.015)
		player.skills.train("exploration", 0.3)
		player.skills.train("observation", 0.18)
		player.skills.train("knowledge", 0.08)

func get_save_state() -> Dictionary:
	return {
		"inside": inside,
		"current_floor": current_floor,
		"deepest_cleared": deepest_cleared,
		"discovered_floors": _discovered_floors.duplicate(),
		"discovery_flags": _discovery_flags.duplicate(true),
		"explored_cells": _explored_cells.duplicate(true),
		"expedition": get_node_or_null("/root/DungeonExpedition").get_snapshot() if get_node_or_null("/root/DungeonExpedition") else {},
		"checkpoint_floor": _checkpoint_floor,
		"checkpoint_position": {"x": _checkpoint_position.x, "y": _checkpoint_position.y, "z": _checkpoint_position.z},
		"return_position": {"x": _return_pos.x, "y": _return_pos.y, "z": _return_pos.z}
	}

func restore_from_save(state: Dictionary) -> void:
	_explored_cells = state.get("explored_cells", {}).duplicate(true)
	_discovery_flags = state.get("discovery_flags", {}).duplicate(true)
	deepest_cleared = clampi(int(state.get("deepest_cleared", 0)), 0, FLOORS)
	if MMORPGNetwork.is_online():
		_request_travel("resume")
		return
	var player = GameManager.player
	if not bool(state.get("inside", false)):
		inside = false
		remove_from_group("dungeon_active")
		for key in _rooms.keys():
			_set_room_active(_rooms[key], false)
		return
	current_floor = clampi(int(state.get("current_floor", 0)), 0, FLOORS - 1)
	PlayerData.stats["deepest_dungeon_floor"] = maxi(int(PlayerData.stats.get("deepest_dungeon_floor", 0)), current_floor + 1)
	deepest_cleared = clampi(int(state.get("deepest_cleared", 0)), 0, FLOORS)
	_discovered_floors.clear()
	_discovery_flags = state.get("discovery_flags", {}).duplicate(true)
	var expedition: Node = get_node_or_null("/root/DungeonExpedition")
	if expedition and state.get("expedition", {}) is Dictionary:
		expedition.restore_snapshot(state.get("expedition", {}))
	for discovered in state.get("discovered_floors", []):
		_discovered_floors.append(int(discovered))
	var rp: Dictionary = state.get("return_position", {})
	_return_pos = Vector3(float(rp.get("x", 0.0)), float(rp.get("y", 0.0)), float(rp.get("z", 0.0)))
	_checkpoint_floor = clampi(int(state.get("checkpoint_floor", 1)), 1, FLOORS)
	var cp: Dictionary = state.get("checkpoint_position", {})
	_checkpoint_position = Vector3(float(cp.get("x", 0.0)), float(cp.get("y", 0.0)), float(cp.get("z", 0.0)))
	inside = true
	if not is_in_group("dungeon_active"):
		add_to_group("dungeon_active")
	var room: Node3D = _ensure_room(current_floor)
	_apply_dungeon_environment(current_floor)
	_show_floor(current_floor)
	_spawn_floor_content(current_floor)
	if player:
		if _checkpoint_position != Vector3.ZERO and _checkpoint_floor == current_floor + 1:
			player.global_position = _checkpoint_position
		else:
			player.global_position = room.global_position + _maze_cell_position(MAZE_START) + Vector3(0, 0.34, 0)
		player.velocity = Vector3.ZERO

func exit_dungeon(cleared: bool = false) -> void:
	if MMORPGNetwork.is_online():
		_request_travel("leave")
		return
	_close_teleport_panel()
	await _show_loading_screen("RETURNING TO ELYNDOR", "Leaving the Depths of Elyndor")
	inside = false
	if _dungeon_map_layer and is_instance_valid(_dungeon_map_layer):
		_dungeon_map_layer.queue_free()
		_dungeon_map_layer = null
		GameManager.pop_ui_lock()
	_restore_overworld_environment()
	var expedition: Node = get_node_or_null("/root/DungeonExpedition")
	if expedition and expedition.active:
		expedition.finish_expedition(cleared)
	remove_from_group("dungeon_active")
	for k in _rooms.keys():
		_set_room_active(_rooms[k], false)
	var player = GameManager.player
	if player:
		if _entrance:
			player.global_position = _entrance.global_position + Vector3(0, 0.4, 3)
		elif _return_pos != Vector3.ZERO:
			player.global_position = _return_pos
		player.velocity = Vector3.ZERO
	if cleared:
		EventBus.toast.emit("You conquered all %d floors! Elyndor celebrates." % FLOORS, "levelup")
		PlayerData.grant_title("Unyielding")
		PlayerData.add_gold(200)
		PlayerData.add_item("mana_crystal", 5)
		var sg = get_tree().get_first_node_in_group("settlement_growth")
		if sg:
			sg.add_progress("elyndor", 40.0, "full clear")
	else:
		EventBus.toast.emit("Left the Depths (cleared up to floor %d)." % deepest_cleared, "info")
