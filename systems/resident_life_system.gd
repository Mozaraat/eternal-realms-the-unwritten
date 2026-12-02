extends Node
class_name ResidentLifeSystem

signal resident_changed(resident_name: String, life: Dictionary)

const GROUP := "resident_life"
const BASE_POPULATION := 10
const MAX_POPULATION := 16
const RECONCILE_INTERVAL := 12.0
const NEED_INTERVAL := 6.0
const SAVE_INTERVAL := 30.0
const MEMORY_LIMIT := 6

const IDENTITIES: Array[Dictionary] = [
	{"name": "Mara Venn", "role": "farmer", "traits": ["diligent", "nurturing"]},
	{"name": "Oren Pike", "role": "farmer", "traits": ["patient", "practical"]},
	{"name": "Selma Thatch", "role": "merchant", "traits": ["sociable", "shrewd"]},
	{"name": "Tobin Reed", "role": "carpenter", "traits": ["diligent", "loyal"]},
	{"name": "Bram Holt", "role": "guard", "traits": ["brave", "watchful"]},
	{"name": "Iona Moss", "role": "herbalist", "traits": ["gentle", "curious"]},
	{"name": "Eamon Wren", "role": "elder", "traits": ["patient", "traditional"]},
	{"name": "Pip Venn", "role": "child", "traits": ["curious", "playful"]},
	{"name": "Leda Marsh", "role": "villager", "traits": ["sociable", "nurturing"]},
	{"name": "Corin Ash", "role": "smith", "traits": ["practical", "reserved"]},
	{"name": "Nessa Flint", "role": "merchant", "traits": ["shrewd", "sociable"]},
	{"name": "Kit Reed", "role": "child", "traits": ["playful", "curious"]},
	{"name": "Alis Barrow", "role": "farmer", "traits": ["independent", "hardworking"]},
	{"name": "Dain Crow", "role": "guard", "traits": ["brave", "blunt"]},
	{"name": "Perrin Oak", "role": "craftsman", "traits": ["creative", "practical"]},
	{"name": "Rosa Dell", "role": "villager", "traits": ["gentle", "sociable"]},
]

const ROLE_WORK_KINDS: Dictionary = {
	"farmer": ["farm_plot", "barn", "small_house"],
	"merchant": ["market_stall", "settlement_hall", "bakery"],
	"carpenter": ["workshop", "settlement_hall"],
	"smith": ["workshop", "settlement_hall"],
	"craftsman": ["workshop", "settlement_hall"],
	"herbalist": ["small_house", "garden", "settlement_hall"],
	"guard": ["settlement_hall", "road_segment", "watch_post"],
	"child": ["settlement_hall", "small_house", "campfire"],
	"elder": ["settlement_hall", "small_house", "campfire"],
	"villager": ["market_stall", "settlement_hall", "campfire"],
}

const INDOOR_ACTIVITIES := ["sleep", "eat", "rest", "shelter"]

var _reconcile_clock: float = 0.0
var _need_clock: float = 0.0
var _save_clock: float = 0.0
var _dirty: bool = false
var _last_weather: String = ""
var _policy_snapshots: Dictionary = {}
var _configured_signatures: Dictionary = {}
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	add_to_group(GROUP)
	_rng.seed = GameManager.world_seed + 99173
	if not PlayerBusinessSystem.settlement_changed.is_connected(_on_settlement_changed):
		PlayerBusinessSystem.settlement_changed.connect(_on_settlement_changed)
	call_deferred("_reconcile_all")

func _process(delta: float) -> void:
	if not _authoritative() or GameManager.current_state != GameManager.GameState.PLAYING:
		return
	_reconcile_clock += delta
	_need_clock += delta
	_save_clock += delta
	if _reconcile_clock >= RECONCILE_INTERVAL:
		_reconcile_clock = 0.0
		_reconcile_all()
	if _need_clock >= NEED_INTERVAL:
		_need_clock = 0.0
		_update_all_needs()
	if _save_clock >= SAVE_INTERVAL:
		_save_clock = 0.0
		_persist()

func _exit_tree() -> void:
	if _dirty and _authoritative():
		_persist()

func _authoritative() -> bool:
	return not MMORPGNetwork.is_online() or MMORPGNetwork.is_authority()

func ensure_settlement(settlement_id: String) -> int:
	if settlement_id.is_empty():
		return 0
	if not _authoritative():
		return get_settlement_population(settlement_id)
	var settlement := PlayerBusinessSystem.get_settlement(settlement_id)
	if settlement.is_empty():
		return 0
	_reconcile_settlement(settlement)
	_request_resident_bodies()
	return get_settlement_population(settlement_id)

func configure_npc(npc: NPC, record: Dictionary) -> void:
	if npc == null or str(record.get("settlement_id", "")).is_empty():
		return
	var settlement := PlayerBusinessSystem.get_settlement(str(record.get("settlement_id", "")))
	if settlement.is_empty():
		return
	var schedule := _build_schedule(record, settlement)
	var signature := str([record.get("role", ""), record.get("home_building_id", ""), record.get("workplace_building_id", ""), schedule])
	var resident_name := str(record.get("name", npc.npc_name))
	var resident_id := str(record.get("npc_id", ""))
	var resident_key := LivingWorldSystem.canonical_npc_key(resident_name)
	var signature_key := resident_id if not resident_id.is_empty() else (resident_key if not resident_key.is_empty() else resident_name)
	if _configured_signatures.get(signature_key, "") != signature or npc.schedule != schedule:
		npc.schedule = schedule
		_configured_signatures[signature_key] = signature
	if not resident_id.is_empty(): npc.set_meta("npc_id", resident_id)
	npc.resident_autonomy = true
	npc.home_center = _anchor(record.get("home_anchor", record.get("home", [])), npc.global_position)
	npc.wander_radius = 24.0 if str(record.get("role", "")) == "child" else 18.0
	npc.dialogue_lines = PackedStringArray(_dialogue_lines(record, settlement))
	var traits: Array = record.get("traits", [])
	npc._personality = 0.75 if "sociable" in traits else (0.35 if "reserved" in traits else 0.55)
	npc.set_meta("settlement_id", str(record.get("settlement_id", "")))
	npc.set_meta("resident_record", record.duplicate(true))
	npc.set_meta("resident_barks", _resident_barks(record, settlement))

