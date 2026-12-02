extends Node

# Development probe: verify the melee windup telegraph and the chain readout.

var _t := 0.0
var _stage := 0
var _main: Node3D
var _wolf: Monster

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_setup()
	elif _stage == 1 and _t >= 5.0:
		_stage = 2
		_capture("08_melee_telegraph.png")
	elif _stage == 2 and _t >= 5.4:
		_stage = 3
		var player: Player = GameManager.player
		player._combat_combo_count = 5
		player._combat_combo_timer = 2.4
		player._riposte_ready = true
	elif _stage == 3 and _t >= 5.8:
		_stage = 4
		_capture("09_combat_chain_hud.png")

func _setup() -> void:
	var player: Player = GameManager.player
	if player == null:
		return
	var noise := TerrainNoise.new(GameManager.world_seed)
	var fwd: Vector3 = -player.global_transform.basis.z
	var spot: Vector3 = player.global_position + fwd * 3.2
	spot.y = noise.get_height(spot.x, spot.z) + 0.4
	_wolf = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
	_wolf.monster_id = "grey_wolf"
	_wolf.position = spot
	player.get_parent().add_child(_wolf)
	_wolf.global_position = spot
	_wolf.state = Monster.State.WINDUP
	_wolf._windup = 1.6
	_wolf._begin_melee_telegraph(1.6)
	print("PROBE_COMBAT wolf=%s player=%s" % [str(_wolf.global_position), str(player.global_position)])

func _capture(name: String) -> void:
	var image := get_viewport().get_texture().get_image()
	var err := image.save_png("res://captures/" + name)
	print("CAPTURE res://captures/%s err=%d" % [name, err])
	if name.begins_with("09"):
		get_tree().quit()
