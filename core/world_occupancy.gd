extends RefCounted

static func players(tree: SceneTree) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if tree == null:
		return result
	var seen: Dictionary = {}
	for node in tree.get_nodes_in_group("player"):
		if node is Node3D and is_instance_valid(node) and node.is_inside_tree():
			var id: int = node.get_instance_id()
			if not seen.has(id):
				seen[id] = true
				result.append(node)
	var local: Variant = GameManager.player
	if local is Node3D and is_instance_valid(local) and local.is_inside_tree():
		var id: int = local.get_instance_id()
		if not seen.has(id):
			result.append(local)
	return result

static func active_npcs(tree: SceneTree) -> Array[Node3D]:
	var result: Array[Node3D] = []
	if tree == null:
		return result
	for node in tree.get_nodes_in_group("npc"):
		if node is Node3D and is_instance_valid(node) and node.is_inside_tree() and node.visible and not node.is_queued_for_deletion():
			result.append(node)
	return result

static func inhabitants(tree: SceneTree) -> Array[Node3D]:
	var result: Array[Node3D] = players(tree)
	var seen: Dictionary = {}
	for node in result:
		seen[node.get_instance_id()] = true
	for node in active_npcs(tree):
		if not seen.has(node.get_instance_id()):
			result.append(node)
	return result

static func detail_anchors(tree: SceneTree) -> Array[Node3D]:
	var result: Array[Node3D] = players(tree)
	return result if not result.is_empty() else active_npcs(tree)

static func nearest_inhabitant_distance(tree: SceneTree, world_position: Vector3) -> float:
	return _nearest(inhabitants(tree), world_position)

static func nearest_anchor_distance(tree: SceneTree, world_position: Vector3) -> float:
	return _nearest(detail_anchors(tree), world_position)

static func nearest_anchor_distance_xz(tree: SceneTree, x: float, z: float) -> float:
	return _nearest_xz(detail_anchors(tree), x, z)

static func streaming_position(tree: SceneTree, fallback: Vector3) -> Vector3:
	var nearby_players: Array[Node3D] = players(tree)
	if not nearby_players.is_empty():
		return nearby_players[0].global_position
	var npcs: Array[Node3D] = active_npcs(tree)
	return npcs[0].global_position if not npcs.is_empty() else fallback

static func _nearest(observers: Array[Node3D], world_position: Vector3) -> float:
	var nearest: float = INF
	for observer in observers:
		if is_instance_valid(observer) and observer.is_inside_tree():
			nearest = minf(nearest, observer.global_position.distance_to(world_position))
	return nearest

static func _nearest_xz(observers: Array[Node3D], x: float, z: float) -> float:
	var nearest: float = INF
	var point := Vector2(x, z)
	for observer in observers:
		if is_instance_valid(observer) and observer.is_inside_tree():
			var position: Vector3 = observer.global_position
			nearest = minf(nearest, point.distance_to(Vector2(position.x, position.z)))
	return nearest
