extends Node

# Development probe: sprinting must break stealth exactly once, and stealth
# cannot be re-entered while sprinting.

var _t := 0.0
var _wait := 0.0
var _step := 0
var _fails: Array = []
var _player: Player = null
var _break_toasts := 0

func _check(label: String, ok: bool) -> void:
	print("STEALTH_CHECK %s: %s" % [label, "PASS" if ok else "FAIL"])
	if not ok:
		_fails.append(label)

func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	_wait = 5.0

func _on_toast(text: String, _kind: String) -> void:
	if text.contains("break cover"):
		_break_toasts += 1
		print("STEALTH_BREAK_TOAST n=%d" % _break_toasts)

func _set_shift(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_SHIFT
	ev.keycode = KEY_SHIFT
	ev.pressed = down
	Input.parse_input_event(ev)

func _process(delta: float) -> void:
	_t += delta
	if _t < _wait:
		return
	match _step:
		0:
			_player = get_tree().get_first_node_in_group("player") as Player
			if _player == null:
				_check("player found", false)
				print("STEALTH_RESULT failures=%d" % _fails.size())
				get_tree().quit()
				return
			EventBus.toast.connect(_on_toast)
			_player.call("_toggle_stealth")
			_check("stealth can be entered when standing", bool(_player.is_stealthed))
			Input.action_press("move_forward")
			_set_shift(true)
			_wait = _t + 1.0
			_step = 1
		1:
			print("STEALTH_RUN running=%s stealthed=%s breaks=%d" % [_player.is_running, _player.is_stealthed, _break_toasts])
			_check("sprinting registers", _player.is_running)
			_check("sprinting breaks stealth", not _player.is_stealthed)
			_check("break cover reported once", _break_toasts == 1)
			_wait = _t + 0.5
			_step = 2
		2:
			_check("break cover does not repeat while still sprinting", _break_toasts == 1)
			_player.call("_toggle_stealth")
			_check("cannot enter stealth while sprinting", not _player.is_stealthed)
			_set_shift(false)
			Input.action_release("move_forward")
			_wait = _t + 0.5
			_step = 3
		3:
			_player.call("_toggle_stealth")
			_check("stealth works again after stopping", bool(_player.is_stealthed))
			_check("no erroneous break cover after stopping", _break_toasts == 1)
			print("STEALTH_RESULT failures=%d" % _fails.size())
			get_tree().quit()
