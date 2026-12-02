extends Node

signal settlement_changed(settlement: Dictionary)

const TERRITORY_RADIUS: float = 55.0
const MAX_TAX_RATE: float = 0.25
const PUBLIC_PROJECTS: Dictionary = {
	"none": {"name": "No public project", "description": "Choose a civic project below.", "cost": 0, "benefit": "None"},
	"granary": {"name": "Granary", "description": "Stores grain against famine and replenishes regional food.", "cost": 180, "benefit": "Reduces food shortages"},
	"watch_post": {"name": "Watch Post", "description": "Patrols the approaches and pressures raiders to withdraw.", "cost": 220, "benefit": "Improves settlement security"},
	"workshop": {"name": "Civic Workshop", "description": "Shared tools increase workshop output and regional tool stores.", "cost": 260, "benefit": "Boosts production"},
	"flood_barrier": {"name": "Flood Barrier", "description": "Raised earthworks protect farms and improve local supply.", "cost": 200, "benefit": "Reduces farm flood stress"}
}

var businesses: Array[Dictionary] = []
var settlements: Array[Dictionary] = []
var _clock := 0.0
var _charter_panel: CanvasLayer

func _ready() -> void:
	add_to_group("player_businesses")
	refresh_from_player_data()

func refresh_from_player_data() -> void:
	var saved_settlements: Variant = PlayerData.stats.get("player_settlements", [])
	settlements.clear()
	if saved_settlements is Array:
		for entry in saved_settlements:
			if entry is Dictionary:
				_normalise_settlement(entry)
				settlements.append(entry)
	var saved: Variant = PlayerData.stats.get("owned_businesses", [])
	businesses.clear()
	if saved is Array:
		for entry in saved:
			if entry is Dictionary:
				_normalise_business(entry)
				businesses.append(entry)
	_save()

func _input(event: InputEvent) -> void:
	if GameManager.input_locked or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F6:
		open_business()
	elif event.keycode == KEY_F8:
		inspect_settlement()
	elif event.keycode == KEY_F7:
		if invest(10):
			EventBus.toast.emit("You invest 10 gold in your business.", "success")
		else:
			EventBus.toast.emit("Not enough gold or no business to invest in.", "warning")

func _process(delta: float) -> void:
	_clock += delta
	if _clock < 90.0:
		return
	_clock = 0.0
	for shop in businesses:
		_produce_business(shop)
	_update_settlements()
	_save()

func _produce_business(shop: Dictionary) -> void:
	var kind := str(shop.get("kind", "market"))
	var input_id := "wheat" if kind == "bakery" else ("wood_log" if kind == "carpenter" else "milk")
	var output_id := "flour" if kind == "bakery" else ("wood_plank" if kind == "carpenter" else "cheese")
	var produced_id := ""
	if kind == "market":
		var sale_items := ["bread", "flour", "wood_plank", "egg", "milk", "wool", "fish_trout", "carrot", "farm_berries", "wheat", "fish_bass", "fish_mackerel"]
		var sales_left := 2 if _production_bonus_applies(shop) else 1
		for sale_id in sale_items:
			if PlayerData.remove_item(sale_id, 1):
				var unit_value := int(ItemDB.def(sale_id).get("value", 4))
				shop["stock"] = int(shop.get("stock", 0)) + 1
				shop["sales"] = int(shop.get("sales", 0)) + 1
				_credit_business_sale(shop, maxi(1, int(float(unit_value) * 0.7)))
				sales_left -= 1
				if sales_left <= 0:
					break
	elif kind == "bakery":
		if PlayerData.count_item("flour") > 0 and PlayerData.remove_item("flour", 1):
			produced_id = "bread"
		elif PlayerData.count_item("wheat") > 0 and PlayerData.remove_item("wheat", 1):
			produced_id = "flour"
	else:
		if PlayerData.count_item(input_id) > 0 and PlayerData.remove_item(input_id, 1):
			produced_id = output_id
	if produced_id != "":
		PlayerData.add_item(produced_id, 1)
		shop["stock"] = int(shop.get("stock", 0)) + 1
		_record_settlement_production(shop, produced_id)
		if _production_bonus_applies(shop):
			PlayerData.add_item(produced_id, 1)
			shop["stock"] = int(shop.get("stock", 0)) + 1
	if int(shop.get("stock", 0)) > 0 and kind != "market":
		shop["sales"] = int(shop.get("sales", 0)) + 1
		_credit_business_sale(shop, 2 + int(shop.get("level", 1)))
		shop["stock"] = int(shop.get("stock", 0)) - 1

