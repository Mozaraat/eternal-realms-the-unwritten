# Main scene glue: puts the player on the ground at the village entrance.
extends Node3D

func _ready() -> void:
	if MMORPGNetwork:
		MMORPGNetwork.set_world_root(self)
	var player: Node3D = get_node_or_null("Player")
	if MMORPGNetwork and MMORPGNetwork.dedicated_mode and is_instance_valid(player):
		player.queue_free()
		GameManager.player = null
		player = null
	if player:
		# Defer height sample so ChunkManager can finish spawn-ring build.
		call_deferred("_place_player", player)
	if GameManager.pending_load_game:
		GameManager.pending_load_game = false
		# Defer load until player registered + chunks exist.
		call_deferred("_deferred_load")
	elif GameManager.pending_new_game_save:
		GameManager.pending_new_game_save = false
		call_deferred("_deferred_new_save")
	if OS.get_cmdline_user_args().has("--dungeon"):
		call_deferred("_deferred_dungeon_spawn")

func _exit_tree() -> void:
	if MMORPGNetwork:
		MMORPGNetwork.clear_world_root(self)
	GameManager.unregister_player()

func _place_player(player: Node3D) -> void:
	if not is_instance_valid(player):
		return
	player.global_position = GameManager.spawn_position(0.3)
	if player.has_method("register") == false and GameManager.player == null:
		# Player._ready should register; ensure PLAYING if already done
		pass

func _deferred_load() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if GameManager.player == null:
		EventBus.toast.emit("Could not load — no player in world", "warning")
		return
	SaveSystem.load_game()

func _deferred_new_save() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if GameManager.player:
		SaveSystem.save_game()

func _deferred_dungeon_spawn() -> void:
	# Run after a deferred save restore so its dungeon state cannot pull the
	# player back out of the pocket once we have descended.
	await get_tree().create_timer(1.0).timeout
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	var waited := 0.0
	while dungeon and not bool(dungeon.get("_progress_ready")) and waited < 15.0:
		await get_tree().create_timer(0.1).timeout
		waited += 0.1
	if dungeon == null or not dungeon.has_method("enter_dungeon"):
		print("[Dungeon] TEST_SPAWN failed: no dungeon system")
	else:
		if not bool(dungeon.get("inside")):
			dungeon.enter_dungeon()
			await get_tree().create_timer(1.2).timeout
		var entered: bool = bool(dungeon.get("inside"))
		print("[Dungeon] TEST_SPAWN %s floor=%d" % ["ok" if entered else "failed", int(dungeon.get("current_floor")) + 1])
	if DisplayServer.get_name() == "headless":
		get_tree().quit()
