extends Node

# Development probe for the ambient world props: kickable stones and branches,
# leaf litter, diggable soil, reeds and clay at the waterline, drinking from a
# stream, respawn state, and the ambient prop spot registry.

var _checks := 0
var _failures := 0
var _root: Node3D
const WildPropScript := preload("res://entities/wild_prop.gd")
const AmbientPropsScript := preload("res://systems/ambient_props.gd")

class StubHealth extends RefCounted:
	var value := 50.0
	func heal(amount: float) -> void:
		value += amount

class StubPlayer extends Node3D:
	var health := StubHealth.new()

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_run()

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_WILDPROPS %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _physics_frames(n: int) -> void:
	for i in range(n):
		await get_tree().physics_frame

func _run() -> void:
	_build_stage()
	await _physics_frames(2)

	# --- item definitions ---
	for id in ["stone", "branch", "river_clay", "reed_bundle"]:
		_check(ItemDB.has_item(id), "item db has %s" % id)

	# --- leaf litter ---
	var leaf = _make_prop("leaf_pile", 11, Vector3(-1.5, 0.01, 0))
	var branch_before: int = PlayerData.count_item("branch")
	var leaf_ok = bool(leaf.get_groups().has("interactable") and leaf.get_groups().has("wild_prop"))
	_check(leaf_ok, "leaf pile is an interactable wild prop")
	_check(leaf.get_prompt() == "Shuffle the Leaf Pile", "leaf prompt reads correctly", leaf.get_prompt())
	leaf.interact(StubPlayer.new())
	var branch_after: int = PlayerData.count_item("branch")
	_check(branch_after == branch_before + 1, "leaf pile yields a branch", "%d -> %d" % [branch_before, branch_after])
	_check(leaf.depleted and not leaf.can_interact(), "leaf pile depletes after shuffling")
	_check(leaf._visual != null and not leaf._visual.visible, "depleted leaf pile removes its visual")
	_check(leaf.respawn_at_msec > Time.get_ticks_msec(), "leaf pile has a respawn timestamp")

	# --- digging, reeds and clay ---
	var dig = _make_prop("dig_spot", 12, Vector3(0.5, 0.01, -1.2))
	var clay_before: int = PlayerData.count_item("river_clay")
	dig.interact(StubPlayer.new())
	var dug: int = PlayerData.count_item("river_clay") - clay_before
	_check(dug >= 1, "dig spot yields river clay", "+%d" % dug)
	_check(dig._hole != null and dig._hole.visible, "dug ground shows a hole")

	var reed = _make_prop("reed_bed", 13, Vector3(2.0, 0.01, 0.4))
	var reed_before: int = PlayerData.count_item("reed_bundle")
	reed.interact(StubPlayer.new())
	_check(PlayerData.count_item("reed_bundle") > reed_before, "reed bed yields a reed bundle")

	var bank = _make_prop("clay_bank", 14, Vector3(-2.4, 0.01, 1.0))
	var bank_before: int = PlayerData.count_item("river_clay")
	bank.interact(StubPlayer.new())
	var banked: int = PlayerData.count_item("river_clay") - bank_before
	_check(banked >= 2, "clay bank yields packed clay", "+%d" % banked)

	var stream = _make_prop("stream_edge", 15, Vector3(1.0, 0.01, 2.0))
	var drinker := StubPlayer.new()
	add_child(drinker)
	var hp_before: float = drinker.health.value
	stream.interact(drinker)
	_check(drinker.health.value > hp_before, "stream edge restores a little health", "%.1f -> %.1f" % [hp_before, drinker.health.value])

	# --- respawn state survives a shortcut timer ---
	leaf.mark_depleted(0.6)
	_check(leaf.depleted, "depleted state can be restored while streamed out")
	await get_tree().create_timer(1.0).timeout
	_check(not leaf.depleted and leaf._visual.visible, "wild prop regrows after its timer")

	# --- kickable stones ---
	var stone := AmbientPropsScript.make_kickable("stone", 42)
	_check(stone.get_groups().has("loose_prop"), "stone is a loose prop")
	_check(_first_of(stone, "CollisionShape3D") != null, "stone has a collision shape")
	_check(_first_of(stone, "MeshInstance3D") != null, "stone has a mesh")
	_check(stone.mass >= 2.0 and stone.mass <= 6.0, "stone mass suits a shove", "%.2f kg" % stone.mass)
	_check(stone.collision_layer == Constants.LAYER_WORLD, "stone occupies the world layer")
	_check((stone.collision_mask & Constants.LAYER_PLAYER) != 0, "stone collides with the player")
	add_child(stone)
	stone.position = Vector3(0, 2.0, 0)
	stone.freeze = false
	await _physics_frames(150)
	_check(stone.global_position.y < 1.0 and stone.global_position.y > -0.6, "stone falls to the ground and settles", "y=%.2f" % stone.global_position.y)
	var rest := stone.global_position
	stone.apply_central_impulse(Vector3(14, 0.5, 0))
	await _physics_frames(60)
	var kicked: float = Vector2(stone.global_position.x - rest.x, stone.global_position.z - rest.z).length()
	_check(kicked > 0.15, "a kicked stone travels", "%.2fm" % kicked)

	# --- branches ---
	var branch := AmbientPropsScript.make_kickable("branch", 7)
	_check(branch.mass < 2.0, "branch is light", "%.2f kg" % branch.mass)
	var box := _first_of(branch, "CollisionShape3D") as CollisionShape3D
	_check(box != null and box.shape is BoxShape3D, "branch uses an oriented box collider")
	add_child(branch)
	branch.position = Vector3(1.2, 1.4, 0.6)
	branch.freeze = false
	await _physics_frames(120)
	var b_rest := branch.global_position
	branch.apply_central_impulse(Vector3(5, 0.3, 0))
	await _physics_frames(40)
	var b_moved: float = Vector2(branch.global_position.x - b_rest.x, branch.global_position.z - b_rest.z).length()
	_check(b_moved > 0.1, "a branch skitters when kicked", "%.2fm" % b_moved)

	# --- spot registry ---
	var registry = AmbientPropsScript.new()
	add_child(registry)
	var key := Vector2i(3, -2)
	var spots: Array[Dictionary] = [
		{"pos": Vector3(10, 1, 10), "kind": "stone"},
		{"pos": Vector3(14, 1, 8), "kind": "leaf_pile"},
		{"pos": Vector3(18, 1, 6), "kind": "reed_bed"},
	]
	registry.register_chunk(key, spots)
	_check(registry.spot_count() == 3, "chunk registers its wild prop spots", str(registry.spot_count()))
	registry.register_chunk(key, spots)
	_check(registry.spot_count() == 3, "re-registering the same chunk does not duplicate spots")
	registry._materialize(spots[0], key)
	registry._materialize(spots[1], key)
	_check(registry.active_count() == 2, "nearby spots materialize on demand", str(registry.active_count()))
	var kinds := {}
	for child in registry.get_children():
		if child is RigidBody3D:
			kinds["body"] = true
		elif child.get_script() == WildPropScript:
			kinds["prop"] = true
	_check(kinds.has("body") and kinds.has("prop"), "both physical and usable props instantiate")
	registry.unregister_chunk(key)
	_check(registry.spot_count() == 0, "unloading a chunk drops its spots")
	registry.queue_free()

	_finish()

func _make_prop(kind: String, seed_value: int, at: Vector3):
	var prop = WildPropScript.new()
	prop.configure(kind, seed_value)
	prop.position = at
	add_child(prop)
	return prop

func _first_of(node: Node, type_name: String) -> Node:
	for c in node.get_children():
		if c.is_class(type_name):
			return c
	return null

func _build_stage() -> void:
	_root = Node3D.new()
	_root.name = "Stage"
	add_child(_root)
	var ground := StaticBody3D.new()
	ground.collision_layer = Constants.LAYER_WORLD
	ground.collision_mask = 0
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(60, 1, 60)
	col.shape = box
	col.position = Vector3(0, -0.5, 0)
	ground.add_child(col)
	_root.add_child(ground)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 35, 0)
	_root.add_child(light)

func _finish() -> void:
	print("PROBE_WILDPROPS SUMMARY %d/%d pass" % [_checks - _failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)