func _production_bonus_applies(shop: Dictionary) -> bool:
	var settlement := get_settlement(str(shop.get("settlement_id", "")))
	if settlement.is_empty():
		return false
	if bool(settlement.get("project_complete", false)) and str(settlement.get("project", "")) == "workshop":
		return true
	var priority := str(settlement.get("production_priority", "balanced"))
	var kind := str(shop.get("kind", ""))
	return (priority == "food" and kind in ["bakery", "dairy"]) or (priority == "industry" and kind in ["carpenter", "bakery", "dairy"]) or (priority == "trade" and kind == "market")

func _credit_business_sale(shop: Dictionary, gross: int) -> void:
	var tax := 0
	var settlement := get_settlement(str(shop.get("settlement_id", "")))
	if not settlement.is_empty():
		tax = clampi(roundi(gross * float(settlement.get("tax_rate", 0.10))), 0, gross)
		var stored := _settlement_by_id(str(settlement.get("id", "")))
		if not stored.is_empty():
			stored["treasury"] = int(stored.get("treasury", 0)) + tax
			stored["taxes_collected"] = int(stored.get("taxes_collected", 0)) + tax
			settlement_changed.emit(stored.duplicate(true))
	shop["revenue"] = int(shop.get("revenue", 0)) + gross
	PlayerData.add_gold(gross - tax)

func _record_settlement_production(shop: Dictionary, item_id: String) -> void:
	var settlement := get_settlement(str(shop.get("settlement_id", "")))
	var region_id := str(settlement.get("region_id", ""))
	if region_id == "":
		return
	var commodity := "food" if item_id in ["bread", "flour", "cheese"] else ("timber" if item_id == "wood_plank" else "")
	if commodity != "":
		WorldLifeSimulation.record_local_production(region_id, commodity, 1.0)

func open_business() -> void:
	if businesses.is_empty():
		EventBus.toast.emit("Build a market stall or workshop, then register it here. F6 manages your businesses.", "info")
		return
	var shop: Dictionary = businesses[0]
	shop["level"] = int(shop.get("level", 1))
	var settlement := get_settlement(str(shop.get("settlement_id", "")))
	var territory := str(settlement.get("name", "Unchartered land"))
	EventBus.toast.emit("%s | %s | Level %d | Stock %d | Sales %d. Supply goods to keep production moving." % [str(shop.get("name", "Your Business")), territory, int(shop.level), int(shop.get("stock", 0)), int(shop.get("sales", 0))], "info")

func register_business(kind: String, name: String = "", position: Vector3 = Vector3.ZERO, settlement_id: String = "", building_id: String = "") -> String:
	if not ["market", "bakery", "carpenter", "dairy"].has(kind):
		return ""
	if position == Vector3.ZERO and GameManager.player != null:
		position = GameManager.player.global_position
	if settlement_id == "":
		settlement_id = settlement_id_at(position)
	var id := _new_id("B")
	businesses.append({"id": id, "kind": kind, "name": name if name != "" else kind.capitalize(), "level": 1, "stock": 0, "sales": 0, "capital": 0, "revenue": 0, "settlement_id": settlement_id, "building_id": building_id, "owner_id": MMORPGNetwork.local_character_id, "guild_id": GuildSystem.my_guild_id, "x": position.x, "y": position.y, "z": position.z})
	_save()
	EventBus.toast.emit("Business registered: " + str(businesses[-1]["name"]), "success")
	return id

