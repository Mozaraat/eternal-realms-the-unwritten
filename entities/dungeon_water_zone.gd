extends Area3D

var zone_name: String = "Black water"
var slow_factor: float = 0.58
var damage: float = 3.5
var cooldown: float = 3.0
var _inside: bool = false
var _chill_timer: float = 0.0
var _warned: bool = false

func _ready() -> void:
	add_to_group("dungeon_water")
	monitoring = true
	monitorable = false
	collision_layer = 0
	collision_mask = Constants.LAYER_PLAYER
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _physics_process(delta: float) -> void:
	if not _inside:
		return
	_chill_timer = maxf(_chill_timer - delta, 0.0)
	if _chill_timer <= 0.0:
		_apply_chill()

func _on_body_entered(body: Node3D) -> void:
	if body != GameManager.player or _inside:
		return
	_inside = true
	_chill_timer = cooldown
	body.set("dungeon_water_factor", slow_factor)
	_apply_chill()
	if not _warned:
		_warned = true
		EventBus.toast.emit("%s — the cold bites. Keep to the broken stones." % zone_name, "warning")
		if body.get("skills") != null:
			body.skills.train("observation", 0.05, true)

func _on_body_exited(body: Node3D) -> void:
	if body == GameManager.player:
		_release()

func _apply_chill() -> void:
	_chill_timer = cooldown
	if _inside and is_instance_valid(GameManager.player):
		GameManager.player.take_damage(damage, self)

func _release() -> void:
	if not _inside:
		return
	_inside = false
	if is_instance_valid(GameManager.player):
		GameManager.player.set("dungeon_water_factor", 1.0)

func _exit_tree() -> void:
	_release()
