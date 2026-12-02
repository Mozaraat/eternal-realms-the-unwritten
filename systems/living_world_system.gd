extends Node

const WorldOccupancy := preload("res://core/world_occupancy.gd")

signal business_changed(business_id: String, stock: Dictionary)
signal world_event_started(event_id: String, title: String)
signal family_bond_changed(family_id: String, bond: int)

const BUSINESS_SEEDS := {
    "elyndor_market": {"name":"Elyndor General Market", "owner":"Mira", "stock":{"healing_potion":5,"fish_mackerel":8,"leather_strip":4,"wood_log":8,"iron_ore":6,"iron_ingot":3,"cloth_tunic":2,"worn_sickle":2}, "specialty":"provisions"},
    "elyndor_forge": {"name":"Gorrim's Forge", "owner":"Gorrim the Smith", "stock":{"iron_ore":8,"iron_ingot":5,"wood_log":4,"worn_pickaxe":2,"copper_pickaxe":2,"worn_hatchet":2,"copper_axe":1,"iron_pickaxe":1}, "specialty":"metalwork"},
    "spire_apothecary": {"name":"Spire Apothecary", "owner":"Archmage Lira", "stock":{"healing_potion":7,"moonberry_preserve":4,"copper_sickle":2,"iron_sickle":1}, "specialty":"alchemy"}
}
const EVENTS := [
    {"id":"caravan_arrival", "title":"The Merchant Caravan Arrives", "detail":"A guarded caravan has reached Elyndor. Market shelves are being replenished.", "color":Color(0.82,0.62,0.28), "guards":2},
    {"id":"festival", "title":"The Lantern Festival", "detail":"Families gather beneath lanterns while musicians and traders fill the square.", "color":Color(0.95,0.72,0.34), "guards":1},
    {"id":"faction_patrol", "title":"Faction Patrol in the Outskirts", "detail":"A faction patrol is questioning travellers. Your reputation may change their welcome.", "color":Color(0.55,0.68,0.82), "guards":3},
    {"id":"relief_convoy", "title":"A Relief Convoy Needs Help", "detail":"Workers are unloading food and timber for families affected by recent shortages.", "color":Color(0.46,0.78,0.55), "guards":1}
]
var businesses: Dictionary = {}
var family_bonds: Dictionary = {}
var _business_tick := 0.0
var _event_tick := 0.0
var _active_event: Dictionary = {}
var _event_root: Node3D
var _event_remaining := 0.0
var _rng := RandomNumberGenerator.new()
var npc_lives: Dictionary = {}
# Derived lookup caches only. npc_lives remains the sole name-keyed population
# registry so legacy scenes, saves and backend payloads keep their existing shape.
var _npc_id_index: Dictionary = {}
var _npc_name_index: Dictionary = {}
var _identity_index_errors: Array[String] = []
var households: Dictionary = {}
var _last_day_phase := -1.0
var _world_day := 0
var _world_day_from_save := false
var _child_spawn_check := 0.0
var expeditions: Dictionary = {}
var society_history: Array[Dictionary] = []
var _shared_dirty := false
var _shared_change_serial := 0
var _shared_timer := 0.0
var _visit_timer := 0.0
var _last_player_region := ""
var _settlement_visit_days: Dictionary = {}
var _last_world_timestamp := 0
var _backend_revision := 0
var _backend_save_busy := false
const GAME_DAY_SECONDS := 480.0
const ADULT_AGE_DAYS := 18 * 365
const SCHOOL_START_AGE_DAYS := 6 * 365
const RETIREMENT_AGE_DAYS := 68 * 365
const SCHOOL_FOCUS_ROLES := {
    "elyndor_common": "",
    "house_of_blade": "guard",
    "arcane_academy": "scholar",
    "rangers_lodge": "hunter",
    "forge_hall": "smith",
}
const MAX_OFFLINE_DAYS := 3650
# Offline catch-up is simulated at full fidelity only within this wall-clock
# budget; the rest of the absence fast-forwards the calendar. This keeps the
# first frame responsive no matter how stale the saved timestamp is.
const CATCHUP_TIME_BUDGET_MSEC := 1200
const MAX_CATCHUP_SIMULATED_DAYS := 30
const SOCIETY_ENTITY_ID := "5b690461-8f11-0398-deaf-cde5aa1050a1"
const DEFENCE_ROLES := ["guard", "soldier", "ranger", "hunter", "adventurer", "mercenary", "swordsman"]
const NPC_SCENE := preload("res://scenes/npc.tscn")

func _ready() -> void:
    add_to_group("living_world")
    _rng.seed = GameManager.world_seed + 7731
    _restore_state()
    call_deferred("_restore_shared_society")

func _process(delta: float) -> void:
    if GameManager.current_state != GameManager.GameState.PLAYING: return
    if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority(): return
    _business_tick += delta
    _event_tick += delta
    _child_spawn_check += delta
    _shared_timer += delta
    _visit_timer += delta
    _update_world_day()
    if _child_spawn_check >= 18.0:
        _child_spawn_check = 0.0
        _ensure_living_residents()
    if _business_tick >= 90.0:
        _business_tick = 0.0
        _restock_businesses()
    if _visit_timer >= 5.0:
        _visit_timer = 0.0
        _check_player_settlement_visit()
    if _shared_dirty and _shared_timer >= 25.0:
        _shared_timer = 0.0
        _persist_shared_society()
    if _event_remaining > 0.0:
        _event_remaining -= delta
        if _event_remaining <= 0.0: _clear_event()
    if _event_tick >= 145.0 and _active_event.is_empty():
        _event_tick = 0.0
        if _rng.randf() < 0.82: _start_world_event()

func _restore_state() -> void:
    var saved: Variant = PlayerData.stats.get("living_businesses", {})
    businesses = saved.duplicate(true) if saved is Dictionary and not saved.is_empty() else BUSINESS_SEEDS.duplicate(true)
    for id in BUSINESS_SEEDS:
        if not businesses.has(id): businesses[id] = BUSINESS_SEEDS[id].duplicate(true)
        if not businesses[id].has("region_id") or str(businesses[id].get("region_id", "")) == "arcane_spire":
            businesses[id]["region_id"] = "mirrorwater" if id == "spire_apothecary" else "elyndor"
    var bonds: Variant = PlayerData.stats.get("family_bonds", {})
    family_bonds = bonds.duplicate(true) if bonds is Dictionary else {}
    var saved_lives: Variant = PlayerData.stats.get("npc_lives", {})
    npc_lives = saved_lives.duplicate(true) if saved_lives is Dictionary else {}
    var saved_households: Variant = PlayerData.stats.get("npc_households", {})
    households = saved_households.duplicate(true) if saved_households is Dictionary else {}
    var saved_expeditions: Variant = PlayerData.stats.get("npc_expeditions", {})
    expeditions = saved_expeditions.duplicate(true) if saved_expeditions is Dictionary else {}
    var saved_history: Variant = PlayerData.stats.get("npc_society_history", [])
    society_history.clear()
    if saved_history is Array:
        for entry in saved_history:
            if entry is Dictionary: society_history.append(entry.duplicate(true))
    var visits: Variant = PlayerData.stats.get("npc_settlement_visits", {})
    _settlement_visit_days = visits.duplicate(true) if visits is Dictionary else {}
    # A new world begins mid-history rather than at day zero, so the world never
    # looks like it started when the player did. A shared society payload loaded
    # below replaces this with the world's real recorded day.
    _world_day_from_save = PlayerData.stats.has("npc_world_day")
    _world_day = int(PlayerData.stats.get("npc_world_day", Constants.WORLD_EPOCH_DAY))
    _last_world_timestamp = int(PlayerData.stats.get("npc_world_timestamp", Time.get_unix_time_from_system()))
    _migrate_society_identity_records()
    _save_player_snapshot_only()

func refresh_from_player_data() -> void:
    var saved: Variant = PlayerData.stats.get("living_businesses", {})
    if saved is Dictionary and not saved.is_empty():
        businesses = saved.duplicate(true)
    var bonds: Variant = PlayerData.stats.get("family_bonds", {})
    family_bonds = bonds.duplicate(true) if bonds is Dictionary else {}
    var saved_lives: Variant = PlayerData.stats.get("npc_lives", {})
    npc_lives = saved_lives.duplicate(true) if saved_lives is Dictionary else {}
    var saved_households: Variant = PlayerData.stats.get("npc_households", {})
    households = saved_households.duplicate(true) if saved_households is Dictionary else {}
    var saved_expeditions: Variant = PlayerData.stats.get("npc_expeditions", {})
    expeditions = saved_expeditions.duplicate(true) if saved_expeditions is Dictionary else {}
    if PlayerData.stats.has("npc_world_day"):
        _world_day = int(PlayerData.stats["npc_world_day"])
        _world_day_from_save = true
    for id in BUSINESS_SEEDS:
        if not businesses.has(id): businesses[id] = BUSINESS_SEEDS[id].duplicate(true)
        if not businesses[id].has("region_id") or str(businesses[id].get("region_id", "")) == "arcane_spire":
            businesses[id]["region_id"] = "mirrorwater" if id == "spire_apothecary" else "elyndor"
    _migrate_society_identity_records()

