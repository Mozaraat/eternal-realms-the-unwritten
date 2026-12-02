# Shared noise + biome logic used by all chunks, vegetation and settlements.
# Real Coder: Single source of truth for terrain data - everything that needs the
# ground height (chunks, NPC placement, buildings, enemy spawns) asks this class.
class_name TerrainNoise
extends RefCounted

# --- Authored places -------------------------------------------------------
# The terrain is gently flattened under each settlement so buildings always sit
# on solid ground instead of floating or sinking (a flat plateau, then a smooth blend).
const START_CENTER: Vector2 = WorldGeography.START_CENTER

const VILLAGE_CENTER: Vector2 = Vector2(-25.0, -30.0)
const SPIRE_CENTER: Vector2 = Vector2(-250.0, -200.0)
# Aurelian Reach is the great city of the far Goldvale Downs: an expedition
# of roughly three thousand metres from Elyndor, on the far side of the wilds.
const CITY_CENTER: Vector2 = Vector2(-2750.0, 1300.0)
# Highvale is the Grand School's own smaller city, raised on the Goldvale
# Downs a short expedition north of the Aurelian road.
const HIGHVALE_CENTER: Vector2 = Vector2(-2230.0, 1240.0)
const VILLAGE_HEIGHT: float = 3.4
const SPIRE_HEIGHT: float = 26.0
const CITY_HEIGHT: float = 24.5
const HIGHVALE_HEIGHT: float = 22.0
const HUNTING_CAMP_CENTER: Vector2 = Vector2(-88.0, 24.0)

const SETTLEMENTS: Array = [
	# [center, height, flat radius, blend radius]
	[Vector2(-25.0, -30.0), 3.4, 27.0, 56.0],
	[Vector2(-250.0, -200.0), 26.0, 21.0, 48.0],
	[Vector2(-2750.0, 1300.0), 24.5, 100.0, 184.0],
	[Vector2(-2230.0, 1240.0), 22.0, 68.0, 140.0],
]

# Level pads for authored buildings that stand outside a settlement's flat core.
# The village inn is 31 m from the plaza, beyond the 27 m flat radius, so the
# residual slope there ran 0.5 m uphill through its interior floor. The pad is
# centred on the building and shares the settlement height so the two blend.
const BUILDING_PADS: Array = [
	# [center, height, flat radius, blend radius]
	[Vector2(-1.0, -50.0), 3.4, 8.5, 20.0],
]

# Painted dirt / cobble paths: [from, to, half width]. A degenerate segment is a disc.
const PATHS: Array = [
	[Vector2(-25.0, -30.0), Vector2(-25.0, -30.0), 7.6],     # village plaza
	[Vector2(-25.0, -30.0), Vector2(-25.0, -6.0), 2.2],       # south entrance
	[Vector2(-25.0, -30.0), Vector2(-39.0, -39.0), 1.7],      # to house A
	[Vector2(-25.0, -30.0), Vector2(-13.0, -40.0), 1.7],      # to house B
	[Vector2(-25.0, -30.0), Vector2(-38.0, -20.0), 1.7],      # to house C
	[Vector2(-25.0, -30.0), Vector2(-12.0, -21.0), 1.7],      # to house D
	[Vector2(-25.0, -30.0), Vector2(-25.0, -50.0), 1.8],      # to the farm
	[Vector2(-25.0, -30.0), Vector2(-112.0, -82.0), 2.0],    # old road to the Frostveil crossing
	[Vector2(-112.0, -82.0), Vector2(-178.0, -130.0), 1.8], # winding mountain approach
	[Vector2(-178.0, -130.0), Vector2(-250.0, -200.0), 1.8], # causeway to the remote Spire
	[Vector2(-250.0, -200.0), Vector2(-250.0, -200.0), 15.6], # remote spire courtyard
	[Vector2(-250.0, -200.0), Vector2(-302.0, -235.0), 1.8], # Frostveil ridge trail
	[Vector2(300.0, -190.0), Vector2(356.0, -232.0), 2.0],   # ridge watch trail into the relocated range
	[Vector2(-25.0, -30.0), Vector2(-92.0, 42.0), 2.3],      # western woodland road
	[Vector2(-92.0, 42.0), Vector2(-156.0, 86.0), 2.0],     # marsh causeway
	# The Goldvale expedition road: a long, graded highway from the last
	# heartland crossing to the gates of Aurelian Reach.
	[Vector2(-156.0, 86.0), Vector2(-320.0, 160.0), 2.6],
	[Vector2(-320.0, 160.0), Vector2(-520.0, 255.0), 2.6],
	[Vector2(-520.0, 255.0), Vector2(-760.0, 380.0), 2.6],
	[Vector2(-760.0, 380.0), Vector2(-1030.0, 520.0), 2.6],
	[Vector2(-1030.0, 520.0), Vector2(-1320.0, 675.0), 2.6],
	[Vector2(-1320.0, 675.0), Vector2(-1620.0, 840.0), 2.6],
	[Vector2(-1620.0, 840.0), Vector2(-1930.0, 1000.0), 2.6],
	[Vector2(-1930.0, 1000.0), Vector2(-2230.0, 1135.0), 2.6],
	[Vector2(-2230.0, 1135.0), Vector2(-2480.0, 1235.0), 2.8],
	[Vector2(-2480.0, 1235.0), Vector2(-2678.1, 1264.9), 3.0], # city gate
	[Vector2(-2678.1, 1264.9), Vector2(-2750.0, 1300.0), 4.0], # gate boulevard to the plaza
	[Vector2(-2750.0, 1300.0), Vector2(-2750.0, 1300.0), 22.0], # Aurelian plaza
	# The Highvale spur leaves the highway at the last waystation and climbs
	# north to the Grand School's gate.
	[Vector2(-2230.0, 1135.0), Vector2(-2230.0, 1180.0), 2.4],
	[Vector2(-2230.0, 1180.0), Vector2(-2230.0, 1240.0), 3.2],
	[Vector2(-2230.0, 1240.0), Vector2(-2230.0, 1240.0), 17.0], # Highvale plaza (matches its paving disc)
	[Vector2(-25.0, -30.0), Vector2(72.0, 112.0), 2.1],     # eastern trade road
	[Vector2(72.0, 112.0), Vector2(188.0, 144.0), 2.0],     # Cinderwake land bridge
]

