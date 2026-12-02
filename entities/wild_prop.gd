# WildProp - the small, examinable things a real landscape is made of.
# Leaf litter, soft diggable soil, river reeds, clay banks and the wet stones at
# a stream's edge all respond to a player: you can scuff them, dig them, cut them
# and drink there. AmbientProps spawns them near walkers and keeps their state.
class_name WildProp
extends Node3D

const CONFIG: Dictionary = {
	"leaf_pile": {"prompt": "Shuffle the Leaf Pile", "respawn": 45.0, "range": 2.6},
	"dig_spot": {"prompt": "Dig the Soft Ground", "respawn": 120.0, "range": 2.4},
	"reed_bed": {"prompt": "Cut the Reeds", "respawn": 150.0, "range": 2.8},
	"clay_bank": {"prompt": "Dig the River Clay", "respawn": 160.0, "range": 2.6},
	"stream_edge": {"prompt": "Drink from the Stream", "respawn": 25.0, "range": 2.8},
}

@export var kind: String = "leaf_pile"
var interact_range: float = 2.6
var depleted: bool = false
var respawn_at_msec: int = 0

var _rng := RandomNumberGenerator.new()
var _visual: Node3D = null
var _hole: Node3D = null

func configure(kind_id: String, seed_value: int) -> void:
	kind = kind_id
	_rng.seed = seed_value
	var cfg: Dictionary = CONFIG.get(kind, CONFIG["leaf_pile"])
	interact_range = float(cfg["range"])
	_build()

func _ready() -> void:
	add_to_group("wild_prop")
	add_to_group("interactable")

func can_interact() -> bool:
	return not depleted

func get_prompt() -> String:
	var cfg: Dictionary = CONFIG.get(kind, CONFIG["leaf_pile"])
	return str(cfg["prompt"])

func interact(player: Node3D) -> void:
	if depleted:
		return
	var cfg: Dictionary = CONFIG.get(kind, CONFIG["leaf_pile"])
	match kind:
		"leaf_pile":
			_puff(Color(0.62, 0.42, 0.16))
			_give(player, "branch", 1, "You scuff through the dry leaves and turn up a sound branch.")
		"dig_spot":
			_puff(Color(0.34, 0.25, 0.16))
			var clay := _rng.randi_range(1, 2)
			_give(player, "river_clay", clay, "You turn the soft soil and roll out a lump of wet clay.")
			if _rng.randf() < 0.25:
				_give(player, "stone", 1, "A flat stone comes up with the clay — useful.")
		"reed_bed":
			_puff(Color(0.36, 0.46, 0.18))
			_give(player, "reed_bundle", _rng.randi_range(1, 2), "You cut an armful of green reeds at the root.")
		"clay_bank":
			_puff(Color(0.45, 0.30, 0.20))
			_give(player, "river_clay", _rng.randi_range(2, 3), "You scoop cold clay from the river bank and pack it tight.")
		"stream_edge":
			_drink(player)
	_deplete(float(cfg["respawn"]))

func _drink(player: Node3D) -> void:
	if player != null and is_instance_valid(player):
		var hp: Variant = player.get("health")
		if hp != null and hp.has_method("heal"):
			hp.heal(3.0)
	EventBus.toast.emit("You cup the stream water. It runs cold, clear and tasting of stone.", "info")
	EventBus.activity.emit("You drank from the stream", "world")

func _give(player: Node3D, item: String, count: int, line: String) -> void:
	var unadded: int = PlayerData.add_item(item, count)
	if unadded >= count:
		EventBus.toast.emit("Your pack has no room for that.", "warning")
		return
	EventBus.toast.emit(line, "info")
	if player != null and is_instance_valid(player):
		PlayerData.stats["gathered"] = int(PlayerData.stats.get("gathered", 0)) + (count - unadded)

func _puff(color: Color) -> void:
	if is_inside_tree():
		VFX.burst(get_parent(), global_position + Vector3(0, 0.25, 0), color, 16, 2.6, 0.05)

func _deplete(seconds: float) -> void:
	depleted = true
	if _visual:
		_visual.visible = false
	if _hole:
		_hole.visible = true
	respawn_at_msec = Time.get_ticks_msec() + int(seconds * 1000.0)
	get_tree().create_timer(maxf(0.5, seconds)).timeout.connect(_respawn)

func mark_depleted(remaining: float) -> void:
	depleted = true
	if _visual:
		_visual.visible = false
	if _hole:
		_hole.visible = true
	respawn_at_msec = Time.get_ticks_msec() + int(maxf(0.5, remaining) * 1000.0)
	get_tree().create_timer(maxf(0.5, remaining)).timeout.connect(_respawn)

func _respawn() -> void:
	if not is_inside_tree():
		return
	depleted = false
	respawn_at_msec = 0
	if _visual:
		_visual.visible = true
	if _hole:
		_hole.visible = false

# ---------------------------------------------------------------------------
# Visuals
# ---------------------------------------------------------------------------
func _build() -> void:
	_visual = Node3D.new()
	_visual.name = "Visual"
	add_child(_visual)
	match kind:
		"leaf_pile": _build_leaf_pile()
		"dig_spot": _build_dig_spot()
		"reed_bed": _build_reed_bed()
		"clay_bank": _build_clay_bank()
		"stream_edge": _build_stream_edge()