func choose_npc_impulse(npc: NPC, _entry: Dictionary) -> Dictionary:
	if npc == null or not _authoritative():
		return {}
	var life: Dictionary = LivingWorldSystem.get_npc_life(npc.npc_name)
	if life.is_empty() or str(life.get("settlement_id", "")).is_empty():
		return {}
	var settlement := PlayerBusinessSystem.get_settlement(str(life.get("settlement_id", "")))
	if settlement.is_empty():
		return {}
	var needs: Dictionary = life.get("needs", {})
	var hunger := float(needs.get("hunger", 0.0))
	var energy := float(needs.get("energy", 100.0))
	var social := float(needs.get("social", 0.0))
	var safety := float(needs.get("safety", 100.0))
	var activity := str(npc.resident_activity)
	var weather := _weather_kind()
	var outdoors := activity not in INDOOR_ACTIVITIES
	if safety < 32.0:
		return _impulse("WANDER", _anchor(life.get("shelter_anchor", life.get("home_anchor", [])), npc.global_position), 8.0, "shelter")
	if hunger > 68.0:
		return _impulse("WANDER", _anchor(life.get("meal_anchor", life.get("social_anchor", [])), npc.global_position), 6.0, "eat")
	if energy < 22.0:
		return _impulse("WANDER", _anchor(life.get("home_anchor", []), npc.global_position), 9.0, "rest")
	if (weather == "storm" or weather == "rain") and outdoors and _rng.randf() < 0.55:
		return _impulse("WANDER", _anchor(life.get("shelter_anchor", life.get("home_anchor", [])), npc.global_position), 7.0, "shelter")
	if str(life.get("role", "")) == "child" and _rng.randf() < 0.35:
		return _impulse("WANDER", _near_anchor(_anchor(life.get("social_anchor", []), npc.global_position), 7.0), 6.0, "play")
	if social > 70.0:
		var friend := _social_target(npc, life)
		if friend != null:
			return _impulse("SOCIAL", friend.global_position, 7.0, "social")
	if activity == "work" and _rng.randf() < 0.12:
		return _impulse("WANDER", _near_anchor(_anchor(life.get("work_anchor", []), npc.global_position), 4.5), 4.0, "errand")
	var roll := _rng.randf()
	if roll < 0.16:
		return _impulse("WANDER", _near_anchor(npc.global_position, 2.0), 5.0, "rest")
	if roll < 0.34:
		return _impulse("WANDER", _near_anchor(_anchor(life.get("social_anchor", life.get("home_anchor", [])), npc.global_position), 9.0), 5.0, "walk")
	if roll > 0.86:
		var friend := _social_target(npc, life)
		if friend != null:
			return _impulse("SOCIAL", friend.global_position, 6.0, "social")
	return {}

func on_npc_arrival(npc: NPC, state: int) -> void:
	if npc == null or not _authoritative() or state == NPC.WillState.FLEE:
		return
	var life_key := LivingWorldSystem.canonical_npc_key(npc.npc_name)
	if life_key.is_empty():
		return
	var life: Dictionary = LivingWorldSystem.get_npc_life(npc.npc_name)
	if life.is_empty() or str(life.get("settlement_id", "")).is_empty():
		return
	var needs: Dictionary = life.get("needs", {})
	var activity := str(npc.resident_activity)
	match activity:
		"eat":
			var household_id := str(life.get("household", ""))
			var household: Dictionary = LivingWorldSystem.households.get(household_id, {})
			var reserve := float(household.get("food_reserve", 0.0))
			if reserve >= 1.0:
				household["food_reserve"] = reserve - 1.0
				needs["hunger"] = maxf(0.0, float(needs.get("hunger", 0.0)) - 46.0)
				needs["comfort"] = minf(100.0, float(needs.get("comfort", 60.0)) + 5.0)
			else:
				needs["hunger"] = maxf(0.0, float(needs.get("hunger", 0.0)) - 18.0)
				needs["comfort"] = maxf(0.0, float(needs.get("comfort", 60.0)) - 8.0)
				_add_memory(life, "The household pantry was empty at mealtime.", "hardship", 2)
			if not household_id.is_empty():
				LivingWorldSystem.households[household_id] = household
		"rest":
			needs["energy"] = minf(100.0, float(needs.get("energy", 100.0)) + 32.0)
			needs["comfort"] = minf(100.0, float(needs.get("comfort", 60.0)) + 8.0)
		"shelter":
			needs["safety"] = minf(100.0, float(needs.get("safety", 100.0)) + 14.0)
			needs["comfort"] = minf(100.0, float(needs.get("comfort", 60.0)) + 10.0)
		"social":
			needs["social"] = maxf(0.0, float(needs.get("social", 0.0)) - 40.0)
			_socialize(npc, life)
		"work":
			life["work_experience"] = float(life.get("work_experience", 0.0)) + 0.03
			var worker_household: Dictionary = LivingWorldSystem.households.get(str(life.get("household", "")), {})
			if not worker_household.is_empty():
				worker_household["wealth"] = float(worker_household.get("wealth", 0.0)) + 0.08
				LivingWorldSystem.households[str(life["household"])] = worker_household
	life["needs"] = needs
	life["last_activity"] = activity
	LivingWorldSystem.npc_lives[life_key] = life
	npc.resident_activity = ""
	npc.set_meta("resident_record", life.duplicate(true))
	_dirty = true
	resident_changed.emit(npc.npc_name, life.duplicate(true))

