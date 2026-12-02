extends RefCounted

const AmbientPropsScript := preload("res://systems/ambient_props.gd")

static func drain(tree: SceneTree, world: Node) -> void:
	if is_instance_valid(world):
		MMORPGNetwork.clear_world_root(world)
		world.queue_free()
	for _frame in range(30):
		await tree.process_frame
	for registry in [ResourceField.instance, AmbientPropsScript.instance]:
		if is_instance_valid(registry):
			registry.queue_free()
	# Autoload presentation that mirrors the loaded world must go with it; the
	# cells rebuild from live hydrology when the next world streams that area.
	if HydrologySystem.has_method("clear_presentation"):
		HydrologySystem.clear_presentation()
	GameManager.unregister_player()
	GameManager.chunk_manager = null
	tree.paused = false
	await tree.process_frame
	await tree.process_frame
