extends Node

# Temporary diagnostic: frame-time distribution and physics catch-up rate for the
# real world scene, optionally with one autoload's processing disabled.

var _main: Node3D
var _t := 0.0
var _deltas: Array[float] = []
var _proc := 0.0
var _phys := 0.0
var _samples := 0
var _phys_frames_start := 0
var _measuring := false
var _m_t := 0.0
var _audit_process := false
var _audited := false
var _disable_script := ""
var _script_disabled := false
var _last_usec := 0
var _no_physics := false
var _physics_off := false
var _disable_all_physics := false
var _all_physics_off := false
var _disable_idle_at_start := false
var _disable_child_late := ""
var _zero_collision := false
var _zero_static := false
var _last_phys_usec := 0
var _phys_gap_ms := 0.0
var _phys_gap_n := 0
var _drained_frames := 0

func _ready() -> void:
	var target := ""
	var group := ""
	var disable_autoloads := false
	var disable_all_nodes := false
	var audit_process := false
	var disable_script := ""
	var disable_child := ""
	var disable_child_late := ""
	var no_physics := false
	var disable_all_physics := false
	var disable_idle_at_start := false
	var zero_collision := false
	var zero_static := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--disable="):
			target = arg.substr(10)
		elif arg.begins_with("--disable_group="):
			group = arg.substr(16)
		elif arg == "--disable_autoloads":
			disable_autoloads = true
		elif arg == "--disable_all_nodes":
			disable_all_nodes = true
		elif arg == "--audit_process":
			audit_process = true
		elif arg.begins_with("--disable_script="):
			disable_script = arg.substr(17)
		elif arg.begins_with("--disable_child="):
			disable_child = arg.substr(16)
		elif arg.begins_with("--disable_child_late="):
			disable_child_late = arg.substr(21)
		elif arg == "--no_physics_server":
			no_physics = true
		elif arg == "--disable_all_physics":
			disable_all_physics = true
		elif arg == "--disable_idle_at_start":
			disable_idle_at_start = true
		elif arg == "--zero_collision":
			zero_collision = true
		elif arg == "--zero_static":
			zero_static = true
	_audit_process = audit_process
	_disable_script = disable_script
	_no_physics = no_physics
	_disable_all_physics = disable_all_physics
	_disable_idle_at_start = disable_idle_at_start
	_disable_child_late = disable_child_late
	_zero_collision = zero_collision
	_zero_static = zero_static
	_main = load("res://scenes/main.tscn").instantiate()
	add_child(_main)
	if disable_child != "":
		var disabled_children := 0
		for child_name in disable_child.split(","):
			var child := _main.get_node_or_null(child_name.strip_edges())
			if child == null:
				print("DIAG missing_child %s" % child_name)
				continue
			var cstack: Array[Node] = [child]
			while not cstack.is_empty():
				var cnode: Node = cstack.pop_back()
				cnode.set_process(false)
				cnode.set_physics_process(false)
				disabled_children += 1
				for c in cnode.get_children():
					cstack.append(c)
		print("DIAG disabled_children=%s nodes=%d" % [disable_child, disabled_children])
	if disable_all_nodes:
		var count := 0
		var stack: Array[Node] = [_main]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			node.set_process(false)
			node.set_physics_process(false)
			count += 1
			for c in node.get_children():
				stack.append(c)
		print("DIAG disabled_nodes=%d" % count)
	if disable_autoloads:
		var keep := ["GameManager", "EventBus", "PlayerData", "MMORPGNetwork", "WorldDeploymentGuard", "MMORPGWorldState"]
		var disabled := 0
		for child in get_node("/root").get_children():
			if child == self or child.name in keep:
				continue
			if child.get_script() != null:
				child.set_process(false)
				child.set_physics_process(false)
				disabled += 1
		print("DIAG disabled_autoloads=%d" % disabled)
	if group != "":
		var members := get_tree().get_nodes_in_group(group)
		for member in members:
			member.set_physics_process(false)
			member.set_process(false)
		print("DIAG disabled_group %s count=%d" % [group, members.size()])
	if target != "":
		var node := get_node_or_null("/root/" + target)
		if node != null:
			node.set_process(false)
			node.set_physics_process(false)
			print("DIAG disabled %s" % target)
		else:
			print("DIAG missing %s" % target)

func _physics_process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	if _measuring and _last_phys_usec > 0:
		_phys_gap_ms += float(now_usec - _last_phys_usec) / 1000.0
		_phys_gap_n += 1
	_last_phys_usec = now_usec