func resident_say(npc: NPC, line: String, duration: float = 3.2) -> void:
	if npc == null:
		return
	npc.show_resident_bubble(line, duration)

func get_settlement_population(settlement_id: String) -> int:
	var population := 0
	for resident_name in LivingWorldSystem.npc_lives.keys():
		var life: Dictionary = LivingWorldSystem.npc_lives[resident_name]
		if bool(life.get("alive", true)) and str(life.get("settlement_id", "")) == settlement_id and str(life.get("location_state", "home")) != "on_expedition":
			population += 1
	return population

func get_settlement_residents(settlement_id: String) -> Array[Dictionary]:
	var residents: Array[Dictionary] = []
	for resident_name in LivingWorldSystem.npc_lives.keys():
		var life: Dictionary = LivingWorldSystem.npc_lives[resident_name]
		if bool(life.get("alive", true)) and str(life.get("settlement_id", "")) == settlement_id:
			residents.append(life.duplicate(true))
	return residents

func get_resident_report(resident_name: String) -> Dictionary:
	var life: Dictionary = LivingWorldSystem.get_npc_life(resident_name).duplicate(true)
	if life.is_empty():
		return {}
	var canonical_id := str(life.get("npc_id", ""))
	var canonical_key := LivingWorldSystem.canonical_npc_key(resident_name)
	var actor_count := 0
	for actor in get_tree().get_nodes_in_group("npc"):
		var actor_id := str(actor.get_meta("npc_id", ""))
		if actor_id.is_empty(): actor_id = str(actor.get("npc_id"))
		var matches := false
		if not canonical_id.is_empty() and not actor_id.is_empty():
			matches = actor_id == canonical_id
		else:
			var actor_name := str(actor.get("npc_name"))
			matches = actor_name == resident_name or actor_name == canonical_key or actor_name == str(life.get("name", canonical_key))
		if matches:
			actor_count += 1
	life["loaded_actor_count"] = actor_count
	return life

func _reconcile_all() -> void:
	if not _authoritative():
		return
	for settlement_variant in PlayerBusinessSystem.settlements:
		var settlement: Dictionary = settlement_variant
		_reconcile_settlement(settlement)

func _reconcile_settlement(settlement: Dictionary) -> void:
	var settlement_id := str(settlement.get("id", ""))
	if settlement_id.is_empty():
		return
	var desired := _desired_population(settlement)
	var residents := get_settlement_residents(settlement_id)
	var changed := false
	if residents.size() < desired:
		var used_indexes: Dictionary = {}
		for life in residents:
			used_indexes[int(life.get("resident_index", -1))] = true
		for index in range(IDENTITIES.size()):
			if get_settlement_population(settlement_id) >= desired:
				break
			if used_indexes.has(index):
				continue
			_create_resident(settlement, index)
			used_indexes[index] = true
			changed = true
	var catalog := _building_catalog(settlement)
	for resident_name in LivingWorldSystem.npc_lives.keys():
		var life: Dictionary = LivingWorldSystem.npc_lives[resident_name]
		if str(life.get("settlement_id", "")) != settlement_id or not bool(life.get("alive", true)):
			continue
		var before := life.duplicate(true)
		_assign_places(life, settlement, catalog)
		LivingWorldSystem.npc_lives[resident_name] = life
		changed = changed or life != before
		var canonical_id := str(life.get("npc_id", ""))
		for actor in get_tree().get_nodes_in_group("npc"):
			var actor_id := str(actor.get_meta("npc_id", ""))
			if actor_id.is_empty(): actor_id = str(actor.get("npc_id"))
			var matches := not canonical_id.is_empty() and not actor_id.is_empty() and actor_id == canonical_id
			if canonical_id.is_empty() or actor_id.is_empty():
				matches = str(actor.get("npc_name")) == str(life.get("name", resident_name))
			if matches and actor is NPC:
				configure_npc(actor as NPC, life)
				break
	_ensure_households(settlement_id)
	_policy_snapshots[settlement_id] = _policy_snapshot(settlement)
	if changed:
		_dirty = true

func _desired_population(settlement: Dictionary) -> int:
	var structures := maxi(1, int(settlement.get("structures", 1)))
	return clampi(BASE_POPULATION + int(floor(float(structures - 1) / 2.0)), BASE_POPULATION, MAX_POPULATION)

func _create_resident(settlement: Dictionary, index: int) -> void:
	var identity: Dictionary = IDENTITIES[index]
	var resident_name := _unique_name(str(identity.name))
	var role := str(identity.role)
	var is_child := role == "child"
	var center := _settlement_position(settlement)
	var angle := float(index) * 2.39996
	var radius := 5.0 + float(index % 4) * 2.1
	var home := center + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	home.y = GameManager.ground_height(home.x, home.z)
	LivingWorldSystem.register_npc(resident_name, role, home, is_child)
	var world_day := int(LivingWorldSystem.get_world_day())
	var life: Dictionary = LivingWorldSystem.get_npc_life(resident_name).duplicate(true)
	life["age_days"] = (9 + index % 6) * 365 if is_child else (64 * 365 if role == "elder" else (22 + index * 3) * 365)
	life["born_day"] = world_day - int(life.get("age_days", 0))
	life["settlement_id"] = str(settlement.get("id", ""))
	life["resident_index"] = index
	life["resident_version"] = 1
	life["generated"] = true
	life["mobile"] = false
	life["location_state"] = "home"
	life["traits"] = Array(identity.get("traits", [])).duplicate()
	life["needs"] = _default_needs(role, index)
	life["relationships"] = {}
	life["memories"] = []
	life["routine_seed"] = absi(resident_name.hash())
	life["mood"] = 72.0
	life["current_activity"] = "settling in"
	life["profession_chosen"] = not is_child and role != "villager"
	life["home"] = [home.x, home.y, home.z]
	LivingWorldSystem.npc_lives[resident_name] = life

