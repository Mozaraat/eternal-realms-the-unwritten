extends Node

# Test-only acceptance harness for the living-world identity/household slice.
# Verifies canonical identity migration, lookup, household reconciliation,
# marriage/birth behavior and society payload round-trip. No implementation
# files are modified. Run through tools/run_gameplay_tests.py:
#   --scene=res://tools/living_world_validation.tscn --expect="LIVING_WORLD_VALIDATION checks="

const SETTLEMENT := "val_settlement"
const BIRTH_HOUSEHOLD := "val_birth_hh"


# Minimal stand-in for a production NPC body: exposes the same members the
# refresh path reads (npc_name, npc_id lookup, apply_life_record) without
# spawning a full character scene in this isolated harness.
class TestActor extends Node3D:
	var npc_name: String = ""
	var role: String = "villager"

	func apply_life_record(record: Dictionary) -> void:
		role = str(record.get("role", role))

var checks := 0
var failures := 0
var failed: Array[String] = []


func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		failed.append(message)


func _ready() -> void:
	if not OS.get_user_data_dir().contains("Gameplay Validation"):
		print("LIVING_WORLD_VALIDATION checks=1 failures=1")
		print("LIVING_WORLD_FAIL must run through tools/run_gameplay_tests.py")
		get_tree().quit(1)
		return
	var rng: RandomNumberGenerator = LivingWorldSystem.get("_rng")
	var snapshot := {
		"lives": LivingWorldSystem.npc_lives.duplicate(true),
		"households": LivingWorldSystem.households.duplicate(true),
		"businesses": LivingWorldSystem.businesses.duplicate(true),
		"bonds": LivingWorldSystem.family_bonds.duplicate(true),
		"history": LivingWorldSystem.society_history.duplicate(true),
		"expeditions": LivingWorldSystem.expeditions.duplicate(true),
		"world_day": int(LivingWorldSystem.get("_world_day")),
		"rng_state": int(rng.state),
		"player_stats": PlayerData.stats.duplicate(true),
	}
	_test_migration()
	_test_lookup()
	_test_duplicate_detection()
	_test_households()
	_test_marriage()
	_test_birth()
	_test_payload()
	_test_refresh()
	LivingWorldSystem.npc_lives = snapshot["lives"]
	LivingWorldSystem.households = snapshot["households"]
	LivingWorldSystem.businesses = snapshot["businesses"]
	LivingWorldSystem.family_bonds = snapshot["bonds"]
	LivingWorldSystem.expeditions = snapshot["expeditions"]
	LivingWorldSystem.society_history.clear()
	for entry in snapshot["history"]:
		LivingWorldSystem.society_history.append(entry)
	LivingWorldSystem.set("_world_day", int(snapshot["world_day"]))
	rng.state = int(snapshot["rng_state"])
	PlayerData.stats = snapshot["player_stats"]
	print("LIVING_WORLD_VALIDATION checks=%d failures=%d" % [checks, failures])
	for message in failed:
		print("LIVING_WORLD_FAIL " + message)
	get_tree().quit(0 if failures == 0 else 1)


func _set_world(lives: Dictionary, households: Dictionary = {}, bonds: Dictionary = {}) -> void:
	LivingWorldSystem.npc_lives = lives
	LivingWorldSystem.households = households
	LivingWorldSystem.family_bonds = bonds
	LivingWorldSystem.businesses = {}
	LivingWorldSystem.expeditions = {}
	LivingWorldSystem.society_history.clear()


func _ids() -> Dictionary:
	var result := {}
	for key in LivingWorldSystem.npc_lives.keys():
		result[str(key)] = str(LivingWorldSystem.npc_lives[key].get("npc_id", ""))
	return result


func _history_contains(kind: String) -> bool:
	for entry in LivingWorldSystem.society_history:
		if str(entry.get("kind", "")) == kind:
			return true
	return false


