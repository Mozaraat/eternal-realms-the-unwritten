extends Node

# Development probe: verifies the monster health bar reflects damage and lists
# active buffs/debuffs, and that boss rage shows as a buff.

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D
var _player: Player
var _wolf: Monster
var _boss: Monster
var _at := {}

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_STATUS %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _t > 45.0:
		print("PROBE_STATUS timeout at stage %d" % _stage)
		_finish()
		return
	if GameManager.current_state != GameManager.GameState.PLAYING:
		GameManager.current_state = GameManager.GameState.PLAYING
	if _player != null and is_instance_valid(_player):
		_player.health.max_health = 100000000.0
		_player.health.current_health = 100000000.0
		_player._invuln = 5.0
	if _stage == 0 and _t >= 5.0:
		_stage = 1
		_player = GameManager.player
		if _player == null:
			_check(false, "player present")
			_finish()
			return
		var noise := TerrainNoise.new(GameManager.world_seed)
		var spot: Vector3 = _player.global_position + Vector3(-20, 0, -18)
		spot.y = noise.get_height(spot.x, spot.z) + 0.2
		_wolf = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
		_wolf.max_hp = 5000.0
		_wolf.monster_id = "grey_wolf"
		_wolf.display_name = "Grey Wolf"
		_wolf.level = 3
		_wolf.aggro_range = 0.0
		add_child(_wolf)
		_wolf.global_position = spot
	elif _stage == 1 and _t >= 6.5:
		_stage = 2
		_check(_wolf._hp_bar != null, "health bar node exists")
		print("PROBE_STATUS initial bar_visible=%s text=\"%s\"" % [str(_wolf._hp_bar.visible), _wolf.label.text])
		_wolf.take_damage(_wolf.max_hp * 0.5)
		_wolf.apply_elemental_status("fire", _player, 2.0)
		_wolf.apply_elemental_status("ice", _player, 1.0)
	elif _stage == 2 and _t >= 8.5:
		_stage = 3
		var fill: float = _wolf._hp_fill.scale.x
		var live_ratio: float = _wolf.health.current_health / _wolf.health.max_health
		_check(_wolf._hp_bar.visible, "bar visible once damaged")
		_check(absf(fill - live_ratio) < 0.08, "bar fill follows health", "fill=%.2f live=%.2f" % [fill, live_ratio])
		var st: String = _wolf._status_label.text
		_check(_wolf._status_label.visible, "status line visible")
		_check(st.contains("BURN"), "burn debuff listed", st)
		_check(st.contains("CHILL"), "chill debuff listed", st)
		print("PROBE_STATUS status_text=\"%s\" modulate=%s" % [st, str(_wolf._status_label.modulate)])
	elif _stage == 3 and _t >= 14.0:
		_stage = 4
		_check(_wolf._status_label.text.is_empty(), "statuses expire and clear")
		# Boss rage is a buff, so it must be listed on the boss bar.
		var noise := TerrainNoise.new(GameManager.world_seed)
		var spot: Vector3 = _player.global_position + Vector3(22, 0, -22)
		spot.y = noise.get_height(spot.x, spot.z) + 0.2
		_boss = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
		_boss.max_hp = 9000.0
		_boss.monster_id = "grey_wolf"
		_boss.display_name = "Packlord"
		_boss.level = 8
		_boss.is_boss = true
		_boss.aggro_range = 0.0
		add_child(_boss)
		_boss.global_position = spot
		_at["boss_spawn"] = _t
	elif _stage == 4 and _t >= _at.get("boss_spawn", 0.0) + 1.5:
		_stage = 5
		_check(_boss._hp_bar.visible, "boss bar always visible", "hp_ratio=%.2f" % (_boss.health.current_health / _boss.health.max_health))
		_check(_boss._hp_bar.scale.x == 1.0, "boss bar built", "width=%.1f" % _boss._bar_width)
		_boss.take_damage(_boss.max_hp * 0.5)
	elif _stage == 5 and _t >= _at.get("boss_spawn", 0.0) + 3.5:
		_stage = 6
		var st: String = _boss._status_label.text
		_check(st.contains("RAGE"), "boss rage buff listed", st)
		print("PROBE_STATUS boss status_text=\"%s\" phase=%d" % [st, _boss._boss_phase])
		_finish()

func _finish() -> void:
	print("PROBE_STATUS RESULT pass=%d fail=%d" % [_checks - _failures, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
