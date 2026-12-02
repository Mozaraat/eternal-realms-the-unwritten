# Rotating single-player regional guild board. Contracts persist across saves;
# rotation is deterministic per real-world day to avoid reroll exploits.
extends Node

signal contracts_changed(region_id: String, contracts: Array)
signal contract_progressed(contract_id: String, progress: int, required: int)
signal contract_completed(contract_id: String, reward_gold: int, reputation: int)

const SAVE_KEY := "guild_contract_state_v1"
const OUTCOME_KEY := "guild_contract_outcomes_v1"
const BOARD_VERSION := 4
const MAX_ACTIVE_CONTRACTS := 5
const MAX_COMPLETED_HISTORY := 200
const REGIONS := ["elyndor_heartlands", "whispering_woods", "crownfall_highlands", "mirror_lake", "ashen_frontier"]
const TYPES := [
	{"kind":"hunt", "title":"Cull the Threat", "desc":"Defeat hostile creatures threatening the roads", "target":5, "gold":90, "rep":8},
	{"kind":"gather", "title":"Field Provisions", "desc":"Gather useful materials for the regional stores", "target":8, "gold":65, "rep":6},
	{"kind":"craft", "title":"Supply the Artisans", "desc":"Craft equipment or useful supplies", "target":3, "gold":110, "rep":9},
	{"kind":"explore", "title":"Chart the Unknown", "desc":"Discover landmarks and forgotten places", "target":2, "gold":100, "rep":8},
	{"kind":"fish", "title":"Freshwater Trade", "desc":"Catch fish for the local kitchens", "target":5, "gold":75, "rep":6},
	{"kind":"dungeon", "title":"Delver's Commission", "desc":"Explore deeper into the underground civilization", "target":2, "gold":140, "rep":12}
]
const SIMULATION_REGIONS := {
	"elyndor_heartlands":"elyndor",
	"whispering_woods":"whispering_woods",
	"crownfall_highlands":"ironback",
	"mirror_lake":"mirrorwater",
	"ashen_frontier":"mirefen"
}
const COMMODITY_NEEDS := [
	{"id":"food", "name":"food", "threshold":20.0, "target":8, "gold":90},
	{"id":"medicine", "name":"medicine", "threshold":5.0, "target":4, "gold":110},
	{"id":"tools", "name":"tools", "threshold":5.0, "target":4, "gold":105},
	{"id":"timber", "name":"timber", "threshold":12.0, "target":7, "gold":80},
	{"id":"herbs", "name":"herbs", "threshold":10.0, "target":6, "gold":85},
	{"id":"ore", "name":"ore", "threshold":12.0, "target":6, "gold":100},
	{"id":"leather", "name":"leather", "threshold":6.0, "target":5, "gold":95}
]
var board: Dictionary = {}
var accepted: Dictionary = {}
var completed_ids: Array = []
var reputation: Dictionary = {}
var current_day: int = -1
var board_version: int = 0
var competition: Dictionary = {} # regional guild influence, persisted with the board

func _ready() -> void:
	_load()
	call_deferred("_roll_daily_board")
	if not EventBus.activity.is_connected(_on_activity):
		EventBus.activity.connect(_on_activity)
	if not EventBus.entity_died.is_connected(_on_entity_died):
		EventBus.entity_died.connect(_on_entity_died)

func _day_index() -> int:
	return int(floor(Time.get_unix_time_from_system() / 86400.0))

func current_contract_region() -> String:
	var player: Node3D = GameManager.player
	if is_instance_valid(player):
		var world_region := WorldLifeSimulation.region_id_at(player.global_position.x, player.global_position.z)
		for contract_region in SIMULATION_REGIONS:
			if str(SIMULATION_REGIONS[contract_region]) == world_region:
				return str(contract_region)
		if REGIONS.has(world_region):
			return world_region
	return "elyndor_heartlands"