func register_settlement(position: Vector3, settlement_name: String = "Hearthstead", hall_id: String = "") -> String:
	for settlement in settlements:
		var existing := _settlement_position(settlement)
		if existing.distance_to(position) < TERRITORY_RADIUS + 12.0:
			EventBus.toast.emit("This area is already part of %s." % str(settlement.get("name", "your settlement")), "info")
			return ""
	var id := _new_id("S")
	var owner_name := MMORPGNetwork.local_character_name
	var clean_name := settlement_name.strip_edges().substr(0, 32)
	if clean_name.length() < 3:
		clean_name = "Hearthstead"
	settlements.append({"id": id, "name": clean_name, "x": position.x, "y": position.y, "z": position.z, "radius": TERRITORY_RADIUS, "owner_id": MMORPGNetwork.local_character_id, "owner_name": owner_name, "guild_id": GuildSystem.my_guild_id, "hall_id": hall_id, "founded": int(Time.get_unix_time_from_system()), "level": 1, "structures": 1, "population": 1, "treasury": 0, "taxes_collected": 0, "tax_rate": 0.10, "production_priority": "balanced", "project": "none", "project_progress": 0, "project_complete": false, "officers": {}, "residents": {MMORPGNetwork.local_character_id: owner_name}, "region_id": WorldLifeSimulation.region_id_at(position.x, position.z)})
	_save()
	EventBus.toast.emit("Settlement founded: %s. F8 opens its charter; build within its 55 metre territory." % str(settlements[-1]["name"]), "success")
	settlement_changed.emit(settlements[-1].duplicate(true))
	var resident_life := get_tree().get_first_node_in_group("resident_life")
	if resident_life:
		resident_life.call_deferred("ensure_settlement", id)
	return id

func settlement_at(position: Vector3) -> Dictionary:
	var nearest: Dictionary = {}
	var nearest_distance := INF
	for settlement in settlements:
		var distance := _settlement_position(settlement).distance_to(position)
		if distance <= float(settlement.get("radius", TERRITORY_RADIUS)) and distance < nearest_distance:
			nearest = settlement
			nearest_distance = distance
	return nearest.duplicate(true)

func settlement_id_at(position: Vector3) -> String:
	return str(settlement_at(position).get("id", ""))

func get_settlement(settlement_id: String) -> Dictionary:
	var settlement := _settlement_by_id(settlement_id)
	return settlement.duplicate(true) if not settlement.is_empty() else {}

func build_permission_at(position: Vector3, placing_hall: bool = false) -> Dictionary:
	if placing_hall:
		for settlement in settlements:
			if _settlement_position(settlement).distance_to(position) < float(settlement.get("radius", TERRITORY_RADIUS)) + 12.0:
				return {"allowed": false, "settlement_id": str(settlement.get("id", "")), "reason": "Too close to the territory of %s." % str(settlement.get("name", "another settlement"))}
		return {"allowed": true, "settlement_id": "", "reason": "Wilderness charter site"}
	var settlement := settlement_at(position)
	if settlement.is_empty():
		return {"allowed": true, "settlement_id": "", "reason": "Unclaimed wilderness"}
	if not can_manage_settlement(settlement):
		return {"allowed": false, "settlement_id": str(settlement.get("id", "")), "reason": "Only civic officers may build in %s." % str(settlement.get("name", "this settlement"))}
	return {"allowed": true, "settlement_id": str(settlement.get("id", "")), "reason": str(settlement.get("name", "Settlement territory"))}