func _migrate_society_identity_records() -> void:
    # Additive migration: retain legacy dictionary keys so old NPC scenes,
    # inventory references and backend records continue to resolve. Existing IDs
    # are never rewritten; only missing IDs are derived, in sorted-key order.
    var life_keys: Array = npc_lives.keys()
    life_keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
    var used_ids: Dictionary = {}
    for npc_key in life_keys:
        var life: Dictionary = npc_lives[npc_key]
        var canonical_name := str(life.get("name", npc_key))
        if canonical_name.is_empty(): canonical_name = str(npc_key)
        life["name"] = canonical_name
        if str(life.get("family_id", "")).is_empty():
            life["family_id"] = str(life.get("household", ""))
        if not (life.get("parents", []) is Array): life["parents"] = []
        if not (life.get("children", []) is Array): life["children"] = []
        if not (life.get("inheritance", {}) is Dictionary):
            life["inheritance"] = {"eligible":true,"estate_value":0.0}
        if not life.has("wellbeing"): life["wellbeing"] = 100.0
        var existing_id := str(life.get("npc_id", ""))
        if not existing_id.is_empty(): used_ids[existing_id] = true
        npc_lives[npc_key] = life
    for npc_key in life_keys:
        var life: Dictionary = npc_lives[npc_key]
        if str(life.get("npc_id", "")).is_empty():
            life["npc_id"] = _derive_missing_npc_id(str(life.get("name", npc_key)), str(npc_key), used_ids)
            used_ids[str(life["npc_id"])] = true
            npc_lives[npc_key] = life
    for household_key in households.keys():
        var household: Dictionary = households[household_key]
        if not household.has("food_reserve"): household["food_reserve"] = 8.0
        if not household.has("hardship_days"): household["hardship_days"] = 0
        households[household_key] = household
    var report: Dictionary = _rebuild_npc_identity_index()
    for message: String in report.get("errors", []):
        push_error("[LivingWorldSystem] " + message)

func _derive_missing_npc_id(canonical_name: String, npc_key: String, used_ids: Dictionary) -> String:
    var base := "npc_%s" % str(absi(canonical_name.hash())).pad_zeros(10)
    if not used_ids.has(base): return base
    var suffix := absi(("npc_key:" + npc_key).hash())
    var candidate := "%s_%s" % [base, str(suffix).pad_zeros(10)]
    var serial := 2
    while used_ids.has(candidate):
        candidate = "%s_%s_%d" % [base, str(suffix).pad_zeros(10), serial]
        serial += 1
    return candidate

func _rebuild_npc_identity_index() -> Dictionary:
    _npc_id_index.clear()
    _npc_name_index.clear()
    _identity_index_errors.clear()
    var keys: Array = npc_lives.keys()
    keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
    var id_counts: Dictionary = {}
    var name_counts: Dictionary = {}
    for npc_key in keys:
        var life: Dictionary = npc_lives[npc_key]
        var npc_id := str(life.get("npc_id", ""))
        var canonical_name := str(life.get("name", npc_key))
        if not npc_id.is_empty(): id_counts[npc_id] = int(id_counts.get(npc_id, 0)) + 1
        if not canonical_name.is_empty(): name_counts[canonical_name] = int(name_counts.get(canonical_name, 0)) + 1
    var reported_ids: Dictionary = {}
    var reported_names: Dictionary = {}
    for npc_key in keys:
        var life: Dictionary = npc_lives[npc_key]
        var npc_id := str(life.get("npc_id", ""))
        var canonical_name := str(life.get("name", npc_key))
        if npc_id.is_empty():
            _identity_index_errors.append("NPC record '%s' has no npc_id after migration" % npc_key)
        elif int(id_counts[npc_id]) == 1:
            _npc_id_index[npc_id] = str(npc_key)
        elif not reported_ids.has(npc_id):
            reported_ids[npc_id] = true
            _identity_index_errors.append("duplicate npc_id '%s' is shared by %d records; no canonical record was selected" % [npc_id, int(id_counts[npc_id])])
        if canonical_name.is_empty():
            _identity_index_errors.append("NPC record '%s' has no canonical name" % npc_key)
        elif int(name_counts[canonical_name]) == 1:
            _npc_name_index[canonical_name] = str(npc_key)
        elif not reported_names.has(canonical_name):
            reported_names[canonical_name] = true
            _identity_index_errors.append("duplicate NPC name '%s' is shared by %d records; no canonical record was selected" % [canonical_name, int(name_counts[canonical_name])])
    return {"valid": _identity_index_errors.is_empty(), "errors": _identity_index_errors.duplicate()}

func canonical_npc_key(reference: String) -> String:
    if reference.is_empty(): return ""
    # Exact legacy keys win, preserving direct name-keyed save compatibility.
    if npc_lives.has(reference): return reference
    if _npc_id_index.has(reference): return str(_npc_id_index[reference])
    if _npc_name_index.has(reference): return str(_npc_name_index[reference])
    return ""

func canonical_npc_id(reference: String) -> String:
    var npc_key := canonical_npc_key(reference)
    if npc_key.is_empty(): return ""
    return str(npc_lives.get(npc_key, {}).get("npc_id", ""))

func get_npc_life_by_id(npc_id: String) -> Dictionary:
    if not _npc_id_index.has(npc_id): return {}
    var record: Variant = npc_lives.get(str(_npc_id_index[npc_id]), {})
    return record.duplicate(true) if record is Dictionary else {}

func validate_npc_identity_index() -> Dictionary:
    return _rebuild_npc_identity_index()

func _household_key_for_reference(reference: String) -> String:
    if reference.is_empty(): return ""
    if households.has(reference): return reference
    var keys: Array = households.keys()
    keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
    for household_key in keys:
        if str(households[household_key].get("household_id", "")) == reference: return str(household_key)
    return ""

func validate_npc_references() -> Dictionary:
    var errors: Array[String] = []
    _rebuild_npc_identity_index()
    var keys: Array = npc_lives.keys()
    keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
    for npc_key in keys:
        var life: Dictionary = npc_lives[npc_key]
        var display_name := str(life.get("name", npc_key))
        var partner := str(life.get("partner", ""))
        if not partner.is_empty() and canonical_npc_key(partner).is_empty():
            errors.append("NPC '%s' has unresolved partner '%s'" % [display_name, partner])
        for field in ["parents", "children"]:
            var links: Variant = life.get(field, [])
            if links is Array:
                for link in links:
                    var reference := str(link)
                    if not reference.is_empty() and canonical_npc_key(reference).is_empty():
                        errors.append("NPC '%s' has unresolved %s reference '%s'" % [display_name, field, reference])
        var household_ref := str(life.get("household", ""))
        if not household_ref.is_empty() and _household_key_for_reference(household_ref).is_empty():
            errors.append("NPC '%s' has unresolved household '%s'" % [display_name, household_ref])
        var family_ref := str(life.get("family_id", ""))
        if not family_ref.is_empty() and _household_key_for_reference(family_ref).is_empty() and not family_bonds.has(family_ref):
            errors.append("NPC '%s' has unresolved family link '%s'" % [display_name, family_ref])
    var household_keys: Array = households.keys()
    household_keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
    for household_key in household_keys:
        var household: Dictionary = households[household_key]
        for field in ["members", "children"]:
            var links: Variant = household.get(field, [])
            if links is Array:
                for link in links:
                    var reference := str(link)
                    if not reference.is_empty() and canonical_npc_key(reference).is_empty():
                        errors.append("Household '%s' has unresolved %s reference '%s'" % [household_key, field, reference])
        var family_ref := str(household.get("family_id", ""))
        if not family_ref.is_empty() and not family_bonds.has(family_ref) and _household_key_for_reference(family_ref).is_empty():
            errors.append("Household '%s' has unresolved family link '%s'" % [household_key, family_ref])
    for identity_error in _identity_index_errors:
        errors.append(identity_error)
    return {"valid": errors.is_empty(), "errors": errors}

func _save_state() -> void:
    PlayerData.stats["living_businesses"] = businesses.duplicate(true)
    PlayerData.stats["family_bonds"] = family_bonds.duplicate(true)
    PlayerData.stats["npc_lives"] = npc_lives.duplicate(true)
    PlayerData.stats["npc_households"] = households.duplicate(true)
    PlayerData.stats["npc_expeditions"] = expeditions.duplicate(true)
    PlayerData.stats["npc_society_history"] = society_history.duplicate(true)
    PlayerData.stats["npc_settlement_visits"] = _settlement_visit_days.duplicate(true)
    PlayerData.stats["npc_world_day"] = _world_day
    PlayerData.stats["npc_world_timestamp"] = Time.get_unix_time_from_system()
    _last_world_timestamp = int(PlayerData.stats["npc_world_timestamp"])
    _shared_change_serial += 1
    _shared_dirty = true

func _society_payload() -> Dictionary:
    return {
        "schema_version": 2,
        "world_day": _world_day,
        "saved_at_unix": Time.get_unix_time_from_system(),
        "businesses": businesses.duplicate(true),
        "family_bonds": family_bonds.duplicate(true),
        "npc_lives": npc_lives.duplicate(true),
        "households": households.duplicate(true),
        "expeditions": expeditions.duplicate(true),
        "history": society_history.duplicate(true),
        "settlement_visits": _settlement_visit_days.duplicate(true)
    }

func _apply_society_payload(payload: Dictionary, allow_older_day: bool = false) -> void:
    if int(payload.get("schema_version", 0)) < 1: return
    var saved_day := int(payload.get("world_day", _world_day))
    # The epoch default is not real history: a world that has never recorded a
    # day must still accept the shared society's day, whatever it is.
    if saved_day < _world_day and not allow_older_day and _world_day_from_save: return
    _world_day = saved_day
    _world_day_from_save = true
    _last_world_timestamp = int(payload.get("saved_at_unix", _last_world_timestamp))
    var next_businesses: Variant = payload.get("businesses", {})
    var next_bonds: Variant = payload.get("family_bonds", {})
    var next_lives: Variant = payload.get("npc_lives", {})
    var next_households: Variant = payload.get("households", {})
    var next_expeditions: Variant = payload.get("expeditions", {})
    var next_history: Variant = payload.get("history", [])
    if next_businesses is Dictionary and not next_businesses.is_empty(): businesses = next_businesses.duplicate(true)
    if next_bonds is Dictionary: family_bonds = next_bonds.duplicate(true)
    if next_lives is Dictionary: npc_lives = next_lives.duplicate(true)
    if next_households is Dictionary: households = next_households.duplicate(true)
    if next_expeditions is Dictionary: expeditions = next_expeditions.duplicate(true)
    if next_history is Array:
        society_history.clear()
        for entry in next_history:
            if entry is Dictionary: society_history.append(entry.duplicate(true))
    var visits: Variant = payload.get("settlement_visits", {})
    if visits is Dictionary: _settlement_visit_days = visits.duplicate(true)
    _shared_dirty = false
    _migrate_society_identity_records()
    _save_player_snapshot_only()
    for resident in get_tree().get_nodes_in_group("npc"):
        var resident_life: Dictionary = get_npc_life(str(resident.get("npc_name")))
        if not resident_life.is_empty() and resident.has_method("apply_life_record"):
            resident.apply_life_record(resident_life)

