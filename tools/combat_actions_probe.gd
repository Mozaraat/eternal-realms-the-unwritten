extends Node

# Development probe: heavy strike, kick, stagger and the new combat poses.

var _t := 0.0
var _release_t := 0.0
var _stage := 0
var _main: Node3D
var _wolf: Monster
var _checks := 0
var _failures := 0
var _heavy_damage := 0.0

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_COMBAT %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_setup()
	elif _stage == 1 and _t >= 4.35:
		_stage = 2
		_capture("combat_heavy_windup.png")
	elif _stage == 2 and _t >= 4.75:
		_stage = 3
		_after_heavy()
	elif _stage == 3 and _t >= 4.85:
		_stage = 4
		_start_kick()
	elif _stage == 4 and _t >= 4.95:
		_stage = 5
		_capture("combat_kick.png")
	elif _stage == 5 and _t >= 5.15:
		_stage = 6
		_after_kick()
	elif _stage == 6 and _t >= 5.45:
		_stage = 7
		_pose_checks()
	elif _stage == 7 and _t >= 5.6:
		_stage = 8
		_capture("combat_roll.png")
	elif _stage == 8 and _t >= 6.1:
		_stage = 9
		_start_unarmed()
	elif _stage == 9 and _t >= 6.35:
		_stage = 10
		_begin_hold_test()
	elif _stage == 10 and GameManager.player._attack_hold_t >= Player.HEAVY_CHARGE_MIN + 0.06:
		_stage = 11
		_release_t = _t
		_release_hold_test()
	elif _stage == 11 and _t >= _release_t + 0.2:
		_stage = 12
		var p: Player = GameManager.player
		_check(p._heavy_buffer > 0.0 or p._heavy_swing_pending or p._heavy_cooldown > 0.0, "hold-release became a heavy swing", "buffer=%.2f pending=%s cooldown=%.2f" % [p._heavy_buffer, str(p._heavy_swing_pending), p._heavy_cooldown])
	elif _stage == 12 and _t >= _release_t + 0.8:
		_stage = 13
		var player: Player = GameManager.player
		_check(player._heavy_cooldown > 0.0 or player.model._attack_style == "heavy", "held swing finished as a heavy")
		_ladder_flow_checks()
		_stage = 14
		await _capture_ladder_gallery()
		_finish()

func _ladder_flow_checks() -> void:
	var sm = GameManager.player.skills
	var saved_values: Dictionary = sm.values.duplicate(true)
	var saved_discovered: Dictionary = sm.discovered_techniques.duplicate(true)
	var saved_cooldowns: Dictionary = sm._ability_cooldowns.duplicate()
	var ladder_ids: Array = ["riposte_cut", "reprise_guard", "cleaving_arc", "breakers_cadence", "worldsplitter", "hamstring", "measured_guard", "skewering_line", "steady_draw", "pinning_volley", "skyfall_arrow"]
	for tech_id in ladder_ids:
		sm.discovered_techniques[tech_id] = true
	sm._ability_cooldowns.clear()
	for pair in [["sword", "swordsmanship", "reprise_guard"], ["dagger", "dagger_mastery", "hamstring"], ["axe", "axe_mastery", "worldsplitter"], ["spear", "spear_mastery", "skewering_line"], ["bow", "archery", "skyfall_arrow"]]:
		sm.values[pair[1]] = 50.0
		sm._ability_cooldowns.clear()
		var selected: String = sm.try_flow_technique(pair[0], 6)
		_check(selected == pair[2], "%s ladder selects its expert form" % pair[0], selected)
	var available: Dictionary = {}
	for ability in sm.available_abilities():
		available[str(ability["id"])] = true
	for tech_id in ladder_ids:
		_check(available.has(tech_id), "expert ability listed " + tech_id)
	sm.values = saved_values
	sm.discovered_techniques = saved_discovered
	sm._ability_cooldowns = saved_cooldowns
	_pinning_volley_check()
	_skyfall_arrow_check()

