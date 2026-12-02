extends Node

const EngineerDirectorScript := preload("res://systems/engineer_director.gd")
const EngineerOverlayScript := preload("res://tools/engineer_overlay.gd")
const WorldTeardown := preload("res://tools/world_teardown.gd")
const AmbientPropsScript := preload("res://systems/ambient_props.gd")
const MAIN_SCENE := preload("res://scenes/main.tscn")
const SLIME_SCENE := preload("res://scenes/slime.tscn")
const CAPTURE_DIRECTORY := "res://captures/validation"
const REPORT_PATH := "res://captures/validation/engineer_slice_report.json"
const WORLD_TOUR_STOPS: Array[Dictionary] = [
	{"id":"forest_shrine", "label":"Forest Shrine", "point":Vector2(-40.0, -50.0), "region":"elyndor", "group":"poi_shrine", "meta_key":"poi_name", "meta_value":"Forest Shrine", "offset":Vector3(10.0, 22.0, 14.0), "lift":1.5},
	{"id":"hunting_camp", "label":"Whispering Woods Hunting Camp", "point":TerrainNoise.HUNTING_CAMP_CENTER, "region":"whispering_woods", "path":"Settlements/ElyndorWhisperingWoodsHuntingCamp", "offset":Vector3(14.0, 24.0, 18.0), "lift":1.0},
	{"id":"river_bridge", "label":"Elyndor River Bridge", "point":TerrainNoise.BRIDGE_CENTER, "region":"elyndor", "path":"Settlements/ElyndorRiverBridge", "offset":Vector3(28.0, 40.0, 32.0), "lift":1.0},
	{"id":"old_watch", "label":"Old Watch Ruin", "point":Vector2(-70.0, -70.0), "region":"elyndor", "group":"poi_ruin", "meta_key":"poi_name", "meta_value":"Old Watch Ruin", "offset":Vector3(12.0, 24.0, 16.0), "lift":1.5},
	{"id":"mirrorwater", "label":"Mirrorwater Basin", "point":Vector2(47.0, -9.0), "region":"mirrorwater", "offset":Vector3(38.0, 62.0, 44.0), "lift":1.0},
	{"id":"amberleaf", "label":"Amberleaf Glade", "point":Vector2(18.0, -112.0), "region":"amberleaf", "offset":Vector3(38.0, 62.0, 44.0), "lift":1.0},
	{"id":"ironback_delve", "label":"Ironback Delve", "point":Vector2(320.0, -228.0), "region":"ironback", "path":"EnvironmentalExploration/IronbackDelve", "offset":Vector3(20.0, 34.0, 24.0), "lift":2.0},
	{"id":"mirefen_vault", "label":"Mirefen Sunken Vault", "point":Vector2(-136.0, 144.0), "region":"mirefen", "path":"EnvironmentalExploration/MirefenSunkenVault", "offset":Vector3(20.0, 34.0, 24.0), "lift":2.0},
	{"id":"sunscorch_cistern", "label":"Sunscorch Cistern", "point":Vector2(126.0, 90.0), "region":"sunscorch", "path":"EnvironmentalExploration/SunscorchCistern", "offset":Vector3(20.0, 34.0, 24.0), "lift":2.0},
	{"id":"emberfall", "label":"Emberfall Reach", "point":Vector2(206.0, -8.0), "region":"emberfall", "offset":Vector3(38.0, 68.0, 44.0), "lift":1.0},
	{"id":"thornwild", "label":"Thornwild Jungle", "point":Vector2(420.0, -60.0), "region":"thornwild", "offset":Vector3(38.0, 68.0, 44.0), "lift":1.0},
	{"id":"dreadwood", "label":"Dreadwood", "point":Vector2(650.0, -55.0), "region":"dreadwood", "offset":Vector3(38.0, 72.0, 44.0), "lift":1.0},
	{"id":"greenveil", "label":"Greenveil Rainforest", "point":Vector2(-450.0, 120.0), "region":"greenveil", "offset":Vector3(38.0, 72.0, 44.0), "lift":1.0},
	{"id":"frostveil_spire", "label":"Arcane Spire", "point":TerrainNoise.SPIRE_CENTER, "region":"frostveil", "path":"Settlements/ArcaneSpire", "offset":Vector3(42.0, 62.0, 46.0), "lift":2.0},
	{"id":"cinderwake", "label":"Cinderwake Continent", "point":Vector2(220.0, 150.0), "region":"cinderwake", "offset":Vector3(38.0, 66.0, 44.0), "lift":1.0},
	{"id":"verdant_reach", "label":"Verdant Reach", "point":Vector2(0.0, -1250.0), "region":"verdant_reach", "offset":Vector3(40.0, 72.0, 46.0), "lift":1.0},
	{"id":"sentinel_highlands", "label":"Sentinel Highlands", "point":Vector2(-1200.0, -2500.0), "region":"sentinel_highlands", "offset":Vector3(40.0, 78.0, 46.0), "lift":1.0},
	{"id":"duskwall_marches", "label":"Duskwall Marches", "point":Vector2(-3600.0, -100.0), "region":"duskwall_marches", "offset":Vector3(40.0, 78.0, 46.0), "lift":1.0},
	{"id":"goldvale_downs", "label":"Goldvale Downs", "point":Vector2(-2400.0, 1200.0), "region":"goldvale_downs", "offset":Vector3(42.0, 80.0, 48.0), "lift":1.0},
	{"id":"aurelian_reach", "label":"Aurelian Reach", "point":TerrainNoise.CITY_CENTER, "region":"goldvale_downs", "path":"Settlements/AurelianReach", "offset":Vector3(42.0, 96.0, 46.0), "lift":3.0},
	{"id":"highvale", "label":"Highvale", "point":TerrainNoise.HIGHVALE_CENTER, "region":"goldvale_downs", "path":"Settlements/Highvale", "offset":Vector3(38.0, 88.0, 42.0), "lift":3.0},
	{"id":"sunspine_uplands", "label":"Sunspine Uplands", "point":Vector2(3300.0, 2650.0), "region":"sunspine_uplands", "offset":Vector3(42.0, 82.0, 48.0), "lift":1.0},
	{"id":"frostfjord", "label":"Frostfjord Coast", "point":Vector2(2600.0, -4400.0), "region":"frostfjord", "offset":Vector3(42.0, 82.0, 48.0), "lift":1.0},
	{"id":"saltwind_coast", "label":"Saltwind Coast", "point":Vector2(2600.0, 1800.0), "region":"saltwind_coast", "offset":Vector3(42.0, 82.0, 48.0), "lift":1.0},
	{"id":"hoarfrost_pines", "label":"Hoarfrost Pines", "point":Vector2(-2200.0, -3000.0), "region":"hoarfrost_pines", "offset":Vector3(40.0, 80.0, 46.0), "lift":1.0},
	{"id":"whitecrown_glacier", "label":"Whitecrown Glacier", "point":Vector2(900.0, -4700.0), "region":"whitecrown_glacier", "offset":Vector3(44.0, 86.0, 50.0), "lift":1.0},
]

var _director := EngineerDirectorScript.new()
var _main: Node3D
var _overlay: CanvasLayer
var _capture_camera: Camera3D
var _previous_camera: Camera3D
var _training_enemy: Slime
var _visual := false
var _baseline_nodes := 0
var _baseline_orphans := 0
var _baseline_node_classes: Dictionary = {}
var _save_load_completed := false
var _loaded_position := Vector3.ZERO
var _loaded_health := 0.0
var _combat_damage_total := 0.0
var _combat_damage_events := 0
var _resident_name := ""
var _resident_identity: Dictionary = {}
var _saved_position := Vector3.ZERO
var _saved_health := 0.0
var _probe_marker := "engineer-slice-2026-11-26"


func _ready() -> void:
	if not OS.get_user_data_dir().contains("Gameplay Validation"):
		push_error("Run through tools/run_gameplay_tests.py to isolate save files.")
		get_tree().quit(1)
		return
	_visual = DisplayServer.get_name() != "headless"
	_baseline_nodes = int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_baseline_orphans = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_baseline_node_classes = _node_class_counts()
	if _visual:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAPTURE_DIRECTORY))
		_overlay = EngineerOverlayScript.new()
		add_child(_overlay)
	_director.begin_run("gameplay_slice", _visual)
	await get_tree().process_frame
	await _run_slice()
	_director.finish_run()
	var totals := _director.totals()
	if is_instance_valid(_overlay):
		_overlay.set_finished(_director.status(), int(totals["checks"]), int(totals["failures"]), int(totals["warnings"]))
	var report_error := _director.write_report(REPORT_PATH)
	if report_error != OK:
		push_error("ENGINEER_REPORT_FAIL path=%s error=%s" % [REPORT_PATH, report_error])
	print(_director.summary_line())
	print("ENGINEER_REPORT path=" + ProjectSettings.globalize_path(REPORT_PATH))
	get_tree().quit(1 if _director.failed() or report_error != OK else 0)