func _save_player_snapshot_only() -> void:
    PlayerData.stats["living_businesses"] = businesses.duplicate(true)
    PlayerData.stats["family_bonds"] = family_bonds.duplicate(true)
    PlayerData.stats["npc_lives"] = npc_lives.duplicate(true)
    PlayerData.stats["npc_households"] = households.duplicate(true)
    PlayerData.stats["npc_expeditions"] = expeditions.duplicate(true)
    PlayerData.stats["npc_society_history"] = society_history.duplicate(true)
    PlayerData.stats["npc_settlement_visits"] = _settlement_visit_days.duplicate(true)
    PlayerData.stats["npc_world_day"] = _world_day

func _restore_shared_society() -> void:
    if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
        return
    if WorldDeploymentGuard.production_mode and MMORPGNetwork.is_authority() and CentralBackend.is_configured():
        var response: Dictionary = await CentralBackend.server_load_region_entities("elyndor")
        if bool(response.get("ok", false)):
            var data: Dictionary = response.get("body", {})
            var rows: Variant = data.get("entities", data.get("items", []))
            if rows is Array:
                for row in rows:
                    if not row is Dictionary: continue
                    if str(row.get("entity_id", "")) == SOCIETY_ENTITY_ID:
                        var state: Variant = row.get("entity_state", {})
                        if state is Dictionary: _apply_society_payload(state, true)
                        _backend_revision = int(row.get("revision", 0))
                        break
    else:
        var shared: Variant = MMORPGWorldState.get_world_value("societies", "npc_lifecycle", {})
        if shared is Dictionary and not shared.is_empty(): _apply_society_payload(shared)
    _catch_up_offline_days()
    _ensure_living_residents()

func _catch_up_offline_days() -> void:
    var now := int(Time.get_unix_time_from_system())
    if _last_world_timestamp <= 0:
        _last_world_timestamp = now
        return
    # A timestamp ahead of the wall clock (clock skew, or a save copied between
    # machines) would otherwise yield a negative span.
    if _last_world_timestamp > now:
        _last_world_timestamp = now
        _save_state()
        return
    var elapsed := now - _last_world_timestamp
    var days := clampi(int(floor(float(elapsed) / GAME_DAY_SECONDS)), 0, MAX_OFFLINE_DAYS)
    if days > 0:
        # A long absence must not be simulated one heavy day at a time inside the
        # first frame. Doing so stalled startup for minutes whenever the shared
        # timestamp went stale, and because the timestamp only advanced after a
        # successful boot, each later launch stalled for even longer.
        var detailed := 0
        var budget_started := Time.get_ticks_msec()
        while detailed < days and detailed < MAX_CATCHUP_SIMULATED_DAYS:
            if Time.get_ticks_msec() - budget_started >= CATCHUP_TIME_BUDGET_MSEC: break
            _world_day += 1
            _advance_households_one_day(false)
            detailed += 1
        if days > detailed:
            _fast_forward_calendar(days - detailed)
        _record_history("world_catchup", "The world continued without you", "%d days of settlement life passed while this world was unattended" % days, "elyndor")
    _last_world_timestamp = now
    _save_state()
    if days > 0:
        # Stamp the fresh timestamp into the shared payload right away so the next
        # launch does not repeat the catch-up from the same stale value.
        _persist_shared_society()

## Ages residents and resolves return travel for calendar days beyond the detailed
## catch-up window, keeping records consistent with the world day without
## re-sampling regional climate, water and markets once per missed day.
func _fast_forward_calendar(extra_days: int) -> void:
    if extra_days <= 0: return
    _world_day += extra_days
    for npc_name in npc_lives.keys():
        var life: Dictionary = npc_lives[npc_name]
        if not bool(life.get("alive", true)): continue
        life["age_days"] = int(life.get("age_days", 0)) + extra_days
        npc_lives[npc_name] = life
    for expedition_id in expeditions.keys():
        var expedition: Dictionary = expeditions[expedition_id]
        expedition["return_day"] = mini(int(expedition.get("return_day", _world_day)), _world_day)
        expeditions[expedition_id] = expedition
    _advance_expeditions_one_day()
    _rebuild_npc_identity_index()

func _persist_shared_society() -> void:
    if not _shared_dirty: return
    var payload := _society_payload()
    var save_serial := _shared_change_serial
    if WorldDeploymentGuard.production_mode:
        if not MMORPGNetwork.is_authority() or not CentralBackend.is_configured() or _backend_save_busy: return
        _backend_save_busy = true
        var result: Dictionary = await CentralBackend.server_save_world_entity(SOCIETY_ENTITY_ID, "npc_society", "elyndor", _backend_revision, payload)
        _backend_save_busy = false
        if bool(result.get("ok", false)):
            var saved_body: Dictionary = result.get("body", {})
            _backend_revision = int(saved_body.get("revision", _backend_revision + 1))
            _shared_dirty = _shared_change_serial != save_serial
        else:
            push_warning("[LivingWorldSystem] Shared society database save failed; changes remain queued for retry.")
    else:
        if MMORPGWorldState.set_world_value("societies", "npc_lifecycle", payload):
            _shared_dirty = _shared_change_serial != save_serial
    if MMORPGNetwork.is_online() and MMORPGNetwork.is_authority():
        rpc("apply_shared_society_snapshot", payload)

@rpc("authority", "call_remote", "reliable")
func apply_shared_society_snapshot(payload: Dictionary) -> void:
    if MMORPGNetwork.is_authority(): return
    _apply_society_payload(payload, true)

func get_business_stock(business_id: String) -> Dictionary:
    return businesses.get(business_id, {}).get("stock", {}).duplicate(true)

func business_id_for_owner(owner_name: String) -> String:
    for id in businesses:
        if str(businesses[id].get("owner", "")) == owner_name:
            return str(id)
    return ""

func mark_business_backend_provisioned(owner_name: String) -> void:
    var business_id := business_id_for_owner(owner_name)
    if business_id.is_empty(): return
    businesses[business_id]["backend_provisioned"] = true
    _save_state()

func get_business_record_for_owner(owner_name: String) -> Dictionary:
    var business_id := business_id_for_owner(owner_name)
    if business_id.is_empty(): return {}
    return businesses[business_id].duplicate(true)

func has_stock(business_id: String, item_id: String, quantity: int = 1) -> bool:
    if business_id == "": return true
    return int(get_business_stock(business_id).get(item_id, 0)) >= quantity

func get_price_multiplier(business_id: String) -> float:
    if business_id == "": return 1.0
    var stock: Dictionary = get_business_stock(business_id)
    var total := 0
    for key in stock: total += int(stock[key])
    if total <= 3: return 1.3
    if total >= 20: return 0.88
    return 1.0

func record_purchase(business_id: String, item_id: String, quantity: int = 1) -> bool:
    if not businesses.has(business_id) or quantity <= 0: return false
    var stock: Dictionary = businesses[business_id].get("stock", {})
    var available := int(stock.get(item_id, 0))
    if available < quantity:
        EventBus.toast.emit("That item is out of stock. Check back after the next caravan.", "warning")
        return false
    stock[item_id] = available - quantity
    businesses[business_id]["stock"] = stock
    _save_state(); business_changed.emit(business_id, stock)
    return true


func record_business_delivery(business_id: String, item_id: String, quantity: int) -> bool:
    if not businesses.has(business_id) or item_id.is_empty() or quantity <= 0:
        return false
    var stock: Dictionary = businesses[business_id].get("stock", {})
    stock[item_id] = int(stock.get(item_id, 0)) + quantity
    businesses[business_id]["stock"] = stock
    businesses[business_id]["last_delivery"] = {"item_id": item_id, "quantity": quantity, "time": Time.get_unix_time_from_system()}
    _save_state()
    business_changed.emit(business_id, stock)
    return true

func register_npc(npc_name: String, role: String, position: Vector3, is_child: bool = false) -> void:
    if npc_name.is_empty(): return
    var record_key := canonical_npc_key(npc_name)
    var record: Dictionary = npc_lives.get(record_key, {}) if not record_key.is_empty() else {}
    if not record.is_empty() and not bool(record.get("alive", true)):
        return
    if record.is_empty():
        record_key = npc_name
        var region_id := WorldLifeSimulation.region_id_at(position.x, position.z)
        if region_id.is_empty(): region_id = "elyndor"
        record = {
            "name":npc_name, "role":role, "age_days":0 if is_child else 9125,
            "partner":"", "household":"", "alive":true, "children":[],
            "home":[position.x, position.y, position.z], "region_id":region_id,
            "adventurer_experience":0, "work_experience":0, "generated":false,
            "born_day":_world_day if is_child else _world_day - 9125,
            "profession_chosen":not is_child and role != "villager"
        }
    else:
        if str(record.get("role", "")) in ["", "villager"] and role != "child":
            record["role"] = role
            if role == "villager": record["profession_chosen"] = false
        var saved_home: Variant = record.get("home", [])
        if not saved_home is Array or saved_home.size() < 3:
            record["home"] = [position.x, position.y, position.z]
        if not record.has("region_id"):
            var region_id := WorldLifeSimulation.region_id_at(position.x, position.z)
            record["region_id"] = region_id if not region_id.is_empty() else "elyndor"
        record["age_days"] = maxi(0, int(record.get("age_days", 0)))
    # Stable identity is derived from the canonical NPC key, not a scene instance.
    # Existing names and records remain valid; legacy records are upgraded in place.
    if str(record.get("npc_id", "")).is_empty():
        var used_ids: Dictionary = {}
        for key in npc_lives.keys():
            var existing_id := str(npc_lives[key].get("npc_id", ""))
            if not existing_id.is_empty(): used_ids[existing_id] = true
        record["npc_id"] = _derive_missing_npc_id(str(record.get("name", record_key)), record_key, used_ids)
    if str(record.get("family_id", "")).is_empty():
        record["family_id"] = str(record.get("household", ""))
    if not record.has("parents"):
        record["parents"] = []
    if not record.has("inheritance"):
        record["inheritance"] = {"eligible": true, "estate_value": 0.0}
    record["last_seen_day"] = _world_day
    npc_lives[record_key] = record
    _rebuild_npc_identity_index()
    _save_state()