func _roll_daily_board() -> void:
	var day := _day_index()
	if current_day == day and not board.is_empty() and board_version == BOARD_VERSION:
		return
	var carried_active: Dictionary = {}
	for region in board:
		for contract in board[region]:
			var contract_id := str(contract.get("id", ""))
			if accepted.has(contract_id) and str(contract.get("status", "")) == "active":
				carried_active[contract_id] = contract.duplicate(true)
	for contract_id in accepted:
		if carried_active.has(str(contract_id)):
			continue
		var saved_contract: Variant = accepted[contract_id]
		if not saved_contract is Dictionary:
			continue
		var recovered: Dictionary = saved_contract.duplicate(true)
		var recovered_region := str(recovered.get("region", "elyndor_heartlands"))
		if not REGIONS.has(recovered_region):
			recovered_region = "elyndor_heartlands"
		recovered["id"] = str(contract_id)
		recovered["region"] = recovered_region
		recovered["status"] = "active"
		recovered["kind"] = str(recovered.get("kind", "gather"))
		recovered["title"] = str(recovered.get("title", "Carried-over Commission"))
		recovered["desc"] = str(recovered.get("desc", "Continue this accepted regional commission."))
		recovered["target"] = maxi(1, int(recovered.get("target", 1)))
		recovered["progress"] = clampi(int(recovered.get("progress", 0)), 0, int(recovered["target"]))
		recovered["gold"] = maxi(0, int(recovered.get("gold", 0)))
		recovered["rep"] = maxi(0, int(recovered.get("rep", 0)))
		carried_active[str(contract_id)] = recovered
	current_day = day
	board.clear()
	var trade_report: Dictionary = WorldLifeSimulation.get_trade_network_report()
	for region in REGIONS:
		var sim_region := str(SIMULATION_REGIONS.get(region, region))
		var report: Dictionary = WorldLifeSimulation.get_region_report(sim_region)
		board[region] = _generate_region_contracts(str(region), day, report, trade_report)
	for contract_id in carried_active:
		var active_contract: Dictionary = carried_active[contract_id]
		var active_region := str(active_contract.get("region", ""))
		if board.has(active_region):
			(board[active_region] as Array).append(active_contract)
	board_version = BOARD_VERSION
	_save()

func _generate_region_contracts(region_id: String, day: int, report: Dictionary, trade_report: Dictionary = {}) -> Array:
	var candidates := _living_candidates(region_id, report, trade_report)
	var entries: Array = []
	var seed_value: int = absi((region_id + str(day)).hash())
	var fallback_index := (seed_value + day % TYPES.size()) % TYPES.size()
	var regional_heat := int(competition.get(region_id, 0))
	var tier := clampi(1 + int(maxi(int(reputation.get(region_id, 0)), 0) / 35) + int(regional_heat / 120), 1, 5)
	for i in range(4):
		var spec: Dictionary
		if i < candidates.size():
			spec = candidates[i].duplicate(true)
		else:
			spec = TYPES[(fallback_index + (i - candidates.size()) * 2) % TYPES.size()].duplicate(true)
			spec["source_signal"] = "regional_rotation"
		spec["id"] = "%s_%d_v%d_%d" % [region_id, day, BOARD_VERSION, i]
		spec["region"] = region_id
		spec["tier"] = tier
		spec["target"] = maxi(1, int(spec.get("target", 1)) + (tier - 1) * 2)
		spec["gold"] = int(spec.get("gold", 50)) * tier
		spec["rep"] = int(spec.get("rep", 5)) + tier * 2
		spec["progress"] = 0
		spec["status"] = "available"
		entries.append(spec)
	return entries

