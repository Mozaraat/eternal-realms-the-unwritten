extends Node

const BOOT_SCENE := preload("res://scenes/boot.tscn")
const SLIME_SCENE := preload("res://scenes/slime.tscn")
const CAPTURE_DIRECTORY := "res://captures/validation"

var _checks := 0
var _failures := 0
var _captures := 0
var _visual := false
var _main: Node3D
var _slime: Slime
var _damage_events := 0
var _damage_total := 0.0
var _load_completed := false


func _ready() -> void:
	if not OS.get_user_data_dir().contains("Gameplay Validation"):
		push_error("Run through tools/run_gameplay_tests.py to isolate save files.")
		get_tree().quit(1)
		return
	_visual = DisplayServer.get_name() != "headless"
	if _visual:
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CAPTURE_DIRECTORY))
	await _run()
	if EventBus.entity_damaged.is_connected(_on_entity_damaged):
		EventBus.entity_damaged.disconnect(_on_entity_damaged)
	if SaveSystem.load_completed.is_connected(_on_load_completed):
		SaveSystem.load_completed.disconnect(_on_load_completed)
	Input.action_release("move_forward")
	Input.action_release("attack")
	Input.action_release("guard")
	print("RELEASE_PLAYTHROUGH checks=%d failures=%d captures=%d" % [_checks, _failures, _captures])
	get_tree().quit(1 if _failures > 0 else 0)


func _run() -> void:
	SaveSystem.delete_save()
	await _wait_frames(1)
	var boot := BOOT_SCENE.instantiate()
	get_tree().root.add_child(boot)
	await _wait_frames(1)
	get_tree().current_scene = boot
	await _wait_frames(45)
	if _visual:
		await _capture("release_boot_menu")
	var new_game := boot.get("_new_game") as Button
	_check(new_game != null, "boot.new_game_button", "The boot menu exposes a real new-game button", true, new_game != null)
	if new_game == null:
		return
	_check(not new_game.disabled and new_game.get_global_rect().size.x > 0.0, "boot.new_game_clickable", "The new-game button is enabled with a laid-out clickable area", true, new_game.get_global_rect())
	new_game.grab_focus()
	await _wait_frames(2)
	await _tap_key(KEY_ENTER)
	var world_ready := await _wait_until(45.0, func() -> bool:
		return GameManager.current_state == GameManager.GameState.PLAYING and is_instance_valid(GameManager.player)
	)
	_check(world_ready, "boot.new_game_enters_world", "Activating the focused new-game button through keyboard input enters the playable world", true, world_ready)
	if not world_ready:
		return
	var player := GameManager.player as Player
	_main = get_tree().current_scene as Node3D
	await _wait_frames(45)
	_check(is_instance_valid(player) and player.is_inside_tree(), "world.player_live", "The boot transition leaves a live player in the tree", true, is_instance_valid(player))
	_check(GameManager.current_state == GameManager.GameState.PLAYING, "world.state_playing", "The game reaches the playing state", GameManager.GameState.PLAYING, GameManager.current_state)
	_check(not GameManager.input_locked and UIStack.depth() == 0, "world.control_ready", "The world starts with control unlocked and no modal panel", [false, 0], [GameManager.input_locked, UIStack.depth()])
	_check(player.is_on_floor(), "world.player_grounded", "The new player settles on real terrain", true, player.is_on_floor())
	var start := player.global_position
	Input.action_press("move_forward")
	await _wait_frames(80, true)
	Input.action_release("move_forward")
	await _wait_frames(20, true)
	var walked := start.distance_to(player.global_position)
	_check(walked > 2.0 and walked < 60.0, "world.forward_input_moves", "Forward input moves the player through the real world", "2m to 60m", walked)
	await _tap_action("menu_inventory")
	var menu := _main.get_node_or_null("GameMenu") as GameMenu
	var inventory_open := menu != null and menu.is_open and menu.tab == GameMenu.Tab.INVENTORY and GameManager.input_locked
	_check(inventory_open, "ui.inventory_action_opens", "The inventory opens from the real menu_inventory action", "open on Inventory", [menu != null and menu.is_open, menu.tab if menu != null else -1])
	if _visual and inventory_open:
		await _capture("release_inventory")
	await _tap_action("menu_inventory")
	_check(menu != null and not menu.is_open and UIStack.depth() == 0 and not GameManager.input_locked, "ui.inventory_action_closes", "Repeating the inventory action closes it and restores control", [false, 0, false], [menu != null and menu.is_open, UIStack.depth(), GameManager.input_locked])
	await _tap_action("menu_map")
	var world_map := _main.get_node_or_null("WorldMap") as WorldMap
	var map_open := world_map != null and world_map.is_open and GameManager.input_locked
	_check(map_open, "ui.map_action_opens", "The survey map opens from the real menu_map action", true, map_open)
	await _tap_action("menu_map")
	_check(world_map != null and not world_map.is_open and UIStack.depth() == 0 and not GameManager.input_locked, "ui.map_action_closes", "The survey map closes and releases its input lock", [false, 0, false], [world_map != null and world_map.is_open, UIStack.depth(), GameManager.input_locked])
	await _test_door(player)
	await _test_combat(player)
	await _test_save_load(player)
	var final_clean := is_instance_valid(player) and not player.health.is_dead and not GameManager.input_locked and UIStack.depth() == 0
	_check(final_clean, "shutdown.ready_to_exit", "The full playthrough reaches a live, unlocked world before process shutdown", "clean live state", [is_instance_valid(player), GameManager.input_locked, UIStack.depth()])