func _exit_tree() -> void:
	Input.action_release("move_forward")
	Input.action_release("attack")
	if EventBus.entity_damaged.is_connected(_on_entity_damaged):
		EventBus.entity_damaged.disconnect(_on_entity_damaged)
	if SaveSystem.load_completed.is_connected(_on_save_load_completed):
		SaveSystem.load_completed.disconnect(_on_save_load_completed)


func _process(_delta: float) -> void:
	_director.sample()


func _run_slice() -> void:
	await _run_stage("boot", _stage_boot)
	await _run_stage("explore", _stage_explore)
	await _run_stage("fight", _stage_fight)
	await _run_stage("settlement", _stage_settlement)
	await _run_stage("hands_on", _stage_hands_on)
	if _visual:
		await _run_stage("tour", _stage_world_tour)
		await _run_stage("weather", _stage_weather_realism)
		await _run_stage("water", _stage_water_realism)
	await _run_stage("save", _stage_save)
	await _run_stage("shutdown", _stage_shutdown)


func _run_stage(stage_name: String, action: Callable) -> void:
	_director.begin_stage(stage_name)
	if is_instance_valid(_overlay):
		_overlay.set_stage(stage_name)
	await action.call()
	_director.finish_stage()
	var totals := _director.totals()
	if is_instance_valid(_overlay):
		_overlay.set_checks(int(totals["checks"]), int(totals["failures"]), int(totals["warnings"]))


func _stage_boot() -> void:
	_open_main()
	var ready := await _wait_until(12.0, func() -> bool:
		return is_instance_valid(GameManager.player) and GameManager.chunk_manager != null and MMORPGNetwork.world_root == _main
	)
	_director.check("boot.world_registered", ready, "The real main world registers its player, chunk manager, and network root", true, ready, "Inspect main.gd startup order and GameManager/MMORPGNetwork registration.")
	_director.check("boot.player_valid", is_instance_valid(GameManager.player), "The world owns a valid player", "valid CharacterBody3D", GameManager.player, "Inspect player spawning and registration in main.gd.")
	_director.check("boot.chunk_manager_valid", GameManager.chunk_manager != null, "The world owns a chunk manager", "non-null ChunkManager", GameManager.chunk_manager, "Inspect ChunkManager creation during world boot.")
	_director.check("boot.network_root_valid", MMORPGNetwork.world_root == _main, "The network root points at the active world", "active main world", MMORPGNetwork.world_root, "Inspect MMORPGNetwork.clear_world_root and world registration.")
	_director.check("boot.resource_registry_valid", is_instance_valid(ResourceField.instance) and ResourceField.instance.is_inside_tree(), "World resource state is alive in the tree", "live ResourceField registry", ResourceField.instance, "Inspect ResourceField world ownership and teardown.")
	_director.check("boot.ambient_registry_valid", is_instance_valid(AmbientPropsScript.instance) and AmbientPropsScript.instance.is_inside_tree(), "World ambient props are alive in the tree", "live AmbientProps registry", AmbientPropsScript.instance, "Inspect AmbientProps world ownership and teardown.")
	_director.check("boot.gameplay_state", GameManager.current_state == GameManager.GameState.PLAYING, "Player registration enters the gameplay state", "PLAYING", GameManager.current_state, "Inspect GameManager.register_player during player startup.")
	_director.check("boot.input_unlocked", not GameManager.input_locked, "Boot leaves player input unlocked", "unlocked", GameManager.input_locked, "Close stale UI locks before accepting gameplay input.")
	var cycle := _main.get_node_or_null("DayNightCycle")
	var quality := int(cycle.get("quality")) if cycle != null else -1
	_director.check("boot.low_graphics_default", quality == 0, "The real world boots at Low graphics", 0, quality, "Inspect DayNightCycle and VisualQualityDirector defaults; never toggle MSAA at runtime.")
	var quality_director := _main.get_node_or_null("VisualQualityDirector")
	var preset := str(quality_director.get("quality_preset")) if quality_director != null else "missing"
	_director.check("boot.performance_preset", preset == "Performance", "The quality director starts on its Performance preset", "Performance", preset, "Keep the session graphics default at Low/Performance.")
	if is_instance_valid(GameManager.player):
		var player: Node3D = GameManager.player
		var position := player.global_position
		var finite := is_finite(position.x) and is_finite(position.y) and is_finite(position.z)
		_director.check("boot.spawn_position_finite", finite, "The player spawns at a finite world position", "finite Vector3", position, "Inspect spawn selection and terrain height sampling.")
		var chunks := GameManager.chunk_manager as ChunkManager
		var ground_ready := chunks != null and chunks.is_ground_ready(position)
		_director.check("boot.spawn_ground_ready", ground_ready, "The occupied spawn chunk has terrain and collision ready", true, ground_ready, "Inspect synchronous spawn-chunk terrain commit in ChunkManager.")
		await _wait_frames(45)
		_director.check("boot.player_grounded", player.is_on_floor(), "The spawned player settles on real terrain collision", "grounded", player.is_on_floor(), "Inspect spawn height and Chunk heightfield collision origin/scale.")
		_director.set_metric("spawn_position", str(position))
		await _capture("boot", player.global_position + Vector3(0.0, 1.2, 0.0), Vector3(10.0, 7.0, 12.0))
		# The prologue card is real content and belongs in the boot capture, but
		# it stays up for 8.5 s and would cover the explore and fight views.
		# Dismiss it the way a player does so those stages show the world.
		await _dismiss_story_cards()
	_director.set_metric("node_count", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_director.set_metric("orphan_nodes", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))


func _dismiss_story_cards() -> void:
	var story: Node = _main.get_node_or_null("StoryLayer") if _main != null else null
	if story == null:
		return
	for _attempt in range(10):
		var showing := bool(story.get("_showing"))
		var queue: Array = story.get("_queue")
		if not showing and (queue == null or queue.is_empty()):
			return
		if showing:
			var press := InputEventKey.new()
			press.keycode = KEY_SPACE
			press.physical_keycode = KEY_SPACE
			press.pressed = true
			Input.parse_input_event(press)
			var release := InputEventKey.new()
			release.keycode = KEY_SPACE
			release.physical_keycode = KEY_SPACE
			release.pressed = false
			Input.parse_input_event(release)
		await _wait_frames(6)


func _stage_explore() -> void:
	if not is_instance_valid(GameManager.player):
		_director.check("explore.player_available", false, "Exploration requires a live player", "live player", null, "Resolve boot failures before running exploration.")
		return
	var player: CharacterBody3D = GameManager.player
	var start := player.global_position
	Input.action_press("move_forward")
	await _wait_frames(100, true)
	Input.action_release("move_forward")
	await _wait_frames(25, true)
	var displacement := player.global_position.distance_to(start)
	var finite := is_finite(player.global_position.x) and is_finite(player.global_position.y) and is_finite(player.global_position.z)
	_director.check("explore.player_moves", displacement > 2.0, "Forward input moves the real player through the world", "distance > 2m", displacement, "Inspect player input mapping, movement speed, and spawn collision.")
	_director.check("explore.movement_bounded", displacement < 60.0, "The exploration bot does not runaway or teleport", "distance < 60m", displacement, "Inspect movement acceleration and physics stepping.")
	_director.check("explore.position_finite", finite, "Exploration keeps the player at a finite world position", "finite Vector3", player.global_position, "Inspect terrain collision and chunk streaming around the player.")
	_director.check("explore.player_grounded", player.is_on_floor(), "The player remains grounded after exploration", "grounded", player.is_on_floor(), "Inspect terrain collision coverage along the explored route.")
	_director.check("explore.streaming_owner_alive", GameManager.chunk_manager != null, "Chunk streaming remains active during exploration", "live ChunkManager", GameManager.chunk_manager, "Inspect ChunkManager lifecycle while the player moves.")
	var chunks := GameManager.chunk_manager as ChunkManager
	var loaded_chunks := int(chunks.loaded_chunks.size()) if chunks != null else 0
	_director.check("explore.chunks_loaded", loaded_chunks > 0, "Exploration runs with streamed terrain chunks loaded", "> 0 chunks", loaded_chunks, "Inspect chunk queueing and terrain commits around the player.")
	_director.set_metric("loaded_chunks", loaded_chunks)
	_director.set_metric("start_position", str(start))
	_director.set_metric("end_position", str(player.global_position))
	_director.set_metric("distance_m", displacement)
	await _capture("explore", player.global_position + Vector3(0.0, 1.2, 0.0), Vector3(8.0, 5.0, 9.0))