func _pinning_volley_check() -> void:
	var player: Player = GameManager.player
	var sm: SkillSystem = player.skills
	var saved_weapon: Dictionary = PlayerData.equipment.get("weapon", {}).duplicate(true)
	var saved_values: Dictionary = sm.values.duplicate(true)
	var saved_discovered: Dictionary = sm.discovered_techniques.duplicate(true)
	var saved_cooldowns: Dictionary = sm._ability_cooldowns.duplicate()
	var saved_resolved: bool = player._attack_impact_resolved
	var saved_pending: String = player._pending_technique
	var saved_riposte: bool = player._riposte_ready
	var saved_combo: int = player._combat_combo_count
	var saved_combo_timer: float = player._combat_combo_timer
	var saved_can_attack: bool = player.can_attack
	var saved_guarding: bool = player.guarding
	var before: Array = _bow_projectiles()
	PlayerData.equipment["weapon"] = ItemDB.make("shortbow")
	player._on_equipment_changed()
	_check(player.equipped_weapon_class() == "bow", "volley check equips a bow")
	sm.values["archery"] = 25.0
	sm.discovered_techniques["pinning_volley"] = true
	sm.discovered_techniques.erase("skyfall_arrow")
	sm._ability_cooldowns.clear()
	player.guarding = false
	player.can_attack = true
	player._riposte_ready = false
	player._combat_combo_count = 4
	player._combat_combo_timer = 2.0
	player._try_attack()
	_check(player._pending_technique == "pinning_volley", "bow rhythm selects pinning volley", player._pending_technique)
	_check(player._attack_style_current == "volley", "pinning volley starts in the volley pose", player._attack_style_current)
	player._on_attack_impact()
	var fired: Array = _bow_projectiles()
	var new_arrows: Array = []
	for arrow in fired:
		if not before.has(arrow):
			new_arrows.append(arrow)
	_check(new_arrows.size() == 3, "pinning volley looses three arrows", str(new_arrows.size()))
	var all_owned: bool = new_arrows.size() == 3
	for arrow in new_arrows:
		all_owned = all_owned and (arrow as ERProjectile).source == player
	_check(all_owned, "all three volley arrows belong to the player")
	for arrow in new_arrows:
		(arrow as Node).queue_free()
	PlayerData.equipment["weapon"] = saved_weapon
	player._on_equipment_changed()
	sm.values = saved_values
	sm.discovered_techniques = saved_discovered
	sm._ability_cooldowns = saved_cooldowns
	player._attack_impact_resolved = saved_resolved
	player._pending_technique = saved_pending
	player._riposte_ready = saved_riposte
	player._combat_combo_count = saved_combo
	player._combat_combo_timer = saved_combo_timer
	player.can_attack = saved_can_attack
	player.guarding = saved_guarding

func _skyfall_arrow_check() -> void:
	var player: Player = GameManager.player
	var sm: SkillSystem = player.skills
	var saved_weapon: Dictionary = PlayerData.equipment.get("weapon", {}).duplicate(true)
	var saved_values: Dictionary = sm.values.duplicate(true)
	var saved_discovered: Dictionary = sm.discovered_techniques.duplicate(true)
	var saved_cooldowns: Dictionary = sm._ability_cooldowns.duplicate()
	var saved_resolved: bool = player._attack_impact_resolved
	var saved_pending: String = player._pending_technique
	var saved_riposte: bool = player._riposte_ready
	var saved_combo: int = player._combat_combo_count
	var saved_combo_timer: float = player._combat_combo_timer
	var saved_can_attack: bool = player.can_attack
	var saved_guarding: bool = player.guarding
	var before: Array = _bow_projectiles()
	PlayerData.equipment["weapon"] = ItemDB.make("shortbow")
	player._on_equipment_changed()
	sm.values["archery"] = 40.0
	sm.discovered_techniques["skyfall_arrow"] = true
	sm.discovered_techniques.erase("pinning_volley")
	sm._ability_cooldowns.clear()
	player.guarding = false
	player.can_attack = true
	player._riposte_ready = false
	player._combat_combo_count = 5
	player._combat_combo_timer = 2.0
	player._try_attack()
	_check(player._pending_technique == "skyfall_arrow", "expert bow rhythm selects skyfall arrow", player._pending_technique)
	_check(player._attack_style_current == "skyfall", "skyfall arrow starts in the skyfall pose", player._attack_style_current)
	player._on_attack_impact()
	var new_arrows: Array = []
	for arrow in _bow_projectiles():
		if not before.has(arrow):
			new_arrows.append(arrow)
	_check(new_arrows.size() == 1, "skyfall arrow looses one heavy projectile", str(new_arrows.size()))
	var carries_stagger: bool = false
	var carries_splash: bool = false
	if new_arrows.size() == 1:
		var arrow: ERProjectile = new_arrows[0]
		carries_stagger = is_equal_approx(arrow.stagger_duration, 0.85)
		carries_splash = is_equal_approx(arrow.impact_radius, 3.0)
	_check(carries_stagger, "skyfall arrow carries its stagger into projectile impact")
	_check(carries_splash, "skyfall arrow keeps its falling impact burst")
	for arrow in new_arrows:
		(arrow as Node).queue_free()
	PlayerData.equipment["weapon"] = saved_weapon
	player._on_equipment_changed()
	sm.values = saved_values
	sm.discovered_techniques = saved_discovered
	sm._ability_cooldowns = saved_cooldowns
	player._attack_impact_resolved = saved_resolved
	player._pending_technique = saved_pending
	player._riposte_ready = saved_riposte
	player._combat_combo_count = saved_combo
	player._combat_combo_timer = saved_combo_timer
	player.can_attack = saved_can_attack
	player.guarding = saved_guarding

