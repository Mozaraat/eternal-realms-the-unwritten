# Sapling that grows over time; chop with interaction if mature. Felling leaves a
# stump that regrows, so a harvested wood recovers instead of thinning forever.
# Fruit now appears near maturity threshold and can be collected for food.
class_name GrowingTree
extends Node3D

const MIN_CHOP_MATURITY := 0.25
const FRUIT_MATURITY := 0.20  # fruit appears near this threshold
const REGROW_MATURITY := 0.06

var maturity: float = 0.0
@export var species: String = "broadleaf"
var _visual: Node3D
var _tree_mesh: MeshInstance3D
var _species_scale: float = 1.0
var _trunk_collision: CollisionShape3D
var _base_lift: float = 0.0
var _trunk_height: float = 4.0
var _trunk_radius: float = 0.35

# Fruit system
var _fruit_timer: float = 0.0
var _fruits: Array[Node3D] = []  # Area3D fruit children

func _ready() -> void:
	add_to_group("sapling")
	add_to_group("growing_tree")
	add_to_group("interactable")
	_build()
	_apply()

func grow(amount: float) -> void:
	maturity = minf(maturity + amount, 1.3)
	_apply()
	# Check if we should spawn fruits near maturity
	if maturity >= FRUIT_MATURITY and _fruit_timer <= 0.0:
		_spawn_fruits()

func can_interact() -> bool:
	return maturity >= MIN_CHOP_MATURITY

func get_prompt() -> String:
	if maturity < MIN_CHOP_MATURITY:
		return "Young sapling"
	return "Chop growing tree"

func interact(player: Node3D = null) -> void:
	if maturity < MIN_CHOP_MATURITY:
		EventBus.toast.emit("Too young to chop", "warning")
		return
	# Prefer woodcutting skill on player
	if player and player.get("skills"):
		player.skills.train("woodcutting", 0.35 + maturity * 0.25)
	# Collect any available fruits first
	_collect_fruits(player)
	# Then yield timber
	var yield_amount := 1 + floori(maturity * 2.0)
	var timber_id := "wood_log"
	match species:
		"redwood": timber_id = "redwood_heartwood"
		"willow": timber_id = "willow_bark"
		"baobab": timber_id = "baobab_fiber"
		"cherry": timber_id = "cherrywood"
		"jungle": timber_id = "jungle_hardwood"
	if species == "redwood" or species == "baobab":
		yield_amount += 2
	PlayerData.add_item(timber_id, yield_amount)
	PlayerData.stats["gathered"] = int(PlayerData.stats.get("gathered", 0)) + 1
	_regrow_from_stump()

func _collect_fruits(player: Node3D = null) -> int:
	"""Collect any ripe fruits from the tree. Returns count collected."""
	var collected: int = 0
	for fruit in _fruits:
		if fruit and is_instance_valid(fruit):
			# Check if player is in range (sphere collision)
			var dist = (player.global_position - fruit.global_position).length()
			if dist < 1.2:
				# Add the fruit item via the stored fruit_id
				var fruit_id: String = fruit.get("fruit_id", "")
				if not fruit_id.is_empty():
					var added: int = PlayerData.add_item(fruit_id, 1)
					collected += (1 - added)  # track what was actually added
				# Queue free the fruit after collection
				fruit.queue_free()
	# Clear the fruits array entirely after collection
	for i in range(_fruits.size()):
		var f = _fruits[i]
		if is_instance_valid(f):
			f.queue_free()
	_fruits.clear()
	return collected

func _fruit_id_for_species(species: String) -> String:
	"""Map tree species to the fruit item ID to collect."""
	match species:
		"broadleaf": return "wild_apple"
		"pine": return "banana"
		"redwood": return "orange"
		"willow": return "pear"
		"baobab": return "peach"
		"cherry": return "wild_apple"
		"jungle": return "orange"
	return "wild_apple"

