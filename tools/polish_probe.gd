extends Node

# Live-world checks for the polishing pass:
#   1. graphics boot at Low and the pause menu can raise/lower it,
#   2. no Elyndor fence crosses a gate road,
#   3. society farm and livestock rails are solid,
#   4. fish stay in water and stranded fish recover or vanish.

var _checks := 0
var _failures := 0
var _main: Node3D

func _ready() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await get_tree().create_timer(2.0).timeout
	_check_graphics()
	_check_fences()
	await _check_fish()
	print("POLISH_PROBE checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("POLISH_PROBE %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

# --- Graphics --------------------------------------------------------------
func _check_graphics() -> void:
	var cycle: Node = _main.get_node_or_null("DayNightCycle")
	_check(cycle != null, "day/night cycle exists")
	if cycle != null:
		_check(int(cycle.get("quality")) == 0, "graphics boot at Low", "quality=%d" % int(cycle.get("quality")))
	var director: Node = _main.get_node_or_null("VisualQualityDirector")
	_check(director != null and str(director.get("quality_preset")) == "Performance", "quality director boots Performance")
	var option: OptionButton = GameServices.get("_quality_option")
	_check(option != null and option.item_count == 4, "pause menu lists four graphics tiers")
	if option != null:
		_check(option.selected == 0 and option.get_item_text(0) == "Low", "menu starts on Low", option.get_item_text(option.selected))
	if cycle != null:
		GameServices.call("_set_quality", 2)
		_check(int(cycle.get("quality")) == 2, "menu selector raises quality")
		GameServices.call("_set_quality", 0)
		_check(int(cycle.get("quality")) == 0, "menu selector returns to Low")

# --- Fences ----------------------------------------------------------------
func _road_segments() -> Array:
	var center := TerrainNoise.VILLAGE_CENTER
	var out: Array = []
	for dir_variant in [Vector2(72.0, 112.0), Vector2(-112.0, -82.0), Vector2(-92.0, 42.0), Vector2(30.0, -39.0)]:
		var dir: Vector2 = (dir_variant - center).normalized()
		out.append([center, center + dir * SettlementWall.RING_RADIUS])
	return out

func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return p.distance_to(a + ab * t)

func _box_of(body: StaticBody3D) -> BoxShape3D:
	for child in body.get_children():
		if child is CollisionShape3D and child.shape is BoxShape3D:
			return child.shape
	return null

func _check_fences() -> void:
	var stable: Node3D = _main.find_child("ElyndorStableYard", true, false) as Node3D
	_check(stable != null, "stable yard exists")
	var roads := _road_segments()
	var min_clear := INF
	var rails := 0
	if stable != null:
		for child in stable.get_children():
			if not (child is StaticBody3D):
				continue
			var body: StaticBody3D = child
			var box := _box_of(body)
			if box == null or box.size.x < 9.0:
				continue
			rails += 1
			var half: float = box.size.x * 0.5
			for s in [-0.5, 0.0, 0.5]:
				var world: Vector3 = body.global_position + body.global_transform.basis.x * half * float(s)
				for road in roads:
					min_clear = minf(min_clear, _segment_distance(Vector2(world.x, world.z), road[0], road[1]))
	_check(rails == 4, "stable yard has four rails", "%d rails" % rails)
	_check(min_clear >= 1.6, "no stable rail crosses a gate road", "clearance=%.1fm" % min_clear)

	var society: Node = _main.get_node_or_null("SocietyPresence")
	_check(society != null, "society presence exists")
	if society == null:
		return
	var site_root: Node = society.get_node_or_null("Society_elyndor")
	if site_root == null:
		society.call("_reconcile_sites")
		site_root = society.get_node_or_null("Society_elyndor")
	_check(site_root != null, "Elyndor society sites built")
	if site_root == null:
		return
	var farm: Node = site_root.get_node_or_null("Farm")
	var pen: Node = site_root.get_node_or_null("Livestock")
	_check(farm != null and _solid_rails(farm) >= 4, "farm rails are solid", "%d bodies" % _solid_rails(farm))
	_check(pen != null and _solid_rails(pen) >= 4, "livestock pen rails are solid", "%d bodies" % _solid_rails(pen))

func _solid_rails(root: Node) -> int:
	var count := 0
	for child in root.get_children():
		if child is StaticBody3D and child.collision_layer == Constants.LAYER_WORLD and _box_of(child) != null:
			count += 1
	return count

# --- Fish ------------------------------------------------------------------
func _depth_at(noise: TerrainNoise, x: float, z: float) -> float:
	var bed: float = noise.get_height(x, z)
	return TideSystem.level_at_bed(bed) - bed

func _check_fish() -> void:
	var noise := TerrainNoise.new(GameManager.world_seed)
	var water := Vector2.ZERO
	var found := false
	for ring in range(1, 85):
		for i in range(24):
			var a := TAU * float(i) / 24.0
			var p := TerrainNoise.VILLAGE_CENTER + Vector2(cos(a), sin(a)) * float(ring) * 4.0
			if _depth_at(noise, p.x, p.y) > 1.1:
				water = p
				found = true
				break
		if found:
			break
	_check(found, "found nearby water for the fish test")
	if not found:
		return
	var surface: float = TideSystem.level_at_bed(noise.get_height(water.x, water.y))
	var fish := MarineFish.new()
	fish.position = Vector3(water.x, surface - 0.4, water.y)
	_main.add_child(fish)
	await get_tree().create_timer(3.0).timeout
	_check(is_instance_valid(fish) and not fish.is_queued_for_deletion(), "fish survives normal swimming")
	if is_instance_valid(fish):
		var depth := _depth_at(noise, fish.global_position.x, fish.global_position.z)
		_check(depth >= 0.4, "fish stays in water while swimming", "depth=%.2f" % depth)
		var plaza := TerrainNoise.VILLAGE_CENTER
		fish.global_position = Vector3(plaza.x + 9.0, noise.get_height(plaza.x + 9.0, plaza.y + 2.0) + 0.4, plaza.y + 2.0)
		await get_tree().create_timer(0.5).timeout
		if is_instance_valid(fish):
			var depth2 := _depth_at(noise, fish.global_position.x, fish.global_position.z)
			_check(depth2 >= 0.5, "stranded fish relocates to water", "depth=%.2f" % depth2)
		else:
			_check(true, "stranded fish with no nearby water is removed")