func _unique_name(base: String) -> String:
	if not LivingWorldSystem.npc_lives.has(base):
		return base
	var surnames := ["Alder", "Briar", "Clay", "Dale", "Ember", "Fen", "Grove", "Heath"]
	var suffix := absi(base.hash()) % surnames.size()
	var candidate: String = base.split(" ")[0] + " " + str(surnames[suffix])
	while LivingWorldSystem.npc_lives.has(candidate):
		suffix = (suffix + 1) % surnames.size()
		candidate = base.split(" ")[0] + " " + str(surnames[suffix])
	return candidate

func _default_needs(role: String, index: int) -> Dictionary:
	return {
		"hunger": 18.0 + float(index % 4) * 5.0,
		"energy": 82.0 if role != "child" else 94.0,
		"social": 20.0 + float(index % 5) * 6.0,
		"safety": 92.0,
		"comfort": 68.0,
	}

func _assign_places(life: Dictionary, settlement: Dictionary, catalog: Array[Dictionary]) -> void:
	var index := int(life.get("resident_index", 0))
	var homes: Array[Dictionary] = []
	var workplaces: Array[Dictionary] = []
	var meals: Array[Dictionary] = []
	var socials: Array[Dictionary] = []
	var shelters: Array[Dictionary] = []
	for entry in catalog:
		match str(entry.get("piece", "")):
			"small_house":
				homes.append(entry)
				shelters.append(entry)
			"market_stall", "campfire":
				socials.append(entry)
				meals.append(entry)
			"settlement_hall", "workshop", "bakery":
				shelters.append(entry)
			"workshop", "bakery", "farm_plot", "barn":
				workplaces.append(entry)
	if meals.is_empty():
		meals = socials.duplicate()
	if meals.is_empty():
		meals = shelters.duplicate()
	if socials.is_empty():
		socials = shelters.duplicate()
	if homes.is_empty():
		homes = shelters.duplicate()
	var home := _pick_anchor(homes, _home_slot(index), settlement, Vector3(5.0, 0.0, 4.0))
	var role := str(life.get("role", "villager"))
	var work := _pick_anchor(workplaces, index, settlement, Vector3(0.0, 0.0, 7.0))
	var kinds: Array = ROLE_WORK_KINDS.get(role, ["settlement_hall"])
	for kind in kinds:
		var matches: Array[Dictionary] = []
		for entry in catalog:
			if str(entry.get("piece", "")) == str(kind):
				matches.append(entry)
		if not matches.is_empty():
			work = _pick_anchor(matches, index, settlement, Vector3(0.0, 0.0, 6.0))
			break
	var meal := _pick_anchor(meals, index, settlement, Vector3(-5.0, 0.0, 1.0))
	var social := _pick_anchor(socials, index, settlement, Vector3(6.0, 0.0, 2.0))
	var shelter := _pick_anchor(shelters, index, settlement, Vector3(0.0, 0.0, -2.8))
	life["home_building_id"] = str(home.get("building_id", ""))
	life["workplace_building_id"] = str(work.get("building_id", ""))
	life["home_anchor"] = _vector_array(home.get("position", _settlement_position(settlement)))
	life["work_anchor"] = _vector_array(work.get("position", _settlement_position(settlement)))
	life["meal_anchor"] = _vector_array(meal.get("position", social.get("position", _settlement_position(settlement))))
	life["social_anchor"] = _vector_array(social.get("position", _settlement_position(settlement)))
	life["shelter_anchor"] = _vector_array(shelter.get("position", home.get("position", _settlement_position(settlement))))
	life["home"] = life["home_anchor"].duplicate()

func _building_catalog(settlement: Dictionary) -> Array[Dictionary]:
	var catalog: Array[Dictionary] = []
	var settlement_id := str(settlement.get("id", ""))
	var center := _settlement_position(settlement)
	var radius := float(settlement.get("radius", 55.0)) + 12.0
	for body in get_tree().get_nodes_in_group("player_built"):
		if not (body is Node3D) or str(body.get_meta("settlement_id", "")) != settlement_id:
			continue
		var node := body as Node3D
		if node.global_position.distance_to(center) > radius:
			continue
		var piece := str(node.get_meta("piece", str(node.name).replace("PlayerBuilt_", "").split("_")[0]))
		var offset := Vector3(0.0, 0.0, -3.0)
		if piece == "settlement_hall":
			offset = Vector3(0.0, 0.0, -6.5)
		elif piece == "market_stall":
			offset = Vector3(0.0, 0.0, -2.2)
		elif piece == "campfire":
			offset = Vector3(0.0, 0.0, 2.0)
		elif piece == "farm_plot":
			offset = Vector3(0.0, 0.0, 1.8)
		var anchor_position := node.global_position + node.global_transform.basis * offset
		catalog.append({"piece": piece, "building_id": str(node.get_meta("building_id", "")), "position": anchor_position})
	for plot in FarmingSystem.plots:
		if str(plot.get("settlement_id", "")) != settlement_id:
			continue
		var plot_position := Vector3(float(plot.get("x", center.x)), float(plot.get("y", center.y)), float(plot.get("z", center.z)))
		if plot_position.distance_to(center) > radius:
			continue
		catalog.append({"piece": "farm_plot", "building_id": str(plot.get("building_id", "")), "position": plot_position + Vector3(0.0, 0.0, 1.8)})
	catalog.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("building_id", "")) < str(b.get("building_id", ""))
	)
	return catalog

