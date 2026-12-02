extends Node

# Development probe: Shift+E second actions on props, and talking/using the city
# crowd. Checks real consequences (gold, items, cooldowns), not just prompts.
const WorldTeardown := preload("res://tools/world_teardown.gd")
const PROP := preload("res://systems/prop_interaction.gd")

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D

func _ready() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_VERBS %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " - " + detail)])

func _prop(kind: String) -> Node3D:
	var p: Node3D = PROP.new()
	p.set("kind", kind)
	_main.add_child(p)
	return p

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_t = 0.0
		var player: Player = GameManager.player
		player.set("_invuln", 999.0)
		player.set_physics_process(false)
		var center := TerrainNoise.CITY_CENTER
		var away := (TerrainNoise.VILLAGE_CENTER - center).normalized()
		var spot := center + away * 40.0
		var noise := TerrainNoise.new(GameManager.world_seed)
		player.global_position = Vector3(spot.x, noise.get_height(spot.x, spot.y) + 1.0, spot.y)
		var day = get_tree().get_first_node_in_group("day_night")
		if day != null:
			day.set("time_of_day", 0.5)
	elif _stage == 1 and _t >= 6.0:
		_stage = 2
		_run()

func _run() -> void:
	var player: Player = GameManager.player
	PlayerData.gold = 100

	# --- props: second actions pay out and then cool down ---
	var wood := _prop("woodpile")
	_check(wood.get_prompt().contains("[Shift+E]"), "woodpile prompt advertises its second action", wood.get_prompt())
	var gold0 := PlayerData.gold
	_check(bool(wood.call("interact_alt", player)), "chopping firewood works")
	_check(PlayerData.gold > gold0, "odd job pays coin", "%d -> %d" % [gold0, PlayerData.gold])
	var gold1 := PlayerData.gold
	_check(not bool(wood.call("interact_alt", player)) and PlayerData.gold == gold1, "odd job cannot be spammed")
	wood.call("interact", player)
	_check(wood.get("_cooldown") > 0.0, "first action still works alongside the second")
	_check(wood.call("can_interact") == (not str(wood.call("alt_label")).is_empty()), "prop stays targetable only while an action is ready")

	var planter := _prop("planter")
	var herbs0 := PlayerData.count_item("dry_herb")
	planter.call("interact_alt", player)
	_check(PlayerData.count_item("dry_herb") == herbs0 + 1, "planter yields a herb")

	var scare := _prop("scarecrow")
	PlayerData.remove_item("hay", PlayerData.count_item("hay"))
	var g := PlayerData.gold
	scare.call("interact_alt", player)
	_check(PlayerData.gold == g, "scarecrow needs hay before it pays")
	PlayerData.add_item("hay", 1)
	scare.set("_alt_cooldown", 0.0)
	scare.call("interact_alt", player)
	_check(PlayerData.count_item("hay") == 0 and PlayerData.gold == g + 2, "mending the scarecrow spends hay and pays")

	var fountain := _prop("fountain")
	g = PlayerData.gold
	fountain.call("interact_alt", player)
	_check(PlayerData.gold <= g - 1 + 6 and PlayerData.gold >= g - 1, "fountain wish costs a coin")

	# --- stall: sell when carrying goods, buy otherwise ---
	var stall := _prop("stall")
	PlayerData.add_item("wheat", 3)
	g = PlayerData.gold
	_check(str(stall.call("alt_label")).begins_with("Sell"), "stall offers to sell carried goods", str(stall.call("alt_label")))
	stall.call("interact_alt", player)
	_check(PlayerData.count_item("wheat") == 0 and PlayerData.gold > g, "selling converts goods to gold", "%d -> %d" % [g, PlayerData.gold])
	_check(str(stall.call("alt_label")).is_empty(), "stall pauses briefly between deals")
	stall.set("_alt_cooldown", 0.0)
	_check(str(stall.call("alt_label")).begins_with("Buy") or str(stall.call("alt_label")).begins_with("Sell"), "stall then offers to buy or sell again")
	for item_id in WorldVerbs.SELLABLE:
		PlayerData.remove_item(item_id, PlayerData.count_item(item_id))
	stall.set("_alt_cooldown", 0.0)
	g = PlayerData.gold
	var before_items := PlayerData.count_item(WorldVerbs.stall_item(int(stall.call("_stall_seed"))))
	stall.call("interact_alt", player)
	_check(PlayerData.gold < g, "buying costs gold", "%d -> %d" % [g, PlayerData.gold])
	_check(PlayerData.count_item(WorldVerbs.stall_item(int(stall.call("_stall_seed")))) == before_items + 1, "buying delivers the item")
	for item_id in WorldVerbs.SELLABLE:
		PlayerData.remove_item(item_id, PlayerData.count_item(item_id))
	PlayerData.gold = 0
	stall.set("_alt_cooldown", 0.0)
	stall.call("interact_alt", player)
	_check(PlayerData.gold == 0 and PlayerData.count_item(WorldVerbs.stall_item(int(stall.call("_stall_seed")))) == 0, "a broke player cannot buy")

	# --- Shift+E routes through the player to the focused prop ---
	var bench := _prop("bench")
	bench.global_position = player.global_position + Vector3(0, 0.2, 0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	PlayerData.gold = 50
	_check(bool(player.call("_try_interact_alt")), "player routes Shift+E to the focused prop")
	player.focus_target = null
	_check(not bool(player.call("_try_interact_alt")), "Shift+E with nothing in focus does nothing")

	# --- the crowd: everyone nearby can be talked to and used ---
	var crowd := _main.get_node_or_null("Settlements/AurelianReach/CityCrowd") as CityCrowd
	_check(crowd != null, "city crowd present")
	if crowd == null:
		_finish()
		return
	var local_player: Vector3 = crowd.to_local(player.global_position)
	var near_enabled := 0
	var far_enabled := 0
	for w in crowd._walkers:
		var talk: CrowdTalk = w["talk"]
		var d: float = Vector2(w["pos"]).distance_to(Vector2(local_player.x, local_player.z))
		if talk.is_in_group("interactable"):
			if d < 8.0:
				near_enabled += 1
			else:
				far_enabled += 1
	_check(far_enabled == 0, "only people near the player are targetable", "far=%d near=%d" % [far_enabled, near_enabled])

	PlayerData.gold = 100
	var seen := {}
	for w in crowd._walkers:
		var kind: String = w["kind"]
		if seen.has(kind):
			continue
		seen[kind] = true
		var talk: CrowdTalk = w["talk"]
		_check(talk.get_prompt().begins_with("Talk to"), "%s can be talked to" % kind, talk.get_prompt())
		_check(talk.get_prompt().contains("[Shift+E]"), "%s has a second action" % kind)
		talk.call("interact", player)
		_check(talk.get("_cooldown") > 0.0, "%s answers" % kind)
		var gb := PlayerData.gold
		_check(bool(talk.call("interact_alt", player)), "%s second action runs" % kind)
		if kind == "citizen":
			_check(PlayerData.gold == gb - CrowdTalk.RUMOUR_PRICE, "a rumour costs %d gold" % CrowdTalk.RUMOUR_PRICE)
		if kind == "merchant":
			_check(PlayerData.gold != gb, "merchant trades")
		_check(float(w["wait"]) >= 4.0 or kind == "child", "%s stops to talk" % kind)
	_check(seen.size() == 5, "all five kinds of townsfolk are usable", str(seen.keys()))
	_finish()

func _finish() -> void:
	print("PROBE_VERBS RESULT checks=%d failures=%d" % [_checks, _failures])
	set_process(false)
	await WorldTeardown.drain(get_tree(), _main)
	get_tree().quit(1 if _failures > 0 else 0)
