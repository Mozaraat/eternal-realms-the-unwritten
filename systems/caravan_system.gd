# Authoritative trade caravans with replicated carts, cargo, guards and ambushes.
extends Node
class_name CaravanSystem

var _timer: float = 60.0
var _active: Array = []
var _terrain: TerrainNoise
var _shipment_sequence: int = 0
var _replication_clock: float = 0.0
var _restore_clock: float = 0.0
var _caravans_restored: bool = false

func _ready() -> void:
	add_to_group("caravans")
	_terrain = TerrainNoise.new(GameManager.world_seed)
	if not multiplayer.peer_connected.is_connected(_on_peer_connected):
		multiplayer.peer_connected.connect(_on_peer_connected)
	call_deferred("_restore_in_transit_caravans")

func _process(delta: float) -> void:
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	if not _caravans_restored:
		_restore_clock -= delta
		if _restore_clock <= 0.0:
			_restore_clock = 3.0
			_restore_in_transit_caravans()
	if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
		_update_replica_visuals(delta)
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = randf_range(70.0, 140.0)
		_spawn_caravan()
	_update_caravans(delta)
	if MMORPGNetwork.is_online():
		_replication_clock += delta
		if _replication_clock >= 0.2:
			_replication_clock = 0.0
			_broadcast_caravan_updates()

func _on_peer_connected(peer_id: int) -> void:
	if not MMORPGNetwork.is_online() or not MMORPGNetwork.is_authority():
		return
	var snapshot: Array = []
	for caravan in _active:
		snapshot.append(_caravan_payload(caravan))
	rpc_id(peer_id, "client_receive_caravan_snapshot", snapshot)

func _restore_in_transit_caravans() -> void:
	if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
		_caravans_restored = true
		return
	if WorldDeploymentGuard.production_mode and not MMORPGWorldState.central_hydration_complete:
		return
	if _caravans_restored:
		return
	for shipment in WorldLifeSimulation.get_in_transit_caravan_shipments():
		var route: Array[Vector3] = []
		for point_variant in shipment.get("route_points", []):
			if point_variant is Array and point_variant.size() >= 3:
				route.append(Vector3(float(point_variant[0]), float(point_variant[1]), float(point_variant[2])))
		var shipment_id := str(shipment.get("id", ""))
		var travel_seconds := maxf(1.0, float(shipment.get("travel_seconds", 90.0)))
		var started_at := int(shipment.get("started_at", shipment.get("created_at", Time.get_unix_time_from_system())))
		if route.size() < 2:
			# Upgrade in-transit reservations created by older builds that had no
			# route metadata. Preserve their cargo and continue the journey.
			var from_center := WorldLifeSimulation.get_region_center(str(shipment.get("from", "")))
			var to_center := WorldLifeSimulation.get_region_center(str(shipment.get("to", "")))
			if from_center == Vector3.ZERO or to_center == Vector3.ZERO:
				continue
			route = _build_road_route(Vector2(from_center.x, from_center.z), Vector2(to_center.x, to_center.z))
			if route.size() < 2:
				continue
			var route_distance := _route_length(route)
			travel_seconds = clampf(route_distance / 2.2, 90.0, 900.0)
			WorldLifeSimulation.store_caravan_route(shipment_id, str(shipment.get("from", "")), str(shipment.get("to", "")), "Trade Caravan", route, travel_seconds, route_distance, started_at)
		var progress := clampf(float(Time.get_unix_time_from_system() - started_at) / travel_seconds, 0.0, 1.0)
		if progress >= 1.0:
			WorldLifeSimulation.resolve_caravan_shipment(shipment_id, true)
			continue
		var payload := {
			"id": shipment_id,
			"name": str(shipment.get("caravan_name", "Trade Caravan")),
			"from": str(shipment.get("from_settlement", "")),
			"to": str(shipment.get("to_settlement", "")),
			"from_region": str(shipment.get("from", "")),
			"to_region": str(shipment.get("to", "")),
			"cargo_type": str(shipment.get("commodity", "food")),
			"cargo_amount": float(shipment.get("amount", 0.0)),
			"route": route,
			"start": route[0],
			"end": route[route.size() - 1],
			"position": _route_position(route, progress),
			"progress": progress,
			"travel_seconds": travel_seconds,
			"route_distance": float(shipment.get("route_distance", _route_length(route))),
			"attacked": false,
			"ambush_position": Vector3.ZERO,
			"ambush_remaining": 0.0,
			"ambush_resolved": false,
			"cargo_lost": false
		}
		_apply_caravan_spawn(payload)
	_caravans_restored = true