func _stage_fight() -> void:
	if not is_instance_valid(GameManager.player):
		_director.check("fight.player_available", false, "Combat requires a live player", "live player", null, "Resolve boot and exploration failures before running combat.")
		return
	var player: Player = GameManager.player as Player
	var fight_center := TerrainNoise.VILLAGE_CENTER + Vector2(145.0, 0.0)
	var teleported := await _teleport(fight_center)
	_director.check("fight.training_ground_ready", teleported, "The combat bot reaches streamed ground outside the rookie safe zone", true, teleported, "Inspect terrain streaming and choose a clear training location outside sanctuary.")
	if not teleported:
		return
	player.rotation.y = 0.0
	player.guarding = false
	var target_position := player.global_position + Vector3(0.0, 0.0, -1.8)
	target_position.y = GameManager.ground_height(target_position.x, target_position.z) + 0.25
	_training_enemy = SLIME_SCENE.instantiate() as Slime
	_main.add_child(_training_enemy)
	_training_enemy.global_position = target_position
	_training_enemy.home = target_position
	_training_enemy.set_physics_process(false)
	_combat_damage_total = 0.0
	_combat_damage_events = 0
	var kills_before := int(PlayerData.stats.get("kills", 0))
	var target_ready := is_instance_valid(_training_enemy) and _training_enemy.health != null and _training_enemy.is_in_group("enemy")
	_director.check("fight.target_ready", target_ready, "A real slime target is live in the enemy group", "live Slime with HealthComponent", _training_enemy, "Inspect the combat target scene and enemy group registration.")
	if not target_ready:
		return
	var initial_health := _training_enemy.health.current_health
	EventBus.entity_damaged.connect(_on_entity_damaged)
	for attempt in range(10):
		if not is_instance_valid(_training_enemy) or _training_enemy.health.is_dead:
			break
		player.can_attack = true
		player.guarding = false
		Input.action_press("attack")
		await _wait_frames(1, true)
		Input.action_release("attack")
		await _wait_frames(45, true)
		if attempt == 0 and is_instance_valid(_training_enemy):
			await _capture("fight", _training_enemy.global_position + Vector3(0.0, 0.8, 0.0), Vector3(4.5, 3.0, 5.0))
	EventBus.entity_damaged.disconnect(_on_entity_damaged)
	var damage_observed := _combat_damage_events > 0 and _combat_damage_total > 0.0
	var target_defeated := not is_instance_valid(_training_enemy) or (_training_enemy.health != null and _training_enemy.health.is_dead)
	var kills_after := int(PlayerData.stats.get("kills", 0))
	_director.check("fight.damage_resolves", damage_observed, "The real light-attack path resolves damage on the target", "> 0 damage events", _combat_damage_events, "Inspect attack input, impact timing, facing, reach, and obstacle rays.")
	_director.check("fight.target_defeated", target_defeated, "Repeated real light attacks defeat the training slime", "dead or released after death", target_defeated, "Inspect damage scaling, attack cooldown, and HealthComponent death flow.")
	_director.check("fight.kill_reward_recorded", kills_after == kills_before + 1, "Defeating the slime records exactly one kill", kills_before + 1, kills_after, "Inspect Slime._on_died reward and PlayerData kill accounting.")
	_director.set_metric("initial_target_health", initial_health)
	_director.set_metric("damage_events", _combat_damage_events)
	_director.set_metric("damage_total", _combat_damage_total)
	_director.set_metric("kills_before", kills_before)
	_director.set_metric("kills_after", kills_after)


func _stage_settlement() -> void:
	if not is_instance_valid(GameManager.player):
		_director.check("settlement.player_available", false, "Settlement verification requires a live player", "live player", null, "Resolve earlier stage failures before settlement verification.")
		return
	var builder := _main.get_node_or_null("Settlements") as SettlementBuilder
	_director.check("settlement.builder_present", builder != null, "The real world owns its settlement builder", "SettlementBuilder", builder, "Inspect the Settlements node in main.tscn.")
	var arrived := await _teleport(TerrainNoise.VILLAGE_CENTER)
	_director.check("settlement.village_ground_ready", arrived, "The player reaches occupied village ground", true, arrived, "Inspect village terrain and chunk readiness.")
	var village := _main.get_node_or_null("Settlements/ElyndorVillage") as Node3D
	_director.check("settlement.village_built", village != null, "Elyndor Village builds for its nearby occupant", "ElyndorVillage", village, "Inspect SettlementBuilder occupancy reconciliation.")
	var wall := _main.get_node_or_null("Settlements/ElyndorVillage/ElyndorWall") as Node3D
	_director.check("settlement.wall_aligned", wall != null and wall.global_position.distance_to(Vector3.ZERO) < 0.1, "The rebuilt village wall keeps world-space alignment", "wall at world origin", wall.global_position if wall != null else Vector3.INF, "Inspect settlement root transforms and wall placement.")
	_director.check("settlement.authored_npc_unique", _count_named_npc("Elara") == 1, "The home authored villager exists exactly once", 1, _count_named_npc("Elara"), "Inspect authored NPC spawning and duplicate prevention.")
	var npc_count := 0
	for node in get_tree().get_nodes_in_group("npc"):
		if node is NPC and is_instance_valid(node):
			npc_count += 1
	_director.check("settlement.residents_visible", npc_count >= 5, "The occupied settlement presents a populated resident scene", ">= 5 NPC bodies", npc_count, "Inspect resident presentation and proximity gating.")
	var solid_bodies := int(village.find_children("*", "StaticBody3D", true, false).size()) if village != null else 0
	_director.check("settlement.solid_architecture", solid_bodies >= 20, "Village architecture includes substantial solid collision", ">= 20 StaticBody3D nodes", solid_bodies, "Inspect BuildingKit collision generation for settlement structures.")
	_resident_name = _pick_resident()
	var resident_record := LivingWorldSystem.get_npc_life(_resident_name) if not _resident_name.is_empty() else {}
	_resident_identity = _resident_identity_for(_resident_name)
	_director.check("settlement.persistent_resident_record", not resident_record.is_empty(), "A persistent living-world resident record is available", "non-empty resident record", _resident_name, "Inspect LivingWorldSystem resident persistence and NPC registration.")
	_director.set_metric("visible_npcs", npc_count)
	_director.set_metric("solid_bodies", solid_bodies)
	_director.set_metric("resident_record", _resident_name)
	if village != null:
		await _capture("settlement", Vector3(TerrainNoise.VILLAGE_CENTER.x, GameManager.ground_height(TerrainNoise.VILLAGE_CENTER.x, TerrainNoise.VILLAGE_CENTER.y) + 2.0, TerrainNoise.VILLAGE_CENTER.y), Vector3(72.0, 58.0, 72.0))
	var left := await _teleport(TerrainNoise.VILLAGE_CENTER + Vector2(520.0, 0.0))
	_director.check("settlement.departure_ground_ready", left, "The player reaches ground beyond the village unload boundary", true, left, "Inspect terrain streaming along the departure route.")
	await _wait_frames(45)
	var unloaded := _main.get_node_or_null("Settlements/ElyndorVillage") == null
	_director.check("settlement.occupancy_unload", unloaded, "Village geometry releases beyond the unload radius", "unloaded", unloaded, "Inspect SettlementBuilder MAJOR_UNLOAD_RADIUS reconciliation.")
	_director.check("settlement.authored_body_released", _count_named_npc("Elara") == 0, "Authored village bodies release with the settlement root", 0, _count_named_npc("Elara"), "Inspect settlement root ownership of NPC bodies.")
	var departed_identity := _resident_identity_for(_resident_name)
	_director.check("settlement.resident_record_survives", not _resident_identity.is_empty() and departed_identity == _resident_identity, "Persistent resident identity survives settlement unload", _resident_identity, departed_identity, "Inspect LivingWorldSystem record ownership independent of settlement bodies.")
	var returned := await _teleport(TerrainNoise.VILLAGE_CENTER)
	var rebuilt := await _wait_until(10.0, func() -> bool: return _main.get_node_or_null("Settlements/ElyndorVillage") != null)
	_director.check("settlement.return_ground_ready", returned, "The player returns to occupied village ground", true, returned, "Inspect terrain streaming on the return route.")
	_director.check("settlement.occupancy_rebuild", rebuilt, "Elyndor Village rebuilds when occupied again", "rebuilt", rebuilt, "Inspect SettlementBuilder occupancy build reconciliation.")
	_director.check("settlement.authored_npc_restored", _count_named_npc("Elara") == 1, "The home villager restores exactly once on rebuild", 1, _count_named_npc("Elara"), "Inspect authored NPC restoration and duplicate prevention.")
	var returned_identity := _resident_identity_for(_resident_name)
	_director.check("settlement.resident_identity_stable", not _resident_identity.is_empty() and returned_identity == _resident_identity, "Resident identity remains stable through unload and rebuild", _resident_identity, returned_identity, "Inspect persistent resident IDs across settlement lifecycle transitions.")


