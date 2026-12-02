extends Area3D

const MONSTER_SCENE = preload("res://scenes/monster.tscn")
const GUARDIAN_NAMES := {
	"grave_knight": "Restless Warden",
	"rune_stalker": "Rune-Bound Sentinel",
	"bronze_sentinel": "Bronze Warden",
}

var _cd: float = 0.0

func _process(delta: float) -> void:
	_cd = maxf(_cd - delta, 0.0)

func can_interact() -> bool:
	return _cd <= 0.0

func get_prompt() -> String:
	match str(get_meta("poi_type", "")):
		"waystone":
			return "Touch %s" % str(get_meta("poi_name", "Waystone"))
		"ruin":
			if _ruin_looted():
				return "Study %s" % str(get_meta("poi_name", "Ruin"))
			return "Search %s for relics" % str(get_meta("poi_name", "Ruin"))
	return "Pray at %s" % str(get_meta("poi_name", "Shrine"))

func interact(player: Node3D = null) -> void:
	match str(get_meta("poi_type", "")):
		"waystone":
			_touch_waystone(player)
		"ruin":
			_search_ruin(player)
		_:
			_pray_shrine(player)

func _pray_shrine(player: Node3D) -> void:
	_cd = 120.0
	var shrine_name := str(get_meta("poi_name", "Shrine"))
	if player and player.get("health"):
		player.health.heal(25.0)
	PlayerData.add_gold(5)
	if player and player.get("skills"):
		player.skills.train("exploration", 0.4)
	_grant_shrine_offering(shrine_name, player)
	if is_instance_valid(ElyndorRegionLife):
		ElyndorRegionLife.record_discovery("shrine_" + shrine_name.to_lower().replace(" ", "_"), shrine_name, "landmark", "The shrine record suggests the next clue lies toward a waystone or hidden ruin.")
	EventBus.toast.emit("The shrine grants a quiet blessing.", "levelup")
	EventBus.activity.emit("Prayed at %s" % shrine_name, "world")
	var sg = get_tree().get_first_node_in_group("settlement_growth")
	if sg:
		sg.add_progress("elyndor", 1.5)

func _grant_shrine_offering(shrine_name: String, player: Node3D) -> void:
	var stored_value: Variant = PlayerData.stats.get("shrine_offerings", {})
	var given: Dictionary = stored_value.duplicate(true) if stored_value is Dictionary else {}
	if bool(given.get(shrine_name, false)):
		return
	given[shrine_name] = true
	PlayerData.stats["shrine_offerings"] = given
	var offering_value: Variant = get_meta("shrine_offering", {})
	if offering_value is Dictionary:
		for item_id in (offering_value as Dictionary).keys():
			PlayerData.add_item(str(item_id), int((offering_value as Dictionary)[item_id]))
	if player and player.get("skills"):
		player.skills.train("spiritual_sense", 0.5)
	EventBus.toast.emit("The shrine's first offering is yours: %s" % str(get_meta("shrine_lore", "")), "levelup")

func _search_ruin(player: Node3D) -> void:
	var ruin_name := str(get_meta("poi_name", "Ruin"))
	if _ruin_looted():
		_cd = 45.0
		EventBus.toast.emit(str(get_meta("ruin_lore", "The stones keep their silence.")), "info")
		EventBus.activity.emit("Studied %s" % ruin_name, "exploration")
		if player and player.get("skills"):
			player.skills.train("archaeology", 0.15)
		return
	_cd = 10.0
	_mark_ruin_looted()
	if is_instance_valid(ElyndorRegionLife):
		ElyndorRegionLife.record_discovery("ruin_" + ruin_name.to_lower().replace(" ", "_"), ruin_name, "secret", str(get_meta("ruin_lore", "A hidden inscription points toward another forgotten place.")))
	var reward_value: Variant = get_meta("ruin_reward", {})
	if reward_value is Dictionary:
		for item_id in (reward_value as Dictionary).keys():
			var amount := int((reward_value as Dictionary)[item_id])
			if str(item_id) == "gold":
				PlayerData.add_gold(amount)
			else:
				PlayerData.add_item(str(item_id), amount)
	if player and player.get("skills"):
		player.skills.train("archaeology", 0.9)
		player.skills.train("ancient_lore", 0.4)
		player.skills.train("exploration", 0.5)
	_awaken_ruin_guardians()
	EventBus.toast.emit("You prise a relic from the altar. The old wardens wake!", "levelup")
	EventBus.toast.emit(str(get_meta("ruin_lore", "")), "info")
	EventBus.activity.emit("Disturbed %s and awakened its wardens" % ruin_name, "world")

func _awaken_ruin_guardians() -> void:
	var ids_value: Variant = get_meta("ruin_guardians", ["rune_stalker"])
	if not (ids_value is Array):
		return
	var ids: Array = ids_value
	for i in range(ids.size()):
		var monster: Monster = MONSTER_SCENE.instantiate()
		var monster_id := str(ids[i])
		monster.monster_id = monster_id
		monster.display_name = str(GUARDIAN_NAMES.get(monster_id, monster_id.replace("_", " ").capitalize()))
		monster.max_hp = 58.0 + float(i) * 12.0
		monster.damage = 10.0 + float(i) * 2.0
		monster.move_speed = 2.8
		monster.aggro_range = 16.0
		monster.attack_range = 2.0
		monster.leash_range = 24.0
		monster.xp_train = 0.45
		monster.gold_min = 3
		monster.gold_max = 10
		monster.position = Vector3(2.4 if i % 2 == 0 else -2.4, 0.4, 1.8)
		add_child(monster)

func _ruin_looted() -> bool:
	var stored_value: Variant = PlayerData.stats.get("ruin_looted", {})
	if not (stored_value is Dictionary):
		return false
	return bool((stored_value as Dictionary).get(str(get_meta("poi_name", "")), false))

func _mark_ruin_looted() -> void:
	var stored_value: Variant = PlayerData.stats.get("ruin_looted", {})
	var stored: Dictionary = stored_value.duplicate(true) if stored_value is Dictionary else {}
	stored[str(get_meta("poi_name", ""))] = true
	PlayerData.stats["ruin_looted"] = stored

func _touch_waystone(player: Node3D) -> void:
	_cd = 45.0
	var stone_name := str(get_meta("poi_name", "Waystone"))
	var newly := PlayerData.discover_zone(stone_name)
	if player and player.get("skills"):
		player.skills.train("exploration", 1.5 if newly else 0.25)
	if newly:
		PlayerData.add_item("mana_crystal", 1)
		if is_instance_valid(ElyndorRegionLife):
			ElyndorRegionLife.record_discovery("waystone_" + stone_name.to_lower().replace(" ", "_"), stone_name, "waystone", "A waystone chart links this route to distant landmarks and the western trade road.")
		EventBus.toast.emit("%s is charted on your map. Its old spark settles in your pack." % stone_name, "levelup")
	else:
		EventBus.toast.emit("%s hums with old power." % stone_name, "levelup")
	EventBus.activity.emit("Touched %s" % stone_name, "world")