func get_npc_life(npc_name_or_id: String) -> Dictionary:
    var record_key := canonical_npc_key(npc_name_or_id)
    if record_key.is_empty(): return {}
    var record: Variant = npc_lives.get(record_key, {})
    return record.duplicate(true) if record is Dictionary else {}

func get_world_day() -> int:
    return _world_day

func count_settlement_residents(settlement_id: String) -> int:
    var population := 0
    for resident_name in npc_lives.keys():
        var life: Dictionary = npc_lives[resident_name]
        if bool(life.get("alive", true)) and str(life.get("settlement_id", "")) == settlement_id and str(life.get("location_state", "home")) != "on_expedition":
            population += 1
    return population

func record_npc_casualty(npc_name: String, cause: String = "combat") -> void:
    if not npc_lives.has(npc_name): return
    var record: Dictionary = npc_lives[npc_name]
    if not bool(record.get("alive", true)): return
    record["alive"] = false
    record["death_day"] = _world_day
    record["death_cause"] = cause
    record["inheritance"] = {"eligible":false,"settled":true,"estate_value":float(record.get("wealth", 0.0)),"settled_day":_world_day}
    npc_lives[npc_name] = record
    _refresh_loaded_npc(npc_name, record)
    var family_id := str(record.get("family_id", record.get("household", "")))
    if not family_id.is_empty():
        change_family_bond(family_id, -18)
        if is_instance_valid(WorldMemorySystem):
            WorldMemorySystem.record_family_event(family_id, "death", npc_name, str(record.get("region_id", "")))
    var partner_name := str(record.get("partner", ""))
    if not partner_name.is_empty() and npc_lives.has(partner_name):
        var surviving_partner: Dictionary = npc_lives[partner_name]
        if bool(surviving_partner.get("alive", true)):
            surviving_partner["partner"] = ""
            npc_lives[partner_name] = surviving_partner
            _record_history("widowhood", "%s is now alone" % partner_name, "%s lost their partner %s" % [partner_name, npc_name], str(surviving_partner.get("region_id", "elyndor")))
    _transfer_business_after_loss(npc_name)
    _record_history("death", "%s has died" % npc_name, "%s died during %s" % [npc_name, cause], str(record.get("region_id", "elyndor")))
    EventBus.activity.emit("%s has died during %s" % [npc_name, cause], "world")
    _save_state()

func _record_history(kind: String, title: String, detail: String, region_id: String) -> void:
    society_history.append({"day":_world_day, "kind":kind, "title":title, "detail":detail, "region_id":region_id})
    while society_history.size() > 80: society_history.pop_front()
    _shared_change_serial += 1
    _shared_dirty = true

func _transfer_business_after_loss(owner_name: String) -> void:
    for business_id in businesses.keys():
        var business: Dictionary = businesses[business_id]
        if str(business.get("owner", "")) != owner_name: continue
        var successor := ""
        var owner_life: Dictionary = npc_lives.get(owner_name, {})
        var household_id := str(owner_life.get("household", ""))
        if households.has(household_id):
            var family: Dictionary = households[household_id]
            var candidates: Array = family.get("members", []) + family.get("children", [])
            for candidate in candidates:
                var life: Dictionary = npc_lives.get(str(candidate), {})
                if str(candidate) != owner_name and bool(life.get("alive", true)) and int(life.get("age_days", 0)) >= ADULT_AGE_DAYS:
                    successor = str(candidate)
                    break
        if successor.is_empty():
            for candidate_name in npc_lives.keys():
                var life: Dictionary = npc_lives[candidate_name]
                if bool(life.get("alive", true)) and str(life.get("region_id", "elyndor")) == str(business.get("region_id", "elyndor")) and str(life.get("role", "")) in ["merchant", "smith", "craftsman"] and str(candidate_name) != owner_name:
                    successor = str(candidate_name)
                    break
        if not successor.is_empty():
            business["owner"] = successor
            business["inherited_day"] = _world_day
            business["closed"] = false
            businesses[business_id] = business
            var successor_life: Dictionary = npc_lives.get(successor, {})
            var specialty := str(business.get("specialty", ""))
            var new_role := "merchant" if specialty in ["provisions", "trade"] else ("smith" if specialty == "metalwork" else "craftsman")
            successor_life["role"] = new_role
            successor_life["profession_chosen"] = true
            npc_lives[successor] = successor_life
            _refresh_loaded_npc(successor, successor_life)
            _record_history("business_inheritance", "%s inherits %s" % [successor, str(business.get("name", business_id))], "%s takes over the business after %s's death" % [successor, owner_name], str(business.get("region_id", "elyndor")))
        else:
            business["closed"] = true
            business["closed_day"] = _world_day
            businesses[business_id] = business
            _record_history("business_closed", "%s closes" % str(business.get("name", business_id)), "No eligible successor remained to operate the business", str(business.get("region_id", "elyndor")))

func _update_world_day() -> void:
    if MMORPGNetwork.is_online() and not multiplayer.is_server(): return
    var day_node := get_tree().get_first_node_in_group("day_night")
    if day_node == null: return
    var phase := float(day_node.get("time_of_day"))
    if _last_day_phase >= 0.0 and phase < _last_day_phase - 0.5:
        _world_day += 1
        _advance_households_one_day()
    _last_day_phase = phase

func _simulate_npc_relationships() -> void:
    if MMORPGNetwork.is_online() and not multiplayer.is_server(): return
    var eligible: Array[String] = []
    for npc_name in npc_lives.keys():
        var life: Dictionary = npc_lives[npc_name]
        if not bool(life.get("alive", true)) or int(life.get("age_days", 0)) < ADULT_AGE_DAYS or not str(life.get("partner", "")).is_empty(): continue
        if str(life.get("role", "")) in ["child", "elder", "" ]: continue
        eligible.append(str(npc_name))
    var relationship_chance := minf(0.008, 0.0018 * float(eligible.size()) / 12.0)
    if eligible.size() < 2 or _rng.randf() > relationship_chance: return
    eligible.shuffle()
    for i in range(eligible.size()):
        var first_name := eligible[i]
        var first: Dictionary = npc_lives[first_name]
        var first_home: Array = first.get("home", [0.0, 0.0, 0.0])
        for j in range(i + 1, eligible.size()):
            var second_name := eligible[j]
            var second: Dictionary = npc_lives[second_name]
            var first_household := str(first.get("household", ""))
            if not first_household.is_empty() and first_household == str(second.get("household", "")): continue
            if str(first.get("region_id", "elyndor")) != str(second.get("region_id", "elyndor")): continue
            if int(second.get("age_days", 0)) >= RETIREMENT_AGE_DAYS: continue
            var second_home: Array = second.get("home", [0.0, 0.0, 0.0])
            if first_home.size() < 3 or second_home.size() < 3: continue
            var distance := Vector2(float(first_home[0]) - float(second_home[0]), float(first_home[2]) - float(second_home[2])).length()
            if distance <= 95.0:
                _form_npc_marriage(first_name, second_name)
                return

func _detach_npc_from_previous_household(npc_name: String) -> void:
    var previous_id := str(npc_lives.get(npc_name, {}).get("household", ""))
    if previous_id.is_empty() or not households.has(previous_id): return
    var previous: Dictionary = households[previous_id]
    var members: Array = previous.get("members", []).duplicate()
    var children: Array = previous.get("children", []).duplicate()
    members.erase(npc_name)
    children.erase(npc_name)
    previous["members"] = members
    previous["children"] = children
    var departed: Array = previous.get("departed_members", []).duplicate()
    if npc_name not in departed: departed.append(npc_name)
    previous["departed_members"] = departed
    households[previous_id] = previous

func _form_npc_marriage(first: String, second: String) -> void:
    var first_key := canonical_npc_key(first)
    var second_key := canonical_npc_key(second)
    if first_key.is_empty() or second_key.is_empty() or first_key == second_key: return
    var first_id := canonical_npc_id(first_key)
    var second_id := canonical_npc_id(second_key)
    if not first_id.is_empty() and first_id == second_id: return
    if not bool(npc_lives[first_key].get("alive", true)) or not bool(npc_lives[second_key].get("alive", true)): return
    if str(npc_lives[first_key].get("partner", "")) != "" or str(npc_lives[second_key].get("partner", "")) != "": return
    var first_name := str(npc_lives[first_key].get("name", first_key))
    var second_name := str(npc_lives[second_key].get("name", second_key))
    _detach_npc_from_previous_household(first_key)
    _detach_npc_from_previous_household(second_key)
    var household_id := "household_%s_%s" % [str(mini(first_key.hash(), second_key.hash())), str(maxi(first_key.hash(), second_key.hash()))]
    npc_lives[first_key]["partner"] = second_name
    npc_lives[second_key]["partner"] = first_name
    npc_lives[first_key]["household"] = household_id
    npc_lives[second_key]["household"] = household_id
    var home: Array = npc_lives[first_key].get("home", [0.0, 0.0, 0.0]).duplicate()
    var region_id := str(npc_lives[first_key].get("region_id", "elyndor"))
    households[household_id] = {"household_id":household_id, "family_id":household_id, "members":[first_name, second_name], "children":[], "formed_day":_world_day, "last_birth_day":_world_day, "home":home, "region_id":region_id, "food_reserve":8.0, "wealth":0.0, "hardship_days":0}
    npc_lives[first_key]["family_id"] = household_id
    npc_lives[second_key]["family_id"] = household_id
    _record_history("marriage", "%s and %s form a household" % [first_name, second_name], "%s and %s have chosen to build a family together" % [first_name, second_name], region_id)
    _save_state()
    EventBus.activity.emit("%s and %s have chosen to marry" % [first_name, second_name], "world")

