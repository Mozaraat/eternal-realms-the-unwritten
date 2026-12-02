extends Node

# Verifies three things in the live world:
#   1. the player's height stops growing at 18 (model, collision, camera),
#   2. the Immortal Peaks only render/simulate while someone is up there,
#   3. dungeon floors only render/simulate while visited.
# Asserts are live in this debug run; any failing invariant aborts the probe.

var _checks := 0
var _failures := 0
var _main: Node3D
var _player: Node

func _ready() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await get_tree().create_timer(2.0).timeout
	_check_growth()
	await _check_realm()
	await _check_dungeon()
	print("PROBE_OCCUPANCY SUMMARY %d/%d pass" % [_checks - _failures, _checks])
	get_tree().quit(0 if _failures == 0 else 1)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_OCCUPANCY %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _check_growth() -> void:
	_player = GameManager.player
	_check(_player != null, "player exists")
	if _player == null:
		return
	var model: CharacterModel = _player.get_node("Model")
	var s5: float = model.set_age(5.0)
	var s10: float = model.set_age(10.0)
	var s18: float = model.set_age(18.0)
	var s25: float = model.set_age(25.0)
	var s60: float = model.set_age(60.0)
	_check(is_equal_approx(s5, 0.6), "age 5 starts as a child", "%.2f" % s5)
	_check(s10 > s5 and s18 > s10, "height grows through childhood", "%.2f -> %.2f -> %.2f" % [s5, s10, s18])
	_check(is_equal_approx(s18, 1.12), "height reaches adult at 18", "%.2f" % s18)
	_check(is_equal_approx(s25, s18) and is_equal_approx(s60, s18), "height stops after 18", "%.2f / %.2f" % [s25, s60])
	var head: Node3D = model.get("head")
	_check(head != null, "character head exists")
	if head != null:
		model.set_age(18.0)
		var head18: float = head.scale.y
		model.set_age(40.0)
		var head40: float = head.scale.y
		_check(is_equal_approx(head18, 1.0) and is_equal_approx(head40, head18), "head proportions settle by 18", "%.2f / %.2f" % [head18, head40])

	_player.set("current_age", 10.0)
	_player.call("refresh_age_visuals")
	var cap10: float = (_player.get_node("CollisionShape3D").shape as CapsuleShape3D).height
	_player.set("current_age", 18.0)
	_player.call("refresh_age_visuals")
	var cap18: float = (_player.get_node("CollisionShape3D").shape as CapsuleShape3D).height
	var eye18: float = (_player.get_node("CameraPivot") as Node3D).position.y
	_player.set("current_age", 25.0)
	_player.call("refresh_age_visuals")
	var cap25: float = (_player.get_node("CollisionShape3D").shape as CapsuleShape3D).height
	var eye25: float = (_player.get_node("CameraPivot") as Node3D).position.y
	_check(cap18 > cap10, "collision grows with the child", "%.2f -> %.2f" % [cap10, cap18])
	_check(is_equal_approx(cap25, cap18) and is_equal_approx(eye25, eye18), "collision and eye height stop at 18", "%.2f / %.2f" % [cap25, eye25])
	_player.set("current_age", Constants.STARTING_AGE)
	_player.call("refresh_age_visuals")

func _check_realm() -> void:
	var realm: Node3D = _main.get_node("CultivationRealm")
	_check(realm != null, "cultivation realm node exists")
	if realm == null:
		return
	_check(not bool(realm.get("_built")), "peaks are not built before first use")
	_check(realm.get_node_or_null("ImmortalPeaks") == null, "no peak geometry exists at boot")
	realm.call("_ensure_built")
	var peak: Node3D = realm.get_node_or_null("ImmortalPeaks")
	_check(peak != null, "peaks build on first use")
	if peak == null:
		return
	_check(not peak.visible and peak.process_mode == Node.PROCESS_MODE_DISABLED, "built peaks stay hidden while unused")
	realm.call("_enter_realm", _player)
	_check(peak.visible and peak.process_mode == Node.PROCESS_MODE_INHERIT, "entering renders and simulates the peaks")
	var cm: Node = GameManager.chunk_manager
	_check(cm != null and not bool(cm.get("streaming_enabled")), "mortal streaming pauses during the visit")
	realm.call("_leave_realm", _player)
	_check(not peak.visible and peak.process_mode == Node.PROCESS_MODE_DISABLED, "leaving hides and freezes the peaks")
	_check(cm != null and bool(cm.get("streaming_enabled")), "mortal streaming resumes after the visit")
	realm.call("_enter_realm", _player)
	_player.global_position = GameManager.spawn_position(2.0)
	await get_tree().create_timer(1.4).timeout
	_check(not bool(realm.get("_player_in_realm")), "stray teleport out ends the visit")
	_check(not peak.visible and peak.process_mode == Node.PROCESS_MODE_DISABLED, "stray teleport out hides the peaks again")
	_check(cm != null and bool(cm.get("streaming_enabled")), "stray teleport out restores streaming")

func _check_dungeon() -> void:
	var dungeon: Node3D = _main.get_node("DungeonSystem")
	_check(dungeon != null, "dungeon system node exists")
	if dungeon == null:
		return
	var rooms: Dictionary = dungeon.get("_rooms")
	_check(rooms.is_empty(), "no dungeon floors exist at boot")
	var room: Node3D = dungeon.call("_ensure_room", 0)
	_check(not room.visible and room.process_mode == Node.PROCESS_MODE_DISABLED, "a new floor starts hidden and idle")
	dungeon.call("_show_floor", 0)
	_check(room.visible and room.process_mode == Node.PROCESS_MODE_INHERIT, "a visited floor renders and simulates")
	var entrance: Node3D = dungeon.get("_entrance")
	var destination: Vector3 = entrance.global_position + Vector3(0, 0.4, 3) if entrance else GameManager.spawn_position(2.0)
	dungeon.call("receive_dungeon_travel", -1, destination, {})
	_check(not bool(dungeon.get("inside")), "leaving clears the active dungeon visit")
	var all_idle := true
	var floor_count := 0
	for key in rooms.keys():
		var cached: Node3D = rooms[key]
		if not is_instance_valid(cached):
			continue
		floor_count += 1
		if cached.visible or cached.process_mode != Node.PROCESS_MODE_DISABLED:
			all_idle = false
	_check(floor_count > 0 and all_idle, "unused floors stop rendering and simulating", "%d floors" % floor_count)
