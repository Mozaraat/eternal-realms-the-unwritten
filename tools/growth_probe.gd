extends Node

# Development probe for living growth: saplings scale and become choppable,
# felling leaves a regrowing stump, growth follows season and moisture (and
# stalls in a blighted region), and mature trees cast seedlings nearby.

var _checks := 0
var _failures := 0
var _terrain: TerrainNoise
const WorldGrowthScript := preload("res://systems/world_growth.gd")

class StubSkills extends RefCounted:
	var trained: Array[String] = []
	func train(skill_id: String, _amount: float) -> void:
		trained.append(skill_id)

class StubPlayer extends Node3D:
	var skills := StubSkills.new()

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_terrain = TerrainNoise.new(GameManager.world_seed)
	_run()

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_GROWTH %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _run() -> void:
	var tree := _make_tree(0.05, Vector3(0.0, 0.05, 0.0))
	var young_scale := _visual_scale(tree)
	_check(tree.get_groups().has("sapling") and tree.get_groups().has("growing_tree"), "sapling joins the growth groups")
	_check(tree.get_prompt() == "Young sapling" and not tree.can_interact(), "young sapling cannot be chopped", tree.get_prompt())
	_check(young_scale < 0.35, "sapling starts small", "scale %.2f" % young_scale)

	var young_shape := _trunk_shape(tree)
	var young_height := young_shape.height if young_shape else 0.0
	_check(young_shape != null, "sapling has trunk collision", "%.2fm" % young_height)
	tree.grow(0.6)
	var grown_shape := _trunk_shape(tree)
	var grown_scale := _visual_scale(tree)
	_check(tree.can_interact() and tree.get_prompt() == "Chop growing tree", "grown tree offers a chop", tree.get_prompt())
	_check(grown_scale > young_scale * 2.0, "tree visibly grows", "%.2f -> %.2f" % [young_scale, grown_scale])
	_check(grown_shape != null and grown_shape.height > young_height * 2.0, "trunk collider grows with the tree", "%.2fm -> %.2fm" % [young_height, grown_shape.height if grown_shape else 0.0])

	# Felling yields timber and leaves a regrowing stump instead of deleting the tree.
	var wood_before: int = PlayerData.count_item("wood_log")
	var chopper := StubPlayer.new()
	add_child(chopper)
	tree.interact(chopper)
	var felled_yield: int = PlayerData.count_item("wood_log") - wood_before
	_check(felled_yield >= 2, "mature tree yields timber", "+%d" % felled_yield)
	_check(is_instance_valid(tree), "felled tree stays in the world")
	_check(tree.maturity <= 0.1 and tree.get_prompt() == "Young sapling", "felling leaves a regrowing stump", "maturity %.2f" % tree.maturity)
	_check(_visual_scale(tree) < grown_scale * 0.5, "stump shrinks back into a sapling")
	_check(chopper.skills.trained.has("woodcutting"), "chopping trains woodcutting")

	# The stump matures again and can be harvested a second time.
	var stump_wood: int = PlayerData.count_item("wood_log")
	tree.grow(1.2)
	tree.interact(chopper)
	var regrown_yield: int = PlayerData.count_item("wood_log") - stump_wood
	_check(regrown_yield >= felled_yield, "regrown tree yields timber again", "+%d" % regrown_yield)

	# Growth follows the weather and the regional state.
	var spring_wet := WorldGrowthScript.growth_multiplier("Spring", 0.4)
	var summer_dry := WorldGrowthScript.growth_multiplier("Summer", -0.4)
	var autumn := WorldGrowthScript.growth_multiplier("Autumn", 0.0)
	var winter := WorldGrowthScript.growth_multiplier("Winter", 0.0)
	var blighted := WorldGrowthScript.growth_multiplier("Spring", 0.4, true)
	_check(spring_wet > summer_dry, "wet spring outgrows a dry summer", "%.2f vs %.2f" % [spring_wet, summer_dry])
	_check(winter < autumn and autumn < spring_wet, "growth slows through autumn into winter", "%.2f / %.2f / %.2f" % [winter, autumn, spring_wet])
	_check(blighted < spring_wet * 0.5, "a regional blight stalls growth", "%.2f vs %.2f" % [blighted, spring_wet])
	_check(winter >= 0.08 and spring_wet <= 1.7, "growth multiplier stays bounded", "%.2f..%.2f" % [winter, spring_wet])

	# Mature trees seed the surrounding ground: the forest spreads on its own.
	var seed_parent_position := _open_ground()
	if seed_parent_position == Vector3.INF:
		_check(false, "found open ground for the seed test")
	else:
		var mature := _make_tree(1.2, seed_parent_position)
		mature.grow(0.2)
		var saplings_before := get_tree().get_nodes_in_group("sapling").size()
		var spread := false
		for i in range(80):
			LivingEcosystem.call("_spread_trees")
			if get_tree().get_nodes_in_group("sapling").size() > saplings_before:
				spread = true
				break
		_check(spread, "a mature tree casts seedlings nearby")
		var seedling: Node3D = null
		for n in get_tree().get_nodes_in_group("sapling"):
			if n != tree and n != mature and (n as Node3D).global_position.distance_to(mature.global_position) < 12.0:
				seedling = n
				break
		_check(seedling != null, "seedling lands within reach of the parent tree")
		if seedling:
			_check((seedling as GrowingTree).species == (mature as GrowingTree).species, "seedling keeps the parent species", (seedling as GrowingTree).species)
			_check((seedling as GrowingTree).maturity < 0.2, "seedling starts young", "%.2f" % (seedling as GrowingTree).maturity)

	_finish()

func _make_tree(maturity_value: float, position: Vector3) -> GrowingTree:
	var tree := GrowingTree.new()
	tree.species = "broadleaf"
	tree.maturity = maturity_value
	tree.position = position
	add_child(tree)
	return tree

func _trunk_shape(tree: GrowingTree) -> CylinderShape3D:
	for child in tree.get_children():
		if child is StaticBody3D:
			for grandchild in child.get_children():
				if grandchild is CollisionShape3D and (grandchild as CollisionShape3D).shape is CylinderShape3D:
					return (grandchild as CollisionShape3D).shape as CylinderShape3D
	return null

func _visual_scale(tree: GrowingTree) -> float:
	for child in tree.get_children():
		if child is Node3D and not (child is StaticBody3D) and str(child.name).begins_with("Growing_"):
			return (child as Node3D).scale.x
	return 0.0

func _open_ground() -> Vector3:
	var center: Vector2 = TerrainNoise.VILLAGE_CENTER
	for step in [40.0, 46.0, 52.0, 58.0]:
		var radius := float(step)
		for i in range(32):
			var angle := TAU * float(i) / 32.0
			var x: float = center.x + cos(angle) * radius
			var z: float = center.y + sin(angle) * radius
			var h: float = _terrain.get_height(x, z)
			if h < 2.0 or h > 10.0:
				continue
			if _terrain.settlement_mask(x, z) > 0.05:
				continue
			return Vector3(x, h, z)
	return Vector3.INF

func _finish() -> void:
	print("PROBE_GROWTH SUMMARY %d/%d pass" % [_checks - _failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)