func _adult(npc_name: String, age_days: int, home: Array) -> Dictionary:
	return {
		"name": npc_name, "role": "farmer", "alive": true, "age_days": age_days,
		"home": home, "region_id": "elyndor", "partner": "", "children": [],
		"parents": [], "household": "", "family_id": "", "profession_chosen": true,
	}


func _test_migration() -> void:
	_set_world({
		"Mira": {"name": "Mira", "role": "merchant", "alive": true, "age_days": 9125, "home": [0.0, 0.0, 0.0], "region_id": "elyndor", "bio": "trader of the square"},
		"Gorrim": {"name": "Gorrim", "role": "smith", "alive": true, "npc_id": "npc_custom_000031", "age_days": 16000, "home": [1.0, 0.0, 1.0], "region_id": "elyndor", "bio": "forge keeper"},
		"Tova": {"name": "Tova", "role": "villager", "alive": true, "age_days": 9000, "home": [2.0, 0.0, 2.0], "region_id": "elyndor", "partner": "", "children": [], "household": "", "family_id": ""},
	})
	LivingWorldSystem.call("_migrate_society_identity_records")
	var mira_id := str(LivingWorldSystem.npc_lives["Mira"].get("npc_id", ""))
	var tova_id := str(LivingWorldSystem.npc_lives["Tova"].get("npc_id", ""))
	check(not mira_id.is_empty() and mira_id.begins_with("npc_"), "legacy record without npc_id receives a derived id (Mira=%s)" % mira_id)
	check(str(LivingWorldSystem.npc_lives["Gorrim"].get("npc_id", "")) == "npc_custom_000031", "existing npc_id is preserved")
	check(not tova_id.is_empty() and tova_id != mira_id, "derived ids are unique per record")
	check(str(LivingWorldSystem.npc_lives["Mira"].get("bio", "")) == "trader of the square", "migration preserves biography fields")
	check(LivingWorldSystem.npc_lives.has("Mira") and LivingWorldSystem.npc_lives.has("Gorrim") and LivingWorldSystem.npc_lives.has("Tova"), "legacy name keys remain the registry keys")
	var expected := "npc_%s" % str(absi("Mira".hash())).pad_zeros(10)
	check(mira_id == expected, "derived id follows the documented deterministic formula")
	var ids_before := _ids()
	LivingWorldSystem.call("_migrate_society_identity_records")
	LivingWorldSystem.call("_migrate_society_identity_records")
	check(_ids() == ids_before, "repeated migration is idempotent (ids unchanged)")
	LivingWorldSystem.npc_lives["Nim"] = {"name": "Nim", "role": "guard", "alive": true, "age_days": 9500, "home": [3.0, 0.0, 3.0], "region_id": "elyndor"}
	LivingWorldSystem.call("_migrate_society_identity_records")
	var ids_after := _ids()
	check(str(ids_after["Mira"]) == mira_id and str(ids_after["Gorrim"]) == "npc_custom_000031", "later migration leaves existing ids untouched")
	check(not str(ids_after["Nim"]).is_empty() and str(ids_after["Nim"]) != mira_id and str(ids_after["Nim"]) != tova_id, "new legacy record receives a unique id")
	print("LIVING_WORLD_ID Mira=%s" % mira_id)
	print("LIVING_WORLD_ID Tova=%s" % tova_id)
	print("LIVING_WORLD_ID Nim=%s" % str(ids_after["Nim"]))