func civic_role(settlement: Dictionary) -> String:
	if settlement.is_empty():
		return "visitor"
	var character_id := MMORPGNetwork.local_character_id
	var character_name := MMORPGNetwork.local_character_name
	if str(settlement.get("owner_id", "")) == character_id or str(settlement.get("owner_name", "")).to_lower() == character_name.to_lower():
		return "steward"
	var guild_id := str(settlement.get("guild_id", ""))
	if not guild_id.is_empty() and guild_id == GuildSystem.my_guild_id:
		var guild := GuildSystem.current_guild()
		var members: Dictionary = guild.get("members", {})
		var member: Dictionary = members.get(character_name, members.get(GuildSystem.player_name, {}))
		var guild_role := str(member.get("role", ""))
		if guild_role == "leader":
			return "steward"
		if guild_role == "officer":
			return "officer"
	if settlement.get("officers", {}).has(character_id):
		return "officer"
	if settlement.get("residents", {}).has(character_id):
		return "resident"
	return "visitor"

func can_manage_settlement(settlement: Dictionary) -> bool:
	return civic_role(settlement) in ["steward", "officer"]

func set_settlement_name(settlement_id: String, new_name: String) -> bool:
	var settlement := _settlement_by_id(settlement_id)
	var clean := new_name.strip_edges()
	if settlement.is_empty() or civic_role(settlement) != "steward" or clean.length() < 3 or clean.length() > 32:
		return false
	settlement["name"] = clean
	_changed(settlement)
	return true

func set_settlement_tax_rate(settlement_id: String, rate: float) -> bool:
	var settlement := _settlement_by_id(settlement_id)
	if settlement.is_empty() or not can_manage_settlement(settlement) or rate < 0.0 or rate > MAX_TAX_RATE:
		return false
	settlement["tax_rate"] = snappedf(rate, 0.01)
	_changed(settlement)
	EventBus.toast.emit("%s tax set to %d%%." % [str(settlement["name"]), roundi(rate * 100.0)], "success")
	return true

func set_production_priority(settlement_id: String, priority: String) -> bool:
	var settlement := _settlement_by_id(settlement_id)
	if settlement.is_empty() or not can_manage_settlement(settlement) or not ["balanced", "food", "industry", "trade"].has(priority):
		return false
	settlement["production_priority"] = priority
	_changed(settlement)
	EventBus.toast.emit("%s now prioritises %s production." % [str(settlement["name"]), priority], "success")
	return true

func set_civic_role(settlement_id: String, member_name: String, role: String) -> bool:
	var settlement := _settlement_by_id(settlement_id)
	var clean_name := member_name.strip_edges()
	var current_role := civic_role(settlement)
	if settlement.is_empty() or not can_manage_settlement(settlement) or clean_name.is_empty() or not ["resident", "officer", "none"].has(role):
		return false
	if clean_name.to_lower() in [str(settlement.get("owner_name", "")).to_lower(), MMORPGNetwork.local_character_name.to_lower()]:
		return false
	if role == "officer" and current_role != "steward":
		return false
	var member_id := _identity_for_name(clean_name)
	var residents: Dictionary = settlement.get("residents", {})
	var officers: Dictionary = settlement.get("officers", {})
	if role == "none":
		residents.erase(member_id)
		officers.erase(member_id)
	else:
		residents[member_id] = clean_name
		if role == "officer":
			officers[member_id] = clean_name
		else:
			officers.erase(member_id)
	settlement["residents"] = residents
	settlement["officers"] = officers
	_changed(settlement)
	EventBus.toast.emit("%s is now %s in %s." % [clean_name, "a civic officer" if role == "officer" else ("a resident" if role == "resident" else "removed from the charter"), str(settlement["name"])], "success")
	return true

func deposit_to_treasury(settlement_id: String, gold: int) -> bool:
	var settlement := _settlement_by_id(settlement_id)
	if settlement.is_empty() or not can_manage_settlement(settlement) or gold <= 0 or not PlayerData.spend_gold(gold):
		return false
	settlement["treasury"] = int(settlement.get("treasury", 0)) + gold
	_changed(settlement)
	return true

