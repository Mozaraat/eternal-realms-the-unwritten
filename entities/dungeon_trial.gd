extends Area3D
## Opt-in party trial at the floor forum: three waves of vowbound plus a champion.
## The ring never blocks the route; a party chooses the fight by interacting.

var floor_index: int = 0
var trial_name: String = "Trial Ring"
var glow_color: Color = Color(0.9, 0.7, 0.3)
var wave_count: int = 3
var interact_range: float = 4.8

var _state: String = "idle"
var _wave: int = 0
var _wave_nodes: Array[Node] = []
var _disengaged: float = 0.0
var _tick_clock: float = 0.0

func _ready() -> void:
	add_to_group("dungeon_trial")
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon and dungeon.has_method("has_discovery") and dungeon.has_discovery(floor_index, "trial"):
		_state = "complete"
		_refresh_label()

func can_interact() -> bool:
	return _state == "idle"

func get_prompt() -> String:
	if _state == "active":
		return "%s — wave %d of %d in progress" % [trial_name, _wave, wave_count]
	if _state == "complete":
		return "%s — already conquered" % trial_name
	return "Begin %s (party trial · %d waves)" % [trial_name, wave_count]

func interact(_player: Node3D = null) -> void:
	if _state == "complete":
		EventBus.toast.emit("%s has already been conquered." % trial_name, "info")
		return
	if _state != "idle":
		return
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon == null or not dungeon.has_method("start_floor_trial"):
		return
	if not bool(dungeon.start_floor_trial(floor_index, self)):
		EventBus.toast.emit("The trial ring is dormant here.", "info")
		return
	_state = "active"
	_wave = 0
	_disengaged = 0.0
	EventBus.toast.emit("%s stirs. The vowbound answer your challenge." % trial_name, "warning")
	_begin_wave()

func _process(delta: float) -> void:
	if _state != "active":
		return
	_tick_clock += delta
	if _tick_clock < 1.0:
		return
	_tick_clock = 0.0
	var player: Node3D = GameManager.player
	if player != null and is_instance_valid(player) and player.global_position.distance_to(global_position) < 36.0:
		_disengaged = 0.0
		return
	_disengaged += 1.0
	if _disengaged >= 25.0:
		_cancel()

func _begin_wave() -> void:
	if _state != "active" or not is_inside_tree():
		return
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon == null or not dungeon.has_method("spawn_trial_wave"):
		_cancel()
		return
	_wave += 1
	var wave_nodes: Array = dungeon.spawn_trial_wave(floor_index, self, _wave)
	_wave_nodes.clear()
	if wave_nodes.is_empty():
		_complete()
		return
	for node in wave_nodes:
		if node == null or not is_instance_valid(node):
			continue
		var health_component: Variant = node.get("health")
		if health_component == null:
			continue
		_wave_nodes.append(node)
		health_component.died.connect(_on_wave_member_died, CONNECT_ONE_SHOT)
	_refresh_label()
	EventBus.toast.emit("%s — wave %d of %d." % [trial_name, _wave, wave_count], "warning")

func _on_wave_member_died(_source: Variant) -> void:
	if _state != "active":
		return
	for node in _wave_nodes:
		if not is_instance_valid(node):
			continue
		var health_component: Variant = node.get("health")
		if health_component != null and not bool(health_component.is_dead):
			return
	_wave_nodes.clear()
	if _wave >= wave_count:
		_complete()
	else:
		get_tree().create_timer(4.0).timeout.connect(_begin_wave)

func _complete() -> void:
	if _state == "complete":
		return
	_state = "complete"
	_refresh_label()
	VFX.burst(get_parent(), global_position + Vector3(0, 1.4, 0), glow_color, 52, 7.0, 0.09)
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon and dungeon.has_method("finish_floor_trial"):
		dungeon.finish_floor_trial(floor_index, self)

func _cancel() -> void:
	if _state != "active":
		return
	for node in _wave_nodes:
		if is_instance_valid(node):
			node.queue_free()
	_wave_nodes.clear()
	_state = "idle"
	_wave = 0
	_refresh_label()
	EventBus.toast.emit("The vowbound return to silence. %s can be challenged again." % trial_name, "info")

func _refresh_label() -> void:
	var label := get_node_or_null("TrialRingLabel") as Label3D
	if label == null:
		return
	if _state == "complete":
		label.text = "%s\nTRIAL CONQUERED" % trial_name.to_upper()
		label.modulate = Color(0.55, 0.92, 0.64)
	elif _state == "active":
		label.text = "%s\nWAVE %d / %d" % [trial_name.to_upper(), _wave, wave_count]
		label.modulate = Color(1.0, 0.64, 0.34)
	else:
		label.text = "%s\nPARTY TRIAL · INTERACT" % trial_name.to_upper()
		label.modulate = glow_color