func _pick_anchor(entries: Array[Dictionary], index: int, settlement: Dictionary, fallback_offset: Vector3) -> Dictionary:
	var angle := float(index) * 2.39996
	if entries.is_empty():
		var center := _settlement_position(settlement)
		var position := center + fallback_offset.rotated(Vector3.UP, angle)
		return {"building_id": "", "position": position}
	var picked: Dictionary = entries[posmod(index, entries.size())].duplicate(true)
	var anchor_position: Vector3 = picked.get("position", _settlement_position(settlement))
	var radius := 1.6 + float(posmod(index, 3)) * 0.55
	picked["position"] = anchor_position + Vector3(cos(angle) * radius, 0.0, sin(angle) * radius)
	return picked

func _home_slot(index: int) -> int:
	if index in [0, 1, 7]:
		return 0
	if index in [3, 8, 11]:
		return 1
	if index >= 4:
		return index - 1
	return 2

func _build_schedule(life: Dictionary, settlement: Dictionary) -> Array:
	var role := str(life.get("role", "villager"))
	var seed := int(life.get("routine_seed", 0))
	var home := _anchor(life.get("home_anchor", []), _settlement_position(settlement))
	var work := _anchor(life.get("work_anchor", []), _settlement_position(settlement))
	var meal := _anchor(life.get("meal_anchor", []), _settlement_position(settlement))
	var social := _anchor(life.get("social_anchor", []), _settlement_position(settlement))
	var wake := _jitter(seed, 1, 5.6, 0.8)
	var sleep := _jitter(seed, 2, 21.2, 0.7)
	var work_start := 7.0
	var work_end := 18.0
	match role:
		"farmer": work_start = 6.2; work_end = 17.8
		"merchant": work_start = 7.8; work_end = 19.0
		"smith", "carpenter", "craftsman": work_start = 7.2; work_end = 18.4
		"guard": work_start = 6.0; work_end = 20.0
		"herbalist": work_start = 7.5; work_end = 17.0
		"elder": work_start = 9.0; work_end = 16.5
		"child": wake = _jitter(seed, 1, 6.8, 0.6); sleep = _jitter(seed, 2, 20.5, 0.5); work_start = 9.0; work_end = 15.5
	work_start += _jitter(seed, 3, 0.0, 0.45)
	work_end += _jitter(seed, 4, 0.0, 0.55)
	var routine: Array = [
		{"h": sleep, "pos": Vector2(home.x, home.z), "sleep": true, "activity": "sleep"},
		{"h": wake, "pos": Vector2(home.x, home.z), "sleep": false, "activity": "morning"},
		{"h": wake + 0.8, "pos": Vector2(meal.x, meal.z), "sleep": false, "activity": "eat"},
		{"h": work_start, "pos": Vector2(work.x, work.z), "sleep": false, "activity": "work"},
		{"h": 12.2 + _jitter(seed, 5, 0.0, 0.4), "pos": Vector2(meal.x, meal.z), "sleep": false, "activity": "eat"},
		{"h": 13.3, "pos": Vector2(work.x, work.z), "sleep": false, "activity": "work"},
		{"h": work_end, "pos": Vector2(social.x, social.z), "sleep": false, "activity": "social"},
		{"h": sleep - 1.0, "pos": Vector2(home.x, home.z), "sleep": false, "activity": "evening"},
	]
	if role == "guard":
		var center := _settlement_position(settlement)
		routine.append({"h": 10.0, "pos": Vector2(center.x + 9.0, center.z + 3.0), "sleep": false, "activity": "patrol"})
		routine.append({"h": 15.5, "pos": Vector2(center.x - 8.0, center.z + 6.0), "sleep": false, "activity": "patrol"})
	if role == "child":
		var center := _settlement_position(settlement)
		routine.append({"h": 16.0, "pos": Vector2(center.x + 5.0, center.z + 2.0), "sleep": false, "activity": "play"})
	routine.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["h"]) < float(b["h"])
	)
	return routine

func _jitter(seed_value: int, salt: int, base: float, spread: float) -> float:
	return base + sin(float(seed_value + salt * 971) * 0.0137) * spread

func _fill_missing_npc_links(existing: Variant, additions: Array) -> Array:
	var result: Array = existing.duplicate() if existing is Array else []
	var identities: Dictionary = {}
	for reference in result:
		var key := LivingWorldSystem.canonical_npc_key(str(reference))
		identities[key if not key.is_empty() else str(reference)] = true
	for reference in additions:
		var key := LivingWorldSystem.canonical_npc_key(str(reference))
		var identity := key if not key.is_empty() else str(reference)
		if identity.is_empty() or identities.has(identity):
			continue
		result.append(reference)
		identities[identity] = true
	return result