func _stage_hands_on() -> void:
	var player := GameManager.player as Player
	var menu := _main.get_node_or_null("GameMenu") as GameMenu
	var world_map := _main.get_node_or_null("WorldMap") as WorldMap
	if player == null or menu == null or world_map == null:
		_director.check("hands_on.systems_available", false, "Hands-on play requires a live player, game menu and world map", "all systems live", null, "Resolve earlier boot failures before driving interface input.")
		return
	var clean_start := UIStack.depth() == 0 and not GameManager.input_locked
	_director.check("hands_on.clean_start", clean_start, "Gameplay resumes with no modal panel or stale input lock", "0 panels unlocked", [UIStack.depth(), GameManager.input_locked], "Close leftover panels and clear UI locks when leaving earlier stages.")
	if not clean_start:
		UIStack.close_all()
	await _tap_action("menu_map")
	var map_open := world_map.is_open and UIStack.is_open("world_map") and GameManager.input_locked and UIStack.depth() == 1
	_director.check("hands_on.map_input_opens", map_open, "The survey map opens from the real menu_map input path", "map open with one UI lock", [world_map.is_open, UIStack.depth(), GameManager.input_locked], "Inspect WorldMap._input, UIStack.push and GameManager.can_open_ui.")
	var before_move := player.global_position
	Input.action_press("move_forward")
	await _wait_frames(24, true)
	Input.action_release("move_forward")
	await _wait_frames(4, true)
	var locked_drift := before_move.distance_to(player.global_position)
	_director.check("hands_on.modal_blocks_movement", map_open and locked_drift < 0.5, "An open panel stops the player from walking underneath it", "drift < 0.5m", locked_drift, "Inspect GameManager.input_locked checks in Player._handle_movement.")
	if _visual:
		var map_canvas: Variant = world_map.get("_canvas")
		var survey_started := Time.get_ticks_msec()
		var survey_ready := await _wait_until(20.0, func() -> bool:
			return map_canvas != null and map_canvas.get("_tex") != null and (map_canvas.get("_bake_tasks") as Array).is_empty())
		var survey_ms := Time.get_ticks_msec() - survey_started
		_director.set_metric("world_map_survey_ms", survey_ms)
		print("ENGINEER_MAP_SURVEY ready=%s waited_ms=%d canvas=%s bake_tasks=%s" % [
			str(survey_ready), survey_ms, str(map_canvas), str((map_canvas.get("_bake_tasks") as Array).size()) if map_canvas != null else "missing"])
		_director.check("hands_on.world_map_survey_ready", survey_ready, "The survey atlas finishes baking before the map is judged", "baked terrain texture", survey_ready, "Inspect MapCanvas worker-thread bake scheduling and terrain height sampling.")
		await _capture_interface("hands_on_world_map")
	await _tap_action("menu_map")
	var map_closed := not world_map.is_open and UIStack.depth() == 0 and not GameManager.input_locked
	_director.check("hands_on.map_input_closes", map_closed, "The survey map closes from the same input without leaving a lock", "closed and unlocked", [world_map.is_open, UIStack.depth(), GameManager.input_locked], "Inspect WorldMap.close_map and UIStack.pop lock unwinding.")
	await _tap_action("menu_inventory")
	var inventory_open := menu.is_open and menu.tab == GameMenu.Tab.INVENTORY and UIStack.is_open("game_menu") and GameManager.input_locked
	_director.check("hands_on.inventory_input_opens", inventory_open, "Inventory opens through the real menu_inventory action", "game menu on Inventory tab", [menu.is_open, menu.tab, UIStack.depth()], "Inspect GameMenu._input, tab mapping and UIStack exclusivity.")
	if _visual:
		await _capture_interface("hands_on_inventory")
	await _tap_action("menu_character")
	var switched_tab := menu.is_open and menu.tab == GameMenu.Tab.CHARACTER and UIStack.depth() == 1
	_director.check("hands_on.tab_switch_without_reopen", switched_tab, "A second tab action switches the open menu instead of stacking panels", "Character tab, one panel", [menu.is_open, menu.tab, UIStack.depth()], "Inspect GameMenu._input handling while is_open.")
	await _tap_action("menu_character")
	var menu_closed := not menu.is_open and UIStack.depth() == 0 and not GameManager.input_locked
	_director.check("hands_on.same_action_closes_tab", menu_closed, "Repeating the active tab action closes the menu and restores control", "closed and unlocked", [menu.is_open, UIStack.depth(), GameManager.input_locked], "Inspect GameMenu.close_menu and input lock release.")
	await _tap_action("menu_chronicle")
	var chronicle_open := menu.is_open and menu.tab == GameMenu.Tab.CHRONICLE and UIStack.depth() == 1
	_director.check("hands_on.chronicle_input_opens", chronicle_open, "The Chronicle opens through its real menu_chronicle action", "game menu on Chronicle tab", [menu.is_open, menu.tab, UIStack.depth()], "Inspect GameMenu Chronicle tab construction and UIStack.")
	if _visual:
		await _capture_interface("hands_on_chronicle")
	await _tap_key(KEY_ESCAPE)
	var escape_closed := not menu.is_open and UIStack.depth() == 0 and not GameManager.input_locked
	_director.check("hands_on.escape_closes_top_panel", escape_closed, "Escape closes the top panel and releases the input lock", "closed and unlocked", [menu.is_open, UIStack.depth(), GameManager.input_locked], "Inspect UIStack._input close_top ordering and GameMenu.close_menu.")
	var door := _nearest_house_door(90.0)
	_director.check("hands_on.house_door_available", door != null, "A real house door is reachable in the occupied village", "HouseDoor nearby", door, "Inspect settlement house generation and the house_door group.")
	var door_reached := false
	if door != null:
		door_reached = await _stand_for_interaction(door)
	_director.check("hands_on.door_focus_input", door_reached, "The player can stand, face and target a real door through normal focus rules", "door focused", player.focus_target, "Inspect Player._update_focus reach, facing and interaction ray checks near the door.")
	var door_opened := false
	if door_reached:
		await _tap_action("interact")
		door_opened = await _wait_until(1.2, func() -> bool: return door.is_open)
		_director.check("hands_on.interact_opens_door", door_opened, "The interact action opens a real hinged door", true, door.is_open, "Inspect Player._unhandled_input interact routing and HouseDoor.interact.")
		if door_opened:
			await _wait_frames(8, true)
			if player.focus_target != door:
				await _stand_for_interaction(door)
			await _tap_action("interact")
			var door_closed := await _wait_until(1.2, func() -> bool: return not door.is_open)
			_director.check("hands_on.interact_closes_door", door_closed, "A second interact action closes the door and restores its collider", false, door.is_open, "Inspect HouseDoor close occupancy check and collider restore.")
	player.guarding = false
	await _wait_frames(4, true)
	Input.action_press("guard")
	var guarded := await _wait_until(0.5, func() -> bool: return player.guarding)
	Input.action_release("guard")
	await _wait_frames(8, true)
	_director.check("hands_on.guard_input", guarded and not player.guarding, "Holding guard enters the guard stance and releasing it restores the neutral stance", [true, false], [guarded, player.guarding], "Inspect guard polling in Player._physics_process and stamina gating.")
	await _tap_action("dodge")
	var dodged := await _wait_until(0.5, func() -> bool: return player._dodge_cooldown > 0.0)
	_director.check("hands_on.dodge_input", dodged, "The dodge action starts a real evasive roll", "dodge cooldown active", player._dodge_cooldown, "Inspect Player._unhandled_input dodge routing and grounded/cooldown gates.")
	await _wait_frames(12, true)
	player.can_attack = true
	Input.action_press("attack")
	await _wait_frames(28, true)
	Input.action_release("attack")
	var heavy_triggered := await _wait_until(2.0, func() -> bool: return player._heavy_cooldown > 1.2)
	_director.check("hands_on.heavy_attack_input", heavy_triggered, "Holding attack through the charge window fires a heavy attack", "heavy cooldown > 1.2s", player._heavy_cooldown, "Inspect attack hold buffering, HEAVY_CHARGE_MIN/MAX and _try_heavy_attack.")
	await _wait_frames(10, true)
	var final_clean := UIStack.depth() == 0 and not GameManager.input_locked and player.is_inside_tree() and not player.health.is_dead
	_director.check("hands_on.control_restored", final_clean, "Hands-on play finishes with no stuck panel, live player and unlocked control", "clean gameplay state", [UIStack.depth(), GameManager.input_locked, player.health.is_dead], "Inspect panel teardown and input lock unwinding after interface use.")
	_director.set_metric("locked_drift_m", locked_drift)
	_director.set_metric("door", str(door.get_path()) if door != null else "missing")
	_director.set_metric("door_opened", door_opened)
	_director.set_metric("heavy_cooldown", player._heavy_cooldown)