func _bow_projectiles() -> Array:
	var arrows: Array = []
	for child in get_tree().current_scene.get_children():
		if child is ERProjectile and (child as ERProjectile).projectile_kind == "bow":
			arrows.append(child)
	return arrows

func _setup() -> void:
	var player: Player = GameManager.player
	if player == null:
		_check(false, "player present")
		_finish()
		return
	_check(InputMap.has_action("kick"), "kick action registered")
	var has_shift_f := false
	for ev in InputMap.action_get_events("kick"):
		if ev is InputEventKey and (ev as InputEventKey).physical_keycode == KEY_F and (ev as InputEventKey).shift_pressed:
			has_shift_f = true
	_check(has_shift_f, "kick bound to Shift+F (F alone stays tame mount)")
	_check(player.attack_style_for("sword", false) == "slash", "sword normal -> slash")
	_check(player.attack_style_for("axe", false) == "overhead", "axe normal -> overhead")
	_check(player.attack_style_for("bow", false) == "ranged", "bow normal -> ranged")
	_check(player.attack_style_for("spear", true) == "thrust", "spear heavy -> thrust")
	_check(player.attack_style_for("bow", true) == "ranged", "bow heavy -> ranged draw")
	_check(player.attack_style_for("sword", true) == "heavy", "sword heavy -> heavy")
	_check(player.attack_style_for("unarmed", false) == "unarmed", "unarmed normal -> unarmed")
	var sm = player.skills
	_check(sm.weapon_skill_id("unarmed") == "unarmed", "unarmed maps to unarmed skill")
	var story := _main.get_node_or_null("StoryLayer")
	if story:
		story._showing = false
		story._queue.clear()
		if story._card:
			story._card.visible = false

	var model = player.model
	model.play_attack(1.0, false, "thrust")
	_check(is_equal_approx(model._attack_impact_fraction, 0.32), "thrust impact fraction", str(model._attack_impact_fraction))
	model.play_attack(1.0, false, "heavy")
	_check(is_equal_approx(model._attack_impact_fraction, 0.55), "heavy impact fraction", str(model._attack_impact_fraction))
	model.play_attack(1.0, false, "unarmed")
	_check(is_equal_approx(model._attack_impact_fraction, 0.3), "unarmed impact fraction", str(model._attack_impact_fraction))
	for pair in [["riposte", 0.3], ["sweep", 0.45], ["breaker", 0.38], ["worldsplitter", 0.6], ["hamstring", 0.32], ["guard_thrust", 0.36], ["line_thrust", 0.3], ["draw", 0.52], ["volley", 0.44], ["skyfall", 0.5]]:
		model.play_attack(1.0, false, pair[0])
		_check(is_equal_approx(model._attack_impact_fraction, pair[1]), "impact fraction " + pair[0], str(model._attack_impact_fraction))
	var ladder_ids: Array = ["riposte_cut", "reprise_guard", "cleaving_arc", "breakers_cadence", "worldsplitter", "hamstring", "measured_guard", "skewering_line", "steady_draw", "pinning_volley", "skyfall_arrow"]
	for tech_id in ladder_ids:
		_check(SkillSystem.TECHNIQUE_REQUIREMENTS.has(tech_id) and sm.technique_style(tech_id) != "", "technique registered " + tech_id)
	_check(sm.technique_style("riposte_cut") == "riposte", "riposte cut style")
	_check(sm.technique_style("worldsplitter") == "worldsplitter", "worldsplitter style")
	_check(sm.technique_style("skyfall_arrow") == "skyfall", "skyfall arrow style")
	model._attack_t = -1.0

	var noise := TerrainNoise.new(GameManager.world_seed)
	var fwd: Vector3 = -player.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var spot: Vector3 = player.global_position + fwd * 2.1
	spot.y = noise.get_height(spot.x, spot.z) + 0.4
	_wolf = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
	_wolf.monster_id = "grey_wolf"
	_wolf.aggro_range = 0.0
	player.get_parent().add_child(_wolf)
	_wolf.global_position = spot
	_wolf.health.max_health = 5000.0
	_wolf.health.current_health = 5000.0
	_wolf.state = Monster.State.IDLE
	_wolf.set_physics_process(false)
	_heavy_damage = _wolf.health.current_health
	player.can_attack = true
	player._heavy_cooldown = 0.0
	player._heavy_buffer = 0.0
	player.guarding = false
	player._try_heavy_attack()
	_check(player._heavy_swing_pending, "heavy swing pending")
	_check(player._heavy_cooldown > 0.0, "heavy cooldown armed")
	print("PROBE_COMBAT heavy_start player=%s wolf=%s" % [str(player.global_position), str(_wolf.global_position)])