func withdraw_from_treasury(settlement_id: String, gold: int) -> bool:
	var settlement := _settlement_by_id(settlement_id)
	if settlement.is_empty() or civic_role(settlement) != "steward" or gold <= 0 or int(settlement.get("treasury", 0)) < gold:
		return false
	settlement["treasury"] = int(settlement["treasury"]) - gold
	PlayerData.add_gold(gold)
	_changed(settlement)
	return true

func start_public_project(settlement_id: String, project_id: String) -> bool:
	var settlement := _settlement_by_id(settlement_id)
	if settlement.is_empty() or not can_manage_settlement(settlement) or not PUBLIC_PROJECTS.has(project_id) or project_id == "none":
		return false
	if str(settlement.get("project", "none")) != "none" and not bool(settlement.get("project_complete", false)):
		return false
	settlement["project"] = project_id
	settlement["project_progress"] = 0
	settlement["project_complete"] = false
	var contribution := mini(int(settlement.get("treasury", 0)), int(PUBLIC_PROJECTS[project_id]["cost"]))
	settlement["treasury"] = int(settlement.get("treasury", 0)) - contribution
	settlement["project_progress"] = contribution
	_changed(settlement)
	if contribution >= int(PUBLIC_PROJECTS[project_id]["cost"]):
		_complete_public_project(settlement)
	else:
		EventBus.toast.emit("%s began: %s. Contribute gold to finish it." % [str(settlement["name"]), str(PUBLIC_PROJECTS[project_id]["name"])], "info")
	return true

func contribute_to_project(settlement_id: String, gold: int) -> bool:
	var settlement := _settlement_by_id(settlement_id)
	var project_id := str(settlement.get("project", "none"))
	if settlement.is_empty() or not can_manage_settlement(settlement) or project_id == "none" or bool(settlement.get("project_complete", false)) or gold <= 0:
		return false
	var cost := int(PUBLIC_PROJECTS.get(project_id, {"cost": 1})["cost"])
	var remaining := cost - int(settlement.get("project_progress", 0))
	if remaining <= 0:
		return false
	var contribution := mini(gold, remaining)
	if not PlayerData.spend_gold(contribution):
		return false
	settlement["project_progress"] = mini(cost, int(settlement.get("project_progress", 0)) + contribution)
	_changed(settlement)
	if int(settlement["project_progress"]) >= cost:
		_complete_public_project(settlement)
	return true

func has_public_project_at(position: Vector3, project_id: String) -> bool:
	var settlement := settlement_at(position)
	return not settlement.is_empty() and bool(settlement.get("project_complete", false)) and str(settlement.get("project", "")) == project_id

func get_settlement_report(settlement_id: String) -> Dictionary:
	var settlement := get_settlement(settlement_id)
	if settlement.is_empty():
		return {}
	var resident_population := LivingWorldSystem.count_settlement_residents(settlement_id)
	var population := maxi(int(settlement.get("population", 1)), resident_population)
	var region_id := str(settlement.get("region_id", ""))
	var region: Dictionary = WorldLifeSimulation.get_region_report(region_id) if not region_id.is_empty() else {}
	var economy: Dictionary = region.get("economy", {})
	var shortages: Array[String] = []
	for commodity in ["food", "timber", "ore", "tools", "medicine"]:
		var threshold := 30.0 if commodity == "food" else 8.0
		if float(economy.get(commodity, 42.0)) < threshold and not (commodity == "food" and str(settlement.get("project", "")) == "granary" and bool(settlement.get("project_complete", false))):
			shortages.append(str(commodity).capitalize())
	var pressure := 0.0
	for threat in region.get("territory_pressure", {}):
		pressure = maxf(pressure, float(region["territory_pressure"][threat]))
	var security := clampf(100.0 - pressure, 0.0, 100.0)
	if str(settlement.get("project", "")) == "watch_post" and bool(settlement.get("project_complete", false)):
		security = minf(100.0, security + 25.0)
	var project_id := str(settlement.get("project", "none"))
	return {"id": settlement_id, "name": str(settlement.get("name", "Settlement")), "level": int(settlement.get("level", 1)), "structures": int(settlement.get("structures", 1)), "population": population, "treasury": int(settlement.get("treasury", 0)), "taxes_collected": int(settlement.get("taxes_collected", 0)), "tax_rate": float(settlement.get("tax_rate", 0.10)), "production_priority": str(settlement.get("production_priority", "balanced")), "project": project_id, "project_progress": int(settlement.get("project_progress", 0)), "project_cost": int(PUBLIC_PROJECTS.get(project_id, {"cost": 0})["cost"]), "project_complete": bool(settlement.get("project_complete", false)), "region_id": region_id, "settlement_supply": float(region.get("settlement_supply", 100.0)), "security": security, "shortages": shortages}