func _spawn_caravan() -> void:
	if MMORPGNetwork.is_online() and not MMORPGNetwork.is_authority():
		return
	var sg = get_tree().get_first_node_in_group("settlement_growth")
	if sg == null or not ("settlements" in sg):
		return
	var ids: Array = sg.settlements.keys()
	if ids.size() < 2:
		ids = ["elyndor", "arcane_spire"]
	var a: String = str(ids[randi() % ids.size()])
	var b: String = str(ids[randi() % ids.size()])
	if a == b:
		return
	var ca: Vector2 = sg.settlements[a]["center"] if sg.settlements.has(a) else TerrainNoise.VILLAGE_CENTER
	var cb: Vector2 = sg.settlements[b]["center"] if sg.settlements.has(b) else TerrainNoise.SPIRE_CENTER
	var caravan_name := "Caravan %s→%s" % [str(sg.settlements.get(a, {}).get("name", a)), str(sg.settlements.get(b, {}).get("name", b))]
	var from_region := WorldLifeSimulation.region_id_at(ca.x, ca.y)
	var to_region := WorldLifeSimulation.region_id_at(cb.x, cb.y)
	if from_region.is_empty() or to_region.is_empty() or from_region == to_region:
		return
	var cargo_amount := 8.0
	var food_quote := WorldLifeSimulation.get_market_quote(from_region, "food")
	var cargo_type := "food"
	if float(food_quote.get("stock", 0.0)) < cargo_amount:
		var timber_quote := WorldLifeSimulation.get_market_quote(from_region, "timber")
		if float(timber_quote.get("stock", 0.0)) < 5.0:
			return
		cargo_type = "timber"
		cargo_amount = 5.0
	var route: Array[Vector3] = _build_road_route(ca, cb)
	if route.size() < 2:
		return
	_shipment_sequence += 1
	var shipment_id := "%s:%s:%d:%d" % [from_region, to_region, int(Time.get_unix_time_from_system()), _shipment_sequence]
	var reservation: Dictionary = WorldLifeSimulation.reserve_caravan_shipment(shipment_id, from_region, to_region, cargo_type, cargo_amount)
	if not bool(reservation.get("ok", false)):
		return
	cargo_amount = float(reservation.get("amount", 0.0))
	var route_distance := _route_length(route)
	var travel_seconds := clampf(route_distance / 2.2, 90.0, 900.0)
	if not WorldLifeSimulation.store_caravan_route(shipment_id, a, b, caravan_name, route, travel_seconds, route_distance):
		WorldLifeSimulation.resolve_caravan_shipment(shipment_id, false)
		return
	var payload := {
		"id": shipment_id, "name": caravan_name, "from": a, "to": b,
		"from_region": from_region, "to_region": to_region,
		"cargo_type": cargo_type, "cargo_amount": cargo_amount,
		"start": route[0],
		"end": route[route.size() - 1], "route": route,
		"position": route[0],
		"progress": 0.0, "travel_seconds": travel_seconds, "route_distance": route_distance, "attacked": false, "ambush_position": Vector3.ZERO,
		"ambush_remaining": 0.0, "ambush_resolved": false, "cargo_lost": false
	}
	_apply_caravan_spawn(payload)
	if MMORPGNetwork.is_online():
		rpc("client_spawn_caravan", payload)
	EventBus.toast.emit("%s departs" % caravan_name, "info")
	EventBus.activity.emit("Trade route active", "world")

func _update_caravans(delta: float) -> void:
	var keep: Array = []
	for c_variant in _active:
		var c: Dictionary = c_variant
		if bool(c.get("attacked", false)) and not bool(c.get("ambush_resolved", false)):
			c["ambush_remaining"] = float(c.get("ambush_remaining", 0.0)) - delta
			if float(c["ambush_remaining"]) <= 0.0:
				c["ambush_resolved"] = true
				c["cargo_lost"] = randf() < 0.55
				_resolve_ambush_visual(c)
				if not bool(c["cargo_lost"]) and not bool(c.get("rerouted_after_attack", false)):
					_reroute_caravan_after_attack(c)
		else:
			c["progress"] = minf(float(c.get("progress", 0.0)) + delta / maxf(float(c.get("travel_seconds", 90.0)), 1.0), 1.0)
		var t := float(c["progress"])
		var route: Array = c.get("route", [c.get("start", Vector3.ZERO), c.get("end", Vector3.ZERO)])
		var pos := _route_position(route, t)
		pos.y = _terrain.get_height(pos.x, pos.z)
		c["position"] = pos
		_update_caravan_visual(c, delta)
		if not bool(c.get("attacked", false)) and not bool(c.get("rerouted_after_attack", false)) and t > 0.35 and t < 0.7 and randf() < 0.012:
			c["attacked"] = true
			c["ambush_position"] = pos
			if is_instance_valid(WorldMemorySystem):
				WorldMemorySystem.record_route_incident(pos, 1.0)
			c["ambush_remaining"] = 7.0
			_apply_ambush_visual(c)
			EventBus.toast.emit("Bandits ambush the %s! Its guards fight to protect the cargo." % str(c["name"]), "scene")
			var rep = get_tree().get_first_node_in_group("reputation")
			if rep:
				rep.add_rep("bandits", -2)
		if t < 1.0:
			keep.append(c)
		else:
			var delivered := not bool(c.get("cargo_lost", false))
			WorldLifeSimulation.resolve_caravan_shipment(str(c.get("id", "")), delivered)
			if delivered:
				EventBus.toast.emit("%s delivered its %s shipment" % [str(c["name"]), str(c.get("cargo_type", "goods"))], "info")
				if is_instance_valid(WorldMemorySystem):
					WorldMemorySystem.record_player_action("trade_delivery", "%s delivered %s" % [str(c["name"]), str(c.get("cargo_type", "goods"))], str(c.get("to", "")), 1, "caravan")
			else:
				EventBus.toast.emit("The %s shipment was lost to bandits" % str(c["name"]), "warning")
			var sg = get_tree().get_first_node_in_group("settlement_growth")
			if sg and delivered:
				sg.add_progress(str(c["to"]), 4.0)
				sg.add_progress(str(c["from"]), 2.0)
			_remove_caravan_visual(c)
			if MMORPGNetwork.is_online():
				rpc("client_remove_caravan", str(c.get("id", "")))
	_active = keep

