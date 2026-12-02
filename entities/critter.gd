# Critter - small ambient animals (chickens in the village, rabbits in the meadows).
# They wander, peck / nibble, and flee when the player gets close. The predators
# among them (wolf, bear, big cats, crocodile) are live combatants: they hold a
# territory, bite intruders and can be fought, killed and harvested.
extends CharacterBody3D
class_name Critter

const DAMAGE_NUMBER_SCENE = preload("res://ui/damage_number.tscn")

@export var kind: String = "chicken"   # chicken | rabbit | deer | wolf | boar

var home: Vector3 = Vector3.ZERO
var _model: Node3D
var _head: Node3D
var _legs: Array[Node3D] = []
var _knees: Array[Node3D] = []
var _tail: Node3D
var _wings: Array[Node3D] = []
var _body_mesh: MeshInstance3D
var _gait_phase: float = 0.0
var _body_base_y: float = 0.0
var _head_base_z: float = 0.0
var _motion_amount: float = 0.0
var _hunger: float = 72.0
var _thirst: float = 76.0
var _energy: float = 82.0
var _t: float = 0.0
var _threat_scan_t: float = 0.0
var _cached_threat_vector: Vector3 = Vector3.ZERO
var _cached_threat_distance: float = 999.0
var _state: String = "idle"
var _timer: float = 0.0
var _dir: Vector3 = Vector3.ZERO
var _leash: float = 10.0
var _flee_range: float = 4.0
var _walk_speed: float = 0.9
var _flee_speed: float = 3.2
var _carcass: bool = false
var _age_ticks: int = 0
var physical_strength: float = 1.0
var _adult_model_scale: Vector3 = Vector3.ONE
var _hunt_target: Critter
var _hunt_cooldown: float = 0.0
var _ambient_lod: AmbientLOD = AmbientLOD.new()
var _max_health: float = 30.0
var _health: float = 30.0
var _provoked_t: float = 0.0
var _aggro: bool = false
var _bite_cd: float = 0.0
var _bite_windup: float = 0.0
var _nameplate: Label3D

const AGGRESSIVE := ["wolf", "grey_wolf", "brown_bear", "snow_leopard", "jaguar", "marsh_crocodile", "hyena", "savanna_lion"]
const TERRITORY := {
	"wolf": [10.0, 9.0], "grey_wolf": [10.0, 9.0], "brown_bear": [8.5, 14.0],
	"snow_leopard": [12.0, 11.0], "jaguar": [11.5, 12.0], "marsh_crocodile": [7.0, 15.0],
	"hyena": [9.5, 8.0], "savanna_lion": [13.0, 15.0]
}

func _ready() -> void:
	add_to_group("critter")
	add_to_group("wildlife")
	if _is_predator():
		add_to_group("wildlife_predator")
		add_to_group("hostile_wildlife")
	collision_layer = Constants.LAYER_CREATURE
	collision_mask = Constants.LAYER_WORLD
	home = global_position
	_t = randf() * 10.0
	_hunger = randf_range(55.0, 95.0)
	_thirst = randf_range(55.0, 95.0)
	_energy = randf_range(65.0, 95.0)
	if kind != "chicken":
		_leash = 30.0
		_flee_range = 7.0
		_walk_speed = 1.6
		_flee_speed = 5.5
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.22
	cs.shape = sh
	cs.position = Vector3(0, 0.22, 0)
	add_child(cs)
	_model = Node3D.new()
	add_child(_model)
	if kind in ["rabbit", "arctic_hare"]:
		_build_rabbit()
	elif kind in ["trout", "reef_shark"]:
		_build_fish()
	elif kind in ["shorebird", "marsh_heron", "vulture"]:
		_build_bird()
	elif kind != "chicken":
		_build_large_wildlife()
	else:
		_build_chicken()
	if _head:
		_head_base_z = _head.position.z
	var size_factor := randf_range(0.9, 1.12)
	match kind:
		"deer", "red_deer", "marsh_deer", "elk", "tundra_muskox", "savanna_elephant": size_factor = randf_range(1.25, 1.55)
		"wolf", "grey_wolf", "brown_bear", "snow_leopard", "jaguar", "marsh_crocodile", "savanna_lion": size_factor = randf_range(1.10, 1.48)
		"boar", "wild_boar", "mountain_goat", "ash_goat", "tapir": size_factor = randf_range(1.15, 1.48)
		"rabbit", "arctic_hare", "red_fox", "snow_fox", "sand_cat", "lynx", "desert_gazelle", "shorebird", "marsh_heron", "monkey", "ember_lizard", "vulture": size_factor = randf_range(0.82, 1.18)
	_model.scale = Vector3.ONE * size_factor
	_adult_model_scale = _model.scale
	physical_strength = _base_species_strength() * 0.55
	_max_health = 18.0 + _base_species_strength() * 7.0
	_health = _max_health
	cs.scale = Vector3.ONE * size_factor
	cs.position.y *= size_factor
	_timer = randf_range(0.5, 3.0)
	if _is_predator() and _is_territorial():
		_nameplate = Label3D.new()
		_nameplate.text = kind.capitalize()
		_nameplate.font_size = 18
		_nameplate.outline_size = 6
		_nameplate.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_nameplate.position.y = 1.35 * size_factor
		_nameplate.modulate = Color(1.0, 0.68, 0.5)
		_nameplate.visible = false
		add_child(_nameplate)

func _is_predator() -> bool:
	return kind in ["wolf", "grey_wolf", "red_fox", "snow_fox", "lynx", "brown_bear", "snow_leopard", "jaguar", "marsh_crocodile", "hyena", "sand_cat", "savanna_lion"]

func _is_territorial() -> bool:
	return kind in AGGRESSIVE

func _prey_kinds() -> Array[String]:
	var prey_map := {
		"wolf": ["deer", "red_deer", "elk", "rabbit", "wild_boar"],
		"grey_wolf": ["red_deer", "elk", "rabbit", "wild_boar"],
		"red_fox": ["rabbit", "arctic_hare", "shorebird"],
		"snow_fox": ["arctic_hare", "rabbit", "shorebird"],
		"lynx": ["rabbit", "red_deer"],
		"brown_bear": ["wild_boar", "red_deer", "trout"],
		"snow_leopard": ["mountain_goat", "tundra_muskox"],
		"jaguar": ["tapir", "wild_boar", "monkey"],
		"marsh_crocodile": ["marsh_deer", "trout"],
		"hyena": ["desert_gazelle", "shorebird"],
		"sand_cat": ["desert_gazelle", "arctic_hare"],
		"savanna_lion": ["desert_gazelle", "savanna_elephant"]
	}
	var result: Array[String] = []
	for prey_kind in prey_map.get(kind, []):
		result.append(str(prey_kind))
	return result

