extends Node

## Persistent consequences shared by the authoritative one-world simulation.
## Stores bounded histories and derived pressures; never replaces character saves.
const SECTION := "world_memory"
const KEY := "history_v1"
const MAX_EVENTS := 160
const MAX_SETTLEMENT_EVENTS := 32
const SAVE_INTERVAL := 8.0

var _state: Dictionary = {}
var _save_clock: float = 0.0
var _economy_clock: float = 45.0
var _loaded: bool = false

func _ready() -> void:
	add_to_group("world_memory")
	_load_state()

func _process(delta: float) -> void:
	if not _loaded:
		_load_state()
		return
	_save_clock -= delta
	_economy_clock -= delta
	if _economy_clock <= 0.0:
		_economy_clock = 45.0
		_refresh_faction_economy()
		_decay_route_danger()
		_decay_hunting_pressure()
		_mark_dirty()
	if _save_clock <= 0.0:
		_save_clock = SAVE_INTERVAL
		_persist()

func _load_state() -> void:
	if WorldDeploymentGuard.production_mode and not MMORPGWorldState.central_hydration_complete:
		return
	var saved: Variant = MMORPGWorldState.get_world_value(SECTION, KEY, {})
	_state = saved.duplicate(true) if saved is Dictionary else {}
	if not _state.has("events") or not (_state["events"] is Array): _state["events"] = []
	if not _state.has("settlements") or not (_state["settlements"] is Dictionary): _state["settlements"] = {}
	if not _state.has("families") or not (_state["families"] is Dictionary): _state["families"] = {}
	if not _state.has("hunting_pressure") or not (_state["hunting_pressure"] is Dictionary): _state["hunting_pressure"] = {}
	if not _state.has("route_danger") or not (_state["route_danger"] is Dictionary): _state["route_danger"] = {}
	if not _state.has("faction_economy") or not (_state["faction_economy"] is Dictionary): _state["faction_economy"] = {}
	_loaded = true

func record_player_action(action: String, detail: String, settlement_id: String = "", weight: int = 1, actor_id: String = "player") -> void:
	if not _can_write(): return
	var event := {"id": "%s:%d:%s" % [actor_id, Time.get_unix_time_from_system(), action], "at": Time.get_unix_time_from_system(), "actor": actor_id, "kind": action, "detail": detail.left(240), "settlement": settlement_id, "weight": clampi(weight, -10, 10)}
	_append_event(event)
	if not settlement_id.is_empty():
		var settlements: Dictionary = _state.get("settlements", {})
		var memory: Dictionary = settlements.get(settlement_id, {"trust": 0, "actions": {}, "history": []})
		var actions: Dictionary = memory.get("actions", {})
		actions[action] = int(actions.get(action, 0)) + maxi(1, abs(weight))
		memory["actions"] = actions
		memory["trust"] = clampi(int(memory.get("trust", 0)) + weight, -100, 100)
		var history: Array = memory.get("history", [])
		history.append(event)
		while history.size() > MAX_SETTLEMENT_EVENTS: history.pop_front()
		memory["history"] = history
		settlements[settlement_id] = memory
		_state["settlements"] = settlements
	_mark_dirty()

func record_family_event(family_id: String, event_kind: String, npc_name: String, region_id: String = "") -> void:
	if not _can_write() or family_id.is_empty(): return
	var families: Dictionary = _state.get("families", {})
	var family: Dictionary = families.get(family_id, {"legacy": 0, "grief": 0, "history": []})
	var history: Array = family.get("history", [])
	var grief := int(family.get("grief", 0))
	if event_kind in ["death", "loss", "widowhood"]:
		grief = mini(100, grief + (20 if event_kind == "death" else 10))
		family["legacy"] = int(family.get("legacy", 0)) + 1
	elif event_kind in ["achievement", "inheritance", "birth"]:
		grief = maxi(0, grief - 5)
		family["legacy"] = int(family.get("legacy", 0)) + 2
	var entry := {"at": Time.get_unix_time_from_system(), "kind": event_kind, "npc": npc_name, "region": region_id, "grief": grief}
	history.append(entry)
	while history.size() > 40: history.pop_front()
	family["history"] = history
	family["grief"] = grief
	families[family_id] = family
	_state["families"] = families
	_append_event({"at": entry["at"], "kind": "family_" + event_kind, "detail": "%s: %s" % [family_id, npc_name], "settlement": region_id})
	if not region_id.is_empty():
		_record_settlement_memory(region_id, "family_" + event_kind, "%s: %s" % [family_id, npc_name], -1 if event_kind == "death" else 1)
	_mark_dirty()

func record_hunting(region_id: String, species: String, amount: int) -> void:
	if not _can_write() or region_id.is_empty(): return
	var pressure: Dictionary = _state.get("hunting_pressure", {})
	var region: Dictionary = pressure.get(region_id, {})
	region[species] = float(region.get(species, 0.0)) + maxi(1, amount)
	pressure[region_id] = region
	_state["hunting_pressure"] = pressure
	record_player_action("hunting", "Hunted %d %s in %s" % [maxi(1, amount), species, region_id], region_id, -1)
	_mark_dirty()

func get_hunting_pressure(region_id: String, species: String) -> float:
	return float(_state.get("hunting_pressure", {}).get(region_id, {}).get(species, 0.0))