func _reroute_caravan_after_attack(caravan: Dictionary) -> void:
	var current: Vector3 = caravan.get("position", Vector3.ZERO)
	var destination: Vector3 = caravan.get("end", Vector3.ZERO)
	var route := _build_road_route(Vector2(current.x, current.z), Vector2(destination.x, destination.z))
	if route.size() < 2:
		return
	var distance := _route_length(route)
	var travel_seconds := clampf(distance / 2.2, 60.0, 900.0)
	caravan["route"] = route
	caravan["start"] = route[0]
	caravan["end"] = route[route.size() - 1]
	caravan["position"] = route[0]
	caravan["progress"] = 0.0
	caravan["travel_seconds"] = travel_seconds
	caravan["route_distance"] = distance
	caravan["attacked"] = false
	caravan["ambush_resolved"] = false
	caravan["rerouted_after_attack"] = true
	WorldLifeSimulation.store_caravan_route(str(caravan.get("id", "")), str(caravan.get("from", "")), str(caravan.get("to", "")), str(caravan.get("name", "Trade Caravan")), route, travel_seconds, distance)
	EventBus.activity.emit("%s changed roads after an ambush" % str(caravan.get("name", "A caravan")), "world")

func _broadcast_caravan_updates() -> void:
	for c in _active:
		rpc("client_update_caravan", str(c.get("id", "")), c.get("position", Vector3.ZERO), float(c.get("progress", 0.0)), bool(c.get("attacked", false)), c.get("ambush_position", Vector3.ZERO), bool(c.get("ambush_resolved", false)), bool(c.get("cargo_lost", false)))

func _caravan_payload(c: Dictionary) -> Dictionary:
	return {
		"id": str(c.get("id", "")), "name": str(c.get("name", "Trade Caravan")),
		"from": str(c.get("from", "")), "to": str(c.get("to", "")),
		"cargo_type": str(c.get("cargo_type", "goods")), "cargo_amount": float(c.get("cargo_amount", 0.0)),
		"start": c.get("start", Vector3.ZERO), "end": c.get("end", Vector3.ZERO),
		"route": c.get("route", [c.get("start", Vector3.ZERO), c.get("end", Vector3.ZERO)]),
		"position": c.get("position", Vector3.ZERO), "progress": float(c.get("progress", 0.0)),
		"travel_seconds": float(c.get("travel_seconds", 90.0)), "route_distance": float(c.get("route_distance", 0.0)),
		"attacked": bool(c.get("attacked", false)), "ambush_position": c.get("ambush_position", Vector3.ZERO),
		"ambush_remaining": float(c.get("ambush_remaining", 0.0)),
		"ambush_resolved": bool(c.get("ambush_resolved", false)), "cargo_lost": bool(c.get("cargo_lost", false))
	}

func _apply_caravan_spawn(payload: Dictionary) -> void:
	var caravan_id := str(payload.get("id", ""))
	if caravan_id.is_empty() or _find_caravan(caravan_id) >= 0:
		return
	var c := payload.duplicate(true)
	c["visual"] = _build_caravan_visual(str(c.get("name", "Trade Caravan")), str(c.get("cargo_type", "goods")), float(c.get("cargo_amount", 0.0)))
	c["visual"].add_to_group("trade_caravan")
	get_tree().current_scene.add_child(c["visual"])
	_active.append(c)
	_update_caravan_visual(c, 0.0)
	if bool(c.get("attacked", false)):
		_apply_ambush_visual(c)
		if bool(c.get("ambush_resolved", false)):
			_resolve_ambush_visual(c)

