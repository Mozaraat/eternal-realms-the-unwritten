extends Node

# Development probe: emotions, willpower and free choice for NPCs and monsters.
const WorldTeardown := preload("res://tools/world_teardown.gd")

var _checks := 0
var _failures := 0
var _main: Node3D

func _ready() -> void:
	_main = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	add_child(_main)
	await get_tree().create_timer(4.0).timeout
	await _run()

func _check(ok: bool, label: String, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_failures += 1
	print("PROBE_PSYCHE %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " - " + detail)])

func _avg(archetype: String, field: String, n: int = 40) -> float:
	var total := 0.0
	for i in range(n):
		total += float(Psyche.create("%s_%d" % [archetype, i], archetype).get(field))
	return total / float(n)

func _run() -> void:
	# --- temperament: individuals and archetypes ---
	var wolves := {}
	for i in range(30):
		wolves[snappedf(Psyche.create("wolf_%d" % i, "predator").bravery, 0.001)] = true
	_check(wolves.size() >= 25, "every wolf has its own temperament", str(wolves.size()))
	_check(_avg("guard", "bravery") > _avg("civilian", "bravery") + 0.25, "guards are braver than villagers")
	_check(_avg("child", "resolve") < _avg("elder", "resolve") - 0.4, "children have less willpower than elders")
	_check(_avg("predator", "aggression") > _avg("herd", "aggression") + 0.3, "predators are more aggressive than herd animals")

	# --- emotions respond and fade ---
	var p := Psyche.create("probe_a", "beast")
	p.on_hurt(0.3, 0.6)
	_check(p.fear > 0.1 and p.anger > 0.1, "being hurt raises fear and anger", "fear=%.2f anger=%.2f" % [p.fear, p.anger])
	var fear_before := p.fear
	p.tick(6.0, true)
	_check(p.fear < fear_before, "fear fades once things are calm")
	var q := Psyche.create("probe_b", "civilian")
	q.on_kindness(0.3)
	_check(q.joy > 0.3 and q.trust_player > 0.5, "kindness lifts joy and trust")
	q.on_ally_died()
	_check(q.sadness > 0.1 and q.fear > 0.05, "a death nearby brings grief and fear")

	# --- nerve, willpower and breaking ---
	var fled := 0
	var held_healthy := 0
	for i in range(40):
		var m := Psyche.create("nerve_%d" % i, "beast")
		m.on_hurt(0.55, 0.2)
		if m.should_flee(0.2):
			fled += 1
		var h := Psyche.create("nerve_h_%d" % i, "beast")
		h.on_hurt(0.04, 0.95)
		if not h.should_flee(0.95):
			held_healthy += 1
	_check(fled >= 28, "most badly wounded beasts lose their nerve", "%d/40" % fled)
	_check(held_healthy >= 38, "healthy beasts hold their ground", "%d/40" % held_healthy)
	var boss := Psyche.create("big_boss", "boss")
	boss.on_hurt(0.5, 0.3)
	_check(not boss.should_flee(0.3), "a boss does not break")
	var weak := Psyche.create("weak_one", "child")
	for i in range(6):
		weak.on_hurt(0.3, 0.4)
	weak.tick(0.5, false)
	_check(weak.is_broken() and weak.should_flee(0.9), "sustained pressure can break willpower outright")
	var recovery := weak.will
	for i in range(80):
		weak.tick(1.0, true)
	_check(weak.will > recovery and not weak.is_broken(), "willpower recovers with rest")

	# --- free will: same situation, different individuals decide differently ---
	var outcomes := {}
	for i in range(120):
		var f := Psyche.create("free_%d" % i, "civilian")
		f.fear = 0.45
		var pick: String = f.choose({"flee": 0.0, "hold": 0.0})
		outcomes[pick] = int(outcomes.get(pick, 0)) + 1
	_check(outcomes.size() == 2, "identical danger, different choices", str(outcomes))
	var routine := 0
	var rested := 0
	for i in range(120):
		var g := Psyche.create("grief_%d" % i, "civilian")
		g.sadness = 0.7
		if g.choose({"follow_routine": 0.0, "rest": -0.1}) == "rest":
			rested += 1
		else:
			routine += 1
	_check(rested > 20 and routine > 5, "grief sometimes overrides duty, sometimes not", "rest=%d routine=%d" % [rested, routine])

	# --- monsters in the world ---
	var wolf_flee := 0
	var wolves_made: Array = []
	for i in range(12):
		var mon: Monster = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
		mon.monster_id = "spore_moth"
		mon.position = Vector3(3000 + i * 4, 40.0, 3000)
		_main.add_child(mon)
		wolves_made.append(mon)
	await get_tree().process_frame
	var all_have := true
	for mon in wolves_made:
		if mon.psyche == null:
			all_have = false
	_check(all_have, "every monster is born with a psyche")
	for mon in wolves_made:
		mon.health.current_health = mon.health.max_health * 0.2
		if bool(mon.call("_react_to_hurt", mon.health.max_health * 0.45)):
			wolf_flee += 1
			if mon.state != Monster.State.RETREAT:
				_check(false, "a creature that loses its nerve retreats")
	_check(wolf_flee >= 7, "wounded beasts break and run", "%d/12" % wolf_flee)
	var runner: Monster = null
	for mon in wolves_made:
		if mon.state == Monster.State.RETREAT:
			runner = mon
			break
	_check(runner != null and runner._emote_label != null and runner._emote_label.visible, "a frightened monster shows it")

	# A kill rattles its neighbours.
	var a: Monster = wolves_made[0]
	var b: Monster = wolves_made[1]
	var fear_b := b.psyche.fear
	a.call("_notify_allies_of_death")
	_check(b.psyche.fear > fear_b and b.psyche.sadness > 0.0, "monsters react to a companion dying")

	var wolf_bold := 0
	for i in range(30):
		var wolf_mind := Psyche.create("wolf_bold_%d" % i, "predator")
		wolf_mind.on_hurt(0.45, 0.2)
		var moth_mind := Psyche.create("moth_bold_%d" % i, "beast")
		moth_mind.on_hurt(0.45, 0.2)
		if not wolf_mind.should_flee(0.2) and moth_mind.should_flee(0.2):
			wolf_bold += 1
	_check(wolf_bold >= 5, "wolves fight on where gentler beasts flee", "%d/30" % wolf_bold)

	var boss_mon: Monster = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
	boss_mon.monster_id = "boss_ash_duke"
	boss_mon.is_boss = true
	boss_mon.position = Vector3(3100, 40.0, 3000)
	_main.add_child(boss_mon)
	await get_tree().process_frame
	boss_mon.health.current_health = boss_mon.health.max_health * 0.1
	_check(not bool(boss_mon.call("_react_to_hurt", boss_mon.health.max_health * 0.5)), "bosses never lose their nerve")
	var rage := Psyche.create("rager", "beast")
	rage.anger = 1.0
	_check(rage.rage_speed() > 1.05, "fury makes monsters faster", "%.2f" % rage.rage_speed())

	# --- NPCs in the world ---
	var threat := Node3D.new()
	threat.position = Vector3(3000, 40.0, 3008)
	_main.add_child(threat)
	var civ_flee := 0
	var guard_flee := 0
	var civs: Array = []
	var guards: Array = []
	for i in range(16):
		var c: Node3D = (load("res://scenes/npc.tscn") as PackedScene).instantiate()
		c.npc_name = "ProbeCivilian%d" % i
		c.role = "farmer"
		c.position = Vector3(3000, 40.0, 3000 + i * 0.01)
		_main.add_child(c)
		civs.append(c)
		var gd: Node3D = (load("res://scenes/npc.tscn") as PackedScene).instantiate()
		gd.npc_name = "ProbeGuard%d" % i
		gd.role = "guard"
		gd.combat_profession = true
		gd.position = Vector3(3000, 40.0, 3000 + i * 0.01)
		_main.add_child(gd)
		guards.append(gd)
	await get_tree().process_frame
	for c in civs:
		threat.global_position = c.global_position + Vector3(0, 0, 8)
		c.call("_decide_threat_response", threat)
		if c.will_state == c.WillState.FLEE:
			civ_flee += 1
	for gd in guards:
		threat.global_position = gd.global_position + Vector3(0, 0, 8)
		gd.call("_decide_threat_response", threat)
		if gd.will_state == gd.WillState.FLEE:
			guard_flee += 1
	_check(civ_flee >= 8 and civ_flee < 16, "most villagers run from a monster, a few stand firm", "%d/16" % civ_flee)
	_check(guard_flee <= 4, "guards mostly face a monster", "%d/16" % guard_flee)
	_check(civs[0].psyche != null and guards[0].psyche.bravery > civs[0].psyche.bravery - 0.4, "NPCs have their own psyche")
	var villager: Node3D = civs[0]
	villager.psyche.sadness = 0.6
	var shaped := {}
	for i in range(60):
		shaped[villager.call("_emotion_shaped_state", "WANDER")] = true
	_check(shaped.has("REST"), "grief can pull a villager off their routine", str(shaped.keys()))

	print("PROBE_PSYCHE RESULT checks=%d failures=%d" % [_checks, _failures])
	await WorldTeardown.drain(get_tree(), _main)
	get_tree().quit(1 if _failures > 0 else 0)