func _test_lookup() -> void:
	var mira_id := str(LivingWorldSystem.npc_lives["Mira"].get("npc_id", ""))
	var by_name: Dictionary = LivingWorldSystem.get_npc_life("Mira")
	var by_id: Dictionary = LivingWorldSystem.get_npc_life_by_id(mira_id)
	check(not by_name.is_empty() and by_name == by_id, "legacy name lookup and canonical id lookup return the same record")
	check(LivingWorldSystem.canonical_npc_key("Mira") == "Mira", "canonical key resolves a legacy name")
	check(LivingWorldSystem.canonical_npc_id("Mira") == mira_id, "canonical id resolves from a legacy name")
	check(str(LivingWorldSystem.get_npc_life("npc_custom_000031").get("name", "")) == "Gorrim", "canonical id lookup finds the record by id")
	LivingWorldSystem.npc_lives["npc_alt_key"] = {"name": "Wren W.", "role": "hunter", "alive": true, "age_days": 9000, "home": [4.0, 0.0, 4.0], "region_id": "elyndor", "npc_id": "npc_alt_000001"}
	LivingWorldSystem.call("_rebuild_npc_identity_index")
	check(LivingWorldSystem.canonical_npc_key("Wren W.") == "npc_alt_key", "canonical lookup resolves a display name whose key differs")
	check(LivingWorldSystem.canonical_npc_id("Wren W.") == "npc_alt_000001", "canonical id resolves through the name index")
	check(LivingWorldSystem.canonical_npc_key("Nobody") == "", "unknown references resolve to empty")
	check(LivingWorldSystem.get_npc_life_by_id("npc_missing").is_empty(), "unknown ids resolve to an empty record")
	var report: Dictionary = LivingWorldSystem.validate_npc_references()
	check(bool(report.get("valid", false)), "reference validation passes for consistent records (%s)" % str(report.get("errors", [])))
	LivingWorldSystem.npc_lives.erase("npc_alt_key")
	LivingWorldSystem.call("_rebuild_npc_identity_index")


func _test_duplicate_detection() -> void:
	_set_world({
		"Dup A": {"name": "Same Name", "role": "villager", "alive": true, "age_days": 9000, "npc_id": "npc_dup_same_01", "bio": "first biography"},
		"Dup B": {"name": "Same Name", "role": "villager", "alive": true, "age_days": 9100, "npc_id": "npc_dup_same_02", "bio": "second biography"},
		"Id One": {"name": "Id One", "role": "villager", "alive": true, "age_days": 9000, "npc_id": "npc_shared_id"},
		"Id Two": {"name": "Id Two", "role": "villager", "alive": true, "age_days": 9000, "npc_id": "npc_shared_id"},
	})
	var report: Dictionary = LivingWorldSystem.validate_npc_identity_index()
	var errors: Array = report.get("errors", [])
	var joined := ""
	for entry in errors:
		joined += str(entry) + " | "
	check(not bool(report.get("valid", true)), "duplicate identities fail index validation")
	check(joined.contains("duplicate NPC name 'Same Name'"), "duplicate names are reported by name")
	check(joined.contains("duplicate npc_id 'npc_shared_id'"), "duplicate ids are reported by id")
	check(LivingWorldSystem.canonical_npc_key("Same Name") == "", "ambiguous duplicate names select no canonical record")
	check(LivingWorldSystem.canonical_npc_key("npc_shared_id") == "" and LivingWorldSystem.get_npc_life_by_id("npc_shared_id").is_empty(), "ambiguous duplicate ids select no canonical record")
	check(str(LivingWorldSystem.npc_lives["Dup A"].get("bio", "")) == "first biography" and str(LivingWorldSystem.npc_lives["Dup B"].get("bio", "")) == "second biography", "duplicate names keep separate biographies")
	check(LivingWorldSystem.npc_lives.size() == 4, "duplicate identities do not merge records")
	var used := {"npc_dup_same_01": true}
	var derived_a := str(LivingWorldSystem.call("_derive_missing_npc_id", "Same Name", "Dup A", used))
	used[derived_a] = true
	var derived_b := str(LivingWorldSystem.call("_derive_missing_npc_id", "Same Name", "Dup B", used))
	check(derived_a != derived_b and not derived_a.is_empty() and not derived_b.is_empty() and not used.has(derived_b), "collision-safe derivation separates identical names")