func _build_road_route(start: Vector2, finish: Vector2) -> Array[Vector3]:
	# Follow authored roads where possible. At each route sample, choose the nearby
	# traversable point with the strongest road preference and least grade change.
	var result: Array[Vector3] = []
	var direction := finish - start
	var distance := direction.length()
	if distance < 1.0:
		return result
	var forward := direction.normalized()
	var side := Vector2(-forward.y, forward.x)
	var steps := maxi(2, ceili(distance / 22.0))
	var previous_height := _terrain.get_height(start.x, start.y)
	for step in range(steps + 1):
		var t := float(step) / float(steps)
		var base := start.lerp(finish, t)
		var best_point := base
		var best_score := INF
		for offset in [-42.0, -28.0, -14.0, 0.0, 14.0, 28.0, 42.0]:
			var candidate = base + side * offset
			var height := _terrain.get_height(candidate.x, candidate.y)
			if height < -0.25 or height > 42.0:
				continue
			var ahead = base + forward * 8.0 + side * offset
			var ahead_height := _terrain.get_height(ahead.x, ahead.y)
			var grade := absf(ahead_height - height) / 8.0
			var road_bonus := _terrain.get_path_amount(candidate.x, candidate.y)
			var deviation := absf(offset) / 42.0
			var danger_penalty := WorldMemorySystem.get_route_danger(candidate.x, candidate.y) * 0.34 if is_instance_valid(WorldMemorySystem) else 0.0
			var score := grade * 42.0 + deviation * 2.0 - road_bonus * 7.5 + danger_penalty
			if step > 0:
				score += absf(height - previous_height) * 0.8
			if score < best_score:
				best_score = score
				best_point = candidate
		var selected_height := _terrain.get_height(best_point.x, best_point.y)
		if result.is_empty() or Vector2(result[result.size() - 1].x, result[result.size() - 1].z).distance_to(best_point) > 5.0:
			result.append(Vector3(best_point.x, selected_height, best_point.y))
		previous_height = selected_height
	if result.is_empty() or Vector2(result[result.size() - 1].x, result[result.size() - 1].z).distance_to(finish) > 2.0:
		result.append(Vector3(finish.x, _terrain.get_height(finish.x, finish.y), finish.y))
	return result

func _route_length(route: Array) -> float:
	var total := 0.0
	for i in range(route.size() - 1):
		var a: Vector3 = route[i]
		var b: Vector3 = route[i + 1]
		total += a.distance_to(b)
	return total

func _route_position(route: Array, progress: float) -> Vector3:
	if route.is_empty():
		return Vector3.ZERO
	if route.size() == 1:
		return route[0]
	var total_length := 0.0
	for i in range(route.size() - 1):
		var a: Vector3 = route[i]
		var b: Vector3 = route[i + 1]
		total_length += Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
	if total_length <= 0.001:
		return route[route.size() - 1]
	var remaining := clampf(progress, 0.0, 1.0) * total_length
	for i in range(route.size() - 1):
		var a: Vector3 = route[i]
		var b: Vector3 = route[i + 1]
		var segment_length := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
		if remaining <= segment_length or i == route.size() - 2:
			return a.lerp(b, clampf(remaining / maxf(segment_length, 0.001), 0.0, 1.0))
		remaining -= segment_length
	return route[route.size() - 1]

func _find_caravan(caravan_id: String) -> int:
	for i in range(_active.size()):
		if str(_active[i].get("id", "")) == caravan_id:
			return i
	return -1