func _living_candidates(region_id: String, report: Dictionary, trade_report: Dictionary = {}) -> Array:
	var candidates: Array = []
	if report.is_empty():
		return candidates
	if trade_report.is_empty():
		trade_report = WorldLifeSimulation.get_trade_network_report()
	var simulation_region := str(SIMULATION_REGIONS.get(region_id, region_id))
	var economy: Dictionary = report.get("economy", {})
	var prices: Dictionary = report.get("prices", {})
	for need in COMMODITY_NEEDS:
		var commodity := str(need.id)
		var stock := float(economy.get(commodity, 0.0))
		var threshold := float(need.threshold)
		var base_price := float({"food":4.0,"medicine":14.0,"tools":18.0,"timber":7.0,"herbs":9.0,"ore":12.0,"leather":10.0}.get(commodity, 5.0))
		var price_pressure := float(prices.get(commodity, base_price)) / base_price
		var shortage_score := maxf((threshold - stock) / threshold, 0.0)
		if shortage_score < 0.12 and price_pressure < 1.35:
			continue
		var need_name := str(need.name)
		var candidate := {
			"kind":"gather",
			"title":"Restock Regional %s" % need_name.capitalize(),
			"desc":"Local %s stocks are low or prices are rising. Gather provisions and supplies for the regional stores." % need_name,
			"target":int(need.target),
			"gold":int(need.gold) + int(round(maxf(price_pressure - 1.0, 0.0) * 20.0)),
			"rep":8,
			"source_signal":"shortage",
			"commodity":commodity,
			"priority":shortage_score * 100.0 + maxf(price_pressure - 1.0, 0.0) * 25.0
		}
		if commodity in ["ore", "timber", "herbs"]:
			candidate["resource_id"] = commodity
		candidates.append(candidate)
	var in_transit: Array = trade_report.get("in_transit", []).duplicate(true)
	in_transit.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return str(a.get("shipment_id", "")) < str(b.get("shipment_id", "")))
	for shipment_variant in in_transit:
		if not shipment_variant is Dictionary:
			continue
		var shipment: Dictionary = shipment_variant
		if str(shipment.get("to", "")) != simulation_region:
			continue
		var shipment_commodity := str(shipment.get("commodity", "goods"))
		var shipment_from := str(shipment.get("from", "nearby"))
		var shipment_amount := float(shipment.get("amount", 0.0))
		candidates.append({
			"kind":"gather",
			"title":"Support the %s Caravan" % shipment_commodity.capitalize(),
			"desc":"A caravan from %s is bringing %.1f %s to local stores. Gather useful supplies to support the trade route." % [shipment_from.replace("_", " "), shipment_amount, shipment_commodity],
			"target":5,
			"gold":105,
			"rep":9,
			"source_signal":"trade_shipment",
			"shipment_id":str(shipment.get("shipment_id", "")),
			"commodity":shipment_commodity,
			"priority":45.0 + minf(shipment_amount, 20.0)
		})
	var pressures: Dictionary = report.get("territory_pressure", {})
	var threat_id := ""
	var threat_level := 0.0
	for faction in pressures:
		if float(pressures[faction]) > threat_level:
			threat_id = str(faction)
			threat_level = float(pressures[faction])
	if threat_level >= 12.0:
		candidates.append({
			"kind":"hunt",
			"title":"Drive Back %s" % threat_id.replace("_", " ").capitalize(),
			"desc":"Regional scouts report rising %s pressure. Hunt hostile forces to protect local roads." % threat_id.replace("_", " "),
			"target":clampi(3 + int(threat_level / 25.0), 3, 10),
			"gold":100 + int(threat_level),
			"rep":10,
			"source_signal":"threat",
			"threat_id":threat_id,
			"priority":threat_level
		})
	var event: Dictionary = report.get("event", {})
	if not event.is_empty():
		var event_title := str(event.get("title", "Regional disturbance"))
		candidates.append({
			"kind":"explore",
			"title":"Investigate: %s" % event_title,
			"desc":"Explore the region and report on the active event: %s." % str(event.get("detail", event_title)),
			"target":1,
			"gold":115,
			"rep":10,
			"source_signal":"event",
			"event_id":str(event.get("id", "")),
			"priority":55.0 + float(event.get("remaining", 0))
		})
	if float(report.get("settlement_supply", 100.0)) < 65.0:
		candidates.append({
			"kind":"gather",
			"title":"Provision the Settlements",
			"desc":"Settlement supplies are running low. Gather useful resources for local recovery.",
			"target":7,
			"gold":95,
			"rep":9,
			"source_signal":"settlement_supply",
			"priority":(65.0 - float(report.get("settlement_supply", 100.0))) * 1.5
		})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var a_priority := float(a.get("priority", 0.0))
		var b_priority := float(b.get("priority", 0.0))
		if is_equal_approx(a_priority, b_priority):
			return str(a.get("title", "")) < str(b.get("title", ""))
		return a_priority > b_priority)
	return candidates