func _test_households() -> void:
	var base := {
		"Alpha": {"name": "Alpha", "role": "farmer", "alive": true, "age_days": 12000, "settlement_id": SETTLEMENT, "resident_index": 0, "home": [10.0, 0.0, 10.0], "region_id": "elyndor", "partner": "", "children": [], "parents": [], "household": "", "family_id": ""},
		"Beta": {"name": "Beta", "role": "farmer", "alive": true, "age_days": 12500, "settlement_id": SETTLEMENT, "resident_index": 1, "home": [10.0, 0.0, 10.0], "region_id": "elyndor", "partner": "", "children": [], "parents": [], "household": "", "family_id": ""},
		"Kid": {"name": "Kid", "role": "child", "alive": true, "age_days": 900, "settlement_id": SETTLEMENT, "resident_index": 7, "home": [10.0, 0.0, 10.0], "region_id": "elyndor", "partner": "", "children": [], "parents": [], "household": "", "family_id": ""},
	}
	_set_world(base)
	LivingWorldSystem.call("_migrate_society_identity_records")
	var rls := ResidentLifeSystem.new()
	rls.call("_ensure_households", SETTLEMENT)
	var key := SETTLEMENT + "_household_00"
	var hh: Dictionary = LivingWorldSystem.households.get(key, {})
	check(not hh.is_empty(), "slot reconciliation creates a household record")
	check(hh.get("members", []).has("Alpha") and hh.get("members", []).has("Beta"), "household members are filled from slots")
	check(hh.get("children", []).has("Kid"), "household children are filled from slots")
	check(str(LivingWorldSystem.npc_lives["Alpha"].get("partner", "")) == "Beta" and str(LivingWorldSystem.npc_lives["Beta"].get("partner", "")) == "Alpha", "missing partner links are filled")
	check(LivingWorldSystem.npc_lives["Kid"].get("parents", []).has("Alpha") and LivingWorldSystem.npc_lives["Kid"].get("parents", []).has("Beta"), "missing parent links are filled")
	check(str(LivingWorldSystem.npc_lives["Kid"].get("household", "")) == key, "child household membership is set when absent")
	var members_before: Array = hh.get("members", []).duplicate()
	var children_before: Array = hh.get("children", []).duplicate()
	rls.call("_ensure_households", SETTLEMENT)
	var hh2: Dictionary = LivingWorldSystem.households[key]
	check(hh2.get("members", []) == members_before and hh2.get("children", []) == children_before, "repeated reconciliation adds no duplicate links")

	# Preservation: organic links must survive slot reconciliation.
	var organic := {
		"Alpha": {"name": "Alpha", "role": "farmer", "alive": true, "age_days": 12000, "settlement_id": SETTLEMENT, "resident_index": 0, "home": [10.0, 0.0, 10.0], "region_id": "elyndor", "partner": "Gamma", "children": ["Kid"], "parents": [], "household": "organic_hh", "family_id": "organic_hh"},
		"Gamma": {"name": "Gamma", "role": "farmer", "alive": true, "age_days": 12500, "settlement_id": SETTLEMENT, "resident_index": 1, "home": [10.0, 0.0, 10.0], "region_id": "elyndor", "partner": "", "children": [], "parents": [], "household": "organic_hh", "family_id": "organic_hh"},
		"Kid": {"name": "Kid", "role": "child", "alive": true, "age_days": 900, "settlement_id": SETTLEMENT, "resident_index": 7, "home": [10.0, 0.0, 10.0], "region_id": "elyndor", "partner": "", "children": [], "parents": ["Gamma", "Delta"], "household": "organic_hh", "family_id": "organic_hh"},
	}
	var organic_household := {"household_id": key, "family_id": key, "members": ["Gamma", "Alpha"], "children": ["Kid"], "region_id": "elyndor", "home": [10.0, 0.0, 10.0], "food_reserve": 8.0, "wealth": 6.0}
	_set_world(organic, {key: organic_household})
	LivingWorldSystem.call("_migrate_society_identity_records")
	rls.call("_ensure_households", SETTLEMENT)
	var preserved: Dictionary = LivingWorldSystem.households[key]
	check(preserved.get("members", []) == ["Gamma", "Alpha"], "organic household membership order is preserved")
	check(preserved.get("children", []) == ["Kid"], "organic household children are preserved")
	check(str(LivingWorldSystem.npc_lives["Alpha"].get("partner", "")) == "Gamma", "non-empty partner link is not overwritten by slot data")
	check(str(LivingWorldSystem.npc_lives["Alpha"].get("household", "")) == "organic_hh", "non-empty household link is not overwritten by slot data")
	check(str(LivingWorldSystem.npc_lives["Alpha"].get("family_id", "")) == "organic_hh", "non-empty family link is not overwritten by slot data")
	check(str(LivingWorldSystem.npc_lives["Kid"].get("household", "")) == "organic_hh", "child household link is not overwritten by slot data")
	print("LIVING_WORLD_NOTE kid_parents=%s" % str(LivingWorldSystem.npc_lives["Kid"].get("parents", [])))
	check(LivingWorldSystem.npc_lives["Kid"].get("parents", []).size() == 2 and LivingWorldSystem.npc_lives["Kid"].get("parents", [])[0] == "Gamma" and LivingWorldSystem.npc_lives["Kid"].get("parents", [])[1] == "Delta", "existing two-parent link is preserved without fabricated extra parents")
	check(LivingWorldSystem.npc_lives["Alpha"].get("children", []).has("Kid"), "existing parent-child link is preserved")
	rls.free()


