# CityCrowd - the everyday throng that makes a city feel inhabited.
#
# Settlements keep at most a few named residents (ResidentLifeSystem). A city
# needs far more bodies than that, so this adds lightweight, purely visual
# townsfolk: citizens walking the streets, shoppers lingering at stalls,
# merchants calling their wares, guards on patrol and children running about.
# They follow a street graph supplied by the settlement builder, thin out at
# night (guards stay on duty, stalls close), step aside for the player, and
# only exist while their city is built, so cost is bounded by the build radius.
#
# They have no collision and carry no save state; named NPCs stay persistent
# residents while nearby crowd members can be talked to or used for small verbs.
extends Node3D
class_name CityCrowd

const CROWD_TALK := preload("res://systems/crowd_talk.gd")

const VIEW_RANGE := 170.0
const NEAR_RANGE := 60.0
const BARK_RANGE := 12.0
const LINK_DISTANCE := 18.0
const ARRIVE_DISTANCE := 0.7
const SIDESTEP_RANGE := 1.4

const KIND_CITIZEN := "citizen"
const KIND_SHOPPER := "shopper"
const KIND_CHILD := "child"
const KIND_GUARD := "guard"
const KIND_MERCHANT := "merchant"

const CLOTHES: Array[Color] = [
	Color(0.62, 0.22, 0.20), Color(0.22, 0.38, 0.62), Color(0.30, 0.52, 0.34), Color(0.72, 0.58, 0.26),
	Color(0.50, 0.32, 0.58), Color(0.78, 0.74, 0.66), Color(0.26, 0.28, 0.34), Color(0.74, 0.40, 0.22),
	Color(0.20, 0.50, 0.52), Color(0.60, 0.46, 0.34),
]
const SKIN: Array[Color] = [
	Color(0.96, 0.80, 0.68), Color(0.86, 0.68, 0.52), Color(0.70, 0.52, 0.38), Color(0.52, 0.36, 0.26), Color(0.92, 0.74, 0.62),
]
const HAIR: Array[Color] = [
	Color(0.14, 0.10, 0.08), Color(0.34, 0.22, 0.12), Color(0.62, 0.44, 0.20), Color(0.80, 0.78, 0.74), Color(0.50, 0.16, 0.12),
]

const BARKS := {
	"merchant": ["Fresh loaves, still warm!", "Herbs, honey and roots - fair prices!", "Fine cloth from the southern looms!", "Lanterns before dark, cheap!", "Salted fish, caught this week!"],
	"shopper": ["Hmm, a bit dear for plain wool...", "Is the market always this busy?", "I'll take two... no, three.", "Is that honey local?"],
	"child": ["Race you to the fountain!", "You can't catch me!", "Look, an adventurer!", "Mama says I can stay out till dark!"],
	"citizen": ["Lovely day for it.", "I'll be late for the guildhall again.", "They say the dungeons are stirring.", "Mind the carts on the boulevard."],
	"guard": ["Keep the peace.", "Move along, citizen.", "All quiet on my watch."],
	"night": ["Lamps are lit. All quiet.", "Get home before the bell.", "Nothing to see here."],
}

var _points: PackedVector2Array = PackedVector2Array()
var _heights: PackedFloat32Array = PackedFloat32Array()
var _links: Array = []
var _hubs: PackedVector2Array = PackedVector2Array()
var _walkers: Array = []
var _rng := RandomNumberGenerator.new()
var _material_cache: Dictionary = {}
var _mesh_cache: Dictionary = {}
var _bark_clock: float = 3.0
var _frame: int = 0
var _activity: float = 1.0
var _day_node: Node = null
var _clock_check: float = 0.0

## Builds a crowd under `parent`. `waypoints` and `hubs` are city-local XZ
## positions; `height_fn` maps a local XZ to the local ground height.
static func spawn(parent: Node3D, waypoints: Array, hubs: Array, count: int, seed_value: int, height_fn: Callable) -> CityCrowd:
	var crowd := CityCrowd.new()
	crowd.name = "CityCrowd"
	parent.add_child(crowd)
	crowd.setup(waypoints, hubs, count, seed_value, height_fn)
	return crowd