func _stage_world_tour() -> void:
	var player := GameManager.player as Player
	if player == null or not is_instance_valid(player):
		_director.check("tour.player_available", false, "The world tour requires a live player", "live Player", null, "Resolve earlier stage failures before touring the world.")
		return
	var previous_invuln := float(player.get("_invuln"))
	var previous_collision_layer := player.collision_layer
	var hidden_ui: Array[Node] = []
	for ui_path in ["DialogueBox", "StoryLayer"]:
		var ui := _main.get_node_or_null(ui_path)
		if ui != null and "visible" in ui:
			hidden_ui.append(ui)
			ui.set("visible", false)
	var day := _main.get_node_or_null("DayNightCycle")
	var previous_time := float(day.get("time_of_day")) if day != null else 0.42
	var day_processing := day.is_processing() if day != null else false
	if day != null:
		day.set("time_of_day", 0.42)
		if day.has_method("_update_visuals"):
			day.call("_update_visuals")
		day.set_process(false)
	player.set("_invuln", 3600.0)
	player.collision_layer = 0
	player.set_physics_process(false)
	var failures_before := int(_director.totals()["failures"])
	var visited: Array[Dictionary] = []
	for index in range(WORLD_TOUR_STOPS.size()):
		var stop: Dictionary = WORLD_TOUR_STOPS[index]
		var stop_id := str(stop["id"])
		var label := str(stop["label"])
		var point: Vector2 = stop["point"]
		if is_instance_valid(_overlay):
			_overlay.set_tour_stop(label, index + 1, WORLD_TOUR_STOPS.size())
		var ready := await _teleport(point, false)
		_director.check("tour.%s.ground_ready" % stop_id, ready, "%s streams solid terrain beneath the scout" % label, true, ready, "Inspect chunk streaming and terrain collision at this tour coordinate.")
		var actual_region := WorldGeography.region_id_at(point.x, point.y)
		_director.check("tour.%s.region" % stop_id, actual_region == str(stop["region"]), "%s resolves to its authored region" % label, stop["region"], actual_region, "Inspect WorldGeography region bounds and terrain classification at this coordinate.")
		if not ready:
			continue
		var target: Node3D = null
		var expects_target := not str(stop.get("path", "")).is_empty() or not str(stop.get("group", "")).is_empty()
		if expects_target:
			var target_ready := await _wait_until(10.0, func() -> bool: return _find_tour_target(stop) != null)
			target = _find_tour_target(stop)
			_director.check("tour.%s.content_ready" % stop_id, target_ready and target != null, "%s builds or reveals its expected live content" % label, "live authored content", target, "Inspect occupancy gating, POI generation, and the expected node path or group.")
		await _wait_frames(8)
		var focus := target.global_position if target != null else player.global_position
		focus += Vector3.UP * float(stop.get("lift", 1.0))
		var offset: Vector3 = stop["offset"]
		await _capture("tour_" + stop_id, focus, offset, 40.0)
		visited.append({
			"id": stop_id,
			"label": label,
			"region": actual_region,
			"position": str(player.global_position),
			"target": str(target.get_path()) if target != null else "landscape",
		})
	var dungeon := _main.get_node_or_null("DungeonSystem") as DungeonSystem
	if dungeon != null:
		dungeon._test_access = true
		await dungeon.enter_dungeon()
		var entered := dungeon.inside and dungeon.current_floor == 0
		_director.check("tour.depths_floor_1_entered", entered, "The scout enters the real Depths of Elyndor first floor", true, entered, "Inspect dungeon progress readiness and the test-only descent access path.")
		if entered:
			await _wait_frames(12)
			if is_instance_valid(_overlay):
				_overlay.set_tour_stop("Depths of Elyndor - Floor 1", WORLD_TOUR_STOPS.size() + 1, WORLD_TOUR_STOPS.size() + 1)
			await _capture_viewport("tour_depths_floor_1")
			await dungeon.exit_dungeon()
		_director.check("tour.depths_exit_restored", not dungeon.inside, "The scout leaves the Depths and restores the overworld", true, not dungeon.inside, "Inspect dungeon exit ordering and overworld environment restoration.")
	var returned := await _teleport(TerrainNoise.VILLAGE_CENTER, true)
	_director.check("tour.return_ground_ready", returned, "The world tour returns to Elyndor before save verification", true, returned, "Inspect the return teleport and spawn-chunk streaming.")
	player.set("_invuln", previous_invuln)
	player.collision_layer = previous_collision_layer
	player.set_physics_process(true)
	for ui in hidden_ui:
		if is_instance_valid(ui):
			ui.set("visible", true)
	if day != null:
		day.set("time_of_day", previous_time)
		if day.has_method("_update_visuals"):
			day.call("_update_visuals")
		day.set_process(day_processing)
	var failures_after := int(_director.totals()["failures"])
	_director.check("tour.all_stops_visited", visited.size() == WORLD_TOUR_STOPS.size() and failures_after == failures_before, "The visual scout completes every authored region and landmark stop without a failed check", WORLD_TOUR_STOPS.size(), visited.size(), "Inspect failed tour checks and rerun the sandboxed visual slice.")
	_director.set_metric("stops_visited", visited.size())
	_director.set_metric("stops_planned", WORLD_TOUR_STOPS.size())
	_director.set_metric("route", visited)