func _test_marriage() -> void:
	_set_world({
		"Mara": _adult("Mara", 11000, [20.0, 0.0, 20.0]),
		"Oren": _adult("Oren", 11500, [24.0, 0.0, 22.0]),
		"npc_alt_key": {"name": "Wren W.", "role": "hunter", "alive": true, "age_days": 9000, "home": [30.0, 0.0, 30.0], "region_id": "elyndor", "partner": "", "children": [], "parents": [], "household": "", "family_id": "", "profession_chosen": true},
		"Tamsin": _adult("Tamsin", 10000, [34.0, 0.0, 30.0]),
	})
	LivingWorldSystem.call("_migrate_society_identity_records")
	LivingWorldSystem.call("_form_npc_marriage", "Mara", "Oren")
	var household_id := str(LivingWorldSystem.npc_lives["Mara"].get("household", ""))
	check(str(LivingWorldSystem.npc_lives["Mara"].get("partner", "")) == "Oren" and str(LivingWorldSystem.npc_lives["Oren"].get("partner", "")) == "Mara", "marriage links both partners")
	check(not household_id.is_empty() and str(LivingWorldSystem.npc_lives["Oren"].get("household", "")) == household_id, "marriage shares one household")
	check(LivingWorldSystem.households.has(household_id) and LivingWorldSystem.households[household_id].get("members", []).size() == 2, "marriage household record holds both partners")
	check(str(LivingWorldSystem.npc_lives["Mara"].get("family_id", "")) == household_id, "marriage sets a family link")
	check(_history_contains("marriage"), "marriage records a society history entry")
	var household_count: int = LivingWorldSystem.households.size()
	LivingWorldSystem.call("_form_npc_marriage", "Mara", "Oren")
	check(LivingWorldSystem.households.size() == household_count and str(LivingWorldSystem.npc_lives["Mara"].get("partner", "")) == "Oren", "existing partnership is not overwritten by a second marriage")
	LivingWorldSystem.call("_form_npc_marriage", "Mara", "Mara")
	check(str(LivingWorldSystem.npc_lives["Mara"].get("partner", "")) == "Oren", "self marriage is refused")
	LivingWorldSystem.call("_form_npc_marriage", "Wren W.", "Tamsin")
	check(str(LivingWorldSystem.npc_lives["npc_alt_key"].get("partner", "")) == "Tamsin" and str(LivingWorldSystem.npc_lives["Tamsin"].get("partner", "")) == "Wren W.", "marriage resolves canonical display names on both sides")
	check(not str(LivingWorldSystem.npc_lives["npc_alt_key"].get("household", "")).is_empty() and str(LivingWorldSystem.npc_lives["npc_alt_key"].get("household", "")) == str(LivingWorldSystem.npc_lives["Tamsin"].get("household", "")), "canonical marriage creates a shared household")


