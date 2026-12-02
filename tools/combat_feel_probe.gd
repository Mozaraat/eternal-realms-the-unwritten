extends Node

# Live-world checks for combat feel and honest key hints:
#   1. menu shortcuts are read from InputMap (no "Skills · K" style lies),
#   2. dodge, guard and parry actually prevent the shove,
#   3. unprotected hits become a short stumble scaled by poise,
#   4. the model raises a guard pose and recoils from a hit.

var _checks := 0
var _failures := 0
var _main: Node3D
var _player: Node
var _model: Node

func _ready() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await get_tree().create_timer(3.0).timeout
	_check_hints()
	_check_knockback()
	await _check_stances()
	print("COMBAT_PROBE checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("COMBAT_PROBE %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _check_hints() -> void:
	_check(UIKit.binding_text("menu_skills") == "Tab", "skills hint comes from its binding", UIKit.binding_text("menu_skills"))
	_check(UIKit.binding_text("menu_titles") == "U", "titles hint comes from its binding", UIKit.binding_text("menu_titles"))
	_check(UIKit.binding_text("attack") == "LMB/K", "attack hint lists mouse and key", UIKit.binding_text("attack"))
	_check(UIKit.binding_text("kick") == "Shift+F", "kick hint lists its modifier", UIKit.binding_text("kick"))
	_check(UIKit.binding_text("guard") == "RMB", "guard hint lists the right button", UIKit.binding_text("guard"))
	var menu: Node = get_tree().get_first_node_in_group("game_menu")
	_check(menu != null, "game menu exists")
	if menu == null:
		return
	var texts: Array = []
	for button in menu.get("_tab_buttons"):
		texts.append((button as Button).text)
	_check("Skills · Tab" in texts, "menu tab shows the real skills key", str(texts))
	_check("Titles · U" in texts, "menu tab shows the real titles key", str(texts))
	_check(not ("Skills · K" in texts) and not ("Titles · T" in texts), "old mismatched shortcuts are gone")

func _reset_hit_state() -> void:
	_player.set("guarding", false)
	_player.set("_guard_time", 0.0)
	_player.set("_invuln", 0.0)
	_player.set("_dodge_window", 0.0)
	_player.set("_kb", Vector3.ZERO)
	_player.set("_stagger_t", 0.0)
	_player.set("_last_hit_outcome", "hit")
	_player.set("guard_stamina", _player.call("guard_stamina_max"))

func _hit(amount: float, impulse: float) -> float:
	_player.call("take_damage", amount, null)
	_player.call("apply_knockback", Vector3(impulse, 0.0, 0.0))
	return (_player.get("_kb") as Vector3).length()

func _check_knockback() -> void:
	_player = GameManager.player
	_check(_player != null, "player exists")
	if _player == null:
		return
	_model = _player.get_node_or_null("Model")
	_check(_model != null, "player model exists")

	# A perfect guard turns the blow aside completely.
	_reset_hit_state()
	_player.set("guarding", true)
	_player.set("_guard_time", 0.0)
	var parried := _hit(4.0, 8.0)
	_check(parried <= 0.5, "perfect guard holds footing", "%.2f" % parried)

	# An ordinary guard skids a little instead of launching the player.
	_reset_hit_state()
	_player.set("guarding", true)
	_player.set("_guard_time", 1.0)
	var guarded := _hit(4.0, 8.0)
	_check(guarded > 0.5 and guarded < 3.0, "ordinary guard braces against the shove", "%.2f" % guarded)

	# A dodge is an evade: no damage, no shove.
	_reset_hit_state()
	_player.set("_invuln", 0.3)
	_player.set("_dodge_window", 0.3)
	var evaded := _hit(4.0, 8.0)
	_check(evaded == 0.0, "dodged hit pushes nothing", "%.2f" % evaded)

	# An unguarded hit stumbles but is scaled by poise and shorter than the raw impulse.
	_reset_hit_state()
	var open_hit := _hit(4.0, 8.0)
	_check(open_hit > 0.5 and open_hit < 7.9, "open hit is poise-scaled", "%.2f" % open_hit)
	var recoiling: bool = _model != null and float(_model.get("_recoil_t")) >= 0.0
	_check(recoiling, "open hit plays the recoil pose")

	# A second hit while off balance must not stack into a pinball.
	_player.set("_invuln", 0.0)
	_player.set("_dodge_window", 0.0)
	var second := _hit(4.0, 8.0)
	_check(second < open_hit * 0.8, "staggered hits do not stack shoves", "%.2f vs %.2f" % [second, open_hit])
	_reset_hit_state()

func _check_stances() -> void:
	if _model == null:
		return
	# The player's physics poll writes the guard stance every frame; pause it so
	# the probe can inspect the animation blend directly.
	_player.set_physics_process(false)
	_model.call("set_guard_stance", true)
	await get_tree().create_timer(0.3).timeout
	var raised := float(_model.get("_guard_pose"))
	_check(raised > 0.6, "guard stance blends in", "%.2f" % raised)
	_model.call("set_guard_stance", false)
	await get_tree().create_timer(0.4).timeout
	var lowered := float(_model.get("_guard_pose"))
	_check(lowered < 0.3, "guard stance releases", "%.2f" % lowered)
	_player.set_physics_process(true)
	await get_tree().create_timer(0.4).timeout
	_check(float(_model.get("_recoil_t")) < 0.0, "recoil pose finishes")
