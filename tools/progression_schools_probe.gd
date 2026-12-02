extends Node

# Development probe: base-skill start, age windows, schools, NPC schooling and
# monster den births.

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_PROGRESSION %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_run_checks()
	elif _stage == 1 and _t >= 4.5:
		_stage = 2
		_capture("skills_schools.png")
		_finish()

func _run_checks() -> void:
	var player: Player = GameManager.player
	if player == null:
		_check(false, "player present")
		_finish()
		return
	var fresh := SkillSystem.new()
	fresh.reset()
	var known_count := 0
	for id in fresh.known_skills.keys():
		if bool(fresh.known_skills[id]):
			known_count += 1
	_check(known_count == 1 and fresh.is_skill_discovered("unarmed"), "new character starts with one base skill", "known=%d" % known_count)
	_check(fresh.get_value("unarmed") >= 1.0, "base Unarmed starts at 1.0", "%.2f" % fresh.get_value("unarmed"))
	_check(SkillSystem.SKILLS.has("strength") and SkillSystem.SKILLS.has("constitution"), "Strength and Constitution exist")
	_check(fresh.min_age_for("strength") == 3, "Strength opens at age 3")
	_check(fresh.min_age_for("swordsmanship") == 5, "Swordsmanship opens at age 5")
	_check(fresh.min_age_for("cultivation") == 8, "Cultivation opens at age 8")
	_check(fresh.age_training_mult("strength", 2.0) == 0.0, "skills cannot be trained below their age")
	_check(fresh.age_training_mult("strength", 10.0) >= 0.5, "age 10 trains at a learning rate", "%.2f" % fresh.age_training_mult("strength", 10.0))
	_check(fresh.age_training_mult("strength", 75.0) < 0.6, "physical skill training slows with age", "%.2f" % fresh.age_training_mult("strength", 75.0))
	_check(fresh.age_training_mult("wisdom", 75.0) > fresh.age_training_mult("strength", 75.0), "mental skills age better than physical ones")
	fresh.values["strength"] = 40.0
	var decayed := fresh.apply_ageing(75.0)
	_check(decayed > 0 and fresh.get_value("strength") < 40.0, "physical skills decline after their decline age", "strength=%.2f" % fresh.get_value("strength"))
	fresh.free()

	# Reset the live player so this probe observes a clean start.
	player.current_age = 12.0
	player.skills.reset()
	var live_known := 0
	for id in player.skills.known_skills.keys():
		if bool(player.skills.known_skills[id]):
			live_known += 1
	_check(live_known == 1, "live player begins with only Unarmed", "known=%d" % live_known)
	player.current_age = 2.0
	var too_young_gain: float = player.skills.train("swordsmanship", 2.0, true)
	_check(too_young_gain == 0.0 and not player.skills.is_skill_discovered("swordsmanship"), "live training is blocked below the age limit")
	player.current_age = 12.0

	_check(SchoolSystem.SCHOOLS.size() >= 5, "five schools registered", "count=%d" % SchoolSystem.SCHOOLS.size())
	_check(SchoolSystem.school_for_teacher("Mistress Aline") == "elyndor_common", "Mistress Aline runs the common school")
	_check(SchoolSystem.school_for_teacher("Master Ren") == "house_of_blade", "Master Ren runs the House of the Blade")
	_check(SchoolSystem.school_teaching("strength") != "", "Strength has a school path")
	PlayerData.add_gold(100)
	var gold_before := PlayerData.gold
	_check(SchoolSystem.enroll("house_of_blade"), "player can pay the House of the Blade's fee")
	_check(PlayerData.gold == gold_before - 25, "House of the Blade tuition is deducted", "%d -> %d" % [gold_before, PlayerData.gold])
	_check(SchoolSystem.is_enrolled("house_of_blade"), "enrolment is recorded")
	var learnable: Array[String] = SchoolSystem.learnable_skills("house_of_blade")
	_check(learnable.has("swordsmanship"), "unknown sword discipline is learnable", "learnable=%s" % str(learnable))
	var learned: bool = SchoolSystem.learn("house_of_blade", "swordsmanship")
	_check(learned and player.skills.is_skill_discovered("swordsmanship"), "school lesson grants the skill")
	_check(player.skills.get_value("swordsmanship") > 0.0, "school lesson grants starter practice", "%.2f" % player.skills.get_value("swordsmanship"))

	var aline: Node = null
	for npc in get_tree().get_nodes_in_group("npc"):
		if str(npc.get("npc_name")) == "Mistress Aline":
			aline = npc
			break
	_check(aline != null, "Mistress Aline is present in Elyndor")
	if aline != null:
		var choices: Array = []
		aline.call("_add_school_choices", choices)
		var found_enrol := false
		for choice in choices:
			if str(choice.get("id", "")).begins_with("school_enroll:"):
				found_enrol = true
		_check(found_enrol, "school teacher offers enrolment choices")

	var test_life := {"household": "", "role": "child", "region_id": "elyndor", "age_days": 6 * 365}
	LivingWorldSystem.call("_update_schooling", "Probe Child", test_life, 6 * 365)
	_check(str(test_life.get("school_id", "")) != "", "NPC child enrols in school at age 6", "school=%s" % str(test_life.get("school_id", "")))
	LivingWorldSystem.call("_update_schooling", "Probe Child", test_life, 18 * 365)
	_check(bool(test_life.get("school_graduated", false)), "NPC child graduates at 18", "focus=%s" % str(test_life.get("school_focus", "")))

	var director: OverworldThreatDirector = get_tree().get_first_node_in_group("threat_director") as OverworldThreatDirector
	_check(director != null, "threat director present")
	if director != null:
		var origin := Vector2(player.global_position.x, player.global_position.z)
		var den_point: Vector2 = director.call("_find_territory_point", origin, 60.0, 140.0)
		_check(den_point != Vector2.INF, "found a valid den site")
		if den_point != Vector2.INF:
			var region_id := WorldGeography.region_id_at(den_point.x, den_point.y)
			var territory: Dictionary = director.call("_create_territory", den_point, "slime", region_id)
			territory["strength"] = 4
			var births_before := int(territory.get("births", 0))
			for _tick in range(8):
				# Keep room below the director's active cap so this measures breeding.
				for child in director.get_children():
					if child is Monster and not bool(child.get_meta("den_birth", false)):
						director.remove_child(child)
						child.queue_free()
				director.call("_grow_territories", player, origin)
			var births_after := int(territory.get("births", 0))
			_check(births_after > births_before, "den brood produces a birth", "births=%d children=%d" % [births_after, director.get_child_count()])
			var young_found: Monster = null
			for child in director.get_children():
				if child is Monster and bool(child.get_meta("den_birth", false)):
					young_found = child as Monster
					break
			_check(young_found != null, "young broodling spawned in the den")
			if young_found != null:
				_check(young_found.growth_rank < 0, "broodling is marked young", "rank=%d" % young_found.growth_rank)
				_check(young_found.display_name.begins_with("Young "), "broodling name reads Young", young_found.display_name)

	var story := _main.get_node_or_null("StoryLayer")
	if story:
		story._showing = false
		story._queue.clear()
		if story._card:
			story._card.visible = false
	var menu: GameMenu = get_tree().get_first_node_in_group("game_menu") as GameMenu
	if menu != null:
		menu.open_tab(GameMenu.Tab.SKILLS)
		_check(menu.is_open, "skills menu opened for capture")
	else:
		_check(false, "game menu present")

func _capture(name: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png("res://captures/" + name)
	print("CAPTURE res://captures/%s err=%d" % [name, err])

func _finish() -> void:
	print("PROBE_PROGRESSION RESULT checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
