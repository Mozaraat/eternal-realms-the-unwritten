extends Node

# Development probe: report boulders and rock instances sitting on or beside the
# village roads, and loose physics rocks that rolled into the settlement.

var _t := 0.0
var _main: Node3D

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(960, 540)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)

func _process(delta: float) -> void:
	_t += delta
	if _t < 12.0:
		return
	var noise := TerrainNoise.new(GameManager.world_seed)
	print("VILLAGE_PROBE")
	var center := TerrainNoise.VILLAGE_CENTER
	_scan(get_tree().root, noise, center)
	get_tree().quit()

func _scan(node: Node, noise: TerrainNoise, center: Vector2) -> void:
	if node is RigidBody3D:
		var p := (node as RigidBody3D).global_position
		if Vector2(p.x, p.z).distance_to(center) < 70.0:
			print("LOOSE_ROCK pos=%s dy=%.1f path=%.2f mask=%.2f" % [
				str(p), p.y - noise.get_height(p.x, p.z),
				noise.get_path_amount(p.x, p.z), noise.settlement_mask(p.x, p.z)])
	elif node is MultiMeshInstance3D and str(node.name).to_lower() == "rock":
		var mmi := node as MultiMeshInstance3D
		for i in range(mmi.multimesh.instance_count):
			var w: Vector3 = mmi.global_transform * mmi.multimesh.get_instance_transform(i).origin
			if Vector2(w.x, w.z).distance_to(center) > 55.0:
				continue
			var path := noise.get_path_amount(w.x, w.z)
			var mask := noise.settlement_mask(w.x, w.z)
			if path > 0.02 or mask > 0.02:
				print("STATIC_ROCK pos=%s dy=%.1f path=%.2f mask=%.2f chunk=%s" % [
					str(w), w.y - noise.get_height(w.x, w.z), path, mask,
					str(mmi.get_parent().name)])
	for c in node.get_children():
		_scan(c, noise, center)