func inspect_settlement() -> void:
	var player: Node3D = GameManager.player
	var settlement := settlement_at(player.global_position) if player != null else {}
	if settlement.is_empty() and not settlements.is_empty():
		settlement = settlements[0]
	if settlement.is_empty():
		EventBus.toast.emit("Build a settlement hall to claim territory. F8 opens its charter.", "info")
		return
	var script := load("res://ui/settlement_charter_panel.gd")
	if script == null:
		EventBus.toast.emit("The charter panel is unavailable.", "warning")
		return
	if not is_instance_valid(_charter_panel):
		var panel := script.new() as CanvasLayer
		add_child(panel)
		_charter_panel = panel
	await get_tree().process_frame
	_charter_panel.call("open", str(settlement.get("id", "")))

func _update_settlements() -> void:
	for settlement in settlements:
		var center := _settlement_position(settlement)
		var radius := float(settlement.get("radius", TERRITORY_RADIUS))
		var count := 0
		for node in get_tree().get_nodes_in_group("player_built"):
			if node is Node3D and (node as Node3D).global_position.distance_to(center) <= radius:
				count += 1
		var old_level := int(settlement.get("level", 1))
		settlement["structures"] = maxi(1, count)
		settlement["level"] = maxi(1, 1 + int(count / 5))
		var residents: Dictionary = settlement.get("residents", {})
		settlement["population"] = maxi(maxi(1, residents.size()), LivingWorldSystem.count_settlement_residents(str(settlement.get("id", ""))))
		if int(settlement["level"]) > old_level:
			EventBus.toast.emit("%s has grown to settlement level %d." % [str(settlement.get("name", "Settlement")), int(settlement["level"])], "success")

func invest(amount: int) -> bool:
	if businesses.is_empty() or amount <= 0 or not PlayerData.spend_gold(amount):
		return false
	businesses[0]["capital"] = int(businesses[0].get("capital", 0)) + amount
	if int(businesses[0]["capital"]) >= 50:
		businesses[0]["capital"] = 0
		businesses[0]["level"] = int(businesses[0].get("level", 1)) + 1
		EventBus.toast.emit("Your business expanded to level %d." % int(businesses[0].level), "success")
	_save()
	return true

func _complete_public_project(settlement: Dictionary) -> void:
	var project_id := str(settlement.get("project", ""))
	if not PUBLIC_PROJECTS.has(project_id):
		return
	settlement["project_progress"] = int(PUBLIC_PROJECTS[project_id]["cost"])
	settlement["project_complete"] = true
	var region_id := str(settlement.get("region_id", ""))
	if not region_id.is_empty():
		match project_id:
			"granary":
				WorldLifeSimulation.apply_commission_consequence(region_id, {"source_signal": "shortage", "commodity": "food", "title": "%s Granary" % str(settlement["name"])})
			"watch_post":
				WorldLifeSimulation.apply_commission_consequence(region_id, {"source_signal": "threat", "threat_id": "raiders", "title": "%s Watch Post" % str(settlement["name"])})
			"workshop":
				WorldLifeSimulation.apply_commission_consequence(region_id, {"source_signal": "trade_shipment", "commodity": "tools", "title": "%s Civic Workshop" % str(settlement["name"])})
			"flood_barrier":
				WorldLifeSimulation.apply_commission_consequence(region_id, {"source_signal": "settlement_supply", "title": "%s Flood Barrier" % str(settlement["name"])})
	_changed(settlement)
	EventBus.activity.emit("%s completed its %s. %s" % [str(settlement["name"]), str(PUBLIC_PROJECTS[project_id]["name"]), str(PUBLIC_PROJECTS[project_id]["benefit"])], "world")
	EventBus.toast.emit("%s completed: %s." % [str(settlement["name"]), str(PUBLIC_PROJECTS[project_id]["name"])], "success")