func _stage_weather_realism() -> void:
	var weather: WeatherSystem = get_tree().get_first_node_in_group("weather") as WeatherSystem
	var season: SeasonClock = get_tree().get_first_node_in_group("seasons") as SeasonClock
	var cycle: Node = _main.get_node_or_null("DayNightCycle")
	var terrain_material: ShaderMaterial = GameManager.chunk_manager.terrain_material if GameManager.chunk_manager != null else null
	var building_material: ShaderMaterial = BuildingKit.get_material("stone") as ShaderMaterial
	if weather == null or season == null or cycle == null or terrain_material == null or not is_instance_valid(GameManager.player):
		_director.check("weather.systems_available", false, "Winter-storm evidence requires live weather, season, atmosphere, terrain and player systems", "all systems live", null, "Resolve earlier boot failures before capturing weather realism.")
		return
	var old_weather: String = weather.kind
	var old_timer: float = weather._timer
	var old_fog: float = weather._fog_strength
	var old_wetness: float = weather._wetness
	var old_terrain_wetness: float = float(terrain_material.get_shader_parameter("rain_wetness"))
	var old_terrain_winter: float = float(terrain_material.get_shader_parameter("season_winter"))
	var old_building_wetness: float = float(building_material.get_shader_parameter("rain_wetness")) if building_material != null else 0.0
	var old_season_index: int = season.season_index
	var old_season_time: float = season.season_time
	var old_season_processing: bool = season.is_processing()
	var old_cloud: float = float(cycle.get("weather_cloud_cover"))
	var old_fog_end: float = float(cycle.env.fog_depth_end)
	var old_fog_density: float = float(cycle.env.fog_density)
	var stop: Dictionary = WORLD_TOUR_STOPS.filter(func(item): return item["id"] == "frostveil_spire")[0]
	weather.kind = "clear"
	weather._apply_weather_state("storm")
	weather._timer = 10000.0
	season.season_index = 3
	season.season_time = 0.0
	season.set_process(false)
	var ready := await _teleport(stop["point"], false)
	await _wait_frames(150, true)
	_director.check("weather.winter_storm_active", ready and weather.kind == "storm" and season.current() == "Winter", "The scout reaches a real region under a live winter storm", "Frostveil / storm / winter", [ready, weather.kind, season.current()], "Inspect weather authority, season state and tour teleport readiness.")
	_director.check("weather.snow_and_wetness", float(terrain_material.get_shader_parameter("season_winter")) > 0.95 and float(terrain_material.get_shader_parameter("rain_wetness")) > 0.65, "Winter storm conditions lower the snow line and wet the terrain shader", "winter=1 wetness>0.65", [terrain_material.get_shader_parameter("season_winter"), terrain_material.get_shader_parameter("rain_wetness")], "Inspect WeatherSystem environment updates and terrain seasonal uniforms.")
	_director.check("weather.clouds_and_wind", float(cycle.get("weather_cloud_cover")) > 0.9 and weather.wind_multiplier() > 2.0 and cycle.env.fog_depth_end < old_fog_end, "Storm clouds, stronger wind and denser atmosphere affect the rendered environment", "cloud>0.9 wind>2 fog reduced", [cycle.get("weather_cloud_cover"), weather.wind_multiplier(), cycle.env.fog_depth_end], "Inspect DayNightCycle cloud attenuation and WeatherSystem fog/wind coupling.")
	_director.check("weather.precipitation_live", weather._particles != null and weather._particles.emitting and weather._particles.amount > 0, "Storm precipitation is live around the occupied scout", "emitting precipitation", weather._particles.amount if weather._particles != null else 0, "Inspect precipitation ownership and indoor exclusion.")
	await _capture("tour_weather_winter_storm", GameManager.player.global_position + Vector3.UP, Vector3(13.0, 8.0, 15.0), 55.0)
	weather.kind = old_weather
	weather._timer = old_timer
	weather._fog_strength = old_fog
	weather._wetness = old_wetness
	weather._environment_timer = 0.0
	weather._apply_env(0.0)
	terrain_material.set_shader_parameter("rain_wetness", old_terrain_wetness)
	terrain_material.set_shader_parameter("season_winter", old_terrain_winter)
	if building_material != null:
		BuildingKit.set_rain_wetness(old_building_wetness)
	season.season_index = old_season_index
	season.season_time = old_season_time
	season.set_process(old_season_processing)
	cycle.set("weather_cloud_cover", old_cloud)
	cycle.env.fog_depth_end = old_fog_end
	cycle.env.fog_density = old_fog_density
	if cycle.has_method("_update_visuals"):
		cycle.call("_update_visuals")


func _stage_water_realism() -> void:
	var player: Player = GameManager.player as Player
	var underwater: UnderwaterExploration = get_tree().get_first_node_in_group("underwater_exploration") as UnderwaterExploration
	if player == null or underwater == null or GameManager.chunk_manager == null:
		_director.check("water.systems_available", false, "Water evidence requires live player, terrain and underwater systems", "all systems live", null, "Resolve earlier boot failures before capturing water realism.")
		return
	var previous_invuln := float(player.get("_invuln"))
	var previous_collision_layer := player.collision_layer
	var previous_physics_processing: bool = player.is_physics_processing()
	var water_point := Vector2(47.0, -9.0)
	var surface: float = TideSystem.level_at(water_point.x, water_point.y)
	var bed: float = GameManager.chunk_manager.noise.get_height(water_point.x, water_point.y)
	player.set("_invuln", 3600.0)
	player.collision_layer = 0
	player.set_physics_process(false)
	var ready := await _teleport(water_point, false)
	_director.check("water.surface_site_ready", ready and surface - bed > 0.5, "The scout reaches real overworld water with a visible submerged bed", "depth>0.5", [ready, surface - bed, water_point], "Inspect terrain streaming and the selected water capture coordinate.")
	await _capture("tour_water_surface", Vector3(water_point.x, surface + 0.15, water_point.y), Vector3(10.0, 6.5, 12.0), 52.0)
	var dive_point := Vector2(6500.0, 0.0)
	surface = TideSystem.level_at(dive_point.x, dive_point.y)
	bed = GameManager.chunk_manager.noise.get_height(dive_point.x, dive_point.y)
	var dive_ready := await _teleport(dive_point, false)
	_director.check("water.submerged_site_ready", dive_ready and surface - bed > 3.5, "The scout reaches a deep coastal basin for submerged evidence", "depth>3.5", [dive_ready, surface - bed, dive_point], "Inspect coastal terrain sampling and the selected dive coordinate.")
	player.set_meta("inside_cave", false)
	var swim_depth := minf(2.4, maxf(1.2, surface - bed - 0.6))
	player.global_position = Vector3(dive_point.x, surface - swim_depth, dive_point.y)
	player.velocity = Vector3.ZERO
	player._handle_movement(0.016)
	underwater._update_underwater_overlay(surface - player.global_position.y, 1.0, false)
	_director.check("water.submerged_camera_active", player.is_swimming and underwater._underwater_overlay.visible and underwater._underwater_strength > 0.8, "The submerged camera activates while the player swims below the surface", "swimming with underwater treatment", [player.is_swimming, underwater._underwater_strength], "Inspect swimming depth detection and underwater overlay updates.")
	var underwater_target := player.global_position - Vector3.UP * 1.2
	var underwater_camera := Vector3(dive_point.x + 4.5, bed + 0.75, dive_point.y + 5.5)
	await _capture("tour_water_underwater", underwater_target, underwater_camera - underwater_target, 62.0)
	var returned := await _teleport(TerrainNoise.VILLAGE_CENTER, true)
	await _wait_frames(30, true)
	_director.check("water.surface_restored", returned and not player.is_swimming and not underwater._underwater_overlay.visible, "Leaving the water restores the surface camera and returns the scout to Elyndor", "dry surface camera", [returned, player.is_swimming, underwater._underwater_overlay.visible], "Inspect swim exit and underwater overlay fade-out.")
	player.set("_invuln", previous_invuln)
	player.collision_layer = previous_collision_layer
	player.set_physics_process(previous_physics_processing)