func _base_species_strength() -> float:
	var strengths := {
		"rabbit": 0.8, "arctic_hare": 0.9, "deer": 1.4, "red_deer": 1.4,
		"marsh_deer": 1.5, "elk": 3.0, "boar": 1.8, "wild_boar": 1.8,
		"wolf": 3.4, "grey_wolf": 3.4, "brown_bear": 6.0, "mountain_goat": 2.8,
		"snow_leopard": 5.2, "snow_fox": 1.8, "red_fox": 2.0, "lynx": 2.7,
		"marsh_crocodile": 5.5, "jaguar": 5.0, "tapir": 2.1, "monkey": 1.1,
		"desert_gazelle": 1.6, "sand_cat": 2.0, "hyena": 3.1, "ash_goat": 2.6,
		"ember_lizard": 1.2, "vulture": 1.7, "savanna_elephant": 8.0,
		"savanna_lion": 5.8, "tundra_muskox": 4.1, "coastal_seal": 2.8,
		"river_otter": 1.7, "reef_shark": 7.0, "trout": 0.9, "shorebird": 0.8,
		"marsh_heron": 1.1
	}
	return float(strengths.get(kind, 1.0))

func get_combat_strength() -> float:
	return physical_strength

func advance_ecological_age() -> void:
	_age_ticks += 1
	var maturity := clampf(float(_age_ticks) / 8.0, 0.12, 1.0)
	physical_strength = _base_species_strength() * maturity
	set_meta("ecological_age_ticks", _age_ticks)
	set_meta("physical_strength", physical_strength)

## Puts the animal to sleep for reuse instead of freeing it. Groups are dropped
## so predators, render culling and interaction sweeps ignore parked nodes.
func park() -> void:
	remove_from_group("elyndor_spawned_wildlife")
	remove_from_group("critter")
	remove_from_group("wildlife")
	remove_from_group("wildlife_predator")
	remove_from_group("hostile_wildlife")
	visible = false
	process_mode = Node.PROCESS_MODE_DISABLED
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_hunt_target = null
	_hunt_cooldown = 0.0
	_aggro = false
	_bite_windup = 0.0
	_bite_cd = 0.0
	_provoked_t = 0.0
	if _nameplate:
		_nameplate.visible = false

## Wakes a parked animal at a new position with a fresh leash and behaviour.
func reuse_at(world_position: Vector3) -> void:
	global_position = world_position
	home = world_position
	_t = randf() * 10.0
	_state = "idle"
	_timer = randf_range(0.5, 3.0)
	_dir = Vector3.ZERO
	velocity = Vector3.ZERO
	_carcass = false
	_hunt_target = null
	_hunt_cooldown = 0.0
	_age_ticks = 0
	physical_strength = _base_species_strength() * 0.55
	_max_health = 18.0 + _base_species_strength() * 7.0
	_health = _max_health
	_aggro = false
	_bite_windup = 0.0
	_bite_cd = 0.0
	_provoked_t = 0.0
	visible = true
	process_mode = Node.PROCESS_MODE_INHERIT
	collision_layer = Constants.LAYER_CREATURE
	collision_mask = Constants.LAYER_WORLD
	set_physics_process(true)
	add_to_group("critter")
	add_to_group("wildlife")
	if _is_predator():
		add_to_group("wildlife_predator")
		add_to_group("hostile_wildlife")
	if _nameplate:
		_nameplate.text = kind.capitalize()
		_nameplate.visible = false
	_ambient_lod.wake()