func _update_caravan_visual(c: Dictionary, delta: float) -> void:
	var visual: Node3D = c.get("visual") as Node3D
	if not is_instance_valid(visual):
		return
	var pos: Vector3 = c.get("position", Vector3.ZERO)
	var moved: float = visual.global_position.distance_to(pos) if visual.has_meta("travel_distance") else 0.0
	visual.global_position = pos
	var route: Array = c.get("route", [c.get("start", pos), c.get("end", pos)])
	var progress := float(c.get("progress", 0.0))
	var direction: Vector3 = _route_position(route, minf(1.0, progress + 0.02)) - _route_position(route, maxf(0.0, progress - 0.02))
	direction.y = 0.0
	if direction.length() > 0.01:
		visual.rotation.y = atan2(-direction.x, -direction.z)
	moved = clampf(moved, 0.0, 6.0)
	var travel: float = float(visual.get_meta("travel_distance", 0.0)) + moved
	visual.set_meta("travel_distance", travel)
	var motion: float = minf(moved / maxf(delta * 2.2, 0.001), 1.0) if delta > 0.0 else 0.0
	var motion_blend: float = 1.0 - exp(-delta * 7.0) if delta > 0.0 else 0.0
	var motion_amount: float = lerpf(float(visual.get_meta("motion_amount", 0.0)), motion, motion_blend)
	visual.set_meta("motion_amount", motion_amount)
	for wheel in visual.get_children():
		if wheel is MeshInstance3D and wheel.has_meta("caravan_wheel"):
			wheel.rotate_object_local(Vector3.UP, -moved / 0.62)
	var phase: float = travel * 3.5
	var horse: Node3D = visual.get_node_or_null("DraftHorse") as Node3D
	if horse:
		var horse_legs: Array = horse.get_meta("legs", [])
		for index in range(horse_legs.size()):
			var offset: float = 0.0 if index in [0, 3] else PI
			horse_legs[index].rotation.x = sin(phase + offset) * 0.46 * motion_amount
			var knees: Array = horse.get_meta("knees", [])
			if index < knees.size():
				knees[index].rotation.x = -maxf(0.0, -sin(phase + offset)) * 0.52 * motion_amount
		var horse_body: Node3D = horse.get_meta("body") as Node3D
		if horse_body:
			horse_body.position.y = float(horse.get_meta("body_base_y", horse_body.position.y)) + absf(cos(phase)) * 0.035 * motion_amount
		var horse_head: Node3D = horse.get_meta("head") as Node3D
		if horse_head:
			horse_head.rotation.x = sin(phase * 0.5) * (0.025 + motion_amount * 0.09)
		var horse_tail: Node3D = horse.get_meta("tail") as Node3D
		if horse_tail:
			horse_tail.rotation.z = sin(phase * 0.43) * (0.08 + motion_amount * 0.15)
	var guards: Node3D = visual.get_node_or_null("Guards") as Node3D
	if guards:
		guards.visible = true
		_animate_crew(guards, phase, motion_amount, bool(c.get("attacked", false)))
	var ambushers: Node3D = visual.get_node_or_null("Ambushers") as Node3D
	if ambushers:
		_animate_crew(ambushers, phase + 1.7, 0.0, true)
	var sign: Label3D = visual.get_node_or_null("RouteSign") as Label3D
	if sign:
		var viewer: Node3D = GameManager.player as Node3D
		sign.visible = viewer == null or viewer.global_position.distance_to(pos) < 32.0

func _animate_crew(parent: Node3D, phase: float, motion: float, fighting: bool) -> void:
	for crew in parent.get_children():
		if not crew is Node3D or crew is Label3D:
			continue
		var legs: Array = crew.get_meta("legs", [])
		var arms: Array = crew.get_meta("arms", [])
		var torso: Node3D = crew.get_meta("torso") as Node3D
		var stride: float = 0.0 if fighting else motion
		for index in range(legs.size()):
			legs[index].rotation.x = sin(phase + float(index) * PI) * 0.42 * stride
		for index in range(arms.size()):
			if arms[index]:
				arms[index].rotation.x = (-0.55 - maxf(0.0, sin(phase * 0.7 + index)) * 0.55) if fighting else sin(phase + float(index) * PI) * 0.18 * stride
		if torso:
			torso.position.y = float(crew.get_meta("torso_base_y", torso.position.y)) + absf(cos(phase)) * 0.025 * stride
			torso.rotation.z = sin(phase * 0.5) * 0.035 * stride

func _update_replica_visuals(delta: float) -> void:
	for c in _active:
		_update_caravan_visual(c, delta)

func _apply_ambush_visual(c: Dictionary) -> void:
	var visual: Node3D = c.get("visual") as Node3D
	if not is_instance_valid(visual) or visual.has_node("Ambushers"):
		return
	var ambushers := Node3D.new()
	ambushers.name = "Ambushers"
	visual.add_child(ambushers)
	var bandit_mat := _mat(Color(0.22, 0.17, 0.16))
	var steel_mat := _mat(Color(0.55, 0.57, 0.58), 0.4)
	var leather_mat := _mat(Color(0.12, 0.075, 0.045))
	var skin_mat := _mat(Color(0.58, 0.42, 0.31))
	for i in range(4):
		var bandit_position := Vector3(-4.0 + float(i % 2) * 8.0, 0.0, -2.5 if i < 2 else 2.5)
		_build_crew_member(ambushers, bandit_position, bandit_mat, skin_mat, steel_mat, leather_mat, true)
	var label := Label3D.new()
	label.name = "AmbushResult"
	label.text = "BANDIT AMBUSH"
	label.font_size = 24
	label.outline_size = 8
	label.shaded = false
	label.modulate = Color(1.0, 0.45, 0.28)
	label.outline_modulate = Color(0.02, 0.01, 0.01)
	label.position = Vector3(0, 2.8, 0)
	ambushers.add_child(label)
	var ambush_tween := create_tween()
	ambush_tween.tween_interval(4.0)
	ambush_tween.tween_property(label, "modulate:a", 0.0, 1.5)
	ambush_tween.tween_callback(label.queue_free)