func _stage_save() -> void:
	if not is_instance_valid(GameManager.player):
		_director.check("save.player_available", false, "Save verification requires a live player", "live player", null, "Resolve earlier stage failures before save verification.")
		return
	var player: Player = GameManager.player as Player
	SaveSystem.delete_save()
	_director.check("save.clean_sandbox", not SaveSystem.has_save(), "The save check starts from a clean sandbox save slot", "no save file", SaveSystem.has_save(), "Verify the runner custom user directory before touching save files.")
	PlayerData.stats[_probe_marker] = true
	_saved_position = player.global_position
	player.health.current_health = clampf(63.0, 1.0, player.health.max_health)
	_saved_health = player.health.current_health
	SaveSystem.save_game()
	var saved := SaveSystem.has_save()
	_director.check("save.file_written", saved, "SaveSystem writes a versioned save in the sandbox user directory", true, saved, "Inspect SaveSystem file access and sandbox user-dir configuration.")
	var parsed: Variant = null
	if saved:
		var file := FileAccess.open(SaveSystem.SAVE_PATH, FileAccess.READ)
		if file != null:
			parsed = JSON.parse_string(file.get_as_text())
			file.close()
	var data: Dictionary = parsed if parsed is Dictionary else {}
	_director.check("save.json_readable", not data.is_empty(), "The written save parses as a JSON dictionary", "non-empty dictionary", data.size(), "Inspect SaveSystem JSON serialization.")
	_director.check("save.version_current", int(data.get("version", 0)) == SaveSystem.SAVE_VERSION, "The save uses the current save schema version", SaveSystem.SAVE_VERSION, data.get("version", 0), "Inspect SAVE_VERSION and migration handling.")
	var progress_value: Variant = data.get("progress", {})
	var progress: Dictionary = progress_value if progress_value is Dictionary else {}
	var stats_value: Variant = progress.get("stats", {})
	var stats: Dictionary = stats_value if stats_value is Dictionary else {}
	_director.check("save.marker_serialized", bool(stats.get(_probe_marker, false)), "The engineer marker survives save serialization", true, stats.get(_probe_marker, false), "Inspect PlayerData.to_dict/from_dict stat persistence.")
	await _close_main()
	_director.check("save.world_released_for_reload", GameManager.player == null and GameManager.chunk_manager == null and MMORPGNetwork.world_root == null, "The first world fully releases before save reload", "all world globals null", [GameManager.player, GameManager.chunk_manager, MMORPGNetwork.world_root], "Inspect WorldTeardown ordering before creating a second world.")
	GameManager.pending_load_game = true
	_save_load_completed = false
	_loaded_position = Vector3.ZERO
	_loaded_health = 0.0
	SaveSystem.load_completed.connect(_on_save_load_completed)
	_open_main()
	var loaded := await _wait_until(20.0, func() -> bool: return _save_load_completed)
	SaveSystem.load_completed.disconnect(_on_save_load_completed)
	GameManager.pending_load_game = false
	_director.check("save.reload_completed", loaded, "A fresh real world loads the sandbox save", true, loaded, "Inspect main.gd deferred load and SaveSystem.load_game.")
	if is_instance_valid(GameManager.player):
		var restored: Player = GameManager.player as Player
		var horizontal_error := Vector2(_loaded_position.x - _saved_position.x, _loaded_position.z - _saved_position.z).length()
		var height_error := absf(_loaded_position.y - _saved_position.y)
		_director.check("save.position_restored", horizontal_error < 0.2 and height_error < 1.0, "Player position survives a full world teardown and reload", _saved_position, _loaded_position, "Inspect save position serialization and deferred restore ordering.")
		var health_error := absf(_loaded_health - _saved_health)
		_director.check("save.health_restored", health_error < 0.01, "Player health survives a full world teardown and reload", _saved_health, _loaded_health, "Inspect health restoration after refresh_stats.")
		_director.check("save.marker_restored", bool(PlayerData.stats.get(_probe_marker, false)), "The engineer marker restores into live PlayerData", true, PlayerData.stats.get(_probe_marker, false), "Inspect PlayerData.from_dict and load completion.")
		await _wait_frames(30)
		await _capture("save", restored.global_position + Vector3(0.0, 1.2, 0.0), Vector3(10.0, 7.0, 12.0))
	_director.set_metric("saved_position", str(_saved_position))
	_director.set_metric("saved_health", _saved_health)
	_director.set_metric("save_path", ProjectSettings.globalize_path(SaveSystem.SAVE_PATH))