func _advance_households_one_day(save: bool = true) -> void:
    if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority(): return
    _simulate_household_environment()
    for npc_name in npc_lives.keys():
        var life: Dictionary = npc_lives[npc_name]
        if not bool(life.get("alive", true)): continue
        var previous_age := int(life.get("age_days", 0))
        var age_days := previous_age + 1
        life["age_days"] = age_days
        _update_schooling(str(npc_name), life, age_days)
        if (previous_age < ADULT_AGE_DAYS and age_days >= ADULT_AGE_DAYS) or (age_days >= ADULT_AGE_DAYS and not bool(life.get("profession_chosen", false))):
            _choose_adult_profession(str(npc_name), life)
        elif age_days >= RETIREMENT_AGE_DAYS and str(life.get("role", "")) not in ["elder", "child"] and _rng.randf() < 0.0005:
            var old_role := str(life.get("role", "villager"))
            life["retired_profession"] = old_role
            life["role"] = "elder"
            _record_history("retirement", "%s retires as an elder" % str(npc_name), "%s steps back from %s duties" % [str(npc_name), old_role], str(life.get("region_id", "elyndor")))
            _refresh_loaded_npc(str(npc_name), life)
        if age_days >= 70 * 365:
            var risk := clampf(0.000015 + float(age_days - 70 * 365) / (365.0 * 100000.0), 0.000015, 0.00065)
            if _rng.randf() < risk:
                call_deferred("record_npc_casualty", str(npc_name), "old age")
        npc_lives[npc_name] = life
        if age_days < ADULT_AGE_DAYS and age_days % 90 == 0:
            _refresh_loaded_npc(str(npc_name), life)
    _simulate_npc_relationships()
    for household_id in households.keys():
        var home: Dictionary = households[household_id]
        var members: Array = home.get("members", [])
        if members.size() < 2: continue
        var eligible_parents := 0
        for member in members:
            var parent: Dictionary = npc_lives.get(str(member), {})
            if bool(parent.get("alive", false)) and int(parent.get("age_days", 0)) >= ADULT_AGE_DAYS and int(parent.get("age_days", 0)) <= 45 * 365:
                eligible_parents += 1
        if eligible_parents < 2: continue
        if _world_day - int(home.get("formed_day", _world_day)) < 365: continue
        if _world_day - int(home.get("last_birth_day", -10000)) < 3 * 365: continue
        var region_id := str(home.get("region_id", "elyndor"))
        var region_report := WorldLifeSimulation.get_region_report(region_id)
        var economy: Dictionary = region_report.get("economy", {})
        var food_stock := float(economy.get("food", 20.0))
        var supply := float(region_report.get("settlement_supply", 100.0))
        var fertility_factor := 0.12 if food_stock < 6.0 or supply < 25.0 else (0.55 if food_stock < 18.0 or supply < 55.0 else 1.0)
        var birth_chance := 0.0009 * fertility_factor
        if _rng.randf() > birth_chance: continue
        var children: Array = home.get("children", [])
        var child_number := children.size() + 1
        var child_name := "%s Child %d" % [str(members[0]), child_number]
        children.append(child_name)
        home["children"] = children
        home["last_birth_day"] = _world_day
        households[household_id] = home
        npc_lives[child_name] = {
            "name":child_name, "role":"child", "age_days":0, "partner":"", "household":household_id,
            "alive":true, "children":[], "home":home.get("home", [0.0,0.0,0.0]).duplicate(),
            "region_id":str(home.get("region_id", "elyndor")), "last_seen_day":_world_day,
            "born_day":_world_day, "generated":true, "profession_chosen":false,
            "school_id":"", "school_started_day":-1, "school_focus":"", "school_graduated":false,
            "npc_id":"npc_%s" % str(absi(child_name.hash())).pad_zeros(10),
            "family_id":household_id, "parents":[str(members[0]), str(members[1])],
            "inheritance":{"eligible":true,"estate_value":0.0}
        }
        for parent_name in members:
            var parent_record: Dictionary = npc_lives.get(str(parent_name), {})
            var parent_children: Array = parent_record.get("children", []).duplicate()
            if child_name not in parent_children: parent_children.append(child_name)
            parent_record["children"] = parent_children
            npc_lives[str(parent_name)] = parent_record
        _record_history("birth", "%s is born" % child_name, "%s joins the %s household" % [child_name, household_id], str(home.get("region_id", "elyndor")))
        EventBus.activity.emit("A child has been born into the %s household" % household_id, "world")
    _advance_expeditions_one_day()
    if _world_day > 0 and _world_day % 365 == 0:
        _consider_household_migration()
        _schedule_expedition()
    _rebuild_npc_identity_index()
    if save: _save_state()

# Households consume local provisions and respond to the same regional climate,
# water and food economy as the ecology simulation. This is an abstract offscreen
# model; named residents remain individual persistent records.
func _simulate_household_environment() -> void:
    if not MMORPGNetwork.is_authority(): return
    for household_id in households.keys():
        var household: Dictionary = households[household_id]
        var region_id := str(household.get("region_id", "elyndor"))
        var report := WorldLifeSimulation.get_region_report(region_id)
        if report.is_empty(): continue
        var economy: Dictionary = report.get("economy", {})
        var environment := ClimateSystem.sample_at(WorldLifeSimulation.get_region_center(region_id))
        var region_position := WorldLifeSimulation.get_region_center(region_id)
        var water: Dictionary = HydrologySystem.get_water_state(region_position)
        var moisture := clampf(float(water.get("soil_saturation", 0.25)) * 0.72 + float(environment.get("humidity", 0.5)) * 0.28, 0.0, 1.0)
        var flood_risk := float(water.get("flood_risk", 0.0))
        var members: Array = household.get("members", []) + household.get("children", [])
        var living_count := 0
        for member in members:
            if bool(npc_lives.get(str(member), {}).get("alive", false)): living_count += 1
        if living_count <= 0: continue
        var reserve := float(household.get("food_reserve", 8.0))
        var local_food := float(economy.get("food", 0.0))
        var daily_need := float(living_count) * 0.018
        var local_access := clampf(local_food / 30.0, 0.0, 1.0)
        var harvest_buffer := clampf((moisture - 0.18) * 0.10, 0.0, 0.045)
        reserve = clampf(reserve + harvest_buffer + local_access * 0.025 - daily_need, 0.0, 18.0)
        household["food_reserve"] = reserve
        var hardship := int(household.get("hardship_days", 0))
        hardship = hardship + 1 if reserve < 1.0 or local_food < 4.0 else maxi(0, hardship - 2)
        household["hardship_days"] = hardship
        household["water_stress"] = clampf(1.0 - moisture + flood_risk * 0.6, 0.0, 1.0)
        if hardship == 7:
            _record_history("food_shortage", "%s faces a food shortage" % str(household_id), "Poor harvests and low regional stores are affecting this household", region_id)
        if hardship >= 20:
            for member in members:
                var life: Dictionary = npc_lives.get(str(member), {})
                if not bool(life.get("alive", false)): continue
                life["wellbeing"] = maxf(0.0, float(life.get("wellbeing", 100.0)) - 0.7)
                if float(life["wellbeing"]) <= 15.0 and _rng.randf() < 0.00008:
                    call_deferred("record_npc_casualty", str(member), "prolonged famine")
                npc_lives[str(member)] = life
        else:
            for member in members:
                var life: Dictionary = npc_lives.get(str(member), {})
                if bool(life.get("alive", false)):
                    life["wellbeing"] = minf(100.0, float(life.get("wellbeing", 100.0)) + 0.08)
                    npc_lives[str(member)] = life
        household["last_simulated_day"] = _world_day
        households[household_id] = household
    _simulate_business_supply()

func _simulate_business_supply() -> void:
    var regional_consumption: Dictionary = {}
    var regional_remaining: Dictionary = {}
    for business_id in businesses.keys():
        var business: Dictionary = businesses[business_id]
        if bool(business.get("closed", false)): continue
        var region_id := str(business.get("region_id", "elyndor"))
        var report := WorldLifeSimulation.get_region_report(region_id)
        if report.is_empty(): continue
        if _world_day <= int(business.get("last_supply_day", -1)): continue
        var economy: Dictionary = report.get("economy", {})
        if not regional_remaining.has(region_id):
            regional_remaining[region_id] = economy.duplicate(true)
        var available_goods: Dictionary = regional_remaining[region_id]
        var stock: Dictionary = business.get("stock", {}).duplicate(true)
        var owner := str(business.get("owner", ""))
        var owner_life: Dictionary = npc_lives.get(owner, {})
        var role := str(owner_life.get("role", "merchant"))
        var region_position := WorldLifeSimulation.get_region_center(region_id)
        var climate := ClimateSystem.sample_at(region_position)
        var water: Dictionary = HydrologySystem.get_water_state(region_position)
        var moisture := clampf(float(water.get("soil_saturation", 0.25)) * 0.72 + float(climate.get("humidity", 0.5)) * 0.28, 0.0, 1.0)
        var supply_factor := clampf(0.25 + float(economy.get("food", 0.0)) / 55.0, 0.15, 1.1)
        if role == "farmer": supply_factor *= clampf(0.35 + moisture, 0.25, 1.2)
        for item_id in stock.keys():
            var item := str(item_id)
            var commodity := _commodity_for_business_item(item)
            if commodity.is_empty(): continue
            var reserve := float(available_goods.get(commodity, 0.0))
            var consumed := 0.75 if commodity in ["food", "timber", "ore", "herbs"] else 0.5
            if reserve < consumed: continue
            var restock_chance := clampf(0.08 + supply_factor * 0.22 + reserve / 360.0, 0.05, 0.42)
            if _rng.randf() < restock_chance and int(stock[item]) < 30:
                stock[item] = int(stock[item]) + 1
                available_goods[commodity] = reserve - consumed
                regional_remaining[region_id] = available_goods
                regional_consumption[region_id] = regional_consumption.get(region_id, {})
                var region_costs: Dictionary = regional_consumption[region_id]
                region_costs[commodity] = float(region_costs.get(commodity, 0.0)) + consumed
                regional_consumption[region_id] = region_costs
        business["stock"] = stock
        business["supply_factor"] = snappedf(supply_factor, 0.01)
        business["last_supply_day"] = _world_day
        businesses[business_id] = business
    # Charge the regional market once per commodity after all shops have been
    # considered; this prevents duplicate restocks from overspending the same snapshot.
    for region_id in regional_consumption.keys():
        var costs: Dictionary = regional_consumption[region_id]
        for commodity in costs.keys():
            WorldLifeSimulation.record_market_sale(str(region_id), str(commodity), float(costs[commodity]))

