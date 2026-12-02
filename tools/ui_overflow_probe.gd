extends Node

# Visual overflow pass: opens every major panel at 1280x720 and saves a PNG so
# text clipping/overlap can be checked by eye instead of assumed.

var _main: Node3D
var _player: Player

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://captures"))
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	await get_tree().create_timer(1.2, true).timeout
	_player = _main.get_node("Player") as Player
	for overlay_name in ["StoryLayer", "OnboardingGuide"]:
		var overlay := _main.get_node_or_null(overlay_name)
		if overlay is CanvasLayer:
			(overlay as CanvasLayer).visible = false
		elif overlay is CanvasItem:
			(overlay as CanvasItem).visible = false
	await _run()

func _run() -> void:
	# 1. HUD with long status strip + toasts + quest guidance.
	_player.is_stealthed = true
	_player.guarding = true
	_player._cultivating = true
	_player._weapon_ready_t = 5.0
	EventBus.toast.emit("Discovered: The Shattered Aqueduct beneath Sentinel Highlands", "info")
	EventBus.toast.emit("Level up! Your cultivation reached the ninth stage — +2 attribute points", "levelup")
	EventBus.toast.emit("Gathered 3 Ironwood Bark and 2 Moonstone Ore from the eastern trail", "xp")
	await _snap("30_hud_long_states")
	_player.is_stealthed = false
	_player.guarding = false
	_player._cultivating = false

	# 2. Game menu tabs with the longest dynamic content.
	var menu: Node = _main.get_node("GameMenu")
	for tab_index in [7, 6, 0, 1, 2, 3, 4, 5, 8, 9]:
		menu.call("open_tab", tab_index)
		await _snap("31_menu_tab_%d" % tab_index)
	menu.call("close_menu")
	await _settle()

	# 3. Crafting station (repair/upgrade controls now live in the left column) and shop.
	var station: Node = _main.get_node("StationPanel")
	station.call("open_station", "forge")
	await _snap("32_station_forge")
	station.call("close_panel")
	await _settle()
	station.call("open_shop", "Mira")
	await _snap("41_station_shop")
	station.call("close_panel")
	await _settle()

	# 4. Bank and market.
	ExchangeSystem.open_panel("bank")
	await _snap("33_exchange_bank")
	ExchangeSystem._panel.call("close_panel")
	ExchangeSystem.open_panel("market")
	await _snap("34_exchange_market")
	ExchangeSystem._panel.call("close_panel")
	await _settle()

	# 5. World map.
	var world_map: Node = _main.get_node("WorldMap")
	world_map.call("open_map")
	# The atlas bakes on a worker thread; capture once the survey has resolved.
	var survey: Object = world_map.get("_canvas")
	var waited := 0.0
	while waited < 20.0:
		if survey != null and survey.get("_tex") != null and (survey.get("_bake_tasks") as Array).is_empty():
			break
		await get_tree().create_timer(0.5, true).timeout
		waited += 0.5
	print("UI_MAP_BAKE waited=%.1f tasks=%s tex=%s" % [waited, str((survey.get("_bake_tasks") as Array).size()), str(survey.get("_tex") != null)])
	await _snap("35_world_map")
	world_map.call("close_map")
	await _settle()

	# 6. Dialogue with five long choices.
	var dialogue: Node = _main.get_node("DialogueBox")
	dialogue.call("start_conversation", "Elder Thoren", ["The ledger remembers what the living forget. Choose how your name will be written."], [
		{"id": "a", "text": "Refuse the Margin and keep the village's history in mortal hands"},
		{"id": "b", "text": "Accept the clean page and let the Unwritten speak for you"},
		{"id": "c", "text": "Ask what happened to the previous archivist of the barley field"},
		{"id": "d", "text": "Demand to see the seals beneath the archive before deciding"},
		{"id": "e", "text": "Walk away and speak with the envoys outside the plaza first"},
	])
	dialogue.call("_finish_typing")
	await _snap("36_dialogue_choices")
	dialogue.call("_close")
	await _settle()

	# 7. Chat window.
	var chat: Node = _main.get_node("ChatWindow")
	chat.call("_toggle")
	await _snap("37_chat")
	chat.call("_close")
	await _settle()

	# 8. Network panel (fixed height and wrapped scroll column).
	var network: Node = _main.get_node("MMORPGNetworkPanel")
	(network.get("panel") as Control).visible = true
	await _snap("38_network")
	(network.get("panel") as Control).visible = false
	await _settle()

	# 9. Pause menu (scroll column).
	GameServices.call("_toggle")
	await get_tree().create_timer(0.25, true).timeout
	await _snap("39_pause")
	GameServices.call("_toggle")
	await _settle()

	# 10. Dungeon campaign ledger.
	var campaign: Node = _main.get_node("DungeonCampaignPanel") if _main.has_node("DungeonCampaignPanel") else null
	if campaign == null:
		for node in get_tree().root.find_children("*", "CanvasLayer", true, false):
			if node.has_method("_open_panel") and node.get_script() != null and str(node.get_script().resource_path).ends_with("dungeon_campaign_panel.gd"):
				campaign = node
				break
	if campaign != null:
		campaign.call("_open_panel")
		await _snap("40_dungeon_campaign")
		campaign.call("_close_panel")

	print("UI_CAPTURE_DONE")
	get_tree().quit()

func _settle() -> void:
	await get_tree().process_frame
	await get_tree().process_frame

func _snap(shot_name: String) -> void:
	await get_tree().create_timer(0.18, true).timeout
	await RenderingServer.frame_post_draw
	var image: Image = get_viewport().get_texture().get_image()
	var path := "res://captures/%s.png" % shot_name
	var error := image.save_png(path)
	print("UI_CAPTURE %s err=%d" % [path, error])