func _stage_shutdown() -> void:
	await _close_main()
	_director.check("shutdown.player_released", GameManager.player == null, "Shutdown releases the player global", null, GameManager.player, "Inspect GameManager.unregister_player and world teardown ordering.")
	_director.check("shutdown.chunk_manager_released", GameManager.chunk_manager == null, "Shutdown releases the chunk manager global", null, GameManager.chunk_manager, "Clear GameManager.chunk_manager after the world drains.")
	_director.check("shutdown.network_root_released", MMORPGNetwork.world_root == null, "Shutdown releases the network world root", null, MMORPGNetwork.world_root, "Inspect MMORPGNetwork.clear_world_root.")
	_director.check("shutdown.resource_registry_released", not is_instance_valid(ResourceField.instance), "Shutdown frees the world resource registry", null, ResourceField.instance, "Queue-free world-owned registries after the world drains.")
	_director.check("shutdown.ambient_registry_released", not is_instance_valid(AmbientPropsScript.instance), "Shutdown frees the world ambient registry", null, AmbientPropsScript.instance, "Queue-free world-owned registries after the world drains.")
	_director.check("shutdown.shared_water_released", ChunkManager.shared_water_material == null, "Shutdown releases the shared world water material", null, ChunkManager.shared_water_material, "Inspect ChunkManager world cleanup.")
	var node_delta := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)) - _baseline_nodes
	var orphan_delta := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)) - _baseline_orphans
	var final_classes := _node_class_counts()
	var class_deltas: Dictionary = {}
	for node_class in final_classes:
		var change := int(final_classes[node_class]) - int(_baseline_node_classes.get(node_class, 0))
		if change != 0:
			class_deltas[node_class] = change
	_director.set_metric("node_class_deltas", class_deltas)
	print("ENGINEER_NODE_CENSUS " + JSON.stringify(class_deltas))
	if node_delta > 80:
		var leftovers: Array[String] = []
		var stack: Array[Node] = get_tree().root.get_children()
		while not stack.is_empty() and leftovers.size() < 140:
			var node: Node = stack.pop_back()
			if node is Node3D:
				var mesh_path := ""
				if node is MeshInstance3D and (node as MeshInstance3D).mesh != null:
					mesh_path = (node as MeshInstance3D).mesh.resource_path
				var owner_name: String = str(node.owner.name) if node.owner != null else "-"
				leftovers.append("%s<owner:%s><mesh:%s>" % [str(node.get_path()), owner_name, mesh_path])
			stack.append_array(node.get_children())
		print("ENGINEER_LEFTOVERS count=%d nodes=%s" % [leftovers.size(), "+".join(leftovers)])
	_director.check("shutdown.orphan_nodes_bounded", orphan_delta <= 5, "Shutdown leaves no accumulating orphan nodes", "orphan delta <= 5", orphan_delta, "Inspect queue_free timing and worker shutdown for leaked nodes.")
	_director.check("shutdown.node_count_bounded", node_delta <= 100, "Shutdown returns close to the pre-world node baseline", "node delta <= 100", node_delta, "Inspect world-owned nodes and singleton registries that survive teardown.")
	_director.set_metric("baseline_nodes", _baseline_nodes)
	_director.set_metric("final_nodes", Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	_director.set_metric("node_delta", node_delta)
	_director.set_metric("orphan_delta", orphan_delta)


func _tap_action(action: StringName) -> void:
	var press := InputEventAction.new()
	press.action = action
	press.pressed = true
	Input.parse_input_event(press)
	await _wait_frames(2)
	var release := InputEventAction.new()
	release.action = action
	release.pressed = false
	Input.parse_input_event(release)
	await _wait_frames(2)


func _tap_key(keycode: int) -> void:
	var press := InputEventKey.new()
	press.physical_keycode = keycode
	press.pressed = true
	Input.parse_input_event(press)
	await _wait_frames(2)
	var release := InputEventKey.new()
	release.physical_keycode = keycode
	release.pressed = false
	Input.parse_input_event(release)
	await _wait_frames(2)


func _nearest_house_door(max_distance: float) -> Node3D:
	var player := GameManager.player as Node3D
	if player == null:
		return null
	var best: Node3D = null
	var best_distance := max_distance
	for node in get_tree().get_nodes_in_group("house_door"):
		if not node is Node3D or not is_instance_valid(node) or not node.is_inside_tree():
			continue
		var distance := player.global_position.distance_to((node as Node3D).global_position)
		if distance < best_distance:
			best_distance = distance
			best = node as Node3D
	return best


func _stand_for_interaction(target: Node3D) -> bool:
	var player := GameManager.player as Player
	if player == null or target == null:
		return false
	var basis := target.global_transform.basis
	var directions: Array[Vector3] = [
		Vector3(basis.z.x, 0.0, basis.z.z).normalized(),
		-Vector3(basis.z.x, 0.0, basis.z.z).normalized(),
		Vector3(basis.x.x, 0.0, basis.x.z).normalized(),
		-Vector3(basis.x.x, 0.0, basis.x.z).normalized(),
	]
	for direction in directions:
		if direction.length_squared() < 0.01:
			continue
		var point := target.global_position + direction * 1.55
		var arrived := await _teleport(Vector2(point.x, point.z), true)
		if not arrived or not is_instance_valid(player):
			continue
		var toward := target.global_position - player.global_position
		toward.y = 0.0
		if toward.length_squared() > 0.001:
			player.rotation.y = atan2(-toward.x, -toward.z)
		player._update_focus()
		await _wait_frames(2, true)
		player._update_focus()
		if player.focus_target == target:
			return true
	return false


func _capture_interface(stage_name: String) -> void:
	if not _visual:
		return
	# The engineer panel covers the top-left of the interface under test; hide it
	# so the evidence shows the real UI and not the harness.
	var overlay_was_visible: bool = is_instance_valid(_overlay) and _overlay.visible
	if overlay_was_visible:
		_overlay.visible = false
	await _wait_frames(4)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := CAPTURE_DIRECTORY.path_join("engineer_%s.png" % stage_name)
	var save_error := image.save_png(path)
	if overlay_was_visible:
		_overlay.visible = true
	_director.add_capture(path)
	_director.check("capture.%s" % stage_name, save_error == OK, "The %s interface state writes visual evidence" % stage_name, "PNG saved", path, "Inspect capture directory permissions and viewport availability.")


func _open_main() -> void:
	_main = MAIN_SCENE.instantiate()
	get_tree().root.add_child(_main)
	get_tree().current_scene = _main


func _close_main() -> void:
	get_tree().current_scene = self
	await WorldTeardown.drain(get_tree(), _main)
	_main = null
	# World systems that fire a deferred spawn while their scene is draining
	# address whatever scene is current. Anything that landed on the probe is
	# stale world content, not probe furniture; a real scene change would have
	# discarded it with the old scene. Two passes cover the same frame's
	# deferred adds.
	for _pass in range(2):
		for child in get_children():
			if child == _overlay or child == _capture_camera:
				continue
			child.queue_free()
		await _wait_frames(1)


func _on_save_load_completed(success: bool) -> void:
	_save_load_completed = success
	var loaded_player := GameManager.player as Player
	if success and is_instance_valid(loaded_player):
		_loaded_position = loaded_player.global_position
		_loaded_health = loaded_player.health.current_health


func _on_entity_damaged(target: Node, amount: float, _source: Node) -> void:
	if is_instance_valid(_training_enemy) and target == _training_enemy:
		_combat_damage_events += 1
		_combat_damage_total += amount


func _find_tour_target(stop: Dictionary) -> Node3D:
	var path := str(stop.get("path", ""))
	if not path.is_empty():
		return _main.get_node_or_null(path) as Node3D
	var group := str(stop.get("group", ""))
	if group.is_empty():
		return null
	var meta_key := str(stop.get("meta_key", ""))
	var meta_value := str(stop.get("meta_value", ""))
	for node in get_tree().get_nodes_in_group(group):
		if node is Node3D and str(node.get_meta(meta_key, "")) == meta_value:
			return node as Node3D
	return null


func _teleport(point: Vector2, settle_player: bool = true) -> bool:
	var player := GameManager.player as CharacterBody3D
	var chunks := GameManager.chunk_manager as ChunkManager
	if player == null or chunks == null:
		return false
	player.set_physics_process(false)
	player.global_position = Vector3(point.x, 4096.0, point.y)
	player.velocity = Vector3.ZERO
	var ready := await _wait_until(20.0, func() -> bool: return chunks.is_ground_ready(Vector3(point.x, 0.0, point.y)))
	if ready:
		player.global_position = Vector3(point.x, GameManager.ground_height(point.x, point.y) + 0.25, point.y)
		player.velocity = Vector3.ZERO
		if settle_player:
			await _wait_frames(12, true)
		else:
			await _wait_frames(6)
	if settle_player:
		player.set_physics_process(true)
	return ready and is_instance_valid(player)


func _pick_resident() -> String:
	for npc_name in LivingWorldSystem.npc_lives.keys():
		if not LivingWorldSystem.get_npc_life(str(npc_name)).is_empty():
			return str(npc_name)
	return ""


func _resident_identity_for(npc_name: String) -> Dictionary:
	if npc_name.is_empty():
		return {}
	var record := LivingWorldSystem.get_npc_life(npc_name)
	return {
		"id": str(record.get("id", npc_name)),
		"name": str(record.get("name", npc_name)),
		"home": str(record.get("home_settlement", record.get("settlement", ""))),
		"alive": bool(record.get("alive", true)),
	}


func _count_named_npc(npc_name: String) -> int:
	var count := 0
	for node in get_tree().get_nodes_in_group("npc"):
		if node is NPC and is_instance_valid(node) and node.npc_name == npc_name:
			count += 1
	return count


func _node_class_counts() -> Dictionary:
	var counts: Dictionary = {}
	var stack: Array[Node] = get_tree().root.get_children()
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		var node_type := node.get_class()
		counts[node_type] = int(counts.get(node_type, 0)) + 1
		stack.append_array(node.get_children())
	return counts


func _wait_frames(count: int, physics: bool = false) -> void:
	for _frame in range(count):
		if physics:
			await get_tree().physics_frame
		else:
			await get_tree().process_frame


func _wait_until(timeout_seconds: float, condition: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + int(timeout_seconds * 1000.0)
	while not bool(condition.call()):
		if Time.get_ticks_msec() >= deadline:
			return false
		await get_tree().process_frame
	return true


func _capture(stage_name: String, target: Vector3, offset: Vector3, fov: float = 58.0) -> void:
	if not _visual:
		return
	# Terrain commits one chunk per frame, so a tour teleport lands on a
	# half-built ring and the sea plane shows through the missing ground.
	# Settle the ring under the camera before the shot is taken.
	await _await_stream_ready(target)
	var hidden_ui: Array[Dictionary] = []
	if stage_name.begins_with("tour_"):
		hidden_ui = _hide_game_ui()
	if _capture_camera == null:
		_capture_camera = Camera3D.new()
		_capture_camera.far = 1200.0
		add_child(_capture_camera)
	_capture_camera.fov = fov
	_previous_camera = get_viewport().get_camera_3d()
	_capture_camera.global_position = target + offset
	_capture_camera.look_at(target, Vector3.UP)
	_capture_camera.current = true
	await _wait_frames(4)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := CAPTURE_DIRECTORY.path_join("engineer_%s.png" % stage_name)
	var save_error := image.save_png(path)
	_capture_camera.current = false
	if is_instance_valid(_previous_camera):
		_previous_camera.current = true
	_restore_game_ui(hidden_ui)
	_director.add_capture(path)
	_director.check("capture.%s" % stage_name, save_error == OK, "The %s stage writes visual evidence" % stage_name, "PNG saved", path, "Inspect capture directory permissions and viewport availability.")


func _await_stream_ready(point: Vector3) -> void:
	var chunks := GameManager.chunk_manager as ChunkManager
	if chunks == null:
		return
	var center := WorldCoordinates.world_to_chunk(point)
	var radius: int = mini(chunks.render_distance, 4)
	await _wait_until(25.0, func() -> bool:
		for x in range(center.x - radius, center.x + radius + 1):
			for z in range(center.y - radius, center.y + radius + 1):
				var chunk: Chunk = chunks.loaded_chunks.get(Vector2i(x, z))
				if chunk == null or chunk.stage < 1:
					return false
		return true)


func _capture_viewport(stage_name: String) -> void:
	if not _visual:
		return
	var hidden_ui := _hide_game_ui()
	await _wait_frames(6)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := CAPTURE_DIRECTORY.path_join("engineer_%s.png" % stage_name)
	var save_error := image.save_png(path)
	_restore_game_ui(hidden_ui)
	_director.add_capture(path)
	_director.check("capture.%s" % stage_name, save_error == OK, "The %s stage writes visual evidence" % stage_name, "PNG saved", path, "Inspect capture directory permissions and viewport availability.")


func _hide_game_ui() -> Array[Dictionary]:
	var hidden: Array[Dictionary] = []
	if is_instance_valid(_main) and _main.process_mode != Node.PROCESS_MODE_DISABLED:
		hidden.append({"node": _main, "process_mode": _main.process_mode})
		_main.set_process_mode(Node.PROCESS_MODE_DISABLED)
	var stack: Array[Node] = [_main]
	if is_instance_valid(_overlay):
		stack.append(_overlay)
	while not stack.is_empty():
		var current: Node = stack.pop_back()
		if current is Label3D:
			var owner: Node = current.get_parent()
			if is_instance_valid(owner) and owner.process_mode != Node.PROCESS_MODE_DISABLED:
				hidden.append({"node": owner, "process_mode": owner.process_mode})
				owner.set_process_mode(Node.PROCESS_MODE_DISABLED)
		if current is CanvasLayer or current is Control or current is Label3D:
			var was_visible := bool(current.get("visible"))
			if was_visible:
				hidden.append({"node": current, "visible": was_visible})
				current.set("visible", false)
		stack.append_array(current.get_children())
	return hidden


func _restore_game_ui(hidden: Array[Dictionary]) -> void:
	for record in hidden:
		if is_instance_valid(record["node"]):
			var node: Node = record["node"]
			if record.has("process_mode"):
				node.set_process_mode(int(record["process_mode"]))
			else:
				node.set("visible", bool(record["visible"]))