func _vertex_material(roughness: float = 1.0) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = roughness
	return mat

func _build_leaf_pile() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Color(0.24, 0.13, 0.05)
	var hi := Color(0.60, 0.34, 0.10).lerp(Color(0.55, 0.20, 0.12), _rng.randf() * 0.7)
	for i in range(6):
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(0.0, 0.55)
		var center := Vector3(cos(a) * d, _rng.randf_range(0.03, 0.12), sin(a) * d)
		var radii := Vector3(_rng.randf_range(0.42, 0.72), _rng.randf_range(0.07, 0.15), _rng.randf_range(0.38, 0.62))
		MeshKit.blob_smooth(st, center, radii, _rng, lo, hi, 0.32, 7, 4, 1.0)
	# Loose leaves around the rim so the edge is ragged, not a dome.
	for i in range(9):
		var a := _rng.randf() * TAU
		var p := Vector3(cos(a) * _rng.randf_range(0.55, 0.95), 0.015, sin(a) * _rng.randf_range(0.55, 0.95))
		var s := _rng.randf_range(0.05, 0.1)
		var side := Vector3(-sin(a), 0, cos(a)) * s
		var tip := p + Vector3(cos(a), 0, sin(a)) * s * 1.6
		MeshKit.flat_tri(st, p - side, p + side, tip, Vector3.UP, hi, hi, hi.lerp(lo, 0.3))
	st.set_material(_vertex_material())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(mi)

func _build_dig_spot() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Color(0.20, 0.13, 0.08)
	var hi := Color(0.42, 0.31, 0.19)
	MeshKit.blob_smooth(st, Vector3(0, 0.06, 0), Vector3(0.85, 0.16, 0.72), _rng, lo, hi, 0.22, 7, 4, 1.0)
	for i in range(3):
		var a := _rng.randf() * TAU
		MeshKit.rock(st, Vector3(cos(a) * _rng.randf_range(0.5, 0.9), 0.05, sin(a) * _rng.randf_range(0.45, 0.8)),
			Vector3.ONE * _rng.randf_range(0.05, 0.11), _rng, Color(0.32, 0.30, 0.27), Color(0.55, 0.52, 0.48))
	st.set_material(_vertex_material())
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_visual.add_child(mi)
	_hole = _flat_disc(0.5, Color(0.10, 0.07, 0.04))
	_hole.position.y = 0.08
	_hole.visible = false
	_visual.add_child(_hole)

func _build_reed_bed() -> void:
	var mesh: ArrayMesh = VegetationKit.get_mesh("reed")
	for i in range(2):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var s := _rng.randf_range(1.05, 1.55)
		mi.scale = Vector3(s, s, s)
		mi.position = Vector3(_rng.randf_range(-0.3, 0.3), 0, _rng.randf_range(-0.3, 0.3))
		mi.rotation.y = _rng.randf() * TAU
		_visual.add_child(mi)

func _build_clay_bank() -> void:
	# A low wet seam of clay rather than loose boulders: the bank should read as
	# something you can scoop out of.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lo := Color(0.34, 0.22, 0.15)
	var hi := Color(0.62, 0.44, 0.30)
	MeshKit.blob_smooth(st, Vector3(0, 0.04, 0), Vector3(0.95, 0.26, 0.72), _rng, lo, hi, 0.24, 7, 4, 1.0)
	MeshKit.blob_smooth(st, Vector3(0.42, 0.03, -0.2), Vector3(0.5, 0.16, 0.4), _rng, lo, hi.lerp(lo, 0.35), 0.3, 6, 3, 1.0)
	for i in range(3):
		var a := _rng.randf() * TAU
		MeshKit.rock(st, Vector3(cos(a) * _rng.randf_range(0.55, 0.8), 0.05, sin(a) * _rng.randf_range(0.45, 0.65)),
			Vector3.ONE * _rng.randf_range(0.05, 0.09), _rng, Color(0.30, 0.27, 0.23), Color(0.52, 0.48, 0.42))
	st.set_material(_vertex_material(0.5))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	_visual.add_child(mi)

func _build_stream_edge() -> void:
	var mesh: ArrayMesh = VegetationKit.get_mesh("pebble")
	for i in range(4):
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		var s := _rng.randf_range(0.7, 1.2)
		mi.scale = Vector3(s, s * 0.6, s)
		mi.position = Vector3(_rng.randf_range(-0.4, 0.4), -0.02, _rng.randf_range(-0.35, 0.35))
		mi.rotation.y = _rng.randf() * TAU
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.30, 0.32, 0.30).lerp(Color(0.44, 0.46, 0.42), _rng.randf())
		mat.roughness = 0.32
		mi.material_override = mat
		_visual.add_child(mi)

func _flat_disc(radius: float, color: Color) -> MeshInstance3D:
	var cyl := CylinderMesh.new()
	cyl.top_radius = radius
	cyl.bottom_radius = radius
	cyl.height = 0.03
	cyl.radial_segments = 10
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 1.0
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
