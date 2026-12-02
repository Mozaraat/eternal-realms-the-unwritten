extends Node

var _checks := 0
var _failures := 0
var _chunk: Chunk

func _ready() -> void:
	_chunk = Chunk.new()
	_chunk.setup(Vector2i.ZERO, TerrainNoise.new(41723), null)
	add_child(_chunk)
	_chunk.build_terrain_now()
	_check(_chunk.stage == 1, "synchronous spawn terrain commits")
	var collision := _chunk.get_node_or_null("TerrainCollision") as CollisionShape3D
	_check(collision != null and collision.shape is HeightMapShape3D, "terrain uses a heightfield collision shape")
	await get_tree().physics_frame
	await get_tree().physics_frame
	for point in [Vector2(2.0, 2.0), Vector2(16.0, 48.0), Vector2(32.0, 32.0), Vector2(48.0, 16.0), Vector2(62.0, 62.0)]:
		var from := Vector3(point.x, 100.0, point.y)
		var to := Vector3(point.x, -100.0, point.y)
		var query := PhysicsRayQueryParameters3D.create(from, to, Constants.LAYER_WORLD)
		var hit := _chunk.get_world_3d().direct_space_state.intersect_ray(query)
		var expected := _chunk.height_local(point.x, point.y)
		_check(not hit.is_empty() and absf(float(hit["position"].y) - expected) < 0.15, "collision follows terrain at %s" % point, "expected=%.3f hit=%s" % [expected, str(hit.get("position", Vector3.INF))])
	print("TERRAIN_COLLISION_RESULT checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)

func _check(condition: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not condition:
		_failures += 1
	print("TERRAIN_COLLISION %s %s%s" % ["PASS" if condition else "FAIL", label, "" if detail.is_empty() else " — " + detail])