func setup(waypoints: Array, hubs: Array, count: int, seed_value: int, height_fn: Callable) -> void:
	_rng.seed = seed_value
	for p in waypoints:
		var v: Vector2 = p
		_points.append(v)
		_heights.append(float(height_fn.call(v)) + 0.1)
	for h in hubs:
		_hubs.append(h as Vector2)
	_build_links()
	if _points.size() < 2:
		return
	for i in range(count):
		_walkers.append(_make_walker(i, count))

func walker_count() -> int:
	return _walkers.size()

func active_count() -> int:
	var n := 0
	for w in _walkers:
		if (w["node"] as Node3D).visible:
			n += 1
	return n

# --- Street graph ----------------------------------------------------------------

func _build_links() -> void:
	_links.clear()
	for i in range(_points.size()):
		var near: Array = []
		for j in range(_points.size()):
			if i != j and _points[i].distance_to(_points[j]) <= LINK_DISTANCE:
				near.append(j)
		if near.size() < 2:
			var ranked: Array = []
			for j in range(_points.size()):
				if i != j:
					ranked.append(j)
			ranked.sort_custom(func(a: int, b: int) -> bool:
				return _points[i].distance_to(_points[a]) < _points[i].distance_to(_points[b]))
			near = ranked.slice(0, 2)
		_links.append(near)

# --- Figures ---------------------------------------------------------------------

func _material(color: Color, rough: float = 0.85) -> StandardMaterial3D:
	var key := "%s_%s" % [color.to_html(false), str(rough)]
	if _material_cache.has(key):
		return _material_cache[key]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = rough
	_material_cache[key] = mat
	return mat

func _shared_mesh(key: String) -> Mesh:
	if _mesh_cache.has(key):
		return _mesh_cache[key]
	var mesh: Mesh
	match key:
		"body":
			var capsule := CapsuleMesh.new()
			capsule.radius = 0.21
			capsule.height = 1.15
			mesh = capsule
		"head":
			var sphere := SphereMesh.new()
			sphere.radius = 0.15
			sphere.height = 0.30
			mesh = sphere
		"hair":
			var cap := SphereMesh.new()
			cap.radius = 0.17
			cap.height = 0.22
			mesh = cap
		"hat":
			var hat := CylinderMesh.new()
			hat.top_radius = 0.11
			hat.bottom_radius = 0.22
			hat.height = 0.16
			mesh = hat
		"spear":
			var spear := CylinderMesh.new()
			spear.top_radius = 0.02
			spear.bottom_radius = 0.025
			spear.height = 2.0
			mesh = spear
		"basket":
			var basket := BoxMesh.new()
			basket.size = Vector3(0.26, 0.16, 0.2)
			mesh = basket
		"apron":
			var apron := BoxMesh.new()
			apron.size = Vector3(0.34, 0.5, 0.05)
			mesh = apron
		"leg":
			var leg := CapsuleMesh.new()
			leg.radius = 0.06
			leg.height = 0.62
			mesh = leg
		"arm":
			var arm := CapsuleMesh.new()
			arm.radius = 0.05
			arm.height = 0.46
			mesh = arm
		_:
			mesh = BoxMesh.new()
	_mesh_cache[key] = mesh
	return mesh

func _add_part(parent: Node3D, mesh_key: String, mat: Material, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _shared_mesh(mesh_key)
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)

func _pick_kind(index: int, total: int) -> String:
	var roll: float = float(index) / float(maxi(total, 1))
	if roll < 0.09:
		return KIND_GUARD
	if roll < 0.19 and not _hubs.is_empty():
		return KIND_MERCHANT
	if roll < 0.29:
		return KIND_CHILD
	if roll < 0.52 and not _hubs.is_empty():
		return KIND_SHOPPER
	return KIND_CITIZEN