func _after_heavy() -> void:
	var player: Player = GameManager.player
	_check(player._attack_impact_resolved, "heavy impact resolved")
	_check(not player._heavy_swing_pending, "heavy flag cleared by impact")
	_check(_wolf.health.current_health < _heavy_damage, "heavy dealt damage", "%.1f -> %.1f" % [_heavy_damage, _wolf.health.current_health])
	_check(_wolf._elemental_stagger_timer > 0.0, "heavy staggered the wolf", str(_wolf._elemental_stagger_timer))
	_heavy_damage = _wolf.health.current_health

func _start_kick() -> void:
	var player: Player = GameManager.player
	player.can_attack = true
	player.guard_stamina = 100.0
	player._kick_cooldown = 0.0
	player._try_kick()
	_check(player._kick_cooldown > 0.0, "kick cooldown armed")
	_check(player.guard_stamina <= 86.5, "kick spent guard stamina", str(player.guard_stamina))
	_check(player.model._kick_t >= 0.0, "kick pose started")

func _after_kick() -> void:
	_check(_wolf.health.current_health < _heavy_damage, "kick dealt damage", "%.1f -> %.1f" % [_heavy_damage, _wolf.health.current_health])
	_check(_wolf._elemental_stagger_timer > 0.0, "kick staggered the wolf", str(_wolf._elemental_stagger_timer))

func _pose_checks() -> void:
	var player: Player = GameManager.player
	player._combat_combo_count = 0
	player._combat_combo_timer = 0.0
	player.camera_pivot.rotation.x = clampf(player.camera_pivot.rotation.x - 0.3, -1.2, 1.2)
	player.model.play_roll()
	_check(player.model._roll_t >= 0.0, "roll pose started")
	player.model.play_cast()
	_check(player.model._cast_t >= 0.0, "cast pose started")
	player.model.play_parry()
	_check(player.model._parry_t >= 0.0, "parry pose started")
	player.model._parry_t = -1.0
	player._riposte_ready = true
	player.can_attack = true
	player._heavy_cooldown = 0.0
	player._combat_combo_count = 0
	player._try_attack()
	_check(player._attack_style_current == "riposte", "riposte-ready swing uses riposte pose", player._attack_style_current)
	player._attack_impact_resolved = true
	player.model._attack_t = -1.0
	player._riposte_ready = false
	player.guarding = true
	player._guard_time = 0.0
	player.guard_stamina = 100.0
	player.take_damage(1.0)
	_check(player._riposte_ready, "perfect guard opens riposte window")
	_check(player.model._parry_t >= 0.0, "perfect guard plays parry pose")
	player.guarding = false
	player._riposte_ready = false
	player.model._parry_t = -1.0