func _test_birth() -> void:
	var lives := {
		"Parent One": _adult("Parent One", 11000, [50.0, 0.0, 50.0]),
		"Parent Two": _adult("Parent Two", 11500, [51.0, 0.0, 50.0]),
	}
	lives["Parent One"]["partner"] = "Parent Two"
	lives["Parent Two"]["partner"] = "Parent One"
	lives["Parent One"]["household"] = BIRTH_HOUSEHOLD
	lives["Parent Two"]["household"] = BIRTH_HOUSEHOLD
	lives["Parent One"]["family_id"] = BIRTH_HOUSEHOLD
	lives["Parent Two"]["family_id"] = BIRTH_HOUSEHOLD
	var household := {"household_id": BIRTH_HOUSEHOLD, "family_id": BIRTH_HOUSEHOLD, "members": ["Parent One", "Parent Two"], "children": [], "formed_day": 0, "last_birth_day": 0, "home": [50.0, 0.0, 50.0], "region_id": "val_birth_region", "food_reserve": 8.0, "wealth": 6.0, "hardship_days": 0}
	_set_world(lives, {BIRTH_HOUSEHOLD: household})
	LivingWorldSystem.set("_world_day", 3000)
	LivingWorldSystem.call("_migrate_society_identity_records")
	var rng: RandomNumberGenerator = LivingWorldSystem.get("_rng")
	var probe := RandomNumberGenerator.new()
	var seed_found := -1
	for candidate in range(1, 200000):
		probe.seed = candidate
		if probe.randf() <= 0.0009:
			seed_found = candidate
			break
	check(seed_found > 0, "found a deterministic rng seed that satisfies the birth roll")
	if seed_found > 0:
		rng.seed = seed_found
		LivingWorldSystem.call("_advance_households_one_day")
		var child_name := "Parent One Child 1"
		check(LivingWorldSystem.npc_lives.has(child_name), "immediate birth still creates a child record")
		if LivingWorldSystem.npc_lives.has(child_name):
			var child: Dictionary = LivingWorldSystem.npc_lives[child_name]
			check(not str(child.get("npc_id", "")).is_empty(), "newborn receives an npc_id")
			check(child.get("parents", []) == ["Parent One", "Parent Two"], "newborn keeps both parents")
			check(str(child.get("household", "")) == BIRTH_HOUSEHOLD, "newborn joins the household")
			check(LivingWorldSystem.households[BIRTH_HOUSEHOLD].get("children", []).has(child_name), "household records the newborn")
			check(LivingWorldSystem.npc_lives["Parent One"].get("children", []).has(child_name), "parents record the newborn")
			check(str(LivingWorldSystem.npc_lives["Parent One"].get("partner", "")) == "Parent Two", "birth preserves the partnership")
			check(_history_contains("birth"), "birth records a society history entry")
			var report: Dictionary = LivingWorldSystem.validate_npc_identity_index()
			check(bool(report.get("valid", true)), "birth does not create duplicate identities (%s)" % str(report.get("errors", [])))