func _commodity_for_business_item(item_id: String) -> String:
    var item := item_id.to_lower()
    if item.contains("wheat") or item.contains("fish") or item.contains("berry") or item.contains("grain") or item.contains("food"):
        return "food"
    if item.contains("wood") or item.contains("timber"):
        return "timber"
    if item.contains("iron_ore") or item.contains("ore"):
        return "ore"
    if item.contains("ingot") or item.contains("tool"):
        return "tools"
    if item.contains("leather") or item.contains("hide"):
        return "leather"
    if item.contains("potion") or item.contains("medicine"):
        return "medicine" if item.contains("potion") else "herbs"
    if item.contains("herb") or item.contains("moonberry"):
        return "herbs"
    return ""

func _update_schooling(npc_name: String, life: Dictionary, age_days: int) -> void:
    if age_days >= SCHOOL_START_AGE_DAYS and age_days < ADULT_AGE_DAYS and str(life.get("school_id", "")) == "":
        var school_id := _assign_school_for_child(npc_name, life)
        life["school_id"] = school_id
        life["school_started_day"] = _world_day
        life["school_focus"] = str(SCHOOL_FOCUS_ROLES.get(school_id, ""))
        _record_history("school", "%s begins school" % npc_name,
            "%s enrols at %s" % [npc_name, _school_name(school_id)], str(life.get("region_id", "elyndor")))
        EventBus.activity.emit("%s has begun lessons at %s" % [npc_name, _school_name(school_id)], "world")
    if age_days >= ADULT_AGE_DAYS and str(life.get("school_id", "")) != "" and not bool(life.get("school_graduated", false)):
        life["school_graduated"] = true
        life["graduated_day"] = _world_day
        var school_id := str(life.get("school_id", ""))
        _record_history("graduation", "%s graduates from %s" % [npc_name, _school_name(school_id)],
            "%s completes their schooling and enters adult life" % npc_name, str(life.get("region_id", "elyndor")))
        EventBus.activity.emit("%s has graduated from %s" % [npc_name, _school_name(school_id)], "world")

func _assign_school_for_child(npc_name: String, life: Dictionary) -> String:
    var ids := ["elyndor_common", "house_of_blade", "arcane_academy", "rangers_lodge", "forge_hall"]
    var weights := [0.55, 0.14, 0.08, 0.13, 0.10]
    var household_id := str(life.get("household", ""))
    var parent_role := ""
    if households.has(household_id):
        var members: Array = households[household_id].get("members", [])
        if not members.is_empty():
            parent_role = str(npc_lives.get(str(members[0]), {}).get("role", ""))
    match parent_role:
        "smith", "craftsman":
            weights[4] += 0.25
        "guard", "soldier":
            weights[1] += 0.20
        "hunter", "ranger":
            weights[3] += 0.25
        "scholar", "mage":
            weights[2] += 0.25
        "merchant":
            weights[0] += 0.10
    var total := 0.0
    for weight in weights:
        total += float(weight)
    var roll := _rng.randf() * total
    for i in range(ids.size()):
        roll -= float(weights[i])
        if roll <= 0.0:
            return str(ids[i])
    return "elyndor_common"

func _school_name(school_id: String) -> String:
    return str(SchoolSystem.SCHOOLS.get(school_id, {}).get("name", school_id.capitalize()))

func _choose_adult_profession(npc_name: String, life: Dictionary) -> void:
    var parent_role := ""
    var household_id := str(life.get("household", ""))
    if households.has(household_id):
        var members: Array = households[household_id].get("members", [])
        if not members.is_empty(): parent_role = str(npc_lives.get(str(members[0]), {}).get("role", ""))
    var options := ["farmer", "guard", "hunter", "merchant", "smith", "craftsman", "adventurer", "herbalist", "scholar", "fisher"]
    var weights := [0.16, 0.13, 0.15, 0.10, 0.10, 0.10, 0.12, 0.06, 0.04, 0.04]
    var region_report := WorldLifeSimulation.get_region_report(str(life.get("region_id", "elyndor")))
    var regional_resources: Dictionary = region_report.get("resources", {})
    var regional_economy: Dictionary = region_report.get("economy", {})
    # Scarcity and abundance steer the next generation toward useful local work.
    weights[0] *= 1.0 + clampf((24.0 - float(regional_economy.get("food", 20.0))) / 24.0, -0.4, 1.4)
    weights[2] *= 1.0 + clampf(float(regional_resources.get("herbs", 20.0)) / 60.0, 0.0, 0.8)
    weights[3] *= 1.0 + clampf((18.0 - float(regional_economy.get("food", 20.0))) / 30.0, -0.3, 0.5)
    weights[5] *= 1.0 + clampf(float(regional_resources.get("timber", 20.0)) / 70.0, 0.0, 0.6)
    weights[9] *= 1.0 + clampf(float(regional_resources.get("fish", 20.0)) / 60.0, 0.0, 0.8)
    if parent_role in options:
        var parent_index := options.find(parent_role)
        weights[parent_index] += 0.10
    var school_focus := str(life.get("school_focus", ""))
    if school_focus in options:
        weights[options.find(school_focus)] += 0.22
    var total := 0.0
    for weight in weights: total += float(weight)
    var roll := _rng.randf() * total
    var chosen := "farmer"
    for i in range(options.size()):
        roll -= float(weights[i])
        if roll <= 0.0:
            chosen = str(options[i])
            break
    life["role"] = chosen
    life["profession_chosen"] = true
    life["profession_day"] = _world_day
    life["work_experience"] = float(life.get("work_experience", 0.0)) + 1.0
    life["generated"] = bool(life.get("generated", false))
    var region_id := str(life.get("region_id", "elyndor"))
    npc_lives[npc_name] = life
    _ensure_profession_business(npc_name, chosen, region_id)
    _record_history("profession", "%s becomes a %s" % [npc_name, chosen], "%s reaches adulthood and chooses a life as a %s" % [npc_name, chosen], region_id)
    _refresh_loaded_npc(npc_name, life)
    EventBus.activity.emit("%s has grown up and become a %s" % [npc_name, chosen], "world")

func _ensure_profession_business(npc_name: String, profession: String, region_id: String) -> void:
    if profession not in ["merchant", "smith", "craftsman"]: return
    if not business_id_for_owner(npc_name).is_empty(): return
    var suffix := str(absi(npc_name.hash())).pad_zeros(6)
    var business_id := "resident_%s" % suffix
    var title := "%s's %s" % [npc_name, "Market Stall" if profession == "merchant" else "Workshop"]
    businesses[business_id] = {"name":title, "owner":npc_name, "region_id":region_id, "specialty":"trade" if profession == "merchant" else "craft", "stock":{"wood_log":2,"iron_ingot":1,"healing_potion":1}, "opened_day":_world_day, "closed":false}
    _record_history("business_opened", "%s opens %s" % [npc_name, title], "%s establishes a new local business" % npc_name, region_id)

func _refresh_loaded_npc(npc_name: String, life: Dictionary) -> void:
    var canonical_id := str(life.get("npc_id", ""))
    var canonical_key := canonical_npc_key(npc_name)
    for resident in get_tree().get_nodes_in_group("npc"):
        if not resident.has_method("apply_life_record"): continue
        var resident_id := str(resident.get_meta("npc_id", ""))
        if resident_id.is_empty():
            # Legacy NPC bodies have no npc_id member at all; reading it yields
            # null, which must not become the literal string "<null>" and defeat
            # the name fallback below.
            var resident_id_value: Variant = resident.get("npc_id")
            if resident_id_value != null:
                resident_id = str(resident_id_value)
        var matches := false
        if not canonical_id.is_empty() and not resident_id.is_empty():
            matches = resident_id == canonical_id
        else:
            matches = str(resident.get("npc_name")) == npc_name or (not canonical_key.is_empty() and str(resident.get("npc_name")) == str(npc_lives.get(canonical_key, {}).get("name", canonical_key)))
        if matches:
            if not canonical_id.is_empty(): resident.set_meta("npc_id", canonical_id)
            resident.apply_life_record(life)
            break