# Regional landform profiles replace the old "everything becomes a mountain"
# heightfield. Only Ironback and Frostveil are true alpine ranges; every other
# territory gets its own gently rolling base altitude and relief, blended with
# the same smooth radial weights used by the biome classifier.
const LANDFORM_PROFILES: Array = [
	{"name": "Greenveil Rainforest", "base": 2.6, "relief": 2.2, "freq": 0.70, "phase": 13.0},
	{"name": "Thornwild Jungle", "base": 3.0, "relief": 2.3, "freq": 0.70, "phase": 47.0},
	{"name": "Dreadwood", "base": 6.8, "relief": 3.0, "freq": 0.85, "phase": 59.0},
	{"name": "Elyndor Heartlands", "base": 4.0, "relief": 2.4, "freq": 0.80, "phase": 71.0},
	{"name": "Whispering Woods", "base": 6.5, "relief": 4.5, "freq": 0.85, "phase": 113.0},
	{"name": "Amberleaf Glade", "base": 5.0, "relief": 3.0, "freq": 0.90, "phase": 157.0},
	{"name": "Mirrorwater Basin", "base": 3.4, "relief": 1.6, "freq": 0.75, "phase": 199.0},
	{"name": "Mirefen Wetlands", "base": 2.4, "relief": 1.0, "freq": 0.60, "phase": 241.0},
	{"name": "Sunscorch Expanse", "base": 5.5, "relief": 3.0, "freq": 1.10, "phase": 283.0},
	{"name": "Emberfall Reach", "base": 8.0, "relief": 7.0, "freq": 1.00, "phase": 331.0},
	# Far-country landforms. These regions name biomes the climate model only
	# produced in fragments: upland downs, a warm dry coast, a boreal pine belt
	# and a high glacial basin.
	{"name": "Goldvale Downs", "base": 20.0, "relief": 10.0, "freq": 0.55, "phase": 401.0},
	{"name": "Saltwind Coast", "base": 4.0, "relief": 4.5, "freq": 0.80, "phase": 443.0},
	{"name": "Hoarfrost Pines", "base": 8.5, "relief": 4.0, "freq": 0.60, "phase": 487.0},
	{"name": "Whitecrown Glacier", "base": 16.0, "relief": 6.0, "freq": 0.45, "phase": 521.0},
]

# Mountain ranges are authored as linear spines, the way real orogens run: a
# chain of summits along one belt with foothills falling away on both sides.
# Flanks are deliberately broad (hundreds of metres per hundred of rise) so the
# land climbs in long gradients instead of a wall of noise.
const MOUNTAIN_RANGES: Array = [
	{
		# The belt stays entirely inside its own territory, north-east of the
		# Heartlands. Its western foothills fade out before the village basin, so
		# the starting meadow has no mountain horizon in it.
		"name": "Ironback Range",
		"spine": [Vector2(272.0, -200.0), Vector2(300.0, -218.0), Vector2(328.0, -236.0), Vector2(356.0, -254.0), Vector2(384.0, -272.0), Vector2(410.0, -288.0)],
		"core": 40.0,
		"shoulder": 150.0,
		"height": 58.0,
		"pass_center": Vector2(340.0, -240.0),
		"pass_radius": 55.0,
		"pass_depth": 0.42,
	},
	{
		"name": "Frostveil Range",
		"spine": [Vector2(-288.0, -232.0), Vector2(-258.0, -208.0), Vector2(-226.0, -184.0)],
		"core": 40.0,
		"shoulder": 168.0,
		"height": 68.0,
		"pass_center": Vector2(-250.0, -200.0),
		"pass_radius": 46.0,
		"pass_depth": 0.5,
	},
	# Distant belts give the expanded continent real geography to travel toward.
	# They are the same authored spine-plus-foothills form, just at expedition scale.
	{
		"name": "Sentinel Range",
		"spine": [Vector2(-4700.0, -2050.0), Vector2(-3300.0, -2500.0), Vector2(-1900.0, -2700.0), Vector2(-500.0, -2550.0), Vector2(900.0, -2750.0), Vector2(2300.0, -2600.0), Vector2(3700.0, -2400.0), Vector2(5000.0, -2100.0)],
		"core": 95.0,
		"shoulder": 540.0,
		"height": 74.0,
		"pass_center": Vector2(-500.0, -2550.0),
		"pass_radius": 300.0,
		"pass_depth": 0.56,
	},
	{
		"name": "Duskwall Range",
		"spine": [Vector2(-3700.0, 1200.0), Vector2(-3900.0, 300.0), Vector2(-3600.0, -600.0), Vector2(-3800.0, -1400.0)],
		"core": 80.0,
		"shoulder": 460.0,
		"height": 58.0,
		"pass_center": Vector2(-3700.0, 300.0),
		"pass_radius": 240.0,
		"pass_depth": 0.54,
	},
	{
		"name": "Sunspine Rise",
		"spine": [Vector2(2200.0, 1900.0), Vector2(2800.0, 2400.0), Vector2(3600.0, 2850.0), Vector2(4400.0, 3200.0)],
		"core": 90.0,
		"shoulder": 420.0,
		"height": 34.0,
		"pass_center": Vector2(2800.0, 2400.0),
		"pass_radius": 200.0,
		"pass_depth": 0.6,
	},
]

# Alpine ground (bare rock, permanent snow) belongs to these authored territories
# only. Everywhere else the height bands top out at HILLS, so an isolated knoll
# can never invent a mountain biome in the middle of the Heartlands.
const MOUNTAIN_REGION_NAMES: Array[String] = [
	"Ironback Range",
	"Frostveil Continent",
	"Sentinel Highlands",
	"Duskwall Marches",
	"Sunspine Uplands",
]

var world_seed: int = 42
var height_noise: FastNoiseLite
var macro_noise: FastNoiseLite
var region_noise: FastNoiseLite
var detail_noise: FastNoiseLite
var moisture_noise: FastNoiseLite
var temperature_noise: FastNoiseLite
var forest_noise: FastNoiseLite
var ridge_noise: FastNoiseLite
var path_noise: FastNoiseLite
var height_scale: float = 3.2
var _ranges: Array = []
var _region_by_name: Dictionary = {}

# Roads are graded into the shared heightfield: the mountain ridges must not cut
# straight across an authored route, so each corridor is flattened and its
# along-route profile is smoothed and grade-limited.
const ROAD_MAX_GRADE: float = 0.14
const ROAD_SAMPLE_STEP: float = 3.0
const ROAD_FLOOR: float = 1.2
const ROAD_SHOULDER: float = 2.4
const ROAD_MAX_SHOULDER: float = 9.0
const ROAD_FORD_BED: float = -0.28
# The eastern trade road crosses a wide braided lake here; the deck spans the
# whole water crossing, aligned with the road rather than the shore.
const BRIDGE_CENTER: Vector2 = Vector2(48.2, 77.2)
const BRIDGE_DIR: Vector2 = Vector2(0.5639, 0.8258)
const BRIDGE_HALF_SPAN: float = 36.0
# Distance from the deck centre within which the crossing is a causeway rather
# than a ford; the lake here is wide and braided, so the road never dips.
const BRIDGE_INFLUENCE: float = 46.0
# Deck surface above the higher bank; the road profile, terrain and the timber
# deck all use this one height so a crossing has no step at either abutment.
const BRIDGE_DECK_LIFT: float = 0.30

var _road_profiles: Array = []
var bridge_deck_y: float = NAN
var _erosion_height_deltas: Dictionary = {}
var hunting_camp_height: float = 5.2
## Serialises the shared erosion dictionary: worker-thread chunk sampling holds
## this while it reads heights, and main-thread erosion writes take it too.
var sampling_lock: Mutex = Mutex.new()