func _resolve_ambush_visual(c: Dictionary) -> void:
	var visual: Node3D = c.get("visual") as Node3D
	if not is_instance_valid(visual):
		return
	var ambushers: Node3D = visual.get_node_or_null("Ambushers") as Node3D
	if not bool(c.get("cargo_lost", false)):
		if is_instance_valid(ambushers):
			ambushers.queue_free()
		var result_label := Label3D.new()
		result_label.name = "AmbushResult"
		result_label.text = "GUARDS HOLD THE ROAD"
		result_label.font_size = 20
		result_label.outline_size = 7
		result_label.shaded = false
		result_label.modulate = Color(0.55, 1.0, 0.62)
		result_label.outline_modulate = Color(0.01, 0.02, 0.01)
		result_label.position = Vector3(0, 2.8, 0)
		visual.add_child(result_label)
		var result_tween := create_tween()
		result_tween.tween_interval(3.0)
		result_tween.tween_property(result_label, "modulate:a", 0.0, 1.5)
		result_tween.tween_callback(result_label.queue_free)
	else:
		var result_label := visual.get_node_or_null("Ambushers/AmbushResult") as Label3D
		if is_instance_valid(result_label):
			result_label.text = "CARGO SEIZED"
			result_label.modulate = Color(1.0, 0.32, 0.22)

func _remove_caravan_visual(c: Dictionary) -> void:
	var visual: Node3D = c.get("visual") as Node3D
	if is_instance_valid(visual):
		visual.queue_free()