func get_contracts(region_id: String = "elyndor_heartlands") -> Array:
	_roll_daily_board()
	return (board.get(region_id, []) as Array).duplicate(true)

func accept_contract(contract_id: String) -> bool:
	_roll_daily_board()
	for region in board:
		for contract in board[region]:
			if str(contract.id) == contract_id and str(contract.status) == "available":
				if accepted.size() >= MAX_ACTIVE_CONTRACTS:
					EventBus.toast.emit("You can hold up to %d active commissions. Complete or abandon one first." % MAX_ACTIVE_CONTRACTS, "info")
					return false
				contract.status = "active"
				var accepted_contract: Dictionary = contract.duplicate(true)
				accepted_contract["region"] = str(region)
				accepted_contract["status"] = "active"
				accepted[contract_id] = accepted_contract
				_save()
				contracts_changed.emit(str(region), get_contracts(str(region)))
				return true
	return false

func abandon_contract(contract_id: String) -> bool:
	if not accepted.has(contract_id):
		return false
	var region := str(accepted[contract_id].region)
	accepted.erase(contract_id)
	for contract in board.get(region, []):
		if str(contract.id) == contract_id:
			contract.status = "abandoned"
	_save()
	contracts_changed.emit(region, get_contracts(region))
	return true

func record_progress(kind: String, amount: int = 1, region_id: String = "", subject_id: String = "") -> void:
	if amount <= 0:
		return
	var target_region := region_id if not region_id.is_empty() else current_contract_region()
	for id in accepted.keys():
		var data: Dictionary = accepted[id]
		if str(data.kind) != kind or str(data.region) != target_region:
			continue
		var required_resource := str(data.get("resource_id", ""))
		if not required_resource.is_empty() and required_resource != subject_id:
			continue
		data.progress = mini(int(data.progress) + amount, int(data.target))
		for contract in board.get(target_region, []):
			if str(contract.id) == str(id):
				contract.progress = int(data.progress)
		contract_progressed.emit(str(id), int(data.progress), int(data.target))
		if int(data.progress) >= int(data.target):
			_complete(str(id))
	_save()

func _complete(contract_id: String) -> void:
	if not accepted.has(contract_id):
		return
	var data: Dictionary = accepted[contract_id]
	var region := str(data.region)
	var gold := int(data.gold)
	var rep := int(data.rep)
	PlayerData.add_gold(gold)
	if is_instance_valid(GuildSystem):
		GuildSystem.add_renown(maxi(1, int(rep / 2)), "Regional commission: %s" % contract_id)
	reputation[region] = clampi(int(reputation.get(region, 0)) + rep, -100, 500)
	competition[region] = clampi(int(competition.get(region, 0)) + rep * 2, 0, 1000)
	var sim_region := str(SIMULATION_REGIONS.get(region, region))
	var consequence: Dictionary = WorldLifeSimulation.apply_commission_consequence(sim_region, data)
	var outcome_effect := str(consequence.get("effect", "Your work improved regional confidence."))
	var outcomes: Array = PlayerData.stats.get(OUTCOME_KEY, [])
	if not outcomes is Array:
		outcomes = []
	outcomes.append({"at":Time.get_unix_time_from_system(), "contract_id":contract_id, "title":str(data.get("title", "Regional commission")), "region":region, "effect":outcome_effect, "gold":gold, "reputation":rep})
	while outcomes.size() > MAX_COMPLETED_HISTORY:
		outcomes.pop_front()
	PlayerData.stats[OUTCOME_KEY] = outcomes
	if is_instance_valid(WorldMemorySystem):
		WorldMemorySystem.record_player_action("commission_complete", "%s — %s" % [str(data.get("title", "Regional commission")), outcome_effect], sim_region, 3)
	if is_instance_valid(ElyndorRegionLife) and region == "elyndor_heartlands":
		ElyndorRegionLife.record_discovery("commission_" + contract_id, str(data.get("title", "Regional commission")), "commission", outcome_effect)
	completed_ids.append(contract_id)
	while completed_ids.size() > MAX_COMPLETED_HISTORY:
		completed_ids.pop_front()
	accepted.erase(contract_id)
	for contract in board.get(region, []):
		if str(contract.id) == contract_id:
			contract.status = "completed"
	contract_completed.emit(contract_id, gold, rep)
	EventBus.toast.emit("Guild contract complete: +%d gold, +%d regional reputation" % [gold, rep], "levelup")
	EventBus.activity.emit("Guild commission completed in %s" % region.replace("_", " ").capitalize(), "guild")
	contracts_changed.emit(region, get_contracts(region))