enum Biome { OCEAN, BEACH, PLAINS, FOREST, HILLS, MOUNTAIN, SNOW, SWAMP, DESERT, AUTUMN_WOOD, VOLCANIC, RAINFOREST, JUNGLE, TAIGA, TUNDRA, SAVANNA, MEDITERRANEAN }

# Canonical region/continent geometry is shared with streaming, discovery and simulation.
const CONTINENTS: Array = WorldGeography.CONTINENTS
const REGIONS: Array = WorldGeography.REGIONS

func _init(seed_value: int = 42) -> void:
	world_seed = seed_value
	# Continental swell: broad and deliberately calm. The old field used five
	# octaves at 23.5 m amplitude, which put a hill and a pond every few dozen
	# metres across the whole map.
	height_noise = _make_noise(seed_value, 0.0028, 3, 2.0, 0.42)
	# Macro landform: one swell over two to four kilometres, so the continent has
	# real uplands and interior basins instead of a single flat sheet.
	macro_noise = _make_noise(seed_value + 7, 0.00048, 3, 2.0, 0.5)
	# Regional rolling hills sit at field scale (roughly 150-250 m wavelengths).
	# This is separate from the continental swell so terrain profiles keep their
	# authored relief when the base scale is lowered.
	region_noise = _make_noise(seed_value + 3, 0.0065, 3, 2.0, 0.45)
	detail_noise = _make_noise(seed_value + 5, 0.016, 2, 2.0, 0.35)
	# Climate fields are hundreds of metres to kilometres wide, the way real
	# temperature and rainfall belts are; small climate noise made every field
	# its own desert or rainforest.
	moisture_noise = _make_noise(seed_value + 17, 0.0016, 3, 2.0, 0.5)
	temperature_noise = _make_noise(seed_value + 31, 0.0011, 3, 2.0, 0.5)
	forest_noise = _make_noise(seed_value + 47, 0.006, 3, 2.0, 0.5)
	# Two octaves keep the chain crest a broad ridge; four octaves turned every
	# summit line into a row of separate spikes.
	ridge_noise = _make_noise(seed_value + 73, 0.009, 3, 2.0, 0.5)
	path_noise = _make_noise(seed_value + 61, 0.18, 2, 2.0, 0.5)
	_region_by_name.clear()
	for region in REGIONS:
		_region_by_name[str(region["name"])] = region
	_build_range_bounds()
	_build_road_profiles()
	# Sample the camp's natural height once so its authored flattening can use a
	# stable target without recursing back into the settlement pass.
	hunting_camp_height = _base_height(HUNTING_CAMP_CENTER.x, HUNTING_CAMP_CENTER.y)

## Pre-computes each chain's bounding box so most of the continent skips the
## uplift entirely instead of measuring distance to every spine on every sample.
func _build_range_bounds() -> void:
	_ranges.clear()
	for range_def in MOUNTAIN_RANGES:
		var spine: Array = range_def["spine"]
		var bounds := Rect2(spine[0], Vector2.ZERO)
		for point in spine:
			bounds = bounds.expand(point)
		bounds = bounds.grow(float(range_def["core"]) + float(range_def["shoulder"]) + 8.0)
		var entry: Dictionary = range_def.duplicate(true)
		entry["bounds"] = bounds
		_ranges.append(entry)