func _build_caravan_visual(caravan_name: String, cargo_type: String, cargo_amount: float) -> Node3D:
	var root := Node3D.new()
	root.name = "TradeCaravan_%s" % str(Time.get_ticks_msec())
	root.set_meta("trade_caravan", true)
	var wood := _mat(Color(0.31, 0.20, 0.12))
	var canvas := _mat(Color(0.58, 0.39, 0.22))
	var metal := _mat(Color(0.22, 0.23, 0.24), 0.35)
	var iron := _mat(Color(0.12, 0.13, 0.14), 0.48)
	var leather := _mat(Color(0.13, 0.085, 0.05), 0.78)
	_add_box(root, Vector3(0, 0.9, 0), Vector3(2.0, 0.28, 3.0), wood)
	_add_box(root, Vector3(0, 1.09, 0), Vector3(2.12, 0.12, 3.1), wood)
	for side in [-0.88, 0.88]:
		var wheel := MeshInstance3D.new()
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.62
		mesh.bottom_radius = 0.62
		mesh.height = 0.16
		mesh.radial_segments = 16
		wheel.mesh = mesh
		wheel.material_override = wood
		wheel.position = Vector3(side, 0.62, 0.0)
		wheel.rotation.z = PI * 0.5
		wheel.set_meta("caravan_wheel", true)
		root.add_child(wheel)
		var rim := MeshInstance3D.new()
		var rim_mesh := TorusMesh.new()
		rim_mesh.inner_radius = 0.55
		rim_mesh.outer_radius = 0.62
		rim_mesh.rings = 16
		rim_mesh.ring_segments = 6
		rim.mesh = rim_mesh
		rim.material_override = iron
		wheel.add_child(rim)
		for spoke_index in range(10):
			var angle: float = TAU * float(spoke_index) / 10.0
			var spoke := _add_box(wheel, Vector3.ZERO, Vector3(1.08, 0.075, 0.055), wood)
			spoke.rotation.y = angle
		var hub := MeshInstance3D.new()
		var hub_mesh := CylinderMesh.new()
		hub_mesh.top_radius = 0.13
		hub_mesh.bottom_radius = 0.13
		hub_mesh.height = 0.24
		hub_mesh.radial_segments = 12
		hub.mesh = hub_mesh
		hub.material_override = iron
		wheel.add_child(hub)
	var crate_count := clampi(int(ceil(cargo_amount / 2.0)), 2, 8)
	for i in range(crate_count):
		var crate_mat := canvas if cargo_type == "food" and i % 3 == 0 else wood
		var crate := _add_box(root, Vector3(-0.58 + float(i % 3) * 0.58, 1.34 + float(i / 3) * 0.48, -0.65 + float(i / 3) * 0.9), Vector3(0.52, 0.48, 0.52), crate_mat)
		for band_y in [-0.17, 0.17]:
			_add_box(crate, Vector3(0, band_y, 0), Vector3(0.55, 0.045, 0.55), iron)
	var horse := Node3D.new()
	horse.name = "DraftHorse"
	horse.position = Vector3(0, 0, -2.15)
	root.add_child(horse)
	var horse_mat := _mat(Color(0.39, 0.23, 0.15))
	var mane_mat := _mat(Color(0.075, 0.05, 0.035), 0.98)
	var hoof_mat := _mat(Color(0.12, 0.105, 0.09), 0.72)
	var horse_body := Node3D.new()
	horse.add_child(horse_body)
	var barrel := _add_sphere(horse_body, Vector3(0, 0.98, 0.06), 0.42, horse_mat)
	barrel.scale = Vector3(0.78, 0.82, 1.42)
	var chest := _add_sphere(horse_body, Vector3(0, 1.02, -0.3), 0.31, horse_mat)
	chest.scale = Vector3(0.92, 1.16, 0.95)
	var rump := _add_sphere(horse_body, Vector3(0, 1.02, 0.4), 0.32, horse_mat)
	rump.scale = Vector3(0.96, 1.02, 1.0)
	var neck := Node3D.new()
	neck.position = Vector3(0, 1.24, -0.38)
	neck.rotation.x = -0.55
	horse_body.add_child(neck)
	_add_capsule(neck, Vector3(0, 0.22, 0), 0.15, 0.58, horse_mat)
	var horse_head := Node3D.new()
	horse_head.position = Vector3(0, 0.49, -0.04)
	neck.add_child(horse_head)
	var head := _add_sphere(horse_head, Vector3(0, 0, -0.04), 0.19, horse_mat)
	head.scale = Vector3(0.78, 0.95, 1.32)
	var muzzle := _add_sphere(horse_head, Vector3(0, -0.07, -0.26), 0.13, mane_mat)
	muzzle.scale = Vector3(0.92, 0.72, 1.2)
	for side in [-1.0, 1.0]:
		var ear := MeshInstance3D.new()
		var ear_mesh := CylinderMesh.new()
		ear_mesh.top_radius = 0.012
		ear_mesh.bottom_radius = 0.055
		ear_mesh.height = 0.19
		ear.mesh = ear_mesh
		ear.material_override = horse_mat
		ear.position = Vector3(side * 0.095, 0.18, 0.01)
		ear.rotation.z = side * -0.16
		horse_head.add_child(ear)
		_add_sphere(horse_head, Vector3(side * 0.145, 0.015, -0.12), 0.025, _mat(Color(0.015, 0.01, 0.008), 0.22))
	var mane := _add_box(neck, Vector3(0, 0.22, 0.13), Vector3(0.055, 0.44, 0.08), mane_mat)
	mane.rotation.x = -0.12
	var horse_tail := Node3D.new()
	horse_tail.position = Vector3(0, 1.14, 0.59)
	horse_body.add_child(horse_tail)
	var tail_mesh := _add_capsule(horse_tail, Vector3(0, -0.27, 0.07), 0.055, 0.62, mane_mat)
	tail_mesh.rotation.x = 0.25
	var horse_legs: Array[Node3D] = []
	var horse_knees: Array[Node3D] = []
	for front in [true, false]:
		for side in [-1.0, 1.0]:
			var leg := Node3D.new()
			leg.position = Vector3(side * 0.22, 0.95, -0.32 if front else 0.4)
			horse_body.add_child(leg)
			_add_capsule(leg, Vector3(0, -0.22, 0), 0.075, 0.44, horse_mat)
			var knee := Node3D.new()
			knee.position = Vector3(0, -0.46, 0)
			leg.add_child(knee)
			_add_capsule(knee, Vector3(0, -0.21, 0.015), 0.052, 0.4, horse_mat)
			_add_box(knee, Vector3(0, -0.45, -0.025), Vector3(0.15, 0.11, 0.2), hoof_mat)
			horse_legs.append(leg)
			horse_knees.append(knee)
	horse.set_meta("legs", horse_legs)
	horse.set_meta("knees", horse_knees)
	horse.set_meta("body", horse_body)
	horse.set_meta("body_base_y", horse_body.position.y)
	horse.set_meta("head", horse_head)
	horse.set_meta("tail", horse_tail)
	for band_z in [-0.27, 0.27]:
		_add_box(horse_body, Vector3(0, 1.22, band_z), Vector3(0.68, 0.055, 0.07), leather)
	for side in [-1.0, 1.0]:
		_add_box(horse_body, Vector3(side * 0.3, 1.03, -0.28), Vector3(0.045, 0.58, 0.055), leather)
		_add_box(root, Vector3(side * 0.25, 0.63, -0.48), Vector3(0.065, 0.075, 2.85), wood)
		_add_box(root, Vector3(side * 0.23, 1.13, -0.58), Vector3(0.018, 0.018, 3.05), leather)
	var guards := Node3D.new()
	guards.name = "Guards"
	root.add_child(guards)
	var guard_mat := _mat(Color(0.22, 0.29, 0.34))
	var skin_mat := _mat(Color(0.66, 0.49, 0.34))
	for side in [-1.0, 1.0]:
		_build_crew_member(guards, Vector3(side * 1.8, 0.0, 0.7), guard_mat, skin_mat, metal, leather, true)
	var sign := Label3D.new()
	sign.name = "RouteSign"
	sign.text = "%s  |  %s" % ["TRADE CARAVAN", cargo_type.to_upper()]
	sign.font_size = 20
	sign.outline_size = 7
	sign.shaded = false
	sign.modulate = Color(0.95, 0.82, 0.56)
	sign.outline_modulate = Color(0.02, 0.015, 0.01)
	sign.position = Vector3(0, 2.35, -1.3)
	root.add_child(sign)
	root.set_meta("route_name", caravan_name)
	return root