func _ensure_households(settlement_id: String) -> void:
	var residents := get_settlement_residents(settlement_id)
	if residents.is_empty():
		return
	var family_groups: Dictionary = {}
	for life in residents:
		var index := int(life.get("resident_index", 0))
		var family_slot := _home_slot(index)
		family_groups[family_slot] = true
	for family_slot in family_groups.keys():
		var household_id := "%s_household_%02d" % [settlement_id, int(family_slot)]
		var members: Array = []
		var children: Array = []
		for life in residents:
			if int(life.get("resident_index", 0)) < 0 or _home_slot(int(life.get("resident_index", 0))) != int(family_slot):
				continue
			var name := str(life.get("name", ""))
			if str(life.get("role", "")) == "child":
				children.append(name)
			else:
				members.append(name)
		if members.is_empty() and children.is_empty():
			continue
		var household: Dictionary = LivingWorldSystem.households.get(household_id, {})
		var home: Array = [0.0, 0.0, 0.0]
		if members.size() > 0:
			home = LivingWorldSystem.get_npc_life(str(members[0])).get("home", home)
		elif children.size() > 0:
			home = LivingWorldSystem.get_npc_life(str(children[0])).get("home", home)
		# Slot reconciliation is additive. Organic genealogy and household links
		# authored by living-world events remain authoritative when non-empty.
		household["members"] = _fill_missing_npc_links(household.get("members", []), members)
		household["children"] = _fill_missing_npc_links(household.get("children", []), children)
		var saved_home: Variant = household.get("home", [])
		if not saved_home is Array or saved_home.size() < 3:
			household["home"] = home.duplicate()
		if str(household.get("household_id", "")).is_empty(): household["household_id"] = household_id
		if str(household.get("family_id", "")).is_empty(): household["family_id"] = household_id
		if str(household.get("region_id", "")).is_empty():
			household["region_id"] = str(LivingWorldSystem.get_npc_life(str((members + children)[0])).get("region_id", ""))
		if not household.has("food_reserve"): household["food_reserve"] = 8.0
		if not household.has("wealth"): household["wealth"] = 6.0
		if not household.has("wellbeing"): household["wellbeing"] = 75.0
		LivingWorldSystem.households[household_id] = household
		for member_name in members:
			var member_key := LivingWorldSystem.canonical_npc_key(str(member_name))
			if member_key.is_empty(): continue
			var life: Dictionary = LivingWorldSystem.npc_lives[member_key]
			if str(life.get("household", "")).is_empty(): life["household"] = household_id
			if str(life.get("family_id", "")).is_empty(): life["family_id"] = household_id
			if str(life.get("partner", "")).is_empty() and members.size() >= 2:
				var member_identity := LivingWorldSystem.canonical_npc_key(str(member_name))
				var first_identity := LivingWorldSystem.canonical_npc_key(str(members[0]))
				var second_identity := LivingWorldSystem.canonical_npc_key(str(members[1]))
				if member_identity == first_identity:
					life["partner"] = str(members[1])
				elif member_identity == second_identity:
					life["partner"] = str(members[0])
			life["children"] = _fill_missing_npc_links(life.get("children", []), children)
			LivingWorldSystem.npc_lives[member_key] = life
		for child_name in children:
			var child_key := LivingWorldSystem.canonical_npc_key(str(child_name))
			if child_key.is_empty(): continue
			var child: Dictionary = LivingWorldSystem.npc_lives[child_key]
			if str(child.get("household", "")).is_empty(): child["household"] = household_id
			if str(child.get("family_id", "")).is_empty(): child["family_id"] = household_id
			# A person has at most two parents. A household slot can also hold an
			# unrelated adult (a grandparent, a lodger), so never append a third
			# parent to a child whose genealogy is already recorded.
			var recorded_parents: Variant = child.get("parents", [])
			if recorded_parents is Array and recorded_parents.size() >= 2:
				child["parents"] = recorded_parents
			else:
				child["parents"] = _fill_missing_npc_links(recorded_parents, members).slice(0, 2)
			LivingWorldSystem.npc_lives[child_key] = child

func _update_all_needs() -> void:
	var reports: Dictionary = {}
	var weather := _weather_kind()
	if weather != _last_weather:
		_last_weather = weather
		if not weather.is_empty() and weather != "clear":
			for resident_name in LivingWorldSystem.npc_lives.keys():
				var weather_life: Dictionary = LivingWorldSystem.npc_lives[resident_name]
				if not str(weather_life.get("settlement_id", "")).is_empty():
					_add_memory(weather_life, "The weather turned %s; plans changed around it." % weather, "weather", 1)
					LivingWorldSystem.npc_lives[resident_name] = weather_life
					_dirty = true
	for resident_name in LivingWorldSystem.npc_lives.keys():
		var life: Dictionary = LivingWorldSystem.npc_lives[resident_name]
		var settlement_id := str(life.get("settlement_id", ""))
		if settlement_id.is_empty() or not bool(life.get("alive", true)):
			continue
		if not reports.has(settlement_id):
			reports[settlement_id] = PlayerBusinessSystem.get_settlement_report(settlement_id)
		var report: Dictionary = reports[settlement_id]
		var settlement := PlayerBusinessSystem.get_settlement(settlement_id)
		var needs: Dictionary = life.get("needs", _default_needs(str(life.get("role", "villager")), 0))
		var activity := str(life.get("current_activity", "walk"))
		var hour := _hour()
		var resting := activity in ["sleep", "rest"]
		var hunger_rate := 0.022 if resting else 0.06
		var season_node: Node = get_tree().get_first_node_in_group("seasons")
		if season_node and str(season_node.current()) == "Winter":
			hunger_rate *= 1.3
		var energy_rate := -0.055 if activity in ["work", "patrol", "play", "errand"] else (-0.018 if not resting else 0.28)
		needs["hunger"] = clampf(float(needs.get("hunger", 0.0)) + hunger_rate * NEED_INTERVAL, 0.0, 100.0)
		needs["energy"] = clampf(float(needs.get("energy", 100.0)) + energy_rate * NEED_INTERVAL, 0.0, 100.0)
		needs["social"] = clampf(float(needs.get("social", 0.0)) + (0.012 if resting else 0.04) * NEED_INTERVAL, 0.0, 100.0)
		var safety_target := clampf(float(report.get("security", 85.0)) - (18.0 if weather == "storm" else (6.0 if weather == "rain" else 0.0)), 0.0, 100.0)
		var comfort_target := 72.0 + (8.0 if bool(report.get("project_complete", false)) else 0.0) - (22.0 if weather in ["storm", "rain"] else 0.0)
		comfort_target -= float(report.get("shortages", []).size()) * 5.0
		if season_node and str(season_node.current()) == "Winter":
			comfort_target -= 8.0
		if str(life.get("home_building_id", "")).is_empty():
			comfort_target -= 12.0
		needs["safety"] = lerpf(float(needs.get("safety", 100.0)), safety_target, 0.05)
		needs["comfort"] = lerpf(float(needs.get("comfort", 60.0)), comfort_target, 0.04)
		var tax := float(settlement.get("tax_rate", 0.1))
		var relationship_average := _relationship_average(life)
		var mood_target := 82.0 - float(needs["hunger"]) * 0.22 - (100.0 - float(needs["energy"])) * 0.14 - (100.0 - float(needs["safety"])) * 0.16 - maxf(0.0, tax - 0.15) * 55.0 + relationship_average * 0.08
		mood_target -= float(report.get("shortages", []).size()) * 4.0
		life["needs"] = needs
		life["mood"] = lerpf(float(life.get("mood", 70.0)), clampf(mood_target, 5.0, 98.0), 0.06)
		life["current_activity"] = _scheduled_activity(life, hour)
		LivingWorldSystem.npc_lives[resident_name] = life
		_dirty = true