func _process(_delta: float) -> void:
	var now_usec := Time.get_ticks_usec()
	var delta := _delta
	if _last_usec > 0:
		delta = float(now_usec - _last_usec) / 1000000.0
	_last_usec = now_usec
	_t += delta
	if _audit_process:
		if not _audited and _t > 28.0:
			_audited = true
			_audit()
		return
	if _no_physics and not _physics_off and _t > 15.0:
		_physics_off = true
		PhysicsServer3D.set_active(false)
		print("DIAG physics_server_off")
	if _disable_all_physics and not _all_physics_off and _t > 15.0:
		_all_physics_off = true
		var pcount := 0
		var pstack: Array[Node] = [_main]
		while not pstack.is_empty():
			var pnode: Node = pstack.pop_back()
			if pnode.is_physics_processing():
				pnode.set_physics_process(false)
				pcount += 1
			for pc in pnode.get_children():
				pstack.append(pc)
		print("DIAG physics_scripts_off=%d" % pcount)
	if _disable_script != "" and not _script_disabled and _t > 15.0:
		_script_disabled = true
		var disabled := 0
		var stack: Array[Node] = [_main]
		while not stack.is_empty():
			var node: Node = stack.pop_back()
			var script: Script = node.get_script()
			if script != null and script.resource_path == _disable_script:
				node.set_process(false)
				node.set_physics_process(false)
				disabled += 1
			for c in node.get_children():
				stack.append(c)
		print("DIAG disabled_script=%s count=%d" % [_disable_script, disabled])
	if not _measuring:
		var manager := get_tree().get_first_node_in_group("chunk_manager")
		var drained: bool = manager == null or manager._building.is_empty()
		if drained:
			_drained_frames += 1
		else:
			_drained_frames = 0
		if _drained_frames >= 40:
			if _zero_collision:
				var zcount := 0
				var zstack: Array[Node] = [_main]
				while not zstack.is_empty():
					var znode: Node = zstack.pop_back()
					if znode is CharacterBody3D:
						(znode as CharacterBody3D).collision_layer = 0
						(znode as CharacterBody3D).collision_mask = 0
						zcount += 1
					for zc in znode.get_children():
						zstack.append(zc)
				print("DIAG zero_collision=%d" % zcount)
			if _zero_static:
				var scount := 0
				var sstack: Array[Node] = [_main]
				while not sstack.is_empty():
					var snode: Node = sstack.pop_back()
					if snode is StaticBody3D:
						(snode as StaticBody3D).collision_layer = 0
						scount += 1
					for sc in snode.get_children():
						sstack.append(sc)
				print("DIAG zero_static=%d" % scount)
			if _disable_idle_at_start:
				var icount := 0
				var istack: Array[Node] = [_main]
				while not istack.is_empty():
					var inode: Node = istack.pop_back()
					if inode.is_processing():
						inode.set_process(false)
						icount += 1
					for ic in inode.get_children():
						istack.append(ic)
				print("DIAG idle_scripts_off=%d" % icount)
			if _disable_child_late != "":
				var lcount := 0
				for lname in _disable_child_late.split(","):
					var lchild := _main.get_node_or_null(lname.strip_edges())
					if lchild == null:
						continue
					var lstack: Array[Node] = [lchild]
					while not lstack.is_empty():
						var lnode: Node = lstack.pop_back()
						lnode.set_process(false)
						lnode.set_physics_process(false)
						lcount += 1
						for lc in lnode.get_children():
							lstack.append(lc)
				print("DIAG late_children_off=%d" % lcount)
			_measuring = true
			_deltas.clear()
			_phys_frames_start = Engine.get_physics_frames()
			_phys_gap_ms = 0.0
			_phys_gap_n = 0
			print("DIAG measuring")
		elif _t > 150.0:
			print("DIAG timeout drained_frames=%d" % _drained_frames)
			get_tree().quit(1)
		return
	_deltas.append(delta)
	_proc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
	_phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
	_samples += 1
	_m_t += delta
	if _m_t >= 10.0:
		var sorted := _deltas.duplicate()
		sorted.sort()
		var total := 0.0
		var slow := 0
		for d in _deltas:
			total += d
			if d > 0.05:
				slow += 1
		var ticks := Engine.get_physics_frames() - _phys_frames_start
		print("DIAG frames=%d fps=%.2f avg_ms=%.1f median_ms=%.1f p95_ms=%.1f max_ms=%.1f slow=%d phys_ticks=%d ticks_per_frame=%.2f phys_step_ms=%.2f process_ms=%.2f physics_ms=%.2f" % [
			_samples,
			float(_samples) / maxf(total, 0.001),
			total / maxf(_samples, 1) * 1000.0,
			sorted[int(sorted.size() * 0.5)] * 1000.0,
			sorted[int(sorted.size() * 0.95)] * 1000.0,
			sorted[sorted.size() - 1] * 1000.0,
			slow,
			ticks,
			float(ticks) / maxf(_samples, 1),
			_phys_gap_ms / maxf(_phys_gap_n, 1),
			_proc / maxf(_samples, 1),
			_phys / maxf(_samples, 1),
		])
		get_tree().quit()

func _audit() -> void:
	var counts := {}
	var physics := {}
	var total := 0
	var with_script := 0
	var stack: Array[Node] = [_main]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		total += 1
		var script: Script = node.get_script()
		if script != null:
			with_script += 1
			var path := script.resource_path
			if node.is_processing() or node.is_physics_processing():
				counts[path] = int(counts.get(path, 0)) + 1
			if node.is_physics_processing():
				physics[path] = int(physics.get(path, 0)) + 1
		for c in node.get_children():
			stack.append(c)
	print("DIAG audit nodes=%d scripted=%d processing_scripts=%d physics_scripts=%d" % [total, with_script, counts.size(), physics.size()])
	var pairs: Array = []
	for key in counts.keys():
		pairs.append([int(counts[key]), key])
	pairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in range(mini(20, pairs.size())):
		print("DIAG top %d %s" % [pairs[i][0], pairs[i][1]])
	var ppairs: Array = []
	for key in physics.keys():
		ppairs.append([int(physics[key]), key])
	ppairs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in range(mini(10, ppairs.size())):
		print("DIAG phys %d %s" % [ppairs[i][0], ppairs[i][1]])
	get_tree().quit()
