extends Area3D
## Teleport gate standing in every floor's safe zone and on the descent landing.
## Once the floor guardian falls it lets the delver leave or continue below.

var interact_range: float = 3.8

func can_interact() -> bool:
	return true

func get_prompt() -> String:
	var d = get_tree().get_first_node_in_group("dungeon")
	if d == null:
		return "Teleport Gate"
	if not d.has_method("is_boss_defeated") or not d.is_boss_defeated():
		return "Teleport Gate sealed — defeat the floor guardian"
	var f: int = int(d.get("current_floor"))
	var total: int = int(d.FLOORS) if d.FLOORS != null else 100
	if f >= total - 1:
		return "Teleport Gate — leave the Depths or rest"
	return "Teleport Gate — leave or descend to Floor %d" % (f + 2)

func interact(_player: Node3D = null) -> void:
	var d = get_tree().get_first_node_in_group("dungeon")
	if d == null:
		return
	if d.has_method("open_teleport_panel"):
		d.open_teleport_panel()
	elif d.has_method("try_advance_or_exit"):
		d.try_advance_or_exit()