func _make_walker(index: int, total: int) -> Dictionary:
	var kind := _pick_kind(index, total)
	var figure := Node3D.new()
	figure.name = "%s_%d" % [kind.capitalize(), index]
	add_child(figure)
	var scale_factor: float = 0.66 if kind == KIND_CHILD else _rng.randf_range(0.94, 1.08)
	figure.scale = Vector3.ONE * scale_factor
	var cloth: Color = CLOTHES[_rng.randi() % CLOTHES.size()]
	if kind == KIND_GUARD:
		cloth = Color(0.24, 0.30, 0.46)
	var skin: Color = SKIN[_rng.randi() % SKIN.size()]
	var hair: Color = HAIR[_rng.randi() % HAIR.size()]
	_add_part(figure, "body", _material(cloth), Vector3(0, 0.78, 0))
	_add_part(figure, "leg", _material(cloth.darkened(0.22)), Vector3(-0.09, 0.36, 0))
	_add_part(figure, "leg", _material(cloth.darkened(0.22)), Vector3(0.09, 0.36, 0))
	_add_part(figure, "arm", _material(cloth.darkened(0.08)), Vector3(-0.25, 1.02, 0), Vector3(0, 0, 0.12))
	_add_part(figure, "arm", _material(cloth.darkened(0.08)), Vector3(0.25, 1.02, 0), Vector3(0, 0, -0.12))
	_add_part(figure, "head", _material(skin, 0.7), Vector3(0, 1.55, 0))
	if kind == KIND_GUARD:
		_add_part(figure, "hat", _material(Color(0.58, 0.60, 0.66), 0.4), Vector3(0, 1.70, 0))
		_add_part(figure, "spear", _material(Color(0.42, 0.30, 0.20)), Vector3(0.32, 1.0, 0.0))
	elif kind == KIND_MERCHANT:
		_add_part(figure, "hair", _material(hair), Vector3(0, 1.62, 0))
		_add_part(figure, "apron", _material(Color(0.88, 0.84, 0.74)), Vector3(0, 0.75, 0.2))
	else:
		_add_part(figure, "hair", _material(hair), Vector3(0, 1.62, 0))
		if kind == KIND_SHOPPER:
			_add_part(figure, "basket", _material(Color(0.60, 0.44, 0.24)), Vector3(0.28, 0.72, 0.1))
		elif _rng.randf() < 0.3:
			_add_part(figure, "hat", _material(cloth.darkened(0.25)), Vector3(0, 1.72, 0))
	var start: int = _rng.randi() % _points.size()
	var threshold: float = _rng.randf()
	if kind == KIND_GUARD:
		threshold = 0.0
	elif kind == KIND_MERCHANT:
		threshold = 0.25
	var speed: float = _rng.randf_range(0.9, 1.4)
	if kind == KIND_CHILD:
		speed = _rng.randf_range(1.8, 2.6)
	elif kind == KIND_GUARD:
		speed = 0.8
	var pos: Vector2 = _points[start]
	var hub_at := Vector2.ZERO
	if kind == KIND_MERCHANT and not _hubs.is_empty():
		hub_at = _hubs[index % _hubs.size()]
		pos = hub_at + Vector2(_rng.randf_range(-1.2, 1.2), _rng.randf_range(1.2, 2.0))
	figure.position = Vector3(pos.x, _heights[start], pos.y)
	var walker := {
		"node": figure, "kind": kind, "pos": pos, "prev": start, "target": start, "speed": speed,
		"wait": _rng.randf_range(0.0, 4.0), "threshold": threshold, "phase": _rng.randf() * TAU,
		"offset": Vector2(_rng.randf_range(-1.1, 1.1), _rng.randf_range(-1.1, 1.1)),
		"hub": hub_at, "label": null, "bark_t": 0.0, "acc": 0.0, "seg": 1.0, "id": index,
		"yaw": _rng.randf() * TAU,
	}
	var talk: CrowdTalk = CROWD_TALK.new()
	talk.person_name = WorldVerbs.person_name(index * 7 + 13)
	talk.kind = kind
	talk.seed_value = index * 11 + 5
	talk.walker = walker
	figure.add_child(talk)
	walker["talk"] = talk
	return walker

# --- Time of day -------------------------------------------------------------------

func _current_hour() -> float:
	if _day_node == null or not is_instance_valid(_day_node):
		_day_node = get_tree().get_first_node_in_group("day_night")
	if _day_node == null:
		return 12.0
	var t: Variant = _day_node.get("time_of_day")
	if t == null:
		return 12.0
	return float(t) * 24.0

static func activity_for_hour(hour: float) -> float:
	if hour < 5.0:
		return 0.10
	if hour < 7.0:
		return 0.10 + (hour - 5.0) / 2.0 * 0.60
	if hour < 18.0:
		return 1.0
	if hour < 22.0:
		return 1.0 - (hour - 18.0) / 4.0 * 0.85
	return 0.15