func _test_payload() -> void:
	_set_world({
		"Mira": {"name": "Mira", "role": "merchant", "alive": true, "age_days": 9125, "home": [0.0, 0.0, 0.0], "region_id": "elyndor"},
		"Gorrim": {"name": "Gorrim", "role": "smith", "alive": true, "npc_id": "npc_custom_000031", "age_days": 16000, "home": [1.0, 0.0, 1.0], "region_id": "elyndor"},
		"Tova": {"name": "Tova", "role": "villager", "alive": true, "age_days": 9000, "home": [2.0, 0.0, 2.0], "region_id": "elyndor", "partner": "", "children": [], "household": "h_tova", "family_id": "h_tova"},
	}, {"h_tova": {"household_id": "h_tova", "family_id": "h_tova", "members": ["Tova"], "children": [], "region_id": "elyndor", "home": [2.0, 0.0, 2.0], "food_reserve": 8.0, "wealth": 6.0}}, {"h_tova": 12})
	LivingWorldSystem.call("_migrate_society_identity_records")
	var ids := _ids()
	var payload: Dictionary = LivingWorldSystem.call("_society_payload")
	check(int(payload.get("schema_version", 0)) == 2, "society payload keeps schema_version 2")
	var encoded := JSON.stringify(payload)
	var decoded: Variant = JSON.parse_string(encoded)
	check(decoded is Dictionary, "society payload survives a JSON round-trip")
	var restored: Dictionary = {}
	if decoded is Dictionary:
		restored = decoded
	check(int(restored.get("schema_version", 0)) == 2, "round-tripped payload keeps schema_version 2")
	var restored_lives: Dictionary = restored.get("npc_lives", {})
	check(restored_lives.size() == 3, "round-trip preserves every npc record")
	check(str(restored_lives.get("Mira", {}).get("npc_id", "")) == str(ids["Mira"]), "round-trip preserves derived ids")
	check(str(restored_lives.get("Gorrim", {}).get("npc_id", "")) == str(ids["Gorrim"]), "round-trip preserves existing ids")
	LivingWorldSystem.npc_lives = {}
	LivingWorldSystem.households = {}
	LivingWorldSystem.family_bonds = {}
	LivingWorldSystem.call("_apply_society_payload", restored, true)
	check(_ids() == ids, "applying a saved payload restores identical identities")
	check(LivingWorldSystem.canonical_npc_id("Mira") == str(ids["Mira"]), "restored records resolve canonically")
	var report: Dictionary = LivingWorldSystem.validate_npc_references()
	check(bool(report.get("valid", false)), "restored payload passes reference validation (%s)" % str(report.get("errors", [])))
	check(int(LivingWorldSystem.call("_society_payload").get("schema_version", 0)) == 2, "resaving a restored payload keeps schema 2")
	LivingWorldSystem.call("_save_state")
	var saved_lives: Variant = PlayerData.stats.get("npc_lives", {})
	check(saved_lives is Dictionary and saved_lives.has("Mira") and saved_lives.has("Gorrim"), "local player save snapshot contains the npc records")
	check(int(SaveSystem.SAVE_VERSION) == 13, "character/world save version constant is unchanged (13)")


func _test_refresh() -> void:
	var actor := TestActor.new()
	actor.npc_name = "Refreshy"
	add_child(actor)
	actor.add_to_group("npc")
	var initial_role := str(actor.get("role"))
	check(initial_role != "guard", "refresh fixture starts without a guard role")
	print("LIVING_WORLD_NOTE missing_property_get_npc_id=%s" % str(actor.get("npc_id")))
	check(str(actor.get_meta("npc_id", "")) == "", "fresh actor has no npc_id meta")
	var record := {"name": "Refreshy", "role": "guard", "alive": true, "age_days": 12000, "npc_id": "npc_refresh_000001", "home": [0.0, 0.0, 0.0], "region_id": "elyndor", "mobile": false, "location_state": "home"}
	LivingWorldSystem.npc_lives["Refreshy"] = record.duplicate(true)
	check(str(LivingWorldSystem.canonical_npc_key("Refreshy")) == "Refreshy", "refresh fixture resolves by name")
	LivingWorldSystem.call("_refresh_loaded_npc", "Refreshy", record)
	print("LIVING_WORLD_NOTE refresh_role_after_name_match=%s" % str(actor.get("role")))
	check(str(actor.get("role")) == "guard", "loaded actor refresh matches an actor without npc_id meta by name")
	actor.set_meta("npc_id", "npc_refresh_000001")
	var record2 := record.duplicate(true)
	record2["role"] = "hunter"
	LivingWorldSystem.call("_refresh_loaded_npc", "Refreshy", record2)
	check(str(actor.get("role")) == "hunter", "loaded actor refresh matches a configured actor by canonical id")
	LivingWorldSystem.npc_lives.erase("Refreshy")
	actor.queue_free()
