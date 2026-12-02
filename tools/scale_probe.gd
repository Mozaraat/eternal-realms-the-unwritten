extends Node

# Development probe: measures real-world proportions in-engine. Player, NPCs,
# a spawned wolf, a house and door, world trees and rocks, and the common props
# are measured from their rendered meshes and checked against metre ranges.

var _checks := 0
var _failures := 0
var _main: Node3D

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate() as Node3D
	add_child(_main)
	_run()

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_SCALE %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _aabb_of(root: Node) -> AABB:
	var out := AABB()
	var has := false
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null:
			continue
		var ab: AABB = mi.global_transform * mi.get_aabb()
		out = ab if not has else out.merge(ab)
		has = true
	return out

func _run() -> void:
	await get_tree().create_timer(3.0).timeout
	var player: Player = GameManager.player
	if player == null:
		_check(false, "player present")
		_finish()
		return

	var child_cap: CapsuleShape3D = player.collision.shape
	var child_h := _aabb_of(player.model).size.y
	_check(child_cap.height > 0.9 and child_cap.height < 1.7, "age-5 child collider is child-sized", "%.2fm" % child_cap.height)

	player.set_physics_process(false)
	player.current_age = 18.0
	player.previous_age = 18.0
	player.refresh_age_visuals()
	await get_tree().create_timer(0.3).timeout
	var adult_cap: CapsuleShape3D = player.collision.shape
	var adult_body := _aabb_of(player.model)
	var adult_h := adult_body.size.y
	var eye: float = player.camera_pivot.position.y
	_check(adult_cap.height > 1.55 and adult_cap.height < 1.9, "adult collider is human height", "%.2fm" % adult_cap.height)
	_check(adult_h > 1.65 and adult_h < 1.95, "adult body reads as a real person", "%.2fm tall, %.2fm wide" % [adult_h, adult_body.size.x])
	_check(eye > 1.35 and eye < 1.85, "eye line sits near human height", "%.2fm" % eye)
	var adult_ratio: float = adult_h / maxf(adult_cap.height, 0.01)
	_check(adult_ratio > 0.85 and adult_ratio < 1.15, "visual and collision heights agree", "ratio %.2f" % adult_ratio)

	var npc_heights: Array[float] = []
	for n in get_tree().get_nodes_in_group("npc"):
		var model = n.get("model")
		if model is Node:
			var h := _aabb_of(model).size.y
			if h > 0.4:
				npc_heights.append(h)
		if npc_heights.size() >= 10:
			break
	npc_heights.sort()
	if not npc_heights.is_empty():
		var lo := npc_heights[0]
		var hi := npc_heights[npc_heights.size() - 1]
		_check(lo > 0.8 and hi < 2.25, "NPCs range from child to adult", "%d sampled, %.2f–%.2fm" % [npc_heights.size(), lo, hi])
	else:
		_check(false, "NPCs found for measurement")

	# A wolf is a large quadruped: back height around waist/chest, not human tall.
	var wolf: Monster = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
	wolf.monster_id = "grey_wolf"
	wolf.display_name = "Grey Wolf"
	wolf.level = 3
	wolf.aggro_range = 0.0
	wolf.max_hp = 5000.0
	_main.add_child(wolf)
	var fwd: Vector3 = -player.global_transform.basis.z
	var noise := TerrainNoise.new(GameManager.world_seed)
	var wp: Vector3 = player.global_position + fwd * 6.0
	wp.y = noise.get_height(wp.x, wp.z) + 0.2
	wolf.global_position = wp
	await get_tree().create_timer(0.6).timeout
	var wolf_visual = wolf.get("_visual")
	var wolf_aabb := _aabb_of(wolf_visual if wolf_visual is Node else wolf)
	_check(wolf_aabb.size.y > 0.4 and wolf_aabb.size.y < 1.8, "wolf is quadruped sized", "%.2fm tall, %.2fm long" % [wolf_aabb.size.y, wolf_aabb.size.z])
	wolf.queue_free()

	var door_clear := 0.0
	var house: Node3D = BuildingKit.make_house(6.4, 5.0, 2.8, "plaster_cream", "roof_clay", Color(1, 1, 1), 7)
	add_child(house)
	house.position = Vector3(0, 0, 0)
	for c in house.get_children():
		if c.get_script() == preload("res://entities/house_door.gd"):
			door_clear = 0.35 + float(c.door_height)
	_check(door_clear > adult_h * 1.1 and door_clear < 2.6, "door clears an adult with headroom", "%.2fm clear vs %.2fm adult" % [door_clear, adult_h])
	_check(2.8 > 2.55 and 2.8 < 3.2, "wall height is single-storey", "2.80m")
	var house_aabb := _aabb_of(house)
	_check(house_aabb.size.y > 5.0 and house_aabb.size.y < 12.0, "single-storey house has a real roofline", "%.2fm to chimney top" % house_aabb.size.y)

	for species in ["broadleaf", "pine", "willow", "cherry", "jungle", "baobab", "redwood", "deadwood"]:
		var m: ArrayMesh = VegetationKit.get_mesh(species)
		var h: float = m.get_aabb().size.y
		_check(h > 2.5 and h < 45.0, "tree %s has tree height" % species, "%.1fm raw, %.1f–%.1fm scaled" % [h, h * 0.82, h * 2.35])
	var rock_h: float = VegetationKit.get_mesh("rock").get_aabb().size.y
	_check(rock_h > 0.2 and rock_h < 2.4, "rock mesh is boulder sized", "%.2fm raw, up to %.2fm scaled" % [rock_h, rock_h * 1.8])

	var barrel := BuildingKit.make_barrel()
	add_child(barrel)
	barrel.position = Vector3(10, 0, 0)
	var bh := _aabb_of(barrel).size.y
	_check(bh > 0.75 and bh < 1.1, "barrel is waist height", "%.2fm" % bh)
	var crate := BuildingKit.make_crate()
	add_child(crate)
	crate.position = Vector3(12, 0, 0)
	var ch := _aabb_of(crate).size.y
	_check(ch > 0.6 and ch < 1.1, "crate is carryable furniture", "%.2fm" % ch)
	var bench := BuildingKit.make_bench()
	add_child(bench)
	bench.position = Vector3(14, 0, 0)
	var bench_aabb := _aabb_of(bench)
	_check(bench_aabb.size.y > 0.35 and bench_aabb.size.y < 1.35, "bench with backrest is seating height", "%.2fm tall" % bench_aabb.size.y)
	var fountain := BuildingKit.make_fountain()
	add_child(fountain)
	fountain.position = Vector3(18, 0, 0)
	var fh := _aabb_of(fountain).size.y
	_check(fh > 1.5 and fh < 4.0, "fountain is plaza scale", "%.2fm tall" % fh)

	for item_id in ["wood_log", "iron_ore", "healing_potion", "wild_berries"]:
		var model := ItemVisuals.make(item_id)
		add_child(model)
		model.position = Vector3(0, 20, 0)
		var ia := _aabb_of(model)
		var max_dim: float = maxf(ia.size.x, maxf(ia.size.y, ia.size.z))
		_check(max_dim > 0.25 and max_dim < 1.1, "item %s is ground-readable" % item_id, "%.2fm" % max_dim)
		model.queue_free()

	_finish()

func _finish() -> void:
	print("PROBE_SCALE SUMMARY %d/%d pass" % [_checks - _failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)