func get_recent_outcomes(limit: int = 12) -> Array:
	var outcomes: Array = PlayerData.stats.get(OUTCOME_KEY, [])
	if not outcomes is Array:
		return []
	var start := maxi(0, outcomes.size() - clampi(limit, 1, MAX_COMPLETED_HISTORY))
	return outcomes.slice(start)

func regional_reputation(region_id: String) -> int:
	return int(reputation.get(region_id, 0))

func regional_competition_score(region_id: String) -> int:
	return int(competition.get(region_id, 0))

func regional_competition_tier(region_id: String) -> String:
	var score := regional_competition_score(region_id)
	if score >= 700: return "Dominant"
	if score >= 400: return "Contender"
	if score >= 150: return "Rising"
	return "Unproven"

func regional_rank(region_id: String) -> String:
	var value := regional_reputation(region_id)
	if value >= 250: return "Exalted"
	if value >= 150: return "Honoured"
	if value >= 75: return "Trusted"
	if value >= 25: return "Recognised"
	if value < 0: return "Distrusted"
	return "Unknown"

func _on_entity_died(entity: Node) -> void:
	if is_instance_valid(entity) and entity.is_in_group("enemy"):
		record_progress("hunt")

func _on_activity(message: String, category: String) -> void:
	# Activity messages are a compatibility bridge for legacy systems. Explicit
	# record_progress calls are preferred for exact item/species accounting.
	var text := message.to_lower()
	var kind := ""
	if category == "loot" and (text.contains("herb") or text.contains("ore") or text.contains("wood") or text.contains("resource")): kind = "gather"
	elif category == "combat" and (text.contains("defeat") or text.contains("slain") or text.contains("hunted")): kind = "hunt"
	elif category == "exploration" and (text.contains("discover") or text.contains("charted")): kind = "explore"
	elif category == "crafting" or text.begins_with("crafted "): kind = "craft"
	elif category == "fishing" or text.contains("caught a fish"): kind = "fish"
	elif category == "dungeon" and (text.contains("floor") or text.contains("descend")): kind = "dungeon"
	if kind != "":
		record_progress(kind)

func _save() -> void:
	PlayerData.stats[SAVE_KEY] = {"version":BOARD_VERSION, "day":current_day, "board":board, "accepted":accepted, "completed":completed_ids, "reputation":reputation, "competition":competition}

func _load() -> void:
	var value: Variant = PlayerData.stats.get(SAVE_KEY, {})
	if value is Dictionary:
		board_version = int(value.get("version", 0))
		current_day = int(value.get("day", -1))
		board = value.get("board", {})
		accepted = value.get("accepted", {})
		completed_ids = value.get("completed", [])
		reputation = value.get("reputation", {})
		competition = value.get("competition", {})
	if not accepted is Dictionary:
		accepted = {}
	var accepted_ids: Array = accepted.keys()
	accepted_ids.sort()
	while accepted_ids.size() > MAX_ACTIVE_CONTRACTS:
		accepted.erase(accepted_ids.pop_front())
	while completed_ids.size() > MAX_COMPLETED_HISTORY:
		completed_ids.pop_front()
