# CombatFeedback — hit-stop, light camera shake, hurt pulse when the player is involved.
# Skips heavy time_scale tricks while online to avoid desync.
extends Node

var _hitstop_left: float = 0.0
var _shake: float = 0.0
var _shake_dir: Vector3 = Vector3.ZERO
var _base_time_scale: float = 1.0
# Cached camera pivot. Shake is applied every frame, so resolving the node path
# once (and re-resolving only when the player is replaced) avoids a string node
# lookup per frame for the whole session.
var _camera_pivot: Node3D = null
var _shake_offset: Vector3 = Vector3.ZERO

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not EventBus.entity_damaged.is_connected(_on_entity_damaged):
		EventBus.entity_damaged.connect(_on_entity_damaged)

func _on_entity_damaged(target: Node, amount: float, source: Node) -> void:
	var player: Node = GameManager.player
	if player == null or amount <= 0.0:
		return
	var online := false
	if MMORPGNetwork and MMORPGNetwork.has_method("is_online"):
		online = bool(MMORPGNetwork.is_online())
	var player_hit := target == player
	var player_struck := source == player
	if not player_hit and not player_struck:
		return
	var strength: float = clampf(amount / 40.0, 0.15, 1.0)

	var audio = get_tree().get_first_node_in_group("audio")
	if audio and audio.has_method("play_sfx"):
		if player_hit:
			var hurt_position: Vector3 = player.global_position if player is Node3D else Vector3.INF
			audio.play_sfx("hurt", -10.0, hurt_position)
		elif player_struck:
			var hit_kind := "hit_flesh"
			var species := str(target.get("monster_id"))
			if species in ["stone_crawler", "rootbound_guardian"]:
				hit_kind = "hit_stone"
			elif species in ["iron_golem_shard", "bronze_sentinel", "boss_iron_warden", "crystal_mimic", "prism_stalker"]:
				hit_kind = "hit_metal"
			elif "skeleton" in species or species in ["bone_skitter", "boss_bone_tyrant", "grave_knight", "drowned_guard"]:
				hit_kind = "hit_bone"
			var hit_position: Vector3 = target.global_position if target is Node3D else Vector3.INF
			audio.play_sfx(hit_kind, -11.0, hit_position)

	if player_hit:
		_shake = maxf(_shake, 0.12 * strength)
		_shake_dir = Vector3(randf_range(-1, 1), randf_range(0.2, 0.8), randf_range(-1, 1)).normalized()
		if not online:
			_request_hitstop(0.04 + 0.03 * strength)
	elif player_struck:
		_shake = maxf(_shake, 0.05 * strength)
		_shake_dir = Vector3(randf_range(-1, 1), 0.15, randf_range(-1, 1)).normalized()
		if not online:
			_request_hitstop(0.028 + 0.02 * strength)

func _request_hitstop(seconds: float) -> void:
	_hitstop_left = maxf(_hitstop_left, seconds)
	if Engine.time_scale > 0.2:
		_base_time_scale = Engine.time_scale
	Engine.time_scale = 0.12

func _process(delta: float) -> void:
	# delta is already scaled while time_scale is reduced — use unscaled for recovery
	var real_delta: float = delta / maxf(Engine.time_scale, 0.001)
	if _hitstop_left > 0.0:
		_hitstop_left -= real_delta
		if _hitstop_left <= 0.0:
			_hitstop_left = 0.0
			Engine.time_scale = _base_time_scale
	_shake = maxf(_shake - real_delta * 2.8, 0.0)
	_apply_camera_shake()

func _apply_camera_shake() -> void:
	var next_offset := Vector3.ZERO
	if _shake > 0.001:
		var player = GameManager.player
		if player != null and is_instance_valid(player) and player is Node3D:
			if _camera_pivot == null or not is_instance_valid(_camera_pivot) or _camera_pivot.get_parent() != player:
				if _camera_pivot != null and is_instance_valid(_camera_pivot):
					_camera_pivot.position -= _shake_offset
				_shake_offset = Vector3.ZERO
				_camera_pivot = player.get_node_or_null("CameraPivot") as Node3D
			if _camera_pivot != null:
				var amp: float = _shake * 0.08
				next_offset = Vector3(_shake_dir.x * amp, 0.0, _shake_dir.z * amp)
	if _camera_pivot != null and is_instance_valid(_camera_pivot):
		_camera_pivot.position -= _shake_offset
		_camera_pivot.position += next_offset
	_shake_offset = next_offset