func _start_unarmed() -> void:
	var player: Player = GameManager.player
	PlayerData.equipment["weapon"] = {}
	player._on_equipment_changed()
	_check(player.equipped_weapon_class() == "unarmed", "empty weapon resolves as unarmed")
	player.can_attack = true
	player._heavy_cooldown = 0.0
	player._try_attack()
	_check(player.model._attack_style == "unarmed", "unarmed swing uses unarmed pose", player.model._attack_style)
	_check(player.model._attack_impact_fraction == 0.3, "unarmed swing impact timing")

func _begin_hold_test() -> void:
	var player: Player = GameManager.player
	player.can_attack = true
	player._heavy_cooldown = 0.0
	player._heavy_buffer = 0.0
	player._attack_hold_t = 0.0
	Input.action_press("attack")

func _release_hold_test() -> void:
	Input.action_release("attack")

func _capture_ladder_gallery() -> void:
	var player: Player = GameManager.player
	var saved_weapon: Dictionary = PlayerData.equipment.get("weapon", {}).duplicate(true)
	var model_was_processing: bool = player.model.is_processing()
	player.set_process(false)
	player.set_physics_process(false)
	player.model.set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hide_interface_nodes(get_tree().root, false)
	var gallery_camera := Camera3D.new()
	get_tree().root.add_child(gallery_camera)
	gallery_camera.current = true
	gallery_camera.fov = 34.0
	gallery_camera.global_position = player.global_position + Vector3(1.8, 1.55, -3.2)
	gallery_camera.look_at(player.global_position + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	await get_tree().process_frame
	var forms: Array = [
		["riposte", "Riposte Cut", "iron_sword"],
		["guard_thrust", "Reprise Guard", "iron_sword"],
		["sweep", "Cleaving Arc", "iron_battleaxe"],
		["breaker", "Breaker's Cadence", "iron_battleaxe"],
		["worldsplitter", "Worldsplitter", "iron_battleaxe"],
		["hamstring", "Hamstring", "fang_dagger"],
		["guard_thrust", "Measured Guard", "ash_spear"],
		["line_thrust", "Skewering Line", "ash_spear"],
		["draw", "Steady Draw", "shortbow"],
		["volley", "Pinning Volley", "shortbow"],
		["skyfall", "Skyfall Arrow", "shortbow"]
	]
	for i in range(forms.size()):
		PlayerData.equipment["weapon"] = ItemDB.make(str(forms[i][2]))
		player._on_equipment_changed()
		player.model._parry_t = -1.0
		player.model.play_attack(0.8, false, str(forms[i][0]))
		# Sample just after impact, where the swing is extended and the silhouette
		# is easiest to distinguish in a still frame.
		player.model._attack_t = player.model.attack_duration * minf(player.model._attack_impact_fraction + 0.06, 0.9)
		# Apply the sampled pose before waiting for the next rendered frame. A
		# process_frame await alone resumes before CharacterModel updates, which
		# would save the preceding idle pose.
		player.model._process(0.0)
		await RenderingServer.frame_post_draw
		# Viewport readback can lag presentation by one frame.
		await RenderingServer.frame_post_draw
		_capture("combat_form_%02d_%s.png" % [i + 1, str(forms[i][1]).to_snake_case()])
	PlayerData.equipment["weapon"] = ItemDB.make("iron_sword")
	player._on_equipment_changed()
	player.model._attack_t = -1.0
	player.model.play_parry()
	player.model._parry_t = 0.04
	player.model._process(0.0)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	_capture("combat_parry.png")
	PlayerData.equipment["weapon"] = saved_weapon
	player._on_equipment_changed()
	player.model.set_process(model_was_processing)
	gallery_camera.queue_free()
	_hide_interface_nodes(get_tree().root, true)

func _hide_interface_nodes(node: Node, visible: bool) -> void:
	if node is CanvasLayer:
		(node as CanvasLayer).visible = visible
	elif node is Control:
		(node as Control).visible = visible
	elif node is Label3D:
		(node as Label3D).visible = visible
	for child in node.get_children():
		_hide_interface_nodes(child, visible)

func _finish() -> void:
	print("PROBE_COMBAT RESULT checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)

func _capture(name: String) -> void:
	var capture_dir := "res://captures/validation"
	DirAccess.make_dir_recursive_absolute(capture_dir)
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png(capture_dir + "/" + name)
	print("CAPTURE %s/%s err=%d" % [capture_dir, name, err])
