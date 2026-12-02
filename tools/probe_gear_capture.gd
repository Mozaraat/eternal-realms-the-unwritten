extends Node

# Development probe: capture a gate guard reacting to a drawn weapon.

var _t := 0.0
var _stage := 0
var _ready_at := 0.0
var _player: Node3D
var _guard: NPC

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)

func _find_guard() -> NPC:
	for n in get_tree().get_nodes_in_group("npc"):
		var npc := n as NPC
		if npc != null and not npc.asleep and npc.npc_name in ["Harlan the Gatewarden", "Wystan of the Watch", "Merra the Gatewatch"]:
			return npc
	return null

func _process(delta: float) -> void:
	_t += delta
	match _stage:
		0:
			if _t < 6.0:
				return
			_player = get_tree().get_first_node_in_group("player") as Node3D
			_guard = _find_guard()
			if _player == null or _guard == null:
				print("GEAR_CAPTURE missing player=%s guard=%s" % [_player != null, _guard != null])
				get_tree().quit()
				return
			var inward := Vector3(TerrainNoise.VILLAGE_CENTER.x, _guard.global_position.y, TerrainNoise.VILLAGE_CENTER.y) - _guard.global_position
			inward.y = 0.0
			var tangent := Vector3(-inward.z, 0.0, inward.x).normalized()
			var spot := _guard.global_position - inward.normalized() * 3.6 + tangent * 1.2
			_player.global_position = Vector3(spot.x, _guard.global_position.y + 0.25, spot.z)
			_player.set("velocity", Vector3.ZERO)
			var pivot: Node3D = _player.get_node("CameraPivot")
			var to_guard := _guard.global_position - _player.global_position
			pivot.rotation.y = atan2(-to_guard.x, -to_guard.z)
			pivot.rotation.x = -0.08
			_player.set("_weapon_ready_t", 8.0)
			_guard.interact(_player)
			_ready_at = _t + 1.5
			_stage = 1
		1:
			if _t < _ready_at:
				return
			var box := get_tree().get_first_node_in_group("dialogue_box")
			var text := ""
			var visible := false
			if box != null:
				var label := box.get("_text") as RichTextLabel
				text = label.text if label != null else ""
				visible = box.visible
			print("GEAR_CAPTURE dialogue_visible=%s first_line=%s" % [visible, text])
			var image := get_viewport().get_texture().get_image()
			var err := image.save_png("res://captures/24_guard_drawn_weapon.png")
			print("CAPTURE res://captures/24_guard_drawn_weapon.png err=%d" % err)
			get_tree().quit()