func _schedule_expedition() -> void:
    if _rng.randf() > 0.38: return
    var candidates: Array[String] = []
    for npc_name in npc_lives.keys():
        var life: Dictionary = npc_lives[npc_name]
        if not bool(life.get("alive", true)) or int(life.get("age_days", 0)) < ADULT_AGE_DAYS: continue
        if str(life.get("role", "")) not in ["adventurer", "hunter", "ranger", "guard", "soldier"]: continue
        if not str(life.get("expedition_id", "")).is_empty(): continue
        candidates.append(str(npc_name))
    if candidates.is_empty(): return
    candidates.shuffle()
    var origin_region := str(npc_lives[candidates[0]].get("region_id", "elyndor"))
    var regional_candidates: Array[String] = []
    for candidate in candidates:
        if str(npc_lives[candidate].get("region_id", "elyndor")) == origin_region:
            regional_candidates.append(candidate)
    candidates = regional_candidates
    var party_size := mini(candidates.size(), _rng.randi_range(1, 3))
    var party: Array[String] = []
    for i in range(party_size): party.append(candidates[i])
    var neighbors: Array[String] = WorldLifeSimulation.get_region_neighbors(origin_region)
    var destination := origin_region if neighbors.is_empty() else neighbors[_rng.randi_range(0, neighbors.size() - 1)]
    var expedition_id := "exp_%d_%d" % [_world_day, absi(_rng.randi())]
    var duration := _rng.randi_range(4, 12)
    var expedition := {"id":expedition_id, "party":party, "origin":origin_region, "destination":destination, "depart_day":_world_day, "return_day":_world_day + duration, "danger":_rng.randf_range(0.18, 0.72), "status":"travelling"}
    expeditions[expedition_id] = expedition
    for member in party:
        npc_lives[member]["expedition_id"] = expedition_id
        npc_lives[member]["location_state"] = "on_expedition"
        npc_lives[member]["mobile"] = true
        var target: Vector3 = WorldLifeSimulation.get_safe_region_location(destination)
        if target == Vector3.ZERO:
            target = WorldLifeSimulation.get_region_center(destination)
        for resident in get_tree().get_nodes_in_group("npc"):
            if str(resident.get("npc_name")) == member and resident.has_method("begin_expedition_journey"):
                resident.begin_expedition_journey(target)
                break
    _record_history("expedition_departure", "An expedition leaves for %s" % destination, "%s set out from %s towards %s" % [", ".join(party), origin_region, destination], origin_region)
    EventBus.activity.emit("%s have departed on an expedition to %s" % [", ".join(party), destination], "world")

func _advance_expeditions_one_day() -> void:
    for expedition_id in expeditions.keys():
        var expedition: Dictionary = expeditions[expedition_id]
        if int(expedition.get("return_day", 0)) > _world_day: continue
        var party: Array = expedition.get("party", [])
        var destination := str(expedition.get("destination", "unknown"))
        var danger := float(expedition.get("danger", 0.4))
        var alive_count := 0
        var experience_total := 0.0
        for member in party:
            var life: Dictionary = npc_lives.get(str(member), {})
            if bool(life.get("alive", false)):
                alive_count += 1
                experience_total += float(life.get("adventurer_experience", 0.0)) + float(life.get("work_experience", 0.0))
        var success_chance := clampf(0.48 + float(alive_count) * 0.08 + experience_total * 0.012 - danger * 0.48, 0.12, 0.94)
        var success := _rng.randf() < success_chance
        var deaths: Array[String] = []
        for member in party:
            var life: Dictionary = npc_lives.get(str(member), {})
            if not bool(life.get("alive", false)): continue
            var death_chance := danger * (0.23 if not success else 0.035)
            if _rng.randf() < death_chance:
                deaths.append(str(member))
            else:
                life["adventurer_experience"] = float(life.get("adventurer_experience", 0.0)) + (2.0 if success else 0.6)
                life["expedition_id"] = ""
                life["location_state"] = "home"
                life["region_id"] = str(expedition.get("origin", "elyndor"))
                life["mobile"] = true
                npc_lives[str(member)] = life
                var home: Array = life.get("home", [0.0, 0.0, 0.0])
                if home.size() >= 3:
                    var home_pos := Vector3(float(home[0]), float(home[1]), float(home[2]))
                    for resident in get_tree().get_nodes_in_group("npc"):
                        if str(resident.get("npc_name")) == str(member) and resident.has_method("return_from_expedition_journey"):
                            resident.return_from_expedition_journey(home_pos)
                            break
        for dead_member in deaths:
            record_npc_casualty(dead_member, "expedition in %s" % destination)
        if success:
            var region_resource := "ore" if destination in ["ironback", "emberfall", "cinderwake"] else ("herbs" if destination in ["amberleaf", "whispering_woods", "greenveil"] else "food")
            WorldLifeSimulation.record_local_production(destination, region_resource, float(maxi(1, alive_count)) * _rng.randf_range(0.8, 2.2))
        var summary := "The expedition to %s returned successfully" % destination if success else "The expedition to %s suffered a defeat" % destination
        if not deaths.is_empty(): summary += "; %s were lost" % ", ".join(deaths)
        _record_history("expedition_return", summary, summary, str(expedition.get("origin", "elyndor")))
        EventBus.activity.emit(summary, "world")
        expeditions.erase(expedition_id)

func _consider_household_migration() -> void:
    for household_id in households.keys():
        var household: Dictionary = households[household_id]
        var current_region := str(household.get("region_id", "elyndor"))
        var current_report := WorldLifeSimulation.get_region_report(current_region)
        var current_economy: Dictionary = current_report.get("economy", {})
        var current_food := float(current_economy.get("food", 0.0))
        var hardship_days := int(household.get("hardship_days", 0))
        var food_reserve := float(household.get("food_reserve", 8.0))
        var water_stress := float(household.get("water_stress", 0.0))
        var under_pressure := hardship_days >= 10 or food_reserve < 1.5 or current_food < 5.0 or water_stress > 0.82
        if not under_pressure or _rng.randf() > 0.35: continue
        var household_members: Array = household.get("members", []) + household.get("children", [])
        var travelling_member := false
        for member in household_members:
            var member_life: Dictionary = npc_lives.get(str(member), {})
            if not str(member_life.get("expedition_id", "")).is_empty():
                travelling_member = true
                break
        if travelling_member: continue
        var neighbors: Array[String] = WorldLifeSimulation.get_region_neighbors(current_region)
        if neighbors.is_empty(): continue
        var destination := current_region
        var best_score := -INF
        for candidate in neighbors:
            var candidate_report := WorldLifeSimulation.get_region_report(candidate)
            var candidate_economy: Dictionary = candidate_report.get("economy", {})
            var candidate_water: Dictionary = HydrologySystem.get_water_state(WorldLifeSimulation.get_region_center(candidate))
            var score := float(candidate_report.get("settlement_supply", 50.0)) * 0.45
            score += minf(float(candidate_economy.get("food", 0.0)), 40.0) * 0.8
            score += minf(float(candidate_economy.get("medicine", 0.0)), 10.0) * 0.4
            score -= float(candidate_water.get("flood_risk", 0.0)) * 18.0
            if score > best_score:
                best_score = score
                destination = candidate
        if destination == current_region: continue
        var destination_report := WorldLifeSimulation.get_region_report(destination)
        var current_score := float(current_report.get("settlement_supply", 50.0)) * 0.45 + minf(current_food, 40.0) * 0.8
        if best_score < current_score + 8.0: continue
        var center: Vector3 = WorldLifeSimulation.get_safe_region_location(destination)
        if center == Vector3.ZERO: continue
        var members: Array = household_members
        for member in members:
            if not npc_lives.has(str(member)) or not bool(npc_lives[str(member)].get("alive", true)): continue
            var life: Dictionary = npc_lives[str(member)]
            life["region_id"] = destination
            life["home"] = [center.x, center.y, center.z]
            life["location_state"] = "migrating"
            life["mobile"] = true
            npc_lives[str(member)] = life
            for resident in get_tree().get_nodes_in_group("npc"):
                if str(resident.get("npc_name")) == str(member) and resident.has_method("begin_expedition_journey"):
                    resident.begin_migration_journey(center)
                    break
        household["region_id"] = destination
        household["home"] = [center.x, center.y, center.z]
        household["migrated_day"] = _world_day
        households[household_id] = household
        for business_id in businesses.keys():
            var business: Dictionary = businesses[business_id]
            if str(business.get("owner", "")) in members and str(business.get("region_id", current_region)) == current_region:
                business["region_id"] = destination
                business["relocated_day"] = _world_day
                businesses[business_id] = business
                _record_history("business_relocated", "%s moves with its family" % str(business.get("name", business_id)), "The business relocates from %s to %s with its owner" % [current_region, destination], destination)
        _record_history("migration", "%s migrates to %s" % [household_id, destination], "The household leaves %s and settles in %s" % [current_region, destination], destination)
        EventBus.activity.emit("A family has left %s for %s" % [current_region, destination], "world")
        break

func _ensure_living_residents() -> void:
    if MMORPGNetwork.is_online() and not multiplayer.is_server(): return
    var scene := get_tree().current_scene
    if scene == null or WorldOccupancy.inhabitants(get_tree()).is_empty(): return
    var existing_names: Dictionary = {}
    for existing in get_tree().get_nodes_in_group("npc"):
        existing_names[str(existing.get("npc_name"))] = true
    var spawned := 0
    for name_variant in npc_lives.keys():
        var name := str(name_variant)
        var record: Dictionary = npc_lives[name]
        if not bool(record.get("alive", true)): continue
        if not bool(record.get("generated", false)) and not bool(record.get("mobile", false)) and str(record.get("role", "")) != "child": continue
        if str(record.get("location_state", "home")) == "on_expedition": continue
        if existing_names.has(name): continue
        var home: Array = record.get("home", [0.0, 0.0, 0.0])
        if home.size() < 3: continue
        var home_position := Vector3(float(home[0]), float(home[1]), float(home[2]))
        if WorldOccupancy.nearest_inhabitant_distance(get_tree(), home_position) > 220.0: continue
        var resident := NPC_SCENE.instantiate() as NPC
        resident.npc_name = name
        resident.role = str(record.get("role", "villager"))
        resident.set_meta("generated_life_record", true)
        resident.position = home_position + Vector3(_rng.randf_range(-2.5, 2.5), 0.0, _rng.randf_range(-2.5, 2.5))
        scene.add_child(resident)
        existing_names[name] = true
        spawned += 1
        if MMORPGNetwork.is_online() and multiplayer.is_server():
            resident.set_meta("mmo_world_entity_id", "world-npc-%08X" % absi(name.hash()))
            MMORPGNetwork.broadcast_world_npc_spawn(resident)
        if spawned >= 18: break

