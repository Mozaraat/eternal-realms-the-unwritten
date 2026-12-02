extends Node

const WorldTeardown := preload("res://tools/world_teardown.gd")
const AmbientPropsScript := preload("res://systems/ambient_props.gd")

var _checks := 0
var _failures := 0

func _check(condition: bool, message: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		push_error("LIFECYCLE_FAIL " + message)

func _ready() -> void:
	if not OS.get_user_data_dir().contains("Gameplay Validation"):
		push_error("Run through tools/run_gameplay_tests.py to isolate save files.")
		get_tree().quit(1)
		return
	GameManager.time_scale = 0.0
	WorldLifeSimulation.set_process(false)
	for cycle in range(2):
		var world: Node3D = load("res://scenes/main.tscn").instantiate()
		add_child(world)
		await get_tree().create_timer(0.8).timeout
		_check(is_instance_valid(GameManager.player), "cycle %d registers a player" % cycle)
		_check(GameManager.chunk_manager != null, "cycle %d registers a chunk manager" % cycle)
		_check(MMORPGNetwork.world_root == world, "cycle %d registers the network world" % cycle)
		_check(ResourceField.instance != null and ResourceField.instance.is_inside_tree(), "cycle %d owns resource state" % cycle)
		_check(AmbientPropsScript.instance != null and AmbientPropsScript.instance.is_inside_tree(), "cycle %d owns ambient prop state" % cycle)
		var map: WorldMap = world.get_node_or_null("WorldMap")
		if map:
			map._canvas._start_bake(1600.0, map._canvas.BAKE_RES)
			_check(not map._canvas._bake_tasks.is_empty(), "cycle %d starts a map survey worker" % cycle)
		await WorldTeardown.drain(get_tree(), world)
		_check(GameManager.player == null, "cycle %d releases the player global" % cycle)
		_check(GameManager.chunk_manager == null, "cycle %d releases the chunk manager global" % cycle)
		_check(MMORPGNetwork.world_root == null, "cycle %d releases the network world global" % cycle)
		_check(not is_instance_valid(ResourceField.instance), "cycle %d releases resource state" % cycle)
		_check(not is_instance_valid(AmbientPropsScript.instance), "cycle %d releases ambient prop state" % cycle)
		_check(ChunkManager.shared_water_material == null, "cycle %d releases shared water" % cycle)
	print("LIFECYCLE_RESULT cycles=2 checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