func record_route_incident(position: Vector3, severity: float = 1.0) -> void:
	if not _can_write(): return
	var key := _route_cell(position.x, position.z)
	var danger: Dictionary = _state.get("route_danger", {})
	var record: Dictionary = danger.get(key, {"risk": 0.0, "last_incident": 0})
	record["risk"] = minf(100.0, float(record.get("risk", 0.0)) + clampf(severity, 0.1, 25.0) * 12.0)
	record["last_incident"] = Time.get_unix_time_from_system()
	danger[key] = record
	_state["route_danger"] = danger
	var region_id := WorldLifeSimulation.region_id_at(position.x, position.z)
	_append_event({"at": Time.get_unix_time_from_system(), "kind": "road_attack", "detail": "A trade route was attacked near %.0f, %.0f" % [position.x, position.z], "settlement": region_id})
	if not region_id.is_empty(): _record_settlement_memory(region_id, "road_attack", "A merchant caravan was attacked on a nearby road", -2)
	_mark_dirty()

func get_route_danger(x: float, z: float) -> float:
	var total := 0.0
	for ox in range(-1, 2):
		for oz in range(-1, 2):
			total += float(_state.get("route_danger", {}).get(_route_cell(x + float(ox) * 70.0, z + float(oz) * 70.0), {}).get("risk", 0.0))
	return minf(100.0, total / 2.5)

func get_settlement_memory(settlement_id: String) -> Dictionary:
	return _state.get("settlements", {}).get(settlement_id, {}).duplicate(true)

func get_family_history(family_id: String) -> Dictionary:
	return _state.get("families", {}).get(family_id, {}).duplicate(true)

func get_faction_economic_strength(faction_id: String) -> float:
	return float(_state.get("faction_economy", {}).get(faction_id, 0.0))

func get_recent_history(limit: int = 20) -> Array:
	var events: Array = _state.get("events", []).duplicate(true)
	var start := maxi(0, events.size() - clampi(limit, 1, MAX_EVENTS))
	return events.slice(start)

func record_family_achievement(family_id: String, description: String, region_id: String = "") -> void:
	record_family_event(family_id, "achievement", description, region_id)

func _refresh_faction_economy() -> void:
	if not WorldLifeSimulation._ready_state: return
	var totals: Dictionary = {}
	var claimed_regions: Dictionary = {}
	var sects: Dictionary = WorldLifeSimulation._state.get("sects", {})
	for faction_id_variant in sects.keys():
		var faction_id := str(faction_id_variant)
		var faction: Dictionary = sects[faction_id]
		var region_id := str(faction.get("territory", ""))
		if region_id.is_empty(): continue
		claimed_regions[region_id] = true
		var region: Dictionary = WorldLifeSimulation.get_region_report(region_id)
		var economy: Dictionary = region.get("economy", {})
		var strength := float(faction.get("treasury", 0.0)) * 0.35 + float(faction.get("members", 0)) * 0.5
		for commodity in ["food", "timber", "ore", "tools", "leather"]:
			strength += float(economy.get(commodity, 0.0)) * 1.8
		totals[faction_id] = strength
	for region_id_variant in WorldLifeSimulation._state.get("regions", {}).keys():
		var region_id := str(region_id_variant)
		if claimed_regions.has(region_id): continue
		var region: Dictionary = WorldLifeSimulation.get_region_report(region_id)
		var economy: Dictionary = region.get("economy", {})
		var strength := float(region.get("treasury", 0.0)) * 0.35
		for commodity in ["food", "timber", "ore", "tools", "leather"]:
			strength += float(economy.get(commodity, 0.0)) * 1.8
		totals[region_id] = strength
	_state["faction_economy"] = totals

func _decay_route_danger() -> void:
	var danger: Dictionary = _state.get("route_danger", {}).duplicate(true)
	for key in danger.keys():
		var record: Dictionary = danger[key]
		record["risk"] = maxf(0.0, float(record.get("risk", 0.0)) - 2.0)
		if float(record["risk"]) <= 0.1: danger.erase(key)
		else: danger[key] = record
	_state["route_danger"] = danger

func _decay_hunting_pressure() -> void:
	var pressure: Dictionary = _state.get("hunting_pressure", {}).duplicate(true)
	for region_id in pressure.keys():
		var region: Dictionary = pressure[region_id]
		for species in region.keys():
			region[species] = maxf(0.0, float(region[species]) - 0.5)
			if float(region[species]) <= 0.1: region.erase(species)
		pressure[region_id] = region
	_state["hunting_pressure"] = pressure

func _record_settlement_memory(settlement_id: String, action: String, detail: String, weight: int) -> void:
	var settlements: Dictionary = _state.get("settlements", {})
	var memory: Dictionary = settlements.get(settlement_id, {"trust": 0, "actions": {}, "history": []})
	var actions: Dictionary = memory.get("actions", {})
	actions[action] = int(actions.get(action, 0)) + 1
	memory["actions"] = actions
	memory["trust"] = clampi(int(memory.get("trust", 0)) + weight, -100, 100)
	var history: Array = memory.get("history", [])
	history.append({"at": Time.get_unix_time_from_system(), "kind": action, "detail": detail})
	while history.size() > MAX_SETTLEMENT_EVENTS: history.pop_front()
	memory["history"] = history
	settlements[settlement_id] = memory
	_state["settlements"] = settlements

func _route_cell(x: float, z: float) -> String:
	return "%d:%d" % [floori(x / 70.0), floori(z / 70.0)]

func _append_event(event: Dictionary) -> void:
	var events: Array = _state.get("events", [])
	events.append(event)
	while events.size() > MAX_EVENTS: events.pop_front()
	_state["events"] = events

func _can_write() -> bool:
	return _loaded and (not MMORPGNetwork.is_online() or MMORPGNetwork.is_authority())

func _mark_dirty() -> void:
	_save_clock = minf(_save_clock, 1.0)

func _persist() -> void:
	if not _loaded or not _can_write(): return
	MMORPGWorldState.set_world_value(SECTION, KEY, _state)