func _mat(c: Color, rough: float = 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _sph(parent: Node3D, r: float, mat: Material, pos: Vector3, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 10
	m.rings = 6
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi

func _cone(parent: Node3D, r: float, h: float, mat: Material, pos: Vector3, rot: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var m := CylinderMesh.new()
	m.top_radius = 0.0
	m.bottom_radius = r
	m.height = h
	m.radial_segments = 6
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _build_large_wildlife() -> void:
	var fur_color := Color(0.48, 0.29, 0.14)
	if kind in ["wolf", "grey_wolf", "snow_fox", "snow_leopard", "lynx"]:
		fur_color = Color(0.48, 0.53, 0.60) if kind != "snow_fox" and kind != "snow_leopard" else Color(0.88, 0.90, 0.94)
	elif kind in ["boar", "wild_boar", "brown_bear", "marsh_crocodile", "jaguar", "savanna_lion"]:
		fur_color = Color(0.30, 0.19, 0.13)
	elif kind in ["mountain_goat", "ash_goat", "tundra_muskox"]:
		fur_color = Color(0.72, 0.70, 0.62)
	elif kind in ["red_fox", "desert_gazelle", "sand_cat", "hyena"]:
		fur_color = Color(0.68, 0.43, 0.22)
	var deer: bool = kind in ["deer", "red_deer", "marsh_deer", "elk", "desert_gazelle", "mountain_goat", "ash_goat"]
	var feline: bool = kind in ["snow_leopard", "jaguar", "savanna_lion", "sand_cat", "lynx"]
	var canine: bool = kind in ["wolf", "grey_wolf", "red_fox", "snow_fox", "hyena"]
	var boar: bool = kind in ["boar", "wild_boar"]
	var crocodile: bool = kind == "marsh_crocodile"
	var elephant: bool = kind == "savanna_elephant"
	var muskox: bool = kind == "tundra_muskox"
	var body_r: float = 0.34
	var body_y: float = 0.62 if deer else 0.52
	var body_len: float = 0.92 if deer else (1.22 if feline or canine else 1.0)
	if boar:
		body_r = 0.40
		body_y = 0.50
	if kind in ["brown_bear", "savanna_elephant"]:
		body_r = 0.46
		body_y = 0.67
	if muskox:
		body_r = 0.48
		body_y = 0.60
		body_len = 1.1
	if crocodile:
		body_r = 0.30
		body_y = 0.26
		body_len = 1.25
	var fur := _mat(fur_color, 0.94)
	var fur_light := _mat(fur_color.lightened(0.17), 0.96)
	var fur_dark := _mat(fur_color.darkened(0.20), 0.92)
	var hoof_mat := _mat(Color(0.075, 0.065, 0.052), 0.72)
	var eye_mat := _mat(Color(0.018, 0.014, 0.01), 0.18)
	var nose_mat := _mat(Color(0.055, 0.042, 0.038), 0.46)
	_body_mesh = _sph(_model, body_r, fur, Vector3(0, body_y, 0), Vector3(1.0, 0.88, body_len / body_r))
	_body_base_y = body_y
	_sph(_model, body_r * 0.88, fur, Vector3(0, body_y - 0.02, -body_len * 0.34), Vector3(0.96, 0.92, 0.78))
	if not crocodile:
		_sph(_model, body_r * 0.82, fur_light, Vector3(0, body_y - body_r * 0.43, -body_len * 0.08), Vector3(0.86, 0.52, 1.42))
	if boar:
		_sph(_model, 0.25, fur_dark, Vector3(0, body_y + 0.20, -0.18), Vector3(0.9, 0.8, 1.1))
	if elephant:
		_sph(_model, 0.40, fur_dark, Vector3(0, body_y + 0.17, -0.05), Vector3(1.1, 0.8, 1.3))
	_head = Node3D.new()
	_head.position = Vector3(0, body_y + (0.26 if deer else 0.19), -body_len - 0.12)
	_model.add_child(_head)
	var head_r: float = 0.19 if deer else (0.23 if boar or kind in ["brown_bear", "savanna_elephant"] else 0.18)
	if elephant:
		head_r = 0.32
	_sph(_head, head_r, fur, Vector3.ZERO, Vector3(0.90, 0.92, 1.16))
	var muzzle_len: float = 0.24 if canine or feline else (0.31 if boar else 0.18)
	_sph(_head, head_r * 0.62, fur_light if not boar else fur_dark, Vector3(0, -0.055, -head_r - muzzle_len * 0.48), Vector3(0.82, 0.66, muzzle_len / maxf(head_r * 0.62, 0.01)))
	_sph(_head, head_r * 0.22, nose_mat, Vector3(0, -0.035, -head_r - muzzle_len * 0.95), Vector3(1.15, 0.72, 0.70))
	for side in [-1.0, 1.0]:
		_sph(_head, 0.026, eye_mat, Vector3(side * head_r * 0.72, 0.035, -head_r * 0.68), Vector3(0.72, 1.0, 0.72))
		var ear := _sph(_head, head_r * (0.30 if feline else 0.38), fur_dark, Vector3(side * head_r * 0.67, head_r * 0.80, 0.01))
		ear.scale = Vector3(0.65, 1.25 if feline or deer else 0.85, 0.48)
		ear.rotation.z = side * -0.28
		if boar:
			var tusk := _cone(_head, 0.026, 0.19, _mat(Color(0.84, 0.78, 0.62), 0.55), Vector3(side * 0.15, -0.10, -0.25), Vector3(-0.75, 0.0, side * 0.45))
			tusk.rotation.x = -0.65
	if elephant:
		var trunk := Node3D.new()
		trunk.name = "Trunk"
		trunk.position = Vector3(0, -0.12, -0.28)
		_head.add_child(trunk)
		for segment in range(4):
			var radius: float = 0.085 - float(segment) * 0.012
			var piece := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = radius * 0.82
			cm.bottom_radius = radius
			cm.height = 0.24
			cm.radial_segments = 9
			piece.mesh = cm
			piece.material_override = fur
			piece.position = Vector3(0, -0.10 - float(segment) * 0.20, -0.06 - float(segment) * 0.055)
			piece.rotation.x = -0.20
			trunk.add_child(piece)
		for side in [-1.0, 1.0]:
			var tusk := _cone(_head, 0.035, 0.48, _mat(Color(0.88, 0.83, 0.70), 0.52), Vector3(side * 0.20, -0.15, -0.28), Vector3(-PI * 0.5, 0.0, side * 0.22))
			tusk.position.y -= 0.08
	_tail = Node3D.new()
	_tail.name = "Tail"
	_tail.position = Vector3(0, body_y + 0.03, body_len * 0.86)
	_model.add_child(_tail)
	var tail_len: float = 0.42 if feline else (0.30 if canine or deer else 0.18)
	_sph(_tail, 0.075, fur if not feline else fur_dark, Vector3(0, -0.03, tail_len * 0.45), Vector3(0.65, 0.65, tail_len / 0.075))
	if crocodile:
		_tail.scale = Vector3(0.8, 0.65, 3.4)
	var leg_length: float = body_y - 0.10
	for front in [true, false]:
		for side in [-1.0, 1.0]:
			var leg := Node3D.new()
			leg.name = "Leg"
			leg.position = Vector3(side * body_r * 0.64, body_y - 0.05, (-0.64 if front else 0.64) * body_len)
			_model.add_child(leg)
			_legs.append(leg)
			var upper_len: float = leg_length * 0.52
			var lower_len: float = leg_length * 0.43
			var upper := MeshInstance3D.new()
			var um := CylinderMesh.new()
			um.top_radius = body_r * (0.22 if deer else 0.27)
			um.bottom_radius = body_r * 0.15
			um.height = upper_len
			um.radial_segments = 8
			upper.mesh = um
			upper.material_override = fur
			upper.position.y = -upper_len * 0.5
			leg.add_child(upper)
			var knee := Node3D.new()
			knee.position.y = -upper_len
			leg.add_child(knee)
			_knees.append(knee)
			var lower := MeshInstance3D.new()
			var lm := CylinderMesh.new()
			lm.top_radius = body_r * 0.14
			lm.bottom_radius = body_r * 0.10
			lm.height = lower_len
			lm.radial_segments = 8
			lower.mesh = lm
			lower.material_override = fur_light if deer else fur
			lower.position.y = -lower_len * 0.5
			knee.add_child(lower)
			var foot := _sph(knee, body_r * 0.14, hoof_mat if deer or boar or kind in ["mountain_goat", "ash_goat", "tundra_muskox"] else fur_dark, Vector3(0, -lower_len, -0.025), Vector3(1.0, 0.52, 1.45 if feline or canine else 1.1))
			foot.rotation.x = 0.08
	if deer:
		for side in [-1.0, 1.0]:
			var antler := Node3D.new()
			antler.position = Vector3(side * 0.12, 0.12, 0.02)
			_head.add_child(antler)
			var antler_mat := _mat(Color(0.72, 0.62, 0.42), 0.88)
			for branch in range(3):
				var beam := MeshInstance3D.new()
				var bm := CylinderMesh.new()
				bm.top_radius = 0.009
				bm.bottom_radius = 0.026
				bm.height = 0.38 + float(branch) * 0.07
				bm.radial_segments = 6
				beam.mesh = bm
				beam.material_override = antler_mat
				beam.position = Vector3(side * (0.05 + float(branch) * 0.05), 0.18 + float(branch) * 0.07, 0.0)
				beam.rotation.z = side * -(0.22 + float(branch) * 0.20)
				antler.add_child(beam)

func _build_fish() -> void:
	var fish_color := Color(0.24, 0.43, 0.46) if kind == "trout" else Color(0.32, 0.40, 0.47)
	var body := _mat(fish_color, 0.38)
	var belly := _mat(fish_color.lightened(0.28), 0.46)
	var fin_mat := _mat(fish_color.darkened(0.22), 0.58)
	var eye_mat := _mat(Color(0.012, 0.01, 0.008), 0.15)
	var shark: bool = kind == "reef_shark"
	_body_mesh = _sph(_model, 0.24 if shark else 0.16, body, Vector3(0, 0.28, 0), Vector3(0.72 if shark else 1.0, 0.62, 3.4 if shark else 2.7))
	_body_base_y = 0.28
	_sph(_model, 0.15 if shark else 0.10, belly, Vector3(0, 0.21, -0.05), Vector3(0.72, 0.42, 2.8))
	_head = Node3D.new()
	_head.position = Vector3(0, 0.29, -0.55 if shark else -0.40)
	_model.add_child(_head)
	_sph(_head, 0.16 if shark else 0.11, body, Vector3.ZERO, Vector3(0.86, 0.65, 1.35))
	for side in [-1.0, 1.0]:
		_sph(_head, 0.018, eye_mat, Vector3(side * (0.12 if shark else 0.075), 0.025, -0.07))
	_tail = Node3D.new()
	_tail.name = "Tail"
	_tail.position = Vector3(0, 0.28, 0.72 if shark else 0.42)
	_model.add_child(_tail)
	var tail := MeshInstance3D.new()
	var tm := PrismMesh.new()
	tm.size = Vector3(0.04, 0.42 if shark else 0.28, 0.36)
	tail.mesh = tm
	tail.material_override = fin_mat
	tail.position.z = 0.12
	_tail.add_child(tail)
	for side in [-1.0, 1.0]:
		var fin := MeshInstance3D.new()
		var fm := PrismMesh.new()
		fm.size = Vector3(0.30 if shark else 0.18, 0.025, 0.20)
		fin.mesh = fm
		fin.material_override = fin_mat
		fin.position = Vector3(side * (0.20 if shark else 0.13), 0.27, 0.02)
		fin.rotation.z = side * -0.28
		_model.add_child(fin)
	var dorsal := MeshInstance3D.new()
	var dm := PrismMesh.new()
	dm.size = Vector3(0.025, 0.30 if shark else 0.20, 0.28)
	dorsal.mesh = dm
	dorsal.material_override = fin_mat
	dorsal.position = Vector3(0, 0.48, 0.10)
	_model.add_child(dorsal)

func _build_bird() -> void:
	var plumage := Color(0.42, 0.36, 0.28)
	if kind == "marsh_heron":
		plumage = Color(0.55, 0.61, 0.60)
	elif kind == "vulture":
		plumage = Color(0.20, 0.18, 0.16)
	var feather := _mat(plumage, 0.92)
	var wing_mat := _mat(plumage.darkened(0.22), 0.94)
	var beak_mat := _mat(Color(0.68, 0.52, 0.22), 0.62)
	var eye_mat := _mat(Color(0.015, 0.012, 0.008), 0.16)
	var heron: bool = kind == "marsh_heron"
	_body_mesh = _sph(_model, 0.20, feather, Vector3(0, 0.48 if heron else 0.34, 0), Vector3(0.82, 0.92, 1.45))
	_body_base_y = _body_mesh.position.y
	_head = Node3D.new()
	_head.position = Vector3(0, 0.82 if heron else 0.55, -0.24)
	_model.add_child(_head)
	_sph(_head, 0.11, feather, Vector3.ZERO, Vector3(0.85, 0.92, 1.0))
	_cone(_head, 0.045, 0.32 if heron else 0.13, beak_mat, Vector3(0, -0.015, -0.16 if heron else -0.10), Vector3(-PI * 0.5, 0.0, 0.0))
	for side in [-1.0, 1.0]:
		_sph(_head, 0.015, eye_mat, Vector3(side * 0.075, 0.02, -0.045))
		var wing := Node3D.new()
		wing.name = "Wing"
		wing.position = Vector3(side * 0.15, 0.04, 0)
		_model.add_child(wing)
		_wings.append(wing)
		_sph(wing, 0.16, wing_mat, Vector3(side * 0.04, -0.03, 0.03), Vector3(0.45, 0.72, 1.75))
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.075, 0.30 if heron else 0.20, 0.02)
		_model.add_child(leg)
		_legs.append(leg)
		var shin := MeshInstance3D.new()
		var sm := CylinderMesh.new()
		sm.top_radius = 0.014
		sm.bottom_radius = 0.010
		sm.height = 0.30 if heron else 0.17
		sm.radial_segments = 6
		shin.mesh = sm
		shin.material_override = beak_mat
		shin.position.y = -sm.height * 0.5
		leg.add_child(shin)

func _build_chicken() -> void:
	var variants: Array[Color] = [Color(0.95, 0.93, 0.88), Color(0.62, 0.36, 0.20), Color(0.25, 0.22, 0.22), Color(0.85, 0.65, 0.35)]
	var body_c: Color = variants[randi() % variants.size()]
	var body := _mat(body_c)
	var orange := _mat(Color(0.95, 0.6, 0.15))
	var red := _mat(Color(0.85, 0.12, 0.1))
	_sph(_model, 0.2, body, Vector3(0, 0.3, 0), Vector3(1.0, 0.95, 1.3))
	_sph(_model, 0.12, body, Vector3(0, 0.42, 0.22), Vector3(0.6, 1.0, 0.8)).rotation.x = -0.5   # tail
	_head = Node3D.new()
	_head.position = Vector3(0, 0.46, -0.2)
	_model.add_child(_head)
	_sph(_head, 0.085, body, Vector3.ZERO)
	_cone(_head, 0.03, 0.09, orange, Vector3(0, -0.01, -0.1), Vector3(-PI * 0.5, 0, 0))
	_sph(_head, 0.035, red, Vector3(0, 0.08, -0.01), Vector3(0.5, 1.0, 1.4))
	_sph(_head, 0.02, _mat(Color(0.9, 0.1, 0.1)), Vector3(0, -0.07, -0.07), Vector3(0.7, 1.2, 0.7))
	var eye := _mat(Color(0.02, 0.02, 0.02))
	for s in [-1.0, 1.0]:
		_sph(_head, 0.014, eye, Vector3(s * 0.065, 0.02, -0.04))
		var leg := MeshInstance3D.new()
		var lm := CylinderMesh.new()
		lm.top_radius = 0.012
		lm.bottom_radius = 0.012
		lm.height = 0.16
		leg.mesh = lm
		leg.material_override = orange
		leg.position = Vector3(s * 0.07, 0.08, 0.02)
		_model.add_child(leg)

func _build_rabbit() -> void:
	var furs: Array[Color] = [Color(0.55, 0.45, 0.35), Color(0.72, 0.68, 0.62), Color(0.4, 0.34, 0.3)]
	var fur: StandardMaterial3D = _mat(furs[randi() % furs.size()], 0.95)
	var white := _mat(Color(0.95, 0.95, 0.95), 0.95)
	_sph(_model, 0.17, fur, Vector3(0, 0.2, 0.04), Vector3(0.9, 0.9, 1.25))
	_sph(_model, 0.065, white, Vector3(0, 0.22, 0.26))   # tail
	_head = Node3D.new()
	_head.position = Vector3(0, 0.3, -0.16)
	_model.add_child(_head)
	_sph(_head, 0.09, fur, Vector3.ZERO, Vector3(0.9, 0.95, 1.1))
	for s in [-1.0, 1.0]:
		var ear := _sph(_head, 0.035, fur, Vector3(s * 0.045, 0.14, 0.02), Vector3(0.5, 2.6, 0.5))
		ear.rotation.z = s * -0.15
		_sph(_head, 0.015, _mat(Color(0.02, 0.02, 0.02)), Vector3(s * 0.065, 0.02, -0.06))
	_sph(_head, 0.018, _mat(Color(0.9, 0.55, 0.55)), Vector3(0, -0.02, -0.095))

func _choose_water_and_food_direction() -> Vector3:
	var best_direction := Vector3.ZERO
	var best_score := -INF
	var climate := ClimateSystem.sample_at(global_position)
	var temperature := float(climate.get("temperature_c", 18.0))
	for i in range(10):
		var angle := TAU * float(i) / 10.0 + randf_range(-0.18, 0.18)
		var distance := randf_range(30.0, 90.0)
		var candidate := global_position + Vector3(cos(angle) * distance, 0.0, sin(angle) * distance)
		var water := HydrologySystem.get_water_state(candidate)
		var moisture := float(water.get("soil_saturation", 0.25))
		var stream := float(water.get("discharge_m3_s", 0.0))
		var flood := float(water.get("flood_risk", 0.0))
		var score := moisture * 1.4 + minf(stream, 3.0) * 0.25 - flood * 1.8
		if kind in ["deer", "boar", "rabbit"]:
			score += moisture * 0.4 # grazing and browse are better where plants can grow
		if kind == "wolf":
			score += 0.2 if temperature > -5.0 and temperature < 30.0 else -0.4
		if temperature < -2.0 and kind in ["chicken", "rabbit"]:
			score -= 0.35
		if score > best_score:
			best_score = score
			best_direction = (candidate - global_position).normalized()
	if best_direction.length() < 0.01:
		var a := randf() * TAU
		return Vector3(cos(a), 0.0, sin(a))
	return best_direction

func become_carcass() -> void:
	if _carcass:
		return
	_carcass = true
	remove_from_group("critter")
	remove_from_group("elyndor_spawned_wildlife")
	remove_from_group("wildlife_predator")
	remove_from_group("hostile_wildlife")
	_aggro = false
	if _nameplate:
		_nameplate.visible = false
	_state = "carcass"
	velocity = Vector3.ZERO
	if _model:
		_model.rotation.z = PI * 0.5
		_model.position.y = 0.035
		_model.scale *= Vector3(1.0, 0.72, 1.0)
		for child in _model.get_children():
			if child is MeshInstance3D:
				var old_material: Material = (child as MeshInstance3D).material_override
				if old_material is StandardMaterial3D:
					var muted := (old_material as StandardMaterial3D).duplicate() as StandardMaterial3D
					muted.albedo_color = muted.albedo_color.darkened(0.28)
					(child as MeshInstance3D).material_override = muted
		set_meta("wildlife_carcass", true)
		set_meta("carcass_species", kind)
		add_to_group("wildlife_carcass")
		var label := Label3D.new()
		label.text = "Carcass"
		label.font_size = 20
		label.outline_size = 5
		label.position.y = 0.55
		label.modulate = Color(0.78, 0.72, 0.58)
		add_child(label)
		get_tree().create_timer(150.0).timeout.connect(queue_free)

func take_damage(amount: float, source: Node = null, crit: bool = false) -> void:
	if _carcass or not _is_predator():
		return
	if MMORPGNetwork.is_online() and not multiplayer.is_server():
		return
	var dealt: float = maxf(amount, 1.0)
	_health -= dealt
	if source is Node3D:
		var away: Vector3 = global_position - (source as Node3D).global_position
		away.y = 0.0
		if away.length_squared() > 0.01:
			velocity += away.normalized() * 2.2
	if source == GameManager.player:
		_provoked_t = maxf(_provoked_t, 9.0)
	var dn: DamageNumber = DAMAGE_NUMBER_SCENE.instantiate()
	var scene: Node = get_tree().current_scene
	if scene != null:
		scene.add_child(dn)
		dn.global_position = global_position + Vector3.UP * 1.4
		dn.setup(dealt, crit)
	VFX.burst(self, global_position + Vector3.UP * 0.6, Color(0.85, 0.32, 0.24), 8, 2.6, 0.05)
	EventBus.entity_damaged.emit(self, dealt, source)
	if _health <= 0.0:
		_perish(source)
	else:
		_refresh_nameplate()

func take_elemental_damage(amount: float, source: Node = null, _element: String = "fire", crit: bool = false) -> void:
	take_damage(amount, source, crit)

func _perish(source: Node) -> void:
	if source == GameManager.player:
		PlayerData.stats["kills"] = int(PlayerData.stats.get("kills", 0)) + 1
		PlayerData.add_xp(6.0 + _base_species_strength() * 6.0, "kill")
		var skills: Variant = source.get("skills")
		if skills != null and skills.has_method("train"):
			skills.call("train", "monster_lore", 0.22, true)
			skills.call("train", "tracking", 0.18, true)
		var table: LootTable = _loot_table()
		for drop in table.roll(0.0):
			PlayerData.add_item(str(drop.get("id", "")), int(drop.get("count", 1)))
		var gold: int = table.roll_gold()
		if gold > 0:
			PlayerData.add_gold(gold)
		EventBus.toast.emit("Tracked and felled a %s — %dg and materials" % [kind.capitalize(), gold], "loot")
		EventBus.activity.emit("Hunted %s" % kind.capitalize(), "combat")
	VFX.burst(get_parent(), global_position + Vector3.UP * 0.5, Color(0.55, 0.35, 0.22), 18, 4.0, 0.08)
	become_carcass()

func _loot_table() -> LootTable:
	var table := LootTable.new()
	match kind:
		"wolf", "grey_wolf":
			table.add("wolf_pelt", 0.85, 1, 2).add("wolf_fang", 0.45, 1, 2).add("bone", 0.35, 1, 2).set_gold(4, 12)
		"brown_bear", "jaguar", "snow_leopard", "savanna_lion", "marsh_crocodile":
			table.add("beast_hide", 0.85, 1, 2).add("bone", 0.4, 1, 2).set_gold(8, 20)
		"hyena", "lynx":
			table.add("hide", 0.8, 1, 2).add("bone", 0.3, 1, 1).set_gold(3, 9)
		_:
			table.add("hide", 0.7, 1, 1).add("bone", 0.3, 1, 1).set_gold(2, 7)
	return table

func _bite_player(player: Node3D) -> void:
	if player == null or not is_instance_valid(player) or not player.has_method("take_damage"):
		return
	var bite_damage: float = 4.0 + _base_species_strength() * 1.25
	player.take_damage(bite_damage, self)
	_bite_cd = 1.45
	var lunge := -global_transform.basis.z * 0.7 + Vector3.UP * 0.7
	VFX.burst(self, global_position + lunge, Color(0.92, 0.3, 0.2), 9, 2.2, 0.04)
	var audio := get_tree().get_first_node_in_group("audio")
	if audio and audio.has_method("play_sfx"):
		audio.play_sfx("hurt", -10.0, global_position + Vector3.UP * 0.5)

func _set_aggro(on: bool) -> void:
	_aggro = on
	_bite_windup = 0.0
	if on:
		_state = "charge"
		_timer = 0.0
	else:
		_state = "walk"
		_timer = 2.5
		var back: Vector3 = home - global_position
		back.y = 0.0
		if back.length() > 0.5:
			_dir = back.normalized()
	_refresh_nameplate()

func _refresh_nameplate() -> void:
	if _nameplate == null:
		return
	_nameplate.visible = _aggro or _provoked_t > 0.0
	_nameplate.text = "%s  %d/%d" % [kind.capitalize(), int(ceil(maxf(_health, 0.0))), int(ceil(_max_health))]

func _near_rookie_ground(point: Vector3) -> bool:
	var flat := Vector2(point.x, point.z)
	return flat.distance_to(TerrainNoise.VILLAGE_CENTER) < Constants.ROOKIE_SAFE_RADIUS \
		or flat.distance_to(TerrainNoise.SPIRE_CENTER) < Constants.ROOKIE_SAFE_RADIUS

func _physics_process(delta: float) -> void:
	if _carcass:
		return
	if not _ground_streamed():
		velocity = Vector3.ZERO
		return
	_recover_from_void_fall()
	# Ambient LOD: distant wildlife keeps its behaviour on a reduced tick rate.
	var step_delta: float = _ambient_lod.step_delta(self, delta)
	if step_delta <= 0.0:
		return
	delta = step_delta
	_t += delta
	if not _carcass and kind not in ["trout", "reef_shark"]:
		var exertion: float = 1.0 if _state in ["walk", "flee", "charge"] else 0.0
		_hunger = clampf(_hunger + delta * (0.012 + exertion * 0.018), 0.0, 100.0)
		_thirst = clampf(_thirst + delta * (0.016 + exertion * 0.022), 0.0, 100.0)
		_energy = clampf(_energy + delta * (-0.009 - exertion * 0.026), 0.0, 100.0)
		if _state == "graze":
			_hunger = minf(100.0, _hunger + delta * 3.2)
		elif _state == "drink":
			_thirst = minf(100.0, _thirst + delta * 7.0)
		elif _state == "rest":
			_energy = minf(100.0, _energy + delta * 2.1)
	if not is_on_floor():
		velocity.y -= PhysicalWorldSystem.STANDARD_GRAVITY * delta
	var player: Node3D = GameManager.player
	var to_player := Vector3.ZERO
	var dist: float = 999.0
	if player:
		to_player = player.global_position - global_position
		to_player.y = 0.0
		dist = to_player.length()

	var player_alive: bool = player != null and is_instance_valid(player)
	if player_alive:
		var player_health: Variant = player.get("health")
		if player_health != null and bool(player_health.get("is_dead")):
			player_alive = false
	_bite_cd = maxf(0.0, _bite_cd - delta)
	_provoked_t = maxf(0.0, _provoked_t - delta)
	var protected_player: bool = player_alive and _near_rookie_ground((player as Node3D).global_position)
	if _aggro:
		var home_distance: float = Vector2(global_position.x - home.x, global_position.z - home.z).length()
		if not player_alive or dist > 26.0 or home_distance > 38.0 or protected_player:
			_set_aggro(false)
	if _is_predator() and player_alive and not _aggro and not protected_player:
		var stealth: bool = bool(player.get("is_stealthed"))
		var start_hunt: bool = _is_territorial() and dist <= float(TERRITORY[kind][0]) and not stealth
		if not start_hunt and _provoked_t > 0.0 and dist <= 14.0:
			start_hunt = true
		if start_hunt:
			_set_aggro(true)
	var combat_focus: bool = _aggro and player_alive

	# Wildlife responds to both the player and nearby threats. Predators and
	# armed hunters disturb grazing animals even when the player is not close.
	var threat_vector := -to_player if dist < _flee_range and not combat_focus else Vector3.ZERO
	var threat_distance := dist
	# Scanning every critter's neighbours each step is the costly part, so the
	# other-animal threat scan refreshes about 4 times a second (jittered so
	# critters don't all scan on the same frame). The live player check above
	# still runs every step.
	_threat_scan_t -= delta
	if _threat_scan_t <= 0.0:
		_threat_scan_t = 0.2 + randf() * 0.1
		for threat in get_tree().get_nodes_in_group("enemy"):
			if threat is Node3D:
				var away := global_position - (threat as Node3D).global_position
				away.y = 0.0
				if away.length() < _flee_range * 1.8 and away.length() > 0.01 and away.length() < threat_distance:
					threat_distance = away.length()
					threat_vector = away
		if not _is_predator():
			for predator in get_tree().get_nodes_in_group("wildlife_predator"):
				if predator == self or not predator is Critter or (predator as Critter)._carcass:
					continue
				var predator_away := global_position - (predator as Node3D).global_position
				predator_away.y = 0.0
				if predator_away.length() < _flee_range * 2.2 and predator_away.length() > 0.01 and predator_away.length() < threat_distance:
					threat_distance = predator_away.length()
					threat_vector = predator_away
		for hunter in get_tree().get_nodes_in_group("npc"):
			if not hunter is Node3D:
				continue
			var hunter_role := str(hunter.get("role"))
			if hunter_role not in ["hunter", "ranger", "guard", "soldier", "mercenary"]:
				continue
			var away := global_position - (hunter as Node3D).global_position
			away.y = 0.0
			var disturbance_range := _flee_range * 0.85 if hunter_role in ["hunter", "ranger"] else _flee_range * 1.35
			if away.length() < disturbance_range and away.length() > 0.01 and away.length() < threat_distance:
				threat_distance = away.length()
				threat_vector = away
		_cached_threat_vector = threat_vector
		_cached_threat_distance = threat_distance
	elif _cached_threat_distance < threat_distance:
		# Between scans, reuse the last neighbour threat, but never let it hide a
		# closer live threat such as the player walking up.
		threat_vector = _cached_threat_vector
		threat_distance = _cached_threat_distance
	if combat_focus:
		# A predator committed to a hunt does not spook mid-charge.
		threat_vector = Vector3.ZERO
		threat_distance = 999.0
	if threat_vector.length() > 0.01:
		_state = "flee"
		_dir = threat_vector.normalized()
	elif _state == "flee" and dist > _flee_range * 1.6:
		_state = "idle"
		_timer = randf_range(1.0, 2.5)

	_hunt_cooldown = maxf(0.0, _hunt_cooldown - delta)
	if _is_predator() and _state != "flee" and not combat_focus:
		if not is_instance_valid(_hunt_target) or _hunt_target._carcass or global_position.distance_to(_hunt_target.global_position) > 24.0:
			_hunt_target = null
			var best_distance := 18.0
			for possible_prey in get_tree().get_nodes_in_group("critter"):
				if possible_prey == self or not possible_prey is Critter or (possible_prey as Critter)._carcass:
					continue
				if str((possible_prey as Critter).kind) not in _prey_kinds():
					continue
				var prey_distance := global_position.distance_to((possible_prey as Node3D).global_position)
				if prey_distance < best_distance:
					best_distance = prey_distance
					_hunt_target = possible_prey as Critter
		if is_instance_valid(_hunt_target):
			var hunt_direction := _hunt_target.global_position - global_position
			hunt_direction.y = 0.0
			if hunt_direction.length() > 0.01:
				_dir = hunt_direction.normalized()
				_state = "walk"
				if hunt_direction.length() < 1.45 and _hunt_cooldown <= 0.0 and MMORPGNetwork.is_authority():
					_hunt_target.become_carcass()
					_hunt_cooldown = 3.0
					_hunt_target = null
	if combat_focus:
		_dir = to_player.normalized() if dist > 0.01 else Vector3.ZERO
		if _bite_windup > 0.0:
			_bite_windup -= delta
			_state = "bite"
			velocity.x = 0.0
			velocity.z = 0.0
			if _bite_windup <= 0.0:
				if dist <= 2.8:
					_bite_player(player)
				else:
					_bite_cd = 0.6
				_state = "charge"
		elif dist <= 2.15 and _bite_cd <= 0.0:
			_bite_windup = 0.34
			_state = "bite"
			velocity.x = 0.0
			velocity.z = 0.0
		else:
			_state = "charge"
		if _nameplate:
			_nameplate.visible = true
	_timer -= delta
	if not combat_focus and _state != "flee" and _timer <= 0.0 and not (_is_predator() and is_instance_valid(_hunt_target)):
		if _state == "idle" and kind not in ["trout", "reef_shark"]:
			if _energy < 18.0:
				_state = "rest"
				_timer = randf_range(8.0, 16.0)
			elif _thirst < 34.0:
				var local_water := HydrologySystem.get_water_state(global_position)
				if float(local_water.get("soil_saturation", 0.0)) > 0.5 or float(local_water.get("discharge_m3_s", 0.0)) > 0.12:
					_state = "drink"
					_timer = randf_range(3.0, 6.0)
				else:
					_state = "walk"
					_dir = _choose_water_and_food_direction()
					_timer = randf_range(2.0, 4.0)
			elif _hunger < 56.0:
				_state = "graze"
				_timer = randf_range(4.0, 8.0)
			elif randf() < 0.6:
				_state = "walk"
				_timer = randf_range(0.8, 2.2)
				var migration_target: Variant = null
				if has_meta("seasonal_migration_target"):
					migration_target = get_meta("seasonal_migration_target")
				if migration_target is Vector3 and global_position.distance_to(migration_target) > 24.0:
					var migration_direction: Vector3 = migration_target - global_position
					migration_direction.y = 0.0
					_dir = migration_direction.normalized()
					_timer = randf_range(3.0, 6.0)
				else:
					var to_home: Vector3 = home - global_position
					to_home.y = 0.0
					if to_home.length() > _leash:
						_dir = to_home.normalized()
					else:
						_dir = _choose_water_and_food_direction()
			else:
				_state = "idle"
				_timer = randf_range(1.2, 4.0)
		else:
			_state = "idle"
			_timer = randf_range(1.2, 4.0)

	var speed: float = 0.0
	if _state == "walk":
		speed = _walk_speed
	elif _state == "flee":
		speed = _flee_speed
	elif _state == "charge":
		speed = _flee_speed * 0.9
	var wish: Vector3 = _dir * speed
	velocity.x = lerpf(velocity.x, wish.x, clampf(delta * 10.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, wish.z, clampf(delta * 10.0, 0.0, 1.0))
	if kind == "rabbit" and speed > 0.0 and is_on_floor() and fmod(_t, 0.45) < delta:
		velocity.y = 3.2
	move_and_slide()

	if speed > 0.0 and _dir.length() > 0.1:
		_model.rotation.y = lerp_angle(_model.rotation.y, atan2(-_dir.x, -_dir.z), clampf(delta * 10.0, 0.0, 1.0))
	_animate_model(delta, speed)

func _animate_model(delta: float, speed: float) -> void:
	_motion_amount = lerpf(_motion_amount, clampf(speed / maxf(_flee_speed * 0.72, 0.1), 0.0, 1.0), clampf(delta * 7.0, 0.0, 1.0))
	_gait_phase += delta * (2.8 + speed * 4.4)
	var gait: float = sin(_gait_phase) * _motion_amount
	if _body_mesh:
		var stride_bob: float = absf(cos(_gait_phase)) * 0.022 * _motion_amount
		var breath: float = sin(_t * 2.1 + float(get_instance_id() % 11)) * 0.006 * (1.0 - _motion_amount)
		var rest_lower: float = -0.18 if _state == "rest" else 0.0
		_body_mesh.position.y = _body_base_y + stride_bob + breath + rest_lower
	if kind in ["trout", "reef_shark"]:
		_tail.rotation.y = sin(_t * (4.0 + speed * 2.5)) * (0.22 + _motion_amount * 0.34)
		_model.rotation.z = sin(_gait_phase * 0.5) * 0.025 * _motion_amount
		return
	if kind in ["shorebird", "marsh_heron", "vulture"]:
		for i in range(_legs.size()):
			_legs[i].rotation.x = 0.0 if _state == "rest" else gait * 0.48 * (1.0 if i == 0 else -1.0)
		for i in range(_wings.size()):
			_wings[i].rotation.z = (1.0 if i == 0 else -1.0) * (0.02 if _state == "rest" else 0.08 + _motion_amount * 0.20 + maxf(0.0, sin(_t * 3.0)) * 0.05)
		_head.rotation.x = -0.35 if _state == "rest" else sin(_t * 2.7) * 0.10 * (1.0 - _motion_amount)
		return
	for i in range(_legs.size()):
		var offset: float = 0.0 if i in [0, 3] else PI
		var swing: float = sin(_gait_phase + offset) * (0.18 + _motion_amount * 0.52)
		if _state == "rest":
			swing = -1.05 if i in [0, 3] else 1.05
		_legs[i].rotation.x = swing
		if i < _knees.size():
			_knees[i].rotation.x = 1.45 if _state == "rest" else -maxf(0.0, -sin(_gait_phase + offset)) * _motion_amount * 0.62
	if _tail:
		_tail.rotation.y = sin(_t * 2.2 + _gait_phase * 0.23) * (0.10 + _motion_amount * 0.16)
		_tail.rotation.x = -0.08 + sin(_t * 1.7) * 0.04
	if _head:
		_head.position.z = _head_base_z
		if kind == "chicken":
			if _state == "idle":
				_head.rotation.x = 0.7 * maxf(0.0, sin(_t * 5.0 + float(get_instance_id() % 7)))
			else:
				_head.position.z = _head_base_z + sin(_t * 12.0) * 0.03
				_head.rotation.x = sin(_gait_phase) * 0.05
		else:
			_head.rotation.x = sin(_t * 2.4 + float(get_instance_id() % 7)) * 0.055 * (1.0 - _motion_amount)
			_head.rotation.y = sin(_t * 0.85 + float(get_instance_id() % 13)) * 0.08 * (1.0 - _motion_amount)
			if _bite_windup > 0.0:
				_head.rotation.x = -0.32 * clampf(_bite_windup / 0.34, 0.0, 1.0)
				_head.position.z = _head_base_z + 0.06
			elif _state == "charge" and _bite_cd > 0.25:
				_head.rotation.x = 0.24
				_head.position.z = _head_base_z - 0.08
			else:
				_head.position.z = _head_base_z
		if _state == "rest":
			_head.rotation.x = -0.48
			_head.rotation.y = 0.0
			_head.position.z = _head_base_z + 0.04
		elif _state == "graze":
			_head.rotation.x = 0.72 + sin(_t * 3.6) * 0.12
			_head.rotation.y = 0.0
			_head.position.z = _head_base_z - 0.035
		elif _state == "drink":
			_head.rotation.x = 0.56 + sin(_t * 2.2) * 0.045
			_head.rotation.y = 0.0
			_head.position.z = _head_base_z - 0.06


func _ground_streamed() -> bool:
	var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
	return cm == null or cm.is_ground_ready(global_position)


func _recover_from_void_fall() -> void:
	var cm: ChunkManager = GameManager.chunk_manager as ChunkManager
	if cm == null:
		return
	var ground: float = cm.get_height(global_position.x, global_position.z)
	if global_position.y < ground - 2.0:
		global_position.y = ground + 0.1
		velocity = Vector3.ZERO