func _ensure_child_residents() -> void:
    _ensure_living_residents()

func _check_player_settlement_visit() -> void:
    var player: Node3D = GameManager.player
    if player == null: return
    var region_id := WorldLifeSimulation.region_id_at(player.global_position.x, player.global_position.z)
    if region_id == "": return
    if region_id != _last_player_region:
        _last_player_region = region_id
        var last_visit := int(_settlement_visit_days.get(region_id, -1))
        if last_visit >= 0 and _world_day - last_visit >= 30:
            var events: Array[Dictionary] = get_recent_settlement_history(region_id, last_visit)
            var report := get_settlement_report(region_id)
            var elapsed := _world_day - last_visit
            EventBus.activity.emit("%s has changed during your absence (%d world days). Population: %d; defenders: %d; families: %d; businesses: %d; expeditions away: %d." % [str(report.get("name", region_id)), elapsed, int(report.get("population", 0)), int(report.get("defenders", 0)), int(report.get("families", 0)), int(report.get("businesses", 0)), int(report.get("active_expeditions", 0))], "world")
            for i in range(mini(3, events.size())):
                EventBus.activity.emit(str(events[i].get("title", "Settlement changed")), "world")
            EventBus.toast.emit("The settlement has changed while you were away", "info")
        _settlement_visit_days[region_id] = _world_day
        _save_state()

func complete_npc_migration(npc_name: String) -> void:
    if not npc_lives.has(npc_name): return
    var life: Dictionary = npc_lives[npc_name]
    life["location_state"] = "home"
    var position: Vector3 = Vector3.ZERO
    for resident in get_tree().get_nodes_in_group("npc"):
        if str(resident.get("npc_name")) == npc_name and resident is Node3D:
            position = (resident as Node3D).global_position
            break
    life["home"] = [position.x, position.y, position.z]
    npc_lives[npc_name] = life
    _save_state()

func get_settlement_report(region_id: String) -> Dictionary:
    var role_counts: Dictionary = {}
    var population := 0
    var defenders := 0
    var family_count := 0
    var active_expeditions := 0
    for npc_name in npc_lives.keys():
        var life: Dictionary = npc_lives[npc_name]
        if not bool(life.get("alive", true)) or str(life.get("region_id", "elyndor")) != region_id: continue
        if str(life.get("location_state", "home")) == "on_expedition": continue
        population += 1
        var role := str(life.get("role", "villager"))
        role_counts[role] = int(role_counts.get(role, 0)) + 1
        if role in DEFENCE_ROLES: defenders += 1
    for expedition_id in expeditions.keys():
        if str(expeditions[expedition_id].get("origin", "elyndor")) == region_id:
            active_expeditions += 1
    for household_id in households.keys():
        var household: Dictionary = households[household_id]
        if str(household.get("region_id", "elyndor")) != region_id: continue
        var living_members := 0
        for member in household.get("members", []) + household.get("children", []):
            if bool(npc_lives.get(str(member), {}).get("alive", false)):
                living_members += 1
        if living_members > 0: family_count += 1
    var business_count := 0
    for business_id in businesses.keys():
        if str(businesses[business_id].get("region_id", "elyndor")) == region_id and not bool(businesses[business_id].get("closed", false)): business_count += 1
    return {"id":region_id, "name":"Elyndor" if region_id == "elyndor" else region_id.replace("_", " ").capitalize(), "population":population, "defenders":defenders, "families":family_count, "businesses":business_count, "active_expeditions":active_expeditions, "professions":role_counts}

func get_recent_settlement_history(region_id: String, after_day: int = -1) -> Array[Dictionary]:
    var result: Array[Dictionary] = []
    for entry in society_history:
        if str(entry.get("region_id", "elyndor")) == region_id and int(entry.get("day", 0)) > after_day:
            result.append(entry.duplicate(true))
    result.reverse()
    return result

func get_family_bond(family_id: String) -> int:
    return int(family_bonds.get(family_id, 0))

func change_family_bond(family_id: String, amount: int) -> void:
    family_bonds[family_id] = clampi(get_family_bond(family_id) + amount, -100, 100)
    _save_state(); family_bond_changed.emit(family_id, get_family_bond(family_id))

func relationship_line(family_id: String) -> String:
    var bond := get_family_bond(family_id)
    if bond >= 40: return "Your household is regarded as a trusted friend of this family."
    if bond <= -25: return "This household remembers your past disagreement and remains guarded."
    return "The family knows your name, but trust is still being earned."

func help_family(family_id: String) -> void:
    change_family_bond(family_id, 5)
    if is_instance_valid(WorldMemorySystem):
        WorldMemorySystem.record_family_achievement(family_id, "The household received help from the player")
        WorldMemorySystem.record_player_action("family_aid", "Helped the %s household" % family_id, "", 2, family_id)
    EventBus.toast.emit("The %s household appreciates your help" % family_id, "success")

func restock_business(business_id: String, amount: int = 1) -> bool:
    if not businesses.has(business_id) or amount <= 0:
        return false
    if WorldDeploymentGuard.production_mode and MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
        return false
    var stock: Dictionary = businesses[business_id].get("stock", {}).duplicate(true)
    for item_id in stock.keys():
        stock[item_id] = mini(30, int(stock[item_id]) + amount)
    businesses[business_id]["stock"] = stock
    _save_state()
    business_changed.emit(business_id, stock)
    return true

func _restock_businesses() -> void:
    if WorldDeploymentGuard.production_mode and MMORPGNetwork.is_online():
        if MMORPGNetwork.is_authority():
            MMORPGNetwork.restock_shared_merchants()
        return
    _simulate_business_supply()
    for id in businesses:
        business_changed.emit(str(id), businesses[id].get("stock", {}))
    _save_state()

func _start_world_event() -> void:
    if get_tree().current_scene == null: return
    _clear_event()
    var event: Dictionary = EVENTS[_rng.randi_range(0, EVENTS.size()-1)].duplicate(true)
    _active_event = event
    _event_remaining = 95.0
    _spawn_event_dressing(event)
    world_event_started.emit(str(event.id), str(event.title))
    EventBus.activity.emit("WORLD EVENT: %s" % event.title, "world")
    EventBus.toast.emit("%s — look for the gathering in Elyndor" % event.title, "info")
    if str(event.id) == "caravan_arrival":
        _restock_businesses()
    elif str(event.id) == "relief_convoy":
        var growth := get_tree().get_first_node_in_group("settlement_growth")
        if growth and growth.has_method("add_progress"): growth.add_progress("elyndor", 10.0, "relief convoy")

func _spawn_event_dressing(event: Dictionary) -> void:
    var scene := get_tree().current_scene
    if scene == null: return
    _event_root = Node3D.new()
    _event_root.name = "VisibleWorldEvent_" + str(event.id)
    _event_root.set_script(preload("res://entities/world_event_visual.gd"))
    scene.add_child(_event_root)
    var center: Vector2 = TerrainNoise.VILLAGE_CENTER
    var ground := GameManager.ground_height(center.x + 17.0, center.y + 8.0)
    _event_root.global_position = Vector3(center.x + 17.0, ground, center.y + 8.0)
    var accent := StandardMaterial3D.new()
    accent.albedo_color = event.color
    accent.metallic = 0.22; accent.roughness = 0.48
    var pole := MeshInstance3D.new(); var pole_mesh := CylinderMesh.new(); pole_mesh.top_radius = 0.045; pole_mesh.bottom_radius = 0.07; pole_mesh.height = 4.2; pole.mesh = pole_mesh
    var wood := StandardMaterial3D.new(); wood.albedo_color = Color(0.24,0.15,0.09); pole.material_override = wood; pole.position.y = 2.1; _event_root.add_child(pole)
    var banner := MeshInstance3D.new(); banner.name = "Banner"; var banner_mesh := BoxMesh.new(); banner_mesh.size = Vector3(1.25,0.85,0.06); banner.mesh = banner_mesh; banner.material_override = accent; banner.position = Vector3(0.62,3.25,0); _event_root.add_child(banner)
    var sign := Label3D.new(); sign.text = str(event.title).to_upper(); sign.font_size = 30; sign.outline_size = 8; sign.position = Vector3(0,4.55,0); sign.modulate = event.color; sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED; _event_root.add_child(sign)
    for i in range(3):
        var crate := MeshInstance3D.new(); var cm := BoxMesh.new(); cm.size = Vector3(0.9,0.75,0.8); crate.mesh = cm; crate.material_override = wood; crate.position = Vector3(-1.6 + float(i)*1.0,0.38,1.0); _event_root.add_child(crate)
    var light := OmniLight3D.new(); light.name = "EventLight"; light.light_color = event.color; light.light_energy = 1.2; light.omni_range = 8.0; light.position = Vector3(0,2.0,1.7); _event_root.add_child(light)
    var npc_scene: PackedScene = load("res://scenes/npc.tscn")
    if npc_scene:
        var count := int(event.get("guards", 1)) + 1
        for i in range(count):
            var npc := npc_scene.instantiate() as NPC
            if npc == null: continue
            npc.npc_name = ("Caravan Guard " if i < int(event.get("guards",1)) else "Travelling Merchant ") + str(i+1)
            npc.role = "guard" if i < int(event.get("guards",1)) else "merchant"
            npc.free_will = true
            npc.position = Vector3(-2.0 + float(i)*1.45, 0.0, 2.4 + float(i%2)*1.0)
            npc.home_center = _event_root.global_position + npc.position
            npc.wander_radius = 3.5
            npc.set_meta("transient_npc", true)
            _event_root.add_child(npc)

func _clear_event() -> void:
    if is_instance_valid(_event_root): _event_root.queue_free()
    _event_root = null
    _active_event.clear()

func get_active_event() -> Dictionary:
    return _active_event.duplicate(true)