func _test_door(player: Player) -> void:
	var door := _nearest_house_door(140.0)
	_check(door != null, "interaction.door_available", "A real house door exists near the player", true, door != null)
	if door == null:
		return
	var reached := await _stand_for_interaction(door)
	_check(reached, "interaction.door_focused", "The player stands and faces a door within real interaction reach", true, reached)
	if not reached:
		return
	await _tap_action("interact")
	var opened := await _wait_until(1.2, func() -> bool: return door.is_open)
	_check(opened, "interaction.door_opens", "The interact action opens the door", true, door.is_open)
	if opened:
		await _wait_frames(8, true)
		if player.focus_target != door:
			await _stand_for_interaction(door)
		await _tap_action("interact")
		var closed := await _wait_until(1.2, func() -> bool: return not door.is_open)
		_check(closed, "interaction.door_closes", "The interact action closes the door again", false, door.is_open)


func _test_combat(player: Player) -> void:
	var teleported := await _teleport(TerrainNoise.VILLAGE_CENTER + Vector2(145.0, 0.0))
	_check(teleported, "combat.training_ground_ready", "The player reaches real ground outside the village sanctuary", true, teleported)
	if not teleported:
		return
	player.rotation.y = 0.0
	var target_position := player.global_position + Vector3(0.0, 0.0, -1.8)
	target_position.y = GameManager.ground_height(target_position.x, target_position.z) + 0.25
	_slime = SLIME_SCENE.instantiate() as Slime
	_main.add_child(_slime)
	_slime.global_position = target_position
	_slime.home = target_position
	_slime.set_physics_process(false)
	var kills_before := int(PlayerData.stats.get("kills", 0))
	_damage_events = 0
	_damage_total = 0.0
	EventBus.entity_damaged.connect(_on_entity_damaged)
	for _attempt in range(10):
		if not is_instance_valid(_slime) or _slime.health.is_dead:
			break
		player.can_attack = true
		Input.action_press("attack")
		await _wait_frames(1, true)
		Input.action_release("attack")
		await _wait_frames(45, true)
	EventBus.entity_damaged.disconnect(_on_entity_damaged)
	var killed := not is_instance_valid(_slime) or (_slime.health != null and _slime.health.is_dead)
	var kills_after := int(PlayerData.stats.get("kills", 0))
	_check(_damage_events > 0 and _damage_total > 0.0, "combat.attack_damages", "Real attack input resolves damage on an enemy", "damage events above zero", [_damage_events, _damage_total])
	_check(killed, "combat.enemy_defeated", "The player defeats a real slime with attack input", "dead or released", killed)
	_check(kills_after == kills_before + 1, "combat.kill_recorded", "The kill is recorded exactly once", kills_before + 1, kills_after)


func _test_save_load(player: Player) -> void:
	var saved_position := player.global_position
	await _tap_key(KEY_F5)
	await _wait_frames(3)
	_check(SaveSystem.has_save(), "save.f5_writes", "Pressing F5 writes a real save file", true, SaveSystem.has_save())
	if not SaveSystem.has_save():
		return
	player.global_position += Vector3(6.0, 0.0, 0.0)
	await _wait_frames(3, true)
	_load_completed = false
	SaveSystem.load_completed.connect(_on_load_completed)
	await _tap_key(KEY_F9)
	var loaded := await _wait_until(10.0, func() -> bool: return _load_completed)
	SaveSystem.load_completed.disconnect(_on_load_completed)
	var restored := is_instance_valid(player) and Vector2(player.global_position.x - saved_position.x, player.global_position.z - saved_position.z).length() < 1.0
	_check(loaded, "save.f9_loads", "Pressing F9 loads the save", true, loaded)
	_check(restored, "save.position_restored", "Loading restores the saved player position", saved_position, player.global_position if is_instance_valid(player) else Vector3.INF)


func _on_load_completed(success: bool) -> void:
	_load_completed = success


func _on_entity_damaged(target: Node, amount: float, _source: Node) -> void:
	if is_instance_valid(_slime) and target == _slime:
		_damage_events += 1
		_damage_total += amount


func _check(condition: bool, check_id: String, message: String, expected: Variant, actual: Variant) -> void:
	_checks += 1
	if condition:
		print("RELEASE_CHECK PASS %s %s" % [check_id, message])
		return
	_failures += 1
	print("RELEASE_FAIL %s %s expected=%s actual=%s" % [check_id, message, str(expected), str(actual)])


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
	press.keycode = keycode
	press.pressed = true
	get_viewport().push_input(press)
	await _wait_frames(2)
	var release := InputEventKey.new()
	release.physical_keycode = keycode
	release.keycode = keycode
	release.pressed = false
	get_viewport().push_input(release)
	await _wait_frames(2)


func _teleport(point: Vector2) -> bool:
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
		await _wait_frames(12, true)
	player.set_physics_process(true)
	return ready and is_instance_valid(player)


func _nearest_house_door(max_distance: float) -> Node3D:
	var player := GameManager.player as Node3D
	if player == null:
		return null
	var best: Node3D = null
	var best_distance := max_distance
	for node in get_tree().get_nodes_in_group("house_door"):
		if not (node is Node3D) or not is_instance_valid(node) or not node.is_inside_tree():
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
		var arrived := await _teleport(Vector2(point.x, point.z))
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


func _capture(stage_name: String) -> void:
	await _wait_frames(4)
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := CAPTURE_DIRECTORY.path_join("release_%s.png" % stage_name)
	var save_error := image.save_png(path)
	if save_error == OK:
		_captures += 1
	_check(save_error == OK, "capture.%s" % stage_name, "The %s state writes visual evidence" % stage_name, "PNG saved", path)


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