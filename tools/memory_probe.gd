extends Node

# Development probe: NPCs remember what the player does, form an opinion, show it,
# and keep it across saves and unloads.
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
	print("PROBE_MEMORY %s %s%s" % ["PASS" if ok else "FAIL", label, ("" if detail == "" else " - " + detail)])

func _spawn(npc_name: String, at: Vector3) -> Node3D:
	var npc: Node3D = (load("res://scenes/npc.tscn") as PackedScene).instantiate()
	npc.npc_name = npc_name
	npc.role = "farmer"
	npc.position = at
	_main.add_child(npc)
	return npc

func _run() -> void:
	# --- the mind itself ---
	var p := Psyche.create("memory_unit", "civilian")
	_check(p.attitude() == "neutral", "a stranger starts neutral")
	for i in range(4):
		p.remember_deed("helped", 0.5)
	_check(p.attitude() in ["friendly", "devoted"], "repeated kindness makes a friend", p.attitude())
	var q := Psyche.create("memory_unit_b", "civilian")
	for i in range(4):
		q.remember_deed("attacked_me", -0.6)
	_check(q.attitude() in ["wary", "hostile"], "repeated harm makes an enemy", q.attitude())
	_check(q.trust_player < 0.5 and q.fear > 0.0, "harm costs trust and brings fear")
	var r := Psyche.create("memory_unit_c", "civilian")
	for i in range(30):
		r.remember_deed("x", 0.1)
	_check(r.deeds.size() <= Psyche.MAX_DEEDS, "memory of deeds is bounded", str(r.deeds.size()))
	var copy := Psyche.create("memory_unit_c", "civilian")
	r.sadness = 0.4
	copy.from_dict(r.to_dict())
	_check(is_equal_approx(copy.affection, r.affection) and is_equal_approx(copy.sadness, 0.4) and copy.deeds.size() == r.deeds.size(), "a mind survives a save round-trip")
	copy.from_dict({"fear": 9.0, "grudge": -4.0, "deeds": "nonsense"})
	_check(copy.fear <= 1.0 and copy.grudge >= 0.0 and copy.deeds.is_empty(), "corrupt save data is clamped, not trusted")
	var grudge_before := q.grudge
	q.tick(600.0, true)
	_check(q.grudge < grudge_before, "grudges fade slowly with time")

	# --- the world ---
	var player: Player = GameManager.player
	player.set_physics_process(false)
	var base := Vector3(3000, 40.0, 3000)
	player.global_position = base + Vector3(30, 0, 0)
	LivingWorldSystem.npc_lives["ProbeVictim"] = {"name": "ProbeVictim"}
	var victim := _spawn("ProbeVictim", base)
	var witness := _spawn("ProbeWitness", base + Vector3(5, 0, 0))
	var distant := _spawn("ProbeDistant", base + Vector3(80, 0, 0))
	await get_tree().process_frame
	await get_tree().process_frame
	_check(victim.psyche != null and victim.get_prompt() == "Talk to ProbeVictim", "a stranger gets the plain prompt", victim.get_prompt())

	for i in range(3):
		victim.set_meta("deed_ready_at", 0.0)
		EventBus.entity_damaged.emit(victim, 20.0, player)
	_check(victim.psyche.grudge > 0.3, "attacking a villager earns their grudge", "%.2f" % victim.psyche.grudge)
	_check(witness.psyche.deeds.size() >= 1 and witness.psyche.fear > 0.0 and witness.psyche.grudge > 0.0 and witness.psyche.grudge < victim.psyche.grudge, "a bystander remembers seeing it, and resents it less than the victim", "witness %.2f victim %.2f" % [witness.psyche.grudge, victim.psyche.grudge])
	_check(distant.psyche.deeds.is_empty(), "someone far away did not see it")
	_check(victim.psyche.attitude() in ["wary", "hostile"], "the victim's attitude has turned", victim.psyche.attitude())
	_check(victim.get_prompt().contains("("), "the prompt shows how they feel", victim.get_prompt())
	var hits_before: int = victim.psyche.deeds.size()
	EventBus.entity_damaged.emit(victim, 20.0, player)
	_check(victim.psyche.deeds.size() == hits_before, "rapid hits are counted once, not spammed")
	victim.psyche.grudge = 0.9
	victim.psyche.affection = 0.0
	victim.interact(player)
	_check(victim._talking_to == null, "a hostile villager refuses to talk")

	# Nothing is remembered about hits that did not come from the player.
	var calm := _spawn("ProbeCalm", base + Vector3(0, 0, 12))
	await get_tree().process_frame
	EventBus.entity_damaged.emit(calm, 20.0, witness)
	_check(calm.psyche.deeds.is_empty(), "only the player's deeds are remembered")

	# The real damage path, not just the signal, must reach the memory system.
	var struck := _spawn("ProbeStruck", base + Vector3(0, 0, 4))
	await get_tree().process_frame
	struck.set_meta("deed_ready_at", 0.0)
	struck.take_damage(12.0, player)
	_check(struck.psyche.grudge > 0.0, "a hit that lands on an NPC is remembered", "%.2f" % struck.psyche.grudge)

	# Killing a nearby monster earns thanks.
	player.global_position = base + Vector3(2, 0, 2)
	var foe: Monster = (load("res://scenes/monster.tscn") as PackedScene).instantiate()
	foe.monster_id = "stone_crawler"
	foe.position = base + Vector3(6, 0, 0)
	_main.add_child(foe)
	await get_tree().process_frame
	var thanks_before: float = witness.psyche.affection
	EventBus.entity_died.emit(foe)
	_check(witness.psyche.affection > thanks_before, "defending the village earns gratitude", "%.2f -> %.2f" % [thanks_before, witness.psyche.affection])
	_check(distant.psyche.affection == 0.0, "far-off people owe no thanks")

	# Friends greet you.
	witness.psyche.affection = 0.8
	witness.psyche.grudge = 0.0
	witness._greet_clock = 0.0
	player.global_position = witness.global_position + Vector3(2, 0, 0)
	witness.call("_react_to_player", 0.1)
	_check(witness._bubble != null and witness._bubble.text.to_lower().contains("friend"), "a devoted friend greets you", witness._bubble.text if witness._bubble != null else "")

	# --- persistence across a save and an unload ---
	witness.psyche.sadness = 0.5
	witness.psyche.remember_deed("gift", 0.4)
	var saved_affection: float = witness.psyche.affection
	LivingWorldSystem.npc_lives["ProbeWitness"] = {"name": "ProbeWitness"}
	witness.call("_store_psyche")
	_check((LivingWorldSystem.npc_lives["ProbeWitness"] as Dictionary).has("psyche"), "the mind is written to the life record")
	LivingWorldSystem._save_state()
	var stats_lives: Dictionary = PlayerData.stats.get("npc_lives", {})
	_check(stats_lives.has("ProbeWitness") and (stats_lives["ProbeWitness"] as Dictionary).has("psyche"), "it is part of the saved world")
	witness.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	var reborn := _spawn("ProbeWitness", base + Vector3(5, 0, 0))
	await get_tree().process_frame
	_check(absf(reborn.psyche.affection - saved_affection) < 0.01, "a reloaded NPC still likes you", "%.2f vs %.2f" % [reborn.psyche.affection, saved_affection])
	_check(reborn.psyche.attitude() == "devoted" or reborn.psyche.attitude() == "friendly", "and still treats you as a friend", reborn.psyche.attitude())

	# --- bridge to the established affinity system, gifts and shops ---
	var rep: Node = get_tree().get_first_node_in_group("reputation")
	_check(rep != null, "the reputation system is present")
	if rep != null:
		_check(int(rep.npc_affinity.get("ProbeVictim", 0)) < 0, "attacks lower the established affinity score", str(rep.npc_affinity.get("ProbeVictim", 0)))
		rep.npc_affinity["ProbeOldFriend"] = 80
		var old_friend := _spawn("ProbeOldFriend", base + Vector3(0, 0, -12))
		await get_tree().process_frame
		_check(old_friend.psyche.attitude() in ["friendly", "devoted"], "a long-standing friend does not start as a stranger", old_friend.psyche.attitude())
		rep.npc_affinity["ProbeOldEnemy"] = -80
		var old_enemy := _spawn("ProbeOldEnemy", base + Vector3(0, 0, -20))
		await get_tree().process_frame
		_check(old_enemy.psyche.attitude() in ["wary", "hostile"], "a long-standing enemy starts wary", old_enemy.psyche.attitude())

	var giftee := _spawn("ProbeGiftee", base + Vector3(-6, 0, 0))
	await get_tree().process_frame
	PlayerData.add_item("bread", 2)
	var fond_before: float = giftee.psyche.affection
	giftee.call("_receive_gift")
	_check(giftee.psyche.affection > fond_before, "a gift is remembered and appreciated", "%.2f -> %.2f" % [fond_before, giftee.psyche.affection])
	var last_deed: Dictionary = giftee.psyche.deeds[giftee.psyche.deeds.size() - 1] if not giftee.psyche.deeds.is_empty() else {}
	_check(str(last_deed.get("kind", "")) == "gift", "the deed is recorded as a gift")

	var panel: Node = get_tree().get_first_node_in_group("station_panel")
	_check(panel != null and panel.has_method("_attitude_discount"), "the shop panel knows about attitudes")
	if panel != null and panel.has_method("_attitude_discount"):
		var friend_mind: Psyche = giftee.psyche
		friend_mind.affection = 0.5
		friend_mind.grudge = 0.0
		var friend_cut: float = float(panel.call("_attitude_discount", "ProbeGiftee"))
		friend_mind.affection = 0.0
		friend_mind.grudge = 0.5
		var wary_cut: float = float(panel.call("_attitude_discount", "ProbeGiftee"))
		_check(friend_cut > 0.0 and wary_cut < 0.0, "friends give a better price than people you have wronged", "%.2f vs %.2f" % [friend_cut, wary_cut])
		_check(float(panel.call("_attitude_discount", "Nobody Here")) == 0.0, "unknown shopkeepers get no adjustment")

	print("PROBE_MEMORY RESULT checks=%d failures=%d" % [_checks, _failures])
	await WorldTeardown.drain(get_tree(), _main)
	get_tree().quit(1 if _failures > 0 else 0)
