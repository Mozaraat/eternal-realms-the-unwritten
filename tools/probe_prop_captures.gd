extends Node

# Development probe: player's-eye captures of the new prop prompts.

var _t := 0.0
var _stage := 0
var _noise: TerrainNoise
var _player: Node3D
var _well: Node3D
var _board: Node3D
var _cart: Node3D
var _ready_at := 0.0

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_noise = TerrainNoise.new(GameManager.world_seed)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)

func _ground(x: float, z: float) -> float:
	return _noise.get_height(x, z)

func _face(dir: Vector3) -> void:
	var pivot: Node3D = _player.get_node("CameraPivot")
	pivot.rotation.y = atan2(-dir.x, -dir.z)
	pivot.rotation.x = -0.12

func _stand_at(p: Vector2, look_at: Vector3) -> void:
	_player.global_position = Vector3(p.x, _ground(p.x, p.y) + 0.35, p.y)
	_player.set("velocity", Vector3.ZERO)
	_face(look_at - Vector3(p.x, _ground(p.x, p.y) + 1.5, p.y))

func _shot(file: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png("res://" + file)
	print("CAPTURE res://%s err=%d" % [file, err])

func _find_prop(kind: String) -> Node3D:
	for n in get_tree().get_nodes_in_group("interactable"):
		var scr: Script = n.get_script()
		if scr != null and str(scr.resource_path).ends_with("prop_interaction.gd") and str(n.get("kind")) == kind:
			return n as Node3D
	return null

# The market cart stands clear of patrol routes; the hauling cart has an NPC on it.
func _find_market_cart() -> Node3D:
	for n in get_tree().get_nodes_in_group("interactable"):
		var scr: Script = n.get_script()
		if scr == null or not str(scr.resource_path).ends_with("prop_interaction.gd"):
			continue
		if str(n.get("kind")) != "cart":
			continue
		if n.global_position.z > TerrainNoise.VILLAGE_CENTER.y + 5.0:
			return n as Node3D
	return null

func _find_village_woodpile() -> Node3D:
	for n in get_tree().get_nodes_in_group("interactable"):
		var scr: Script = n.get_script()
		if scr == null or not str(scr.resource_path).ends_with("prop_interaction.gd"):
			continue
		if str(n.get("kind")) != "woodpile":
			continue
		var local: Vector3 = (n as Node3D).global_position - Vector3(TerrainNoise.VILLAGE_CENTER.x, 0.0, TerrainNoise.VILLAGE_CENTER.y)
		if absf(local.x + 11.6) < 2.5 and absf(local.z + 17.4) < 2.5:
			return n as Node3D
	return null

func _process(delta: float) -> void:
	_t += delta
	match _stage:
		0:
			if _t < 6.0:
				return
			_player = get_tree().get_first_node_in_group("player") as Node3D
			_well = _find_prop("well")
			_board = _find_prop("notice_board")
			_cart = _find_prop("cart")
			if _player == null or _well == null or _board == null or _cart == null:
				print("CAPTURE missing player/prop: player=%s well=%s board=%s cart=%s" % [_player != null, _well != null, _board != null, _cart != null])
				get_tree().quit()
				return
			var wp: Vector2 = Vector2(_well.global_position.x, _well.global_position.z)
			_stand_at(wp + Vector2(-2.3, 0.4), _well.global_position + Vector3(0, 1.6, 0))
			_ready_at = _t + 1.6
			_stage = 1
		1:
			if _t < _ready_at:
				return
			_shot("captures/20_well_prompt.png")
			var bp: Vector2 = Vector2(_board.global_position.x, _board.global_position.z)
			_stand_at(bp + Vector2(0.0, 2.2), _board.global_position + Vector3(0, 1.4, 0))
			_ready_at = _t + 1.6
			_stage = 2
		2:
			if _t < _ready_at:
				return
			_shot("captures/21_notice_board_prompt.png")
			var cp: Vector2 = Vector2(_cart.global_position.x, _cart.global_position.z)
			_stand_at(cp + Vector2(-2.4, -2.0), _cart.global_position + Vector3(0, 1.2, 0))
			_ready_at = _t + 1.6
			_stage = 3
		3:
			if _t < _ready_at:
				return
			_shot("captures/22_cart_prompt.png")
			var pile := _find_village_woodpile()
			if pile == null:
				print("CAPTURE missing woodpile")
				get_tree().quit()
				return
			var pp: Vector2 = Vector2(pile.global_position.x, pile.global_position.z)
			_stand_at(pp + Vector2(-2.4, 0.0), pile.global_position + Vector3(0, 0.8, 0))
			_ready_at = _t + 1.6
			_stage = 4
		4:
			if _t < _ready_at:
				return
			_shot("captures/23_woodpile_and_loose_logs.png")
			get_tree().quit()