func _make_noise(s: int, freq: float, octaves: int, lac: float, gain: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = s
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = freq
	n.fractal_octaves = octaves
	n.fractal_lacunarity = lac
	n.fractal_gain = gain
	return n

# ---------------------------------------------------------------------------
# Height
# ---------------------------------------------------------------------------
func get_height(x: float, z: float) -> float:
	# Road corridors are graded against natural ground; the settlement flattening
	# is applied last so a road ramp can never rise through a plaza or courtyard
	# and bury the buildings standing on it.
	var height := _apply_settlements(x, z, _apply_roads(x, z, _base_height(x, z)))
	return height + _erosion_height_at(x, z)

## Applies a persistent, small terrain-height change to the shared heightfield.
## Negative values represent erosion; positive values represent deposited sediment.
func apply_erosion(x: float, z: float, height_delta_m: float) -> void:
	if absf(height_delta_m) < 0.0000001:
		return
	var key := Vector2i(roundi(x / 8.0), roundi(z / 8.0))
	sampling_lock.lock()
	_erosion_height_deltas[key] = clampf(float(_erosion_height_deltas.get(key, 0.0)) + height_delta_m, -2.5, 1.5)
	sampling_lock.unlock()

func deposit_sediment(x: float, z: float, height_delta_m: float) -> void:
	apply_erosion(x, z, absf(height_delta_m))

func _erosion_height_at(x: float, z: float) -> float:
	var result := 0.0
	var cell := Vector2i(roundi(x / 8.0), roundi(z / 8.0))
	for oz in range(-1, 2):
		for ox in range(-1, 2):
			var key := cell + Vector2i(ox, oz)
			if not _erosion_height_deltas.has(key):
				continue
			var distance := Vector2(x, z).distance_to(Vector2(float(key.x), float(key.y)) * 8.0)
			var weight := exp(-distance * distance / 96.0)
			result += float(_erosion_height_deltas[key]) * weight
	return result

func _base_height(x: float, z: float) -> float:
	var distance_from_home := Vector2(x, z).distance_to(START_CENTER)
	# Continental swell above a dry shelf, so the mainland is a coherent landmass
	# instead of an archipelago of noise-sized islands. Two scales: a kilometre-
	# wide undulation and a multi-kilometre rise-and-basin pattern.
	var h: float = 6.5 + macro_noise.get_noise_2d(x, z) * 6.5 + height_noise.get_noise_2d(x, z) * height_scale
	# Earth-like coast: a broad, gently lobed outline roughly six kilometres out,
	# then a slow continental shelf into deep water. The old 650 m ring put the sea
	# within a few minutes' walk of every village.
	var coast_wobble := height_noise.get_noise_2d(x * 0.30 + 31.0, z * 0.30 - 47.0) * 620.0
	var coast_radius: float = 5850.0 + coast_wobble
	h = lerpf(h, -11.0, smoothstep(coast_radius, coast_radius + 300.0, distance_from_home))
	# A sea channel separates the Frostveil massif from the mainland. It is a
	# local feature (the cape sits 320 m from the village), so its band is fixed
	# rather than tied to the new continental coastline.
	var frostveil_bearing := atan2(-200.0 - START_CENTER.y, -250.0 - START_CENTER.x)
	var coast_angle := atan2(z - START_CENTER.y, x - START_CENTER.x)
	var channel_angle := 1.0 - smoothstep(0.20, 0.55, absf(angle_difference(coast_angle, frostveil_bearing)))
	var channel_band := smoothstep(130.0, 185.0, distance_from_home) * (1.0 - smoothstep(320.0, 400.0, distance_from_home))
	if channel_angle * channel_band > 0.0:
		h = lerpf(h, -7.0, channel_angle * channel_band)
	# Frostveil is a mountainous cape held just offshore by its own massif. No
	# water ring is carved around it: a ring inside the coast read as a moat.
	var frostveil_shore := region_noise.get_noise_2d(x * 0.02 + 53.0, z * 0.02 - 21.0) * 22.0
	var frostveil_distance: float = Vector2(x, z).distance_to(Vector2(-250.0, -200.0)) + frostveil_shore
	var frostveil_land: float = 1.0 - smoothstep(104.0, 148.0, frostveil_distance)
	if frostveil_land > 0.0:
		var frostveil_height: float = 10.0 + height_noise.get_noise_2d(x, z) * 2.6
		h = lerpf(h, frostveil_height, frostveil_land)
	# Cinderwake is an inland volcanic highland, so its relief comes from the
	# Emberfall landform profile rather than an island envelope in dry grassland.
	# The authored regions need their own landforms, not just a different ground
	# colour. Each profile replaces the generic swell with a low-frequency rolling
	# base, cross-faded by the same smooth region weight so territories meet
	# without seams. Fine detail is damped inside these basins so grassland and
	# marsh read as broad, calm landforms.
	for profile in LANDFORM_PROFILES:
		var landform: float = get_region_weight(x, z, str(profile["name"]))
		if landform <= 0.0:
			continue
		var freq: float = float(profile["freq"])
		var phase: float = float(profile["phase"])
		var rolling: float = region_noise.get_noise_2d(x * freq + phase, z * freq - phase) * float(profile["relief"])
		rolling += detail_noise.get_noise_2d(x, z) * 0.18
		h = lerpf(h, float(profile["base"]) + rolling, landform * 0.94)
	# The only alpine relief in the world is the authored mountain chains. The
	# old radial ridge belt lifted everything past 240 m from spawn, which is
	# what made mountains appear in every direction. A clearance around the
	# village keeps nearby foothills from spilling their massif into the settled
	# basin; the chains rise to full height once past the Heartlands.
	var home_clearance := smoothstep(170.0, 380.0, distance_from_home)
	h += _mountain_chain_uplift(x, z) * home_clearance
	# Shallow sea floor, taller peaks (both continuous - no cliffs at the seam).
	if h < 0.0:
		h *= 0.45
	elif h > 9.0:
		h = 9.0 + (h - 9.0) * 1.55
	# The swell dips below the tidal sand band in random pockets across every
	# region. Those pockets lose their canopies and grass, which reads as bald
	# scars in otherwise continuous cover. Lift the low band into proper lowland;
	# the lift is zero at the waterline so the coastline keeps its shape.
	h += 1.7 * smoothstep(0.0, 2.4, h) * (1.0 - smoothstep(2.4, 5.2, h))
	h += detail_noise.get_noise_2d(x, z) * 0.22
	# The authored hydrology, pond, causeways and bluffs all live inside the
	# heartland. Gating them keeps far-field height sampling cheap as the player
	# walks out toward the distant ranges.
	if distance_from_home < 620.0:
		# The waterfall river is part of the same height field as streamed chunks.
		# Its shallow channel continues well beyond the landmark water meshes so the
		# riverbed, bank heights and chunk collision remain continuous as chunks load.
		var river_distance := _dist_to_segment(Vector2(x, z), Vector2(42.0, -8.0), Vector2(42.0, 95.0))
		var river_mask := 1.0 - smoothstep(3.8, 10.5, river_distance)
		var river_bed := -0.82 + clampf((z + 8.0) / 103.0, 0.0, 1.0) * 0.14
		h = lerpf(h, river_bed, river_mask)
		# Two additional winding river systems cut across the distant wilderness.
		# Their continuous beds stream with the terrain and become natural chokepoints.
		var river_two_distance := minf(
			_dist_to_segment(Vector2(x, z), Vector2(-360.0, -230.0), Vector2(-230.0, -105.0)),
			minf(_dist_to_segment(Vector2(x, z), Vector2(-230.0, -105.0), Vector2(-65.0, 8.0)),
			_dist_to_segment(Vector2(x, z), Vector2(-65.0, 8.0), Vector2(155.0, 185.0))))
		var river_two_mask := 1.0 - smoothstep(3.2, 9.2, river_two_distance)
		# Full-strength carve at the channel core: a partial lerp leaves the bed above
		# the water plane wherever the underlying terrain is high (dry sand rivers).
		h = lerpf(h, -0.76, river_two_mask)
		var river_three_distance := minf(
			_dist_to_segment(Vector2(x, z), Vector2(-310.0, 285.0), Vector2(-155.0, 180.0)),
			minf(_dist_to_segment(Vector2(x, z), Vector2(-155.0, 180.0), Vector2(28.0, 52.0)),
			_dist_to_segment(Vector2(x, z), Vector2(28.0, 52.0), Vector2(250.0, -110.0))))
		var river_three_mask := 1.0 - smoothstep(3.0, 8.5, river_three_distance)
		h = lerpf(h, -0.79, river_three_mask)
		# Tropical streams wind through the rainforest and jungle basins, giving the
		# humid regions a water spine and natural clearings in the canopy.
		var tropical_streams: Array = [
			[Vector2(-520.0, 55.0), Vector2(-478.0, 92.0), Vector2(-452.0, 130.0), Vector2(-418.0, 158.0), Vector2(-396.0, 196.0)],
			[Vector2(350.0, -135.0), Vector2(382.0, -95.0), Vector2(410.0, -62.0), Vector2(445.0, -30.0), Vector2(478.0, 8.0)],
		]
		for stream in tropical_streams:
			var stream_distance := INF
			for i in range(stream.size() - 1):
				stream_distance = minf(stream_distance, _dist_to_segment(Vector2(x, z), stream[i], stream[i + 1]))
			if stream_distance < 8.5:
				var stream_mask := 1.0 - smoothstep(2.6, 8.5, stream_distance)
				h = lerpf(h, -0.55, stream_mask)
		# A narrow natural causeway links the mainland road to Frostveil across the sea channel.
		# It remains a chokepoint: the surrounding water and mountain walls are still barriers.
		var causeway_distance := minf(
			_dist_to_segment(Vector2(x, z), Vector2(-25.0, -30.0), Vector2(-112.0, -82.0)),
			minf(_dist_to_segment(Vector2(x, z), Vector2(-112.0, -82.0), Vector2(-178.0, -130.0)),
			_dist_to_segment(Vector2(x, z), Vector2(-178.0, -130.0), Vector2(-250.0, -200.0))))
		var causeway_mask := 1.0 - smoothstep(6.0, 11.0, causeway_distance)
		h = lerpf(h, maxf(h, 1.85), causeway_mask)
		# The eastern trade road climbs onto the Cinderwake volcanic rise. Its
		# corridor stays above the seasonal flood flats so the route is walkable year
		# round even where the surrounding land dips to the water table.
		var cinder_causeway_distance := _dist_to_segment(Vector2(x, z), Vector2(72.0, 112.0), Vector2(188.0, 144.0))
		var cinder_causeway_mask := 1.0 - smoothstep(5.0, 10.0, cinder_causeway_distance)
		h = lerpf(h, maxf(h, 1.85), cinder_causeway_mask)
		# Mirror Pond's north headwall: the waterfall needs a real bluff to pour from
		# and a feeder channel along its top, not a sheet rising out of flat water.
		var bluff_width := 1.0 - smoothstep(10.0, 20.0, absf(x - 42.0))
		# The headwall is a short band just north of the pond, not everything north of it:
		# an inverted mask here raised a 40 m-wide wall from the pond to the map edge.
		var bluff_north := smoothstep(-34.0, -26.0, z) * (1.0 - smoothstep(-26.0, -22.5, z))
		h = lerpf(h, maxf(h, 8.4), bluff_width * bluff_north * 0.96)
		var feeder_x := 1.0 - smoothstep(2.4, 5.2, absf(x - 42.0))
		var feeder_z := smoothstep(-56.0, -48.0, z) * (1.0 - smoothstep(-25.5, -24.0, z))
		h = lerpf(h, 6.55, feeder_x * feeder_z * bluff_north * 0.95)
		# Mirror Pond is a real submerged basin, not a flat water decal over dry ground.
		var lake_dx: float = (x - 47.0) / 15.0
		var lake_dz: float = (z + 9.0) / 12.0
		var lake_radius := sqrt(lake_dx * lake_dx + lake_dz * lake_dz)
		var lake_mask := 1.0 - smoothstep(0.72, 1.12, lake_radius)
		h = lerpf(h, -0.95, lake_mask * 0.98)
		# The braided lake under the eastern trade bridge is authored, not a lucky
		# dip in the noise: the timber span and its abutments expect open water.
		var braid_offset := Vector2(x, z) - BRIDGE_CENTER
		var braid_radius := braid_offset.length() / 34.0 + region_noise.get_noise_2d(x * 0.13 + 5.0, z * 0.13 - 9.0) * 0.07
		var braid_mask := 1.0 - smoothstep(0.55, 1.0, braid_radius)
		h = lerpf(h, -1.5, braid_mask * 0.97)
		# Plunge basin at the waterfall's foot: the sheet lands in real submerged
		# ground that joins Mirror Pond, so the water never reads as a flat
		# rectangle resting on the bank.
		var plunge_dx: float = (x - 42.0) / 7.0
		var plunge_dz: float = (z + 20.5) / 4.6
		var plunge_radius := sqrt(plunge_dx * plunge_dx + plunge_dz * plunge_dz)
		var plunge_mask := 1.0 - smoothstep(0.45, 1.05, plunge_radius)
		h = lerpf(h, -0.92, plunge_mask * 0.97)
	return h

func _apply_settlements(x: float, z: float, h: float) -> float:
	var p := Vector2(x, z)
	for s in SETTLEMENTS:
		var d: float = p.distance_to(s[0])
		var t: float = 1.0 - smoothstep(s[2], s[3], d)
		if t > 0.0:
			h = lerpf(h, s[1], t)
	# The hunting camp is a small working site rather than a village, but its
	# shelter still needs a level pad instead of a slope running through it.
	var camp_d: float = p.distance_to(HUNTING_CAMP_CENTER)
	var camp_t: float = 1.0 - smoothstep(9.0, 22.0, camp_d)
	if camp_t > 0.0:
		h = lerpf(h, hunting_camp_height, camp_t)
	for pad in BUILDING_PADS:
		var pad_t: float = 1.0 - smoothstep(pad[2], pad[3], p.distance_to(pad[0]))
		if pad_t > 0.0:
			h = lerpf(h, pad[1], pad_t)
	return h

## 1.0 inside a settlement's flat area, fading to 0 just outside. Used to keep wild vegetation out.
func settlement_mask(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var m: float = 0.0
	for s in SETTLEMENTS:
		var d: float = p.distance_to(s[0])
		m = maxf(m, 1.0 - smoothstep(s[2] - 2.0, s[2] + 7.0, d))
	# Keep canopy and boulders off the camp pad.
	m = maxf(m, 1.0 - smoothstep(7.0, 13.0, p.distance_to(HUNTING_CAMP_CENTER)))
	for pad in BUILDING_PADS:
		m = maxf(m, 1.0 - smoothstep(pad[2] - 2.0, pad[2] + 7.0, p.distance_to(pad[0])))
	return m

# ---------------------------------------------------------------------------
# Roads
# ---------------------------------------------------------------------------
## Precomputes a grade-limited elevation profile per authored road segment so a
## corridor can be carved through ridges instead of draping the path over them.
func _build_road_profiles() -> void:
	_road_profiles.clear()
	for seg in PATHS:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var half: float = float(seg[2])
		if half > 5.0:
			continue # plazas and courtyards are flattened by their settlements
		var length: float = a.distance_to(b)
		if length < 1.0:
			continue
		var count: int = maxi(2, int(ceil(length / ROAD_SAMPLE_STEP)))
		var step_length: float = length / float(count)
		var heights := PackedFloat32Array()
		heights.resize(count + 1)
		var fords := PackedByteArray()
		fords.resize(count + 1)
		for i in range(count + 1):
			var p: Vector2 = a.lerp(b, float(i) / float(count))
			var ground: float = _base_height(p.x, p.y)
			# Water crossings stay water: the road dips to a shallow ford bed
			# instead of filling the channel up to dry road grade. Deep marsh and
			# sea beds are causeways, not fords.
			fords[i] = 1 if ground < -0.05 and ground > -1.3 else 0
			heights[i] = maxf(ground, ROAD_FORD_BED) if fords[i] == 1 else maxf(ground, ROAD_FLOOR)
		# The bridge span is pinned to the same deck height the timber crossing is
		# built at; the approach samples around it stay dry road instead of fording.
		var span_start: int = -1
		var span_end: int = -1
		var bridge_influence: float = BRIDGE_INFLUENCE
		for i in range(count + 1):
			var p: Vector2 = a.lerp(b, float(i) / float(count))
			var to_center: float = p.distance_to(BRIDGE_CENTER)
			if to_center <= bridge_influence:
				fords[i] = 0
			if to_center <= BRIDGE_HALF_SPAN:
				if span_start < 0:
					span_start = i
				span_end = i
		if span_start >= 0:
			bridge_deck_y = bridge_deck_surface()
			for i in range(span_start, span_end + 1):
				heights[i] = bridge_deck_y
		for i in range(count + 1):
			if fords[i] == 1:
				heights[i] = ROAD_FORD_BED
		# Junctions must agree, so both ends stay pinned to their ground height.
		# When the endpoints differ by more than the normal grade allows, the
		# segment becomes a steady ramp instead of a cliff at one end.
		var start_height: float = heights[0]
		var end_height: float = heights[count]
		var grade: float = maxf(ROAD_MAX_GRADE, absf(end_height - start_height) / length)
		var max_delta: float = grade * step_length
		heights = _settle_road_profile(heights, count, max_delta, span_start, span_end, fords)
		for _pass in range(2):
			var prev := heights.duplicate()
			heights[0] = start_height
			heights[count] = end_height
			for i in range(1, count):
				if fords[i] == 1 or (i >= span_start and i <= span_end):
					continue
				heights[i] = (prev[i - 1] + prev[i] * 2.0 + prev[i + 1]) * 0.25
		heights[0] = start_height
		heights[count] = end_height
		heights = _settle_road_profile(heights, count, max_delta, span_start, span_end, fords)
		var bounds := Rect2(a, Vector2.ZERO).expand(b).grow(half + ROAD_MAX_SHOULDER + 8.0)
		_road_profiles.append({"a": a, "b": b, "half": half, "heights": heights, "bounds": bounds})

## Enforces the maximum grade between neighbouring samples while leaving both
## endpoints untouched, so connected segments always meet at the same height.
## Ford beds and the bridge span are pinned in place, so the road ramps down to
## the water and back up instead of dropping off a sandbar edge.
func _settle_road_profile(heights: PackedFloat32Array, count: int, max_delta: float, pin_start: int = -1, pin_end: int = -1, pin_mask: PackedByteArray = PackedByteArray()) -> PackedFloat32Array:
	for iteration in range(32):
		for i in range(1, count):
			if _profile_pinned(i, pin_start, pin_end, pin_mask):
				continue
			heights[i] = clampf(heights[i], heights[i - 1] - max_delta, heights[i - 1] + max_delta)
		for i in range(count - 1, 0, -1):
			if _profile_pinned(i, pin_start, pin_end, pin_mask):
				continue
			heights[i] = clampf(heights[i], heights[i + 1] - max_delta, heights[i + 1] + max_delta)
	return heights

func _profile_pinned(i: int, pin_start: int, pin_end: int, pin_mask: PackedByteArray) -> bool:
	if i >= pin_start and i <= pin_end:
		return true
	return i < pin_mask.size() and pin_mask[i] == 1

## Carves the road corridor into the terrain: flat across the painted width,
## then a proportional cut/fill shoulder that lets ridges fall away naturally.
func _apply_roads(x: float, z: float, h: float) -> float:
	var p := Vector2(x, z)
	var best_distance: float = INF
	var best_height: float = 0.0
	var best_half: float = 0.0
	for road in _road_profiles:
		if not (road["bounds"] as Rect2).has_point(p):
			continue
		var a: Vector2 = road["a"]
		var ab: Vector2 = road["b"] - a
		var len2: float = ab.length_squared()
		var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var d: float = p.distance_to(a + ab * t)
		if d >= best_distance:
			continue
		best_distance = d
		best_half = float(road["half"])
		var heights: PackedFloat32Array = road["heights"]
		var f: float = t * float(heights.size() - 1)
		var i: int = clampi(int(f), 0, heights.size() - 2)
		best_height = lerpf(heights[i], heights[i + 1], f - float(i))
	if best_distance == INF:
		return h
	if h < 0.05:
		# The lake stays open beneath the full deck; only the last few metres at
		# each abutment fill up into the approach embankment.
		var bl: Vector2 = bridge_local(p)
		if absf(bl.y) <= 4.6 and absf(bl.x) <= BRIDGE_HALF_SPAN - 0.5:
			return lerpf(h, best_height, smoothstep(BRIDGE_HALF_SPAN - 6.0, BRIDGE_HALF_SPAN - 0.5, absf(bl.x)))
	var inner: float = best_half + ROAD_SHOULDER
	if best_distance >= inner:
		var shoulder: float = clampf(absf(h - best_height) * 1.4, 2.5, ROAD_MAX_SHOULDER)
		if best_distance >= inner + shoulder:
			return h
		# Embankments must not bury a live channel: the fill target dives to the
		# ford bed as the natural ground submerges, keeping water continuous.
		var target: float = best_height
		if h < 0.0:
			target = lerpf(best_height, ROAD_FORD_BED, clampf(-h / 0.35, 0.0, 1.0))
		return lerpf(h, target, 1.0 - smoothstep(inner, inner + shoulder, best_distance))
	return best_height

func get_path_amount(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var wob: float = path_noise.get_noise_2d(x, z) * 0.9
	var best: float = 0.0
	for seg in PATHS:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var half: float = float(seg[2])
		var reach: float = half + 9.0
		if p.x < minf(a.x, b.x) - reach or p.x > maxf(a.x, b.x) + reach or p.y < minf(a.y, b.y) - reach or p.y > maxf(a.y, b.y) + reach:
			continue
		# Plazas and courtyards are edged by paving meshes on exact circles, so the
		# country-lane wobble would leave the painted surface lagging behind them.
		var d: float = _dist_to_segment(p, a, b) + wob * (1.0 if half < 5.0 else 0.22)
		best = maxf(best, 1.0 - smoothstep(half, half + 1.3, d))
	return best

func _dist_to_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab: Vector2 = b - a
	var len2: float = ab.length_squared()
	if len2 < 0.0001:
		return p.distance_to(a)
	var t: float = clampf((p - a).dot(ab) / len2, 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _distance_to_polyline(p: Vector2, points: Array) -> float:
	var best: float = INF
	for i in range(points.size() - 1):
		best = minf(best, _dist_to_segment(p, points[i], points[i + 1]))
	return best

## Alpine uplift for the authored ranges only. Elevation follows distance from
## the chain's spine: a narrow crest, broad foothills, and a real pass where an
## authored road crosses. Ridge noise varies the summits along the spine instead
## of scattering isolated peaks across the countryside.
func _mountain_chain_uplift(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var ridge: float = 1.0 - absf(ridge_noise.get_noise_2d(x, z))
	# A softer exponent widens the crest line; the old 2.2 turned every summit
	# into a blade. The chain still has a definite ridge, it just rolls over it.
	var crest: float = pow(clampf(ridge, 0.0, 1.0), 1.55)
	var total: float = 0.0
	for range_def in _ranges:
		if not (range_def["bounds"] as Rect2).has_point(p):
			continue
		var distance: float = _distance_to_polyline(p, range_def["spine"])
		var core: float = float(range_def["core"])
		var shoulder: float = float(range_def["shoulder"])
		if distance >= core + shoulder:
			continue
		# Straight flanks meeting at the crest give a ridge its edge; a
		# smoothstep falloff rounded every chain into a single whaleback.
		var t: float = clampf(1.0 - (distance - core) / shoulder, 0.0, 1.0)
		var massif: float = t * t * (0.5 + 0.5 * crest)
		var pass_center: Vector2 = range_def["pass_center"]
		var pass_radius: float = float(range_def["pass_radius"])
		var pass_factor: float = 1.0 - float(range_def["pass_depth"]) * (1.0 - smoothstep(pass_radius * 0.55, pass_radius, p.distance_to(pass_center)))
		# Slow along-spine undulation breaks the crest into massifs and saddles,
		# so a long belt reads as separate summits rather than one extruded wall.
		var along: float = macro_noise.get_noise_2d(x * 3.0 + 21.0, z * 3.0 - 17.0) * 0.5 + 0.5
		var variation: float = 0.55 + 0.55 * clampf(along, 0.0, 1.0)
		total += float(range_def["height"]) * massif * pass_factor * variation
	return total

## Deck elevation shared by the road profile and the settlement builder so the
## road grade, abutments and walkable deck all meet at the same height.
func bridge_deck_height() -> float:
	if not is_nan(bridge_deck_y):
		return bridge_deck_y
	return bridge_deck_surface()

func bridge_deck_surface() -> float:
	# Clear the highest bank or islet anywhere on the span, so no ground pokes
	# through the planks and both abutments meet the road at the same height.
	var highest: float = -INF
	for i in range(25):
		var t: float = -BRIDGE_HALF_SPAN + float(i) * (2.0 * BRIDGE_HALF_SPAN / 24.0)
		var p: Vector2 = BRIDGE_CENTER + BRIDGE_DIR * t
		highest = maxf(highest, _base_height(p.x, p.y))
	return maxf(highest + BRIDGE_DECK_LIFT, Constants.WATER_LEVEL + 1.15)

func bridge_local(p: Vector2) -> Vector2:
	var d: Vector2 = p - BRIDGE_CENTER
	return Vector2(d.dot(BRIDGE_DIR), d.x * BRIDGE_DIR.y - d.y * BRIDGE_DIR.x)

## Coarse bake of the shared heightfield. The water shader reads it to attenuate
## the ocean tide by bed depth: inland streams and lakes must not drain at low tide.
func build_height_map(res: int = 192, extent: float = 6000.0) -> ImageTexture:
	var img := Image.create(res, res, false, Image.FORMAT_RF)
	var step: float = 2.0 * extent / float(res)
	for iy in range(res):
		var z: float = -extent + (float(iy) + 0.5) * step
		for ix in range(res):
			var x: float = -extent + (float(ix) + 0.5) * step
			img.set_pixel(ix, iy, Color(get_height(x, z), 0.0, 0.0, 1.0))
	return ImageTexture.create_from_image(img)

# ---------------------------------------------------------------------------
# Climate / biomes
# ---------------------------------------------------------------------------
func get_moisture(x: float, z: float) -> float:
	return moisture_noise.get_noise_2d(x, z)

func get_temperature(x: float, z: float, height_hint: float = NAN) -> float:
	# Normalised climate temperature: a north-south gradient (cold north, warm
	# south), broad weather noise, and an elevation lapse rate. High ridges are
	# colder than nearby valleys even at the same latitude.
	var elevation := maxf(0.0, get_height(x, z) if is_nan(height_hint) else height_hint)
	var latitude := clampf(z / 4200.0, -1.0, 1.0) * 0.42
	return temperature_noise.get_noise_2d(x, z) + latitude - maxf(0.0, elevation - 12.0) * 0.009

## 0..1 how wooded this spot is.
func get_forest_density(x: float, z: float, h: float) -> float:
	var n: float = forest_noise.get_noise_2d(x, z) + moisture_noise.get_noise_2d(x, z) * 0.35
	var d: float = smoothstep(-0.05, 0.4, n)
	d *= 1.0 - smoothstep(12.0, 19.0, h)
	d *= smoothstep(1.3, 2.6, h)
	# The old-growth and wetland regions have deliberately denser canopy cover.
	d = maxf(d, get_region_weight(x, z, "Whispering Woods") * 0.78)
	d = maxf(d, get_region_weight(x, z, "Mirefen Wetlands") * 0.58)
	d = maxf(d, get_region_weight(x, z, "Amberleaf Glade") * 0.38)
	d = maxf(d, get_region_weight(x, z, "Greenveil Rainforest") * 0.96)
	d = maxf(d, get_region_weight(x, z, "Thornwild Jungle") * 0.90)
	d = maxf(d, get_region_weight(x, z, "Dreadwood"))
	return d

func get_region_weight(x: float, z: float, region_name: String) -> float:
	var region: Dictionary = _region_by_name.get(region_name, {})
	if region.is_empty():
		return 0.0
	var center: Vector2 = region["center"]
	var nx: float = (x - center.x) / float(region["rx"])
	var nz: float = (z - center.y) / float(region["rz"])
	var radial := sqrt(nx * nx + nz * nz)
	return 1.0 - smoothstep(0.72, 1.0, radial)

func get_region_name(x: float, z: float) -> String:
	return WorldGeography.region_name_at(x, z)

func get_region_id(x: float, z: float) -> String:
	return WorldGeography.region_id_at(x, z)

func get_continent_name(x: float, z: float) -> String:
	return str(WorldGeography.continent_at(x, z).get("name", "Uncharted Waters"))

func get_region_anchor_data() -> Array:
	return REGIONS.duplicate(true)

func get_continent_data() -> Array:
	return CONTINENTS.duplicate(true)

func get_biome(x: float, z: float, height: float) -> Biome:
	var temp := get_temperature(x, z, height)
	var moisture := get_moisture(x, z)
	if height < Constants.WATER_LEVEL:
		return Biome.OCEAN
	var region_name := get_region_name(x, z)
	# Dreadwood's floor stays jungle even in its wet swales; a low pocket must not
	# turn into a bald sand scar inside an otherwise closed canopy.
	if region_name == "Dreadwood":
		return Biome.JUNGLE
	if height < 1.3:
		return Biome.BEACH
	# Alpine bands belong to the authored mountain territories. Outside them the
	# altitude scale stops at HILLS, so a stray knoll cannot paint bare rock or
	# snow across a meadow region. Region identity owns the ground everywhere else.
	if region_name in MOUNTAIN_REGION_NAMES:
		if height >= 72.0 and temp < 0.48:
			return Biome.SNOW
		if height >= 48.0:
			return Biome.MOUNTAIN
		if height >= 27.0:
			return Biome.HILLS
	if region_name == "The Uncharted Wilds" and height >= 27.0:
		return Biome.HILLS
	if region_name != "The Uncharted Wilds":
		match region_name:
			"Greenveil Rainforest": return Biome.RAINFOREST
			"Thornwild Jungle": return Biome.JUNGLE
			"Frostveil Continent": return Biome.TAIGA if temp < 0.12 and moisture > -0.35 else Biome.FOREST
			"Cinderwake Continent", "Emberfall Reach": return Biome.VOLCANIC
			"Elyndor Heartlands": return Biome.FOREST if get_forest_density(x, z, height) > 0.58 else Biome.PLAINS
			"Whispering Woods": return Biome.FOREST
			"Mirrorwater Basin": return Biome.PLAINS
			"Amberleaf Glade": return Biome.AUTUMN_WOOD
			"Ironback Range": return Biome.TAIGA if temp < 0.08 else Biome.FOREST
			"Mirefen Wetlands": return Biome.SWAMP
			"Sunscorch Expanse": return Biome.DESERT if moisture < -0.15 else Biome.SAVANNA
			"Verdant Reach": return Biome.PLAINS
			"Sentinel Highlands": return Biome.HILLS
			"Duskwall Marches": return Biome.FOREST
			"Sunspine Uplands": return Biome.SAVANNA
			"Frostfjord Coast": return Biome.TUNDRA if temp < -0.1 else Biome.TAIGA
			"Goldvale Downs": return Biome.HILLS
			"Saltwind Coast": return Biome.MEDITERRANEAN
			"Hoarfrost Pines": return Biome.TAIGA
			"Whitecrown Glacier": return Biome.SNOW
	if temp < -0.35:
		return Biome.TUNDRA
	if temp < -0.08 and moisture > -0.35:
		return Biome.TAIGA
	if moisture > 0.62 and temp > 0.18:
		return Biome.JUNGLE
	if moisture > 0.48 and height < 5.0:
		return Biome.SWAMP
	if moisture > 0.48 and temp > 0.12:
		return Biome.RAINFOREST
	if temp > 0.48 and moisture < -0.32:
		return Biome.DESERT
	if temp > 0.28 and moisture < -0.05:
		return Biome.SAVANNA
	if temp > 0.10 and moisture > -0.1 and moisture < 0.28:
		return Biome.MEDITERRANEAN
	if get_forest_density(x, z, height) > 0.45:
		return Biome.AUTUMN_WOOD if temp < -0.12 else Biome.FOREST
	return Biome.PLAINS

## Base ground tint (sRGB). The terrain shader adds rock / sand / snow / path detail on top.
## alpha channel = how much "path" is painted here.
## Colours are blended continuously from rainfall, warmth and altitude, so biome
## boundaries fade into one another the way vegetation belts do on Earth instead
## of stepping at a hard line.
func get_ground_color(x: float, z: float, h: float) -> Color:
	var moisture: float = clampf(moisture_noise.get_noise_2d(x, z) * 0.9 + 0.5, 0.0, 1.0)
	var temp: float = clampf(get_temperature(x, z, h) * 0.9 + 0.5, 0.0, 1.0)
	var meadow := Color(0.30, 0.42, 0.19)
	var dry_grass := Color(0.50, 0.47, 0.25)
	var sand := Color(0.72, 0.60, 0.38)
	var tundra := Color(0.45, 0.47, 0.39)
	var jungle_floor := Color(0.09, 0.25, 0.12)
	var c := meadow.lerp(dry_grass, smoothstep(0.55, 0.18, moisture))
	# Warm, dry ground turns to steppe and then desert sand.
	var dry_hot: float = smoothstep(0.55, 0.80, temp) * smoothstep(0.50, 0.25, moisture)
	c = c.lerp(sand, dry_hot * 0.82)
	# Hot, wet ground carries deep rainforest litter.
	var wet_hot: float = smoothstep(0.50, 0.78, moisture) * smoothstep(0.45, 0.70, temp)
	c = c.lerp(jungle_floor, wet_hot * 0.86)
	# Cold ground is lichen and tundra grass, never a lawn.
	var cold: float = 1.0 - smoothstep(0.10, 0.42, temp)
	c = c.lerp(tundra, cold * 0.8)
	# A dense canopy darkens its own floor.
	var f: float = get_forest_density(x, z, h)
	c = c.lerp(Color(0.15, 0.28, 0.11), f * 0.62)
	# The settled heartland is deliberately uniform meadow country. Without this
	# the same climate noise that gives the continent its variety also scatters
	# dry steppe and cold lichen patches through the village's front fields.
	var heartland: float = get_region_weight(x, z, "Elyndor Heartlands")
	if heartland > 0.0:
		var meadow_floor := Color(0.31, 0.43, 0.20).lerp(Color(0.35, 0.47, 0.22), moisture * 0.5)
		meadow_floor = meadow_floor.lerp(Color(0.15, 0.28, 0.11), f * 0.62)
		c = c.lerp(meadow_floor, heartland * 0.80)
	# Authored territories keep a recognisable signature through broad, smooth
	# overlays. The weights fade at the border, so no hard seams appear.
	c = c.lerp(Color(0.58, 0.31, 0.12), get_region_weight(x, z, "Amberleaf Glade") * 0.30)
	var volcanic: float = maxf(get_region_weight(x, z, "Cinderwake Continent"), get_region_weight(x, z, "Emberfall Reach"))
	c = c.lerp(Color(0.21, 0.18, 0.16), volcanic * 0.76)
	c = c.lerp(Color(0.18, 0.30, 0.20), get_region_weight(x, z, "Mirefen Wetlands") * 0.62)
	c = c.lerp(Color(0.66, 0.55, 0.30), get_region_weight(x, z, "Sunscorch Expanse") * 0.55)
	c = c.lerp(Color(0.62, 0.72, 0.74), get_region_weight(x, z, "Frostveil Continent") * 0.30)
	# The far country carries its own broad signatures, so a traveller can read
	# the biome belt they are crossing from the ground underfoot.
	c = c.lerp(Color(0.24, 0.35, 0.19), get_region_weight(x, z, "Verdant Reach") * 0.34)
	c = c.lerp(Color(0.30, 0.29, 0.23), get_region_weight(x, z, "Sentinel Highlands") * 0.26)
	c = c.lerp(Color(0.18, 0.29, 0.16), get_region_weight(x, z, "Duskwall Marches") * 0.48)
	c = c.lerp(Color(0.60, 0.50, 0.28), get_region_weight(x, z, "Sunspine Uplands") * 0.45)
	c = c.lerp(Color(0.50, 0.56, 0.50), get_region_weight(x, z, "Frostfjord Coast") * 0.35)
	c = c.lerp(Color(0.40, 0.41, 0.20), get_region_weight(x, z, "Goldvale Downs") * 0.30)
	c = c.lerp(Color(0.56, 0.48, 0.27), get_region_weight(x, z, "Saltwind Coast") * 0.42)
	c = c.lerp(Color(0.17, 0.28, 0.22), get_region_weight(x, z, "Hoarfrost Pines") * 0.40)
	c = c.lerp(Color(0.78, 0.84, 0.88), get_region_weight(x, z, "Whitecrown Glacier") * 0.62)
	# Dreadwood's floor rots under a closed roof: near-black humus, no meadow light.
	c = c.lerp(Color(0.06, 0.15, 0.07), get_region_weight(x, z, "Dreadwood") * 0.78)
	# Altitude takes the colour to bare rock long before the snow line.
	c = c.lerp(Color(0.36, 0.35, 0.33), smoothstep(30.0, 56.0, h) * 0.72)
	c.a = get_path_amount(x, z)
	return c