func _spawn_fruits() -> void:
	"""Spawn fruit Area3D children on the mature tree."""
	var fruit_id: String = _fruit_id_for_species(species)
	var radius: float = 0.18 * max(1.0, _species_scale)
	var height_offset: float = 2.5 * max(1.0, _species_scale)
	
	# Spawn 3-5 fruits distributed around the canopy
	var fruit_count := 3 + floori(maturity * 2.0)
	for i in range(fruit_count):
		var a := TAU * float(i) / max(1, fruit_count)
		var pos := Vector3(cos(a) * radius, height_offset, sin(a) * radius) + _visual.global_position
		var fruit_area := Area3D.new()
		fruit_area.name = "Fruit_%s_%d" % [species, i]
		fruit_area.position = pos
		
		# Create mesh instance for the fruit using VegetationKit fruit meshes
		var mesh: ArrayMesh
		match species:
			"broadleaf": mesh = VegetationKit._build_broadleaf_fruit()
			"pine": mesh = VegetationKit._build_pine_fruit()
			"redwood": mesh = VegetationKit._build_redwood_fruit()
			"willow": mesh = VegetationKit._build_willow_fruit()
			"baobab": mesh = VegetationKit._build_baobab_fruit()
			"cherry": mesh = VegetationKit._build_cherry_fruit()
			"jungle": mesh = VegetationKit._build_jungle_fruit()
		if mesh.get_primitive_count() == 0:
			# Fallback: simple sphere via SurfaceTool
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			MeshKit.sphere_blob(st, Vector3(0, 0, 0), 0.12, 12, Color(0.95, 0.45, 0.35), Color(0.88, 0.38, 0.28))
			st.set_material(_foliage_material(0.0, 0.0, 1.0, 0.85, 0.60, 1.0, 0.9, 3.4))
			st.commit(mesh)
		var fruit_mesh := MeshInstance3D.new()
		fruit_mesh.mesh = mesh
		fruit_mesh.scale = Vector3(_species_scale, _species_scale, _species_scale) * 0.8
		fruit_mesh.cast_shadow = false
		fruit_area.add_child(fruit_mesh)
		
		# Add collision sphere for player interaction (body_entered signal)
		var sphere_collision := CollisionShape3D.new()
		var sphere_shape := SphereShape3D.new()
		sphere_shape.radius = radius * 0.6
		sphere_collision.shape = sphere_shape
		# Position collision so it sits on top of the fruit mesh
		sphere_collision.position = Vector3(0, radius * 0.6, 0)
		fruit_area.add_child(sphere_collision)
		
		# Store fruit ID for collection via body_entered signal
		fruit_area.set("fruit_id", fruit_id)
		# Connect body_entered signal - when player enters, collect the fruit
		fruit_area.connect("body_entered", null, self, "_on_fruit_entered", fruit_area)
		_fruits.append(fruit_area)
		add_child(fruit_area)
	
	_fruit_timer = 300.0  # 5 seconds timer so we don't respawn every frame

# Called when a player's body enters a fruit's collision area
func _on_fruit_entered(body: Node3D, fruit_area: Node3D) -> void:
	"""Handle player entering fruit collision - collect the fruit."""
	var fid: String = fruit_area.get("fruit_id", "")
	if not fid.is_empty():
		PlayerData.add_item(fid, 1)
	fruit_area.queue_free()

func _regrow_from_stump() -> void:
	maturity = REGROW_MATURITY
	_apply()
	# Remove old fruits when tree regenerates
	for f in _fruits:
		if is_instance_valid(f):
			f.queue_free()
	_fruits.clear()

func _apply() -> void:
	var growth := 0.18 + maturity * 0.95
	if species == "redwood":
		growth = 0.12 + maturity * 1.45
	var final_scale := growth * _species_scale
	if _visual:
		_visual.scale = Vector3.ONE * final_scale
	if _trunk_collision and _trunk_collision.shape is CylinderShape3D:
		var trunk_shape := _trunk_collision.shape as CylinderShape3D
		trunk_shape.height = maxf(0.45, _trunk_height * final_scale)
		trunk_shape.radius = maxf(0.16, _trunk_radius * final_scale)
		_trunk_collision.position.y = (_base_lift + _trunk_height * 0.5) * final_scale

# ---------------------------------------------------------------------------
# Fruit spawn control (timer so fruits don't respawn every physics tick)
# ---------------------------------------------------------------------------
func _physics_process(delta: float) -> void:
	if _fruit_timer > 0.0:
		_fruit_timer = maxf(_fruit_timer - delta, 0.0)
		if _fruit_timer <= 0.0 and _fruits.size() > 0:
			# Fruits have been collected, allow new ones to spawn next grow cycle
			pass