# --- Simulation --------------------------------------------------------------------

func _process(delta: float) -> void:
	if _walkers.is_empty():
		return
	var player: Node3D = GameManager.player as Node3D
	if player == null or not is_instance_valid(player):
		return
	_frame += 1
	_clock_check -= delta
	if _clock_check <= 0.0:
		_clock_check = 2.0
		_activity = activity_for_hour(_current_hour())
	var local_player: Vector3 = to_local(player.global_position)
	var player_xz := Vector2(local_player.x, local_player.z)
	var dead_clock: bool = _activity < 0.5
	for w in _walkers:
		_step_walker(w, delta, player_xz, local_player.y)
	_bark_clock -= delta
	if _bark_clock <= 0.0:
		_bark_clock = _rng.randf_range(3.5, 7.0)
		_try_bark(player_xz, dead_clock)

func _step_walker(w: Dictionary, delta: float, player_xz: Vector2, _player_y: float) -> void:
	var figure: Node3D = w["node"]
	var pos: Vector2 = w["pos"]
	var kind: String = w["kind"]
	var far: bool = pos.distance_to(player_xz) > NEAR_RANGE
	var should_show: bool = float(w["threshold"]) <= _activity and pos.distance_to(player_xz) < VIEW_RANGE
	if should_show != figure.visible:
		if should_show:
			_wake(w, player_xz)
		elif pos.distance_to(player_xz) > 22.0:
			figure.visible = false
			w["leaving"] = false
		elif not bool(w.get("leaving", false)):
			_send_away(w, player_xz)
	if not figure.visible:
		return
	# Only the nearby handful enter the global interactable group, so the
	# player's focus survey stays cheap while distant walkers keep sleeping.
	var talk: CrowdTalk = w["talk"]
	talk.set_enabled(pos.distance_to(player_xz) <= 8.0)
	w["acc"] = float(w["acc"]) + delta
	if far and (_frame + int(w["id"])) % 3 != 0:
		return
	var dt: float = float(w["acc"])
	w["acc"] = 0.0
	var to_player: Vector2 = player_xz - pos
	var player_dist: float = to_player.length()
	# Bark labels fade after a few seconds.
	if float(w["bark_t"]) > 0.0:
		w["bark_t"] = float(w["bark_t"]) - dt
		if float(w["bark_t"]) <= 0.0 and w["label"] != null:
			(w["label"] as Label3D).visible = false
	# Step aside when the player walks into them.
	if player_dist < SIDESTEP_RANGE and player_dist > 0.01:
		pos -= to_player.normalized() * (SIDESTEP_RANGE - player_dist) * minf(1.0, dt * 6.0)
		w["pos"] = pos
	if float(w["wait"]) > 0.0:
		w["wait"] = float(w["wait"]) - dt
		var look: Vector2 = to_player if player_dist < 5.0 else (Vector2(w["hub"]) - pos if kind == KIND_MERCHANT else Vector2.ZERO)
		if look.length() > 0.1:
			w["yaw"] = lerp_angle(float(w["yaw"]), atan2(look.x, look.y), minf(1.0, dt * 4.0))
		_apply_pose(w, false)
		return
	if kind == KIND_MERCHANT and not bool(w.get("leaving", false)):
		w["wait"] = _rng.randf_range(4.0, 9.0)
		return
	var target_pos: Vector2 = _points[int(w["target"])] + Vector2(w["offset"])
	var to_target: Vector2 = target_pos - pos
	if to_target.length() <= ARRIVE_DISTANCE:
		_choose_next(w)
		return
	var dir: Vector2 = to_target.normalized()
	var speed: float = float(w["speed"])
	if player_dist < 2.2 and kind != KIND_CHILD:
		speed *= 0.6
	pos += dir * speed * dt
	w["pos"] = pos
	w["phase"] = float(w["phase"]) + dt * speed * 5.5
	w["yaw"] = lerp_angle(float(w["yaw"]), atan2(dir.x, dir.y), minf(1.0, dt * 8.0))
	_apply_pose(w, true)