func _scheduled_activity(life: Dictionary, hour: float) -> String:
	var role := str(life.get("role", "villager"))
	if hour >= 20.8 or hour < 5.8:
		return "sleep"
	if hour < 7.0:
		return "morning"
	if hour >= 12.0 and hour < 13.3:
		return "eat"
	if role == "guard":
		return "patrol"
	if role == "child":
		return "play" if hour >= 15.5 else "school"
	if role == "elder":
		return "rest" if hour < 9.0 else "social"
	if hour >= 7.0 and hour < (19.0 if role == "merchant" else 18.0):
		return "work"
	return "social"

func _social_target(npc: NPC, life: Dictionary) -> Node3D:
	var relationships: Dictionary = life.get("relationships", {})
	var best: Node3D = null
	var best_score := -INF
	for candidate in get_tree().get_nodes_in_group("npc"):
		if candidate == npc or not (candidate is Node3D) or bool(candidate.get("asleep")):
			continue
		var other := candidate as Node3D
		var distance := npc.global_position.distance_to(other.global_position)
		if distance > 24.0 or distance < 1.2:
			continue
		var other_life: Dictionary = LivingWorldSystem.get_npc_life(str(candidate.get("npc_name")))
		if str(other_life.get("settlement_id", "")) != str(life.get("settlement_id", "")):
			continue
		var score := float(relationships.get(str(candidate.get("npc_name")), 10.0)) + _rng.randf_range(-4.0, 4.0) - distance * 0.5
		if score > best_score:
			best_score = score
			best = other
	return best

func _socialize(npc: NPC, life: Dictionary) -> void:
	var other := _social_target(npc, life)
	if other == null:
		return
	var other_name := str(other.get("npc_name"))
	var life_key := LivingWorldSystem.canonical_npc_key(npc.npc_name)
	var other_key := LivingWorldSystem.canonical_npc_key(other_name)
	if life_key.is_empty() or other_key.is_empty():
		return
	var other_life: Dictionary = LivingWorldSystem.get_npc_life(other_name)
	if other_life.is_empty():
		return
	var relationships: Dictionary = life.get("relationships", {})
	var other_relationships: Dictionary = other_life.get("relationships", {})
	var shared_trait := false
	for resident_trait in life.get("traits", []):
		if resident_trait in other_life.get("traits", []):
			shared_trait = true
			break
	var gain := 3.0 if shared_trait else 1.5
	relationships[other_name] = clampf(float(relationships.get(other_name, 12.0)) + gain, -20.0, 100.0)
	other_relationships[npc.npc_name] = clampf(float(other_relationships.get(npc.npc_name, 12.0)) + gain, -20.0, 100.0)
	life["relationships"] = relationships
	other_life["relationships"] = other_relationships
	_add_memory(life, "Shared a few words with %s." % other_name, "social", 2)
	_add_memory(other_life, "Shared a few words with %s." % npc.npc_name, "social", 2)
	LivingWorldSystem.npc_lives[life_key] = life
	LivingWorldSystem.npc_lives[other_key] = other_life
	var lines := ["Good to see you about.", "How are things at home?", "The market should be busy today.", "Mind the rain if you're heading out."]
	var line: String = lines[_rng.randi() % lines.size()]
	npc.show_resident_bubble(line)
	if other is NPC:
		(other as NPC).show_resident_bubble(["Likewise.", "Busy enough, thank you.", "It has been a good day."][_rng.randi() % 3])

func _relationship_average(life: Dictionary) -> float:
	var relationships: Dictionary = life.get("relationships", {})
	if relationships.is_empty():
		return 0.0
	var total := 0.0
	for value in relationships.values():
		total += float(value)
	return total / float(relationships.size())

func _on_settlement_changed(settlement: Dictionary) -> void:
	var settlement_id := str(settlement.get("id", ""))
	if settlement_id.is_empty() or not _authoritative():
		return
	var previous: Dictionary = _policy_snapshots.get(settlement_id, {})
	var snapshot := _policy_snapshot(settlement)
	_policy_snapshots[settlement_id] = snapshot
	for resident_name in LivingWorldSystem.npc_lives.keys():
		var life: Dictionary = LivingWorldSystem.npc_lives[resident_name]
		if str(life.get("settlement_id", "")) != settlement_id:
			continue
		var old_tax := float(previous.get("tax_rate", -1.0))
		if old_tax >= 0.0 and float(snapshot.tax_rate) > old_tax + 0.025:
			_add_memory(life, "%s raised the tax; coin is tighter at home." % str(settlement.get("name", "The steward")), "policy", 3)
			life["mood"] = maxf(5.0, float(life.get("mood", 70.0)) - 5.0)
		if str(previous.get("production_priority", "")) != str(snapshot.production_priority) and not str(previous.get("production_priority", "")).is_empty():
			_add_memory(life, "The settlement changed its production priority to %s." % str(snapshot.production_priority), "policy", 1)
		if bool(snapshot.project_complete) and not bool(previous.get("project_complete", false)):
			_add_memory(life, "%s was completed; the settlement feels safer and more capable." % str(settlement.get("project", "public work")).replace("_", " "), "civic", 4)
			life["mood"] = minf(98.0, float(life.get("mood", 70.0)) + 6.0)
		LivingWorldSystem.npc_lives[resident_name] = life
		_dirty = true
	call_deferred("_reconcile_settlement", settlement.duplicate(true))