func _normalise_business(business: Dictionary) -> void:
	if not business.has("id"):
		business["id"] = _new_id("B")
	for key in ["stock", "sales", "capital", "revenue", "level"]:
		if not business.has(key):
			business[key] = 1 if key == "level" else 0
	if not business.has("settlement_id"):
		business["settlement_id"] = settlement_id_at(Vector3(float(business.get("x", 0.0)), float(business.get("y", 0.0)), float(business.get("z", 0.0)))) if business.has("x") else (str(settlements[0].get("id", "")) if settlements.size() == 1 else "")

func _normalise_settlement(settlement: Dictionary) -> void:
	if not settlement.has("id"):
		settlement["id"] = _new_id("S")
	if not settlement.has("owner_id"):
		settlement["owner_id"] = MMORPGNetwork.local_character_id
	if not settlement.has("owner_name"):
		settlement["owner_name"] = MMORPGNetwork.local_character_name
	if not settlement.has("guild_id"):
		settlement["guild_id"] = GuildSystem.my_guild_id
	if not settlement.has("radius"):
		settlement["radius"] = TERRITORY_RADIUS
	if not settlement.has("region_id"):
		settlement["region_id"] = WorldLifeSimulation.region_id_at(float(settlement.get("x", 0.0)), float(settlement.get("z", 0.0)))
	for key in ["treasury", "taxes_collected", "structures", "population", "project_progress", "founded"]:
		if not settlement.has(key):
			settlement[key] = 1 if key in ["structures", "population"] else 0
	if not settlement.has("tax_rate"):
		settlement["tax_rate"] = 0.10
	if not settlement.has("production_priority"):
		settlement["production_priority"] = "balanced"
	if not settlement.has("project"):
		settlement["project"] = "none"
	if not settlement.has("project_complete"):
		settlement["project_complete"] = false
	if not settlement.has("officers"):
		settlement["officers"] = {}
	if not settlement.has("residents"):
		settlement["residents"] = {}
	if not settlement.has("hall_id"):
		settlement["hall_id"] = ""

func _settlement_by_id(settlement_id: String) -> Dictionary:
	for settlement in settlements:
		if str(settlement.get("id", "")) == settlement_id:
			return settlement
	return {}

func _settlement_position(settlement: Dictionary) -> Vector3:
	return Vector3(float(settlement.get("x", 0.0)), float(settlement.get("y", 0.0)), float(settlement.get("z", 0.0)))

func _identity_for_name(member_name: String) -> String:
	if member_name.to_lower() == MMORPGNetwork.local_character_name.to_lower():
		return MMORPGNetwork.local_character_id
	for peer in MMORPGNetwork.peer_characters.values():
		if str(peer.get("display_name", "")).to_lower() == member_name.to_lower():
			return str(peer.get("character_id", "name:" + member_name.to_lower()))
	return "name:" + member_name.to_lower()

func _changed(settlement: Dictionary) -> void:
	_save()
	settlement_changed.emit(settlement.duplicate(true))

func _save() -> void:
	PlayerData.stats["owned_businesses"] = businesses.duplicate(true)
	PlayerData.stats["player_settlements"] = settlements.duplicate(true)

func _new_id(prefix: String) -> String:
	return "%s-%d-%04d" % [prefix, int(Time.get_unix_time_from_system()), randi_range(1000, 9999)]