func _apply_pose(w: Dictionary, moving: bool) -> void:
	var figure: Node3D = w["node"]
	var pos: Vector2 = w["pos"]
	var base: float = _height_between(w)
	var bob: float = 0.0
	var sway: float = 0.0
	if moving:
		bob = absf(sin(float(w["phase"]))) * 0.06
		sway = sin(float(w["phase"])) * 0.05
	figure.position = Vector3(pos.x, base + bob, pos.y)
	figure.rotation = Vector3(0.0, float(w["yaw"]), sway)

func _height_between(w: Dictionary) -> float:
	var prev: int = int(w["prev"])
	var target: int = int(w["target"])
	var a: Vector2 = _points[prev]
	var b: Vector2 = _points[target]
	var seg: float = a.distance_to(b)
	if seg < 0.5:
		return _heights[target]
	var t: float = clampf((Vector2(w["pos"]) - a).dot(b - a) / (seg * seg), 0.0, 1.0)
	return lerpf(_heights[prev], _heights[target], t)

func _choose_next(w: Dictionary) -> void:
	var here: int = int(w["target"])
	var options: Array = (_links[here] as Array).duplicate()
	var prev: int = int(w["prev"])
	if options.size() > 1:
		options.erase(prev)
	var next: int = options[_rng.randi() % options.size()]
	w["prev"] = here
	w["target"] = next
	var kind: String = w["kind"]
	var here_pos: Vector2 = _points[here]
	if kind == KIND_SHOPPER:
		for hub in _hubs:
			if here_pos.distance_to(hub) < 7.0:
				w["wait"] = _rng.randf_range(4.0, 10.0)
				w["hub"] = hub
				return
	if kind == KIND_CITIZEN and _rng.randf() < 0.12:
		w["wait"] = _rng.randf_range(2.0, 6.0)
	w["offset"] = Vector2(_rng.randf_range(-1.1, 1.1), _rng.randf_range(-1.1, 1.1))

## Night falls or the stalls close: whoever is still in the player's sight walks
## off toward the far side of the city instead of vanishing on the spot.
func _send_away(w: Dictionary, player_xz: Vector2) -> void:
	var best: int = int(w["target"])
	var best_dist: float = -1.0
	for _attempt in range(8):
		var candidate: int = _rng.randi() % _points.size()
		var d: float = _points[candidate].distance_to(player_xz)
		if d > best_dist:
			best_dist = d
			best = candidate
	w["prev"] = int(w["target"])
	w["target"] = best
	w["wait"] = 0.0
	w["leaving"] = true
	w["offset"] = Vector2.ZERO

func _wake(w: Dictionary, player_xz: Vector2) -> void:
	var figure: Node3D = w["node"]
	w["leaving"] = false
	if str(w["kind"]) != KIND_MERCHANT:
		# Arrive out of sight where possible so nobody pops in beside the player.
		var best: int = _rng.randi() % _points.size()
		for _attempt in range(6):
			var candidate: int = _rng.randi() % _points.size()
			if _points[candidate].distance_to(player_xz) > 25.0:
				best = candidate
				break
		w["pos"] = _points[best]
		w["prev"] = best
		w["target"] = best
		w["wait"] = 0.0
	figure.visible = true
	_apply_pose(w, false)

# --- Calls and chatter -------------------------------------------------------------

func _try_bark(player_xz: Vector2, night: bool) -> void:
	var candidates: Array = []
	for w in _walkers:
		if not (w["node"] as Node3D).visible:
			continue
		if Vector2(w["pos"]).distance_to(player_xz) <= BARK_RANGE:
			candidates.append(w)
	if candidates.is_empty():
		return
	var w: Dictionary = candidates[_rng.randi() % candidates.size()]
	var kind: String = w["kind"]
	if night and kind != KIND_GUARD:
		return
	var pool: Array = BARKS["night"] if night else BARKS.get(kind, BARKS["citizen"])
	var label: Label3D = w["label"]
	if label == null:
		label = Label3D.new()
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.font_size = 28
		label.pixel_size = 0.004
		label.outline_size = 8
		label.modulate = Color(1.0, 0.95, 0.82)
		label.position = Vector3(0, 2.2, 0)
		label.no_depth_test = true
		(w["node"] as Node3D).add_child(label)
		w["label"] = label
	label.text = str(pool[_rng.randi() % pool.size()])
	label.visible = true
	w["bark_t"] = 3.4