func _build_crew_member(parent: Node3D, position: Vector3, cloth: Material, skin: Material, metal: Material, leather: Material, armed: bool) -> Node3D:
	var crew := Node3D.new()
	crew.position = position
	parent.add_child(crew)
	var torso := Node3D.new()
	torso.position.y = 0.98
	crew.add_child(torso)
	_add_capsule(torso, Vector3.ZERO, 0.22, 0.68, cloth)
	_add_box(torso, Vector3(0, -0.12, -0.2), Vector3(0.38, 0.12, 0.055), leather)
	_add_sphere(torso, Vector3(0, 0.53, 0), 0.17, skin)
	_add_sphere(torso, Vector3(0, 0.65, 0.025), 0.17, leather).scale = Vector3(1.0, 0.55, 1.0)
	var legs: Array[Node3D] = []
	var arms: Array[Node3D] = []
	for side in [-1.0, 1.0]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.11, 0.68, 0)
		crew.add_child(leg)
		_add_capsule(leg, Vector3(0, -0.27, 0), 0.075, 0.5, cloth)
		_add_box(leg, Vector3(0, -0.56, -0.04), Vector3(0.16, 0.12, 0.25), leather)
		legs.append(leg)
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.25, 1.2, 0)
		torso.add_child(arm)
		_add_capsule(arm, Vector3(0, -0.24, 0), 0.065, 0.46, cloth)
		_add_sphere(arm, Vector3(0, -0.49, 0), 0.07, skin)
		arms.append(arm)
	if armed:
		_add_box(arms[1], Vector3(0.02, -0.27, -0.12), Vector3(0.055, 0.86, 0.055), metal)
		_add_box(arms[1], Vector3(0.02, 0.15, -0.12), Vector3(0.16, 0.045, 0.07), metal)
		var shield := MeshInstance3D.new()
		var shield_mesh := CylinderMesh.new()
		shield_mesh.top_radius = 0.3
		shield_mesh.bottom_radius = 0.3
		shield_mesh.height = 0.06
		shield_mesh.radial_segments = 12
		shield.mesh = shield_mesh
		shield.material_override = metal
		shield.position = Vector3(0, -0.22, -0.18)
		shield.rotation.x = PI * 0.5
		arms[0].add_child(shield)
	crew.set_meta("legs", legs)
	crew.set_meta("arms", arms)
	crew.set_meta("torso", torso)
	crew.set_meta("torso_base_y", torso.position.y)
	return crew

func _mat(color: Color, roughness: float = 0.9) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	return material

func _add_box(parent: Node3D, position: Vector3, size: Vector3, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance

func _add_sphere(parent: Node3D, position: Vector3, radius: float, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance

func _add_capsule(parent: Node3D, position: Vector3, radius: float, height: float, material: Material) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	instance.mesh = mesh
	instance.material_override = material
	instance.position = position
	parent.add_child(instance)
	return instance

@rpc("authority", "reliable")
func client_spawn_caravan(payload: Dictionary) -> void:
	if MMORPGNetwork.is_authority():
		return
	_apply_caravan_spawn(payload)

@rpc("authority", "unreliable")
func client_update_caravan(caravan_id: String, position: Vector3, progress: float, attacked: bool, ambush_position: Vector3, ambush_resolved: bool, cargo_lost: bool) -> void:
	if MMORPGNetwork.is_authority():
		return
	var index := _find_caravan(caravan_id)
	if index < 0:
		return
	var c: Dictionary = _active[index]
	c["position"] = position
	c["progress"] = progress
	if attacked and not bool(c.get("attacked", false)):
		c["attacked"] = true
		c["ambush_position"] = ambush_position
		_apply_ambush_visual(c)
	if ambush_resolved and not bool(c.get("ambush_resolved", false)):
		c["ambush_resolved"] = true
		c["cargo_lost"] = cargo_lost
		_resolve_ambush_visual(c)
	_active[index] = c

@rpc("authority", "reliable")
func client_remove_caravan(caravan_id: String) -> void:
	if MMORPGNetwork.is_authority():
		return
	var index := _find_caravan(caravan_id)
	if index >= 0:
		_remove_caravan_visual(_active[index])
		_active.remove_at(index)

@rpc("authority", "reliable")
func client_receive_caravan_snapshot(snapshot: Array) -> void:
	if MMORPGNetwork.is_authority():
		return
	for existing in _active:
		_remove_caravan_visual(existing)
	_active.clear()
	for payload in snapshot:
		if payload is Dictionary:
			_apply_caravan_spawn(payload)

func get_map_markers() -> Array:
	var out: Array = []
	for c in _active:
		var pos: Vector3 = c.get("position", Vector3.ZERO)
		out.append({"name": "Caravan", "pos": Vector2(pos.x, pos.z), "kind": "caravan", "title": "Trade Route", "color": Color(0.95, 0.8, 0.3)})
	return out
