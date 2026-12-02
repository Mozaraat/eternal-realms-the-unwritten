extends Node

# Development probe: school entry terms are enforced through fees, feeder
# recommendations and special cases, and surfaced in the Skills tab.

var _t := 0.0
var _stage := 0
var _checks := 0
var _failures := 0
var _main: Node3D

func _ready() -> void:
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1280, 720)
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_ENTRY %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " — " + detail)])

func _process(delta: float) -> void:
	_t += delta
	if _stage == 0 and _t >= 4.0:
		_stage = 1
		_run_checks()
	elif _stage == 1 and _t >= 4.5:
		_stage = 2
		_run_ui_check()
		_finish()

func _drain_gold() -> void:
	if PlayerData.gold > 0:
		PlayerData.spend_gold(PlayerData.gold)

func _run_checks() -> void:
	var player: Player = GameManager.player
	if player == null:
		_check(false, "player present")
		return
	player.current_age = 12.0
	player.skills.reset()
	SchoolSystem.reset()
	_drain_gold()

	_check(not SchoolSystem.school_entry("house_of_blade").is_empty(), "House of the Blade publishes entry terms")
	_check(not bool(SchoolSystem.entry_status("house_of_blade").get("ok", true)), "broke player without merit is refused")
	PlayerData.add_gold(25)
	var paid_status: Dictionary = SchoolSystem.entry_status("house_of_blade")
	_check(str(paid_status.get("route", "")) == "fee", "25g opens the paid tuition route", "route=%s" % str(paid_status.get("route", "")))
	var gold_before: int = PlayerData.gold
	var paid_ok: bool = SchoolSystem.enroll("house_of_blade")
	_check(paid_ok, "paying tuition enrols the student")
	_check(PlayerData.gold == gold_before - 25, "tuition is deducted once", "%d -> %d" % [gold_before, PlayerData.gold])
	_check(SchoolSystem.is_enrolled("house_of_blade"), "paid enrolment is recorded")

	SchoolSystem.reset()
	_check(SchoolSystem.enroll("elyndor_common"), "common school remains open to all")
	var learned_a: bool = SchoolSystem.learn("elyndor_common", "exploration")
	var learned_b: bool = SchoolSystem.learn("elyndor_common", "wisdom")
	_check(learned_a and learned_b, "common school lessons complete", "lessons=%d" % SchoolSystem._total_lessons())
	var rec_status: Dictionary = SchoolSystem.entry_status("house_of_blade")
	_check(str(rec_status.get("route", "")) == "recommendation", "two common lessons earn a recommendation", "route=%s" % str(rec_status.get("route", "")))
	_drain_gold()
	_check(SchoolSystem.enroll("house_of_blade"), "recommended student enrols without tuition")
	_check(PlayerData.gold == 0, "recommendation route costs no gold")

	SchoolSystem.reset()
	_drain_gold()
	PlayerData.add_item("wolf_pelt", 1)
	var hunt_status: Dictionary = SchoolSystem.entry_status("rangers_lodge")
	_check(str(hunt_status.get("route", "")) == "special", "a wolf pelt proves merit for the Ranger's Lodge", "route=%s" % str(hunt_status.get("route", "")))
	_check(SchoolSystem.enroll("rangers_lodge"), "special-case student is admitted")
	PlayerData.remove_item("wolf_pelt", 1)

	SchoolSystem.reset()
	player.current_age = 11.0
	_check(not SchoolSystem.enroll("aurelian_university"), "university still refuses students below age 12")
	player.current_age = 12.0
	_drain_gold()
	PlayerData.add_gold(350)
	var uni_status: Dictionary = SchoolSystem.entry_status("aurelian_university")
	_check(str(uni_status.get("route", "")) == "fee", "university accepts the 350g tuition route", "route=%s" % str(uni_status.get("route", "")))
	_check(SchoolSystem.enroll("aurelian_university"), "tuition admits a university student")
	_check(PlayerData.gold == 0, "university fee is deducted", "gold=%d" % PlayerData.gold)

func _run_ui_check() -> void:
	SchoolSystem.reset()
	var menu: GameMenu = get_tree().get_first_node_in_group("game_menu") as GameMenu
	if menu == null:
		_check(false, "game menu present")
		return
	menu.open_tab(GameMenu.Tab.SKILLS)
	var blob := _control_blob(menu)
	_check(blob.contains("Entry:"), "Skills tab lists school entry terms")
	_check(blob.contains("25g fee"), "entry terms show the gold fee")
	_check(blob.contains("recommendation"), "entry terms show the recommendation route")

func _control_blob(node: Node) -> String:
	var out := ""
	if node is Label or node is Button or node is RichTextLabel:
		out += str(node.get("text")) + "\n"
	for child in node.get_children():
		out += _control_blob(child)
	return out

func _finish() -> void:
	print("PROBE_ENTRY RESULT checks=%d failures=%d" % [_checks, _failures])
	get_tree().quit(0 if _failures == 0 else 1)
