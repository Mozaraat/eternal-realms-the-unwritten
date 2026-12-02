## Canonical conversion between world-space X/Z metres and streamed terrain chunks.
## Keep all chunk indexing here so negative coordinates always use mathematical floor.
class_name WorldCoordinates
extends RefCounted

static func world_to_chunk(position: Vector3) -> Vector2i:
	return Vector2i(
		floori(position.x / float(Constants.CHUNK_SIZE)),
		floori(position.z / float(Constants.CHUNK_SIZE))
	)

static func world_xz_to_chunk(position: Vector2) -> Vector2i:
	return Vector2i(
		floori(position.x / float(Constants.CHUNK_SIZE)),
		floori(position.y / float(Constants.CHUNK_SIZE))
	)

static func chunk_origin(chunk: Vector2i) -> Vector3:
	return Vector3(
		float(chunk.x * Constants.CHUNK_SIZE),
		0.0,
		float(chunk.y * Constants.CHUNK_SIZE)
	)

static func chunk_center(chunk: Vector2i) -> Vector3:
	var origin := chunk_origin(chunk)
	var half_size := float(Constants.CHUNK_SIZE) * 0.5
	return origin + Vector3(half_size, 0.0, half_size)