func _policy_snapshot(settlement: Dictionary) -> Dictionary:
	return {"tax_rate": float(settlement.get("tax_rate", 0.1)), "production_priority": str(settlement.get("production_priority", "balanced")), "project_complete": bool(settlement.get("project_complete", false)), "project": str(settlement.get("project", "none"))}

func _add_memory(life: Dictionary, text: String, kind: String, weight: int) -> void:
	var memories: Array = life.get("memories", [])
	var memory := {"text": text, "kind": kind, "day": int(LivingWorldSystem.get_world_day()), "weight": weight}
	for existing in memories:
		if str(existing.get("text", "")) == text and int(existing.get("day", -1)) == int(memory.day):
			return
	memories.append(memory)
	while memories.size() > MEMORY_LIMIT:
		var lowest := 0
		for index in range(1, memories.size()):
			if int(memories[index].get("weight", 1)) < int(memories[lowest].get("weight", 1)):
				lowest = index
		memories.remove_at(lowest)
	life["memories"] = memories

func _resident_barks(life: Dictionary, settlement: Dictionary) -> Array:
	var needs: Dictionary = life.get("needs", {})
	var role := str(life.get("role", "villager"))
	var settlement_name := str(settlement.get("name", "this settlement"))
	var lines: Array = []
	if float(needs.get("hunger", 0.0)) > 65.0:
		lines.append("A hot meal would do me good.")
	if float(needs.get("energy", 100.0)) < 28.0:
		lines.append("My feet need a rest.")
	if float(needs.get("social", 0.0)) > 65.0:
		lines.append("It has been quiet around here.")
	if float(needs.get("safety", 100.0)) < 45.0:
		lines.append("Stay near the hall until this blows over.")
	if _weather_kind() in ["rain", "storm"]:
		lines.append("This weather is no friend to the fields.")
	if float(settlement.get("tax_rate", 0.1)) > 0.2:
		lines.append("The steward's tax reaches every household.")
	var role_lines: Dictionary = {
		"farmer": ["The soil tells you more than any ledger.", "We need dry days for the next harvest."],
		"merchant": ["Fresh goods, fair prices.", "Trade keeps %s alive." % settlement_name],
		"guard": ["Keep your blade sheathed in town.", "I watch the road so others can work."],
		"herbalist": ["There is a remedy in almost every hedgerow.", "Bring me clean water and I will do the rest."],
		"carpenter": ["Measure twice, then cut once.", "A sound frame outlives its maker."],
		"smith": ["Good iron remembers every hammer blow.", "Bring me ore and I will put it to use."],
		"elder": ["I remember when this was all fields.", "Patience builds a town as surely as timber."],
		"child": ["Wait until I grow up!", "I know a secret path by the hall."],
		"villager": ["There is always work that needs doing.", "Home is where the smoke rises."],
	}
	lines.append_array(role_lines.get(role, ["A fine day to be alive."]))
	var memories: Array = life.get("memories", [])
	if not memories.is_empty() and _rng.randf() < 0.25:
		lines.append(str(memories[-1].get("text", "")))
	lines.append("%s will endure." % settlement_name)
	return lines

func _dialogue_lines(life: Dictionary, settlement: Dictionary) -> Array:
	var role := str(life.get("role", "villager"))
	var household := str(life.get("household", "")).replace(settlement.get("id", "") + "_household_", "house ")
	var lines := ["I am %s. I make my home in %s." % [str(life.get("name", "a resident")), str(settlement.get("name", "Hearthstead"))]]
	if not household.is_empty():
		lines.append("My household is part of this place, not just passing through.")
	match role:
		"farmer": lines.append("Give me good soil and I will give you a harvest.")
		"merchant": lines.append("Goods come and go, but reputation stays.")
		"guard": lines.append("The roads are safer when a settlement works together.")
		"child": lines.append("When I grow up, I want to see every road from here.")
		"elder": lines.append("A village is built one ordinary day at a time.")
	lines.append_array(_resident_barks(life, settlement))
	return lines

func _impulse(state: String, target: Vector3, duration: float, activity: String) -> Dictionary:
	return {"state": state, "target": target, "duration": duration, "activity": activity}

func _near_anchor(anchor: Vector3, radius: float) -> Vector3:
	var angle := _rng.randf() * TAU
	var distance := _rng.randf_range(1.5, radius)
	return anchor + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)

func _anchor(value: Variant, fallback: Vector3) -> Vector3:
	if value is Array and value.size() >= 3:
		return Vector3(float(value[0]), float(value[1]), float(value[2]))
	if value is Vector3:
		return value
	return fallback

func _vector_array(value: Variant) -> Array:
	var position := value as Vector3
	return [position.x, position.y, position.z]

func _settlement_position(settlement: Dictionary) -> Vector3:
	return Vector3(float(settlement.get("x", 0.0)), float(settlement.get("y", 0.0)), float(settlement.get("z", 0.0)))

func _weather_kind() -> String:
	var weather := get_tree().get_first_node_in_group("weather")
	return str(weather.get("kind")) if weather != null else "clear"

func _hour() -> float:
	var day := get_tree().get_first_node_in_group("day_night")
	return float(day.get("time_of_day")) * 24.0 if day != null else 10.0

func _request_resident_bodies() -> void:
	LivingWorldSystem.call_deferred("_ensure_living_residents")

func _persist() -> void:
	if not _dirty:
		return
	LivingWorldSystem._save_state()
	_dirty = false
