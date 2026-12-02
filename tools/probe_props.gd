extends Node

# Development probe: verifies the village props carry working E-prompts and that
# using them changes state (cooldowns, item grants, resting) without errors.

var _t := 0.0
var _wait := 0.0
var _step := 0
var _props: Array = []
var _fails: Array = []
var _dummy: Node3D = null
var _hay_before: int = 0
var _rest_bench: Node = null

func _check(label: String, ok: bool) -> void:
	print("PROP_CHECK %s: %s" % [label, "PASS" if ok else "FAIL"])
	if not ok:
		_fails.append(label)

func _first(kind: String) -> Node:
	for p in _props:
		if str(p.get("kind")) == kind:
			return p
	return null

func _ready() -> void:
	var main := (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	_wait = 5.0

func _process(delta: float) -> void:
	_t += delta
	if _t < _wait:
		return
	match _step:
		0:
			var counts: Dictionary = {}
			for n in get_tree().get_nodes_in_group("interactable"):
				var scr: Script = n.get_script()
				if scr != null and str(scr.resource_path).ends_with("prop_interaction.gd"):
					_props.append(n)
					var k: String = str(n.get("kind"))
					counts[k] = int(counts.get(k, 0)) + 1
			print("PROP_KINDS: %s" % str(counts))
			var required: Dictionary = {
				"well": 1, "fountain": 1, "notice_board": 1, "signpost": 2, "bench": 4,
				"cart": 2, "cart_empty": 1, "woodpile": 2, "laundry": 2, "trough": 2,
				"planter": 4, "sacks": 3, "barrel": 4, "crate": 3, "hay": 5,
				"scarecrow": 1, "arch": 1, "stall": 3,
			}
			for k in required:
				_check("has %s x%d" % [k, int(required[k])], int(counts.get(k, 0)) >= int(required[k]))
			var all_prompts := true
			for p in _props:
				if str(p.get_prompt()).strip_edges().is_empty():
					all_prompts = false
			_check("every prop has a prompt", all_prompts and _props.size() > 0)
			_step = 1
			_wait = _t + 0.2
		1:
			var well: Node = _first("well")
			_check("well interactable", well != null and well.can_interact())
			if well != null:
				well.interact(null)
				_check("well goes on cooldown", float(well.get("_cooldown")) > 0.0)
			var board: Node = _first("notice_board")
			_check("board prompt names the board", board != null and str(board.get_prompt()).begins_with("Read the Notice"))
			if board != null:
				board.interact(null)
				_check("board goes on cooldown", float(board.get("_cooldown")) > 0.0)
			var hay: Node = _first("hay")
			_hay_before = PlayerData.count_item("hay")
			if hay != null:
				hay.interact(null)
			_check("hay bale grants hay", PlayerData.count_item("hay") == _hay_before + 1)
			var scare: Node = _first("scarecrow")
			_check("scarecrow has an inspect prompt", scare != null and str(scare.get_prompt()).begins_with("Inspect"))
			if scare != null:
				scare.interact(null)
			var arch: Node = _first("arch")
			_check("arch reads ELYNDOR", arch != null and str(arch.get_prompt()).begins_with("Read the Carved"))
			_rest_bench = _first("bench")
			_dummy = Node3D.new()
			add_child(_dummy)
			if _rest_bench != null:
				_dummy.global_position = _rest_bench.global_position + Vector3(0.4, 0.0, 0.0)
				_rest_bench.interact(_dummy)
				_check("bench starts resting", not _rest_bench.can_interact())
			_step = 2
			_wait = _t + 7.0
		2:
			_check("bench rest ends and is usable again", _rest_bench != null and _rest_bench.can_interact())
			print("PROP_RESULT failures=%d" % _fails.size())
			get_tree().quit()
