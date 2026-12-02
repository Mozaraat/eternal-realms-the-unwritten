# CrowdTalk - turns one member of the city crowd into someone the player can use.
#
# E talks to them. Shift+E does what that kind of person is good for: merchants
# trade, guards share rumours, children play tag, shoppers talk prices and
# townsfolk will sell a rumour for a few coins. The crowd switches this on only
# for the few people standing close to the player, so the interaction scan stays
# cheap.
extends Node3D
class_name CrowdTalk

const RUMOUR_PRICE := 5

@export var interact_range: float = 2.8
var person_name: String = "Townsperson"
var kind: String = "citizen"
var seed_value: int = 0
## The crowd's own record for this person; changing "wait" makes them stop and listen.
var walker: Dictionary = {}

var _enabled: bool = false
var _cooldown: float = 0.0
var _alt_cooldown: float = 0.0
var _talk_index: int = 0

func set_enabled(on: bool) -> void:
	if on == _enabled:
		return
	_enabled = on
	if on:
		add_to_group("interactable")
	else:
		remove_from_group("interactable")

func _ready() -> void:
	set_process(false)

func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta
	if _alt_cooldown > 0.0:
		_alt_cooldown -= delta
	if _cooldown <= 0.0 and _alt_cooldown <= 0.0:
		set_process(false)

func role_title() -> String:
	match kind:
		"merchant": return "Merchant"
		"guard": return "City Guard"
		"child": return "Child"
		"shopper": return "Shopper"
	return "Townsperson"

func can_interact() -> bool:
	return _cooldown <= 0.0 or not alt_label().is_empty()

func get_prompt() -> String:
	var base: String = "Talk to %s (%s)" % [person_name, role_title()]
	var alt: String = alt_label()
	if alt.is_empty():
		return base
	return "%s   [Shift+E] %s" % [base, alt]

func alt_label() -> String:
	if _alt_cooldown > 0.0:
		return ""
	match kind:
		"merchant": return WorldVerbs.trade_preview(seed_value)
		"guard": return "Ask for Rumours"
		"child": return "Play a Game of Tag"
		"shopper": return "Chat About Prices"
	return "Buy a Rumour (%d gold)" % RUMOUR_PRICE

func _listen() -> void:
	# Whoever you speak to stops and turns to you for a few seconds.
	if not walker.is_empty():
		walker["wait"] = maxf(float(walker.get("wait", 0.0)), 5.0)

func interact(player: Node3D) -> void:
	if _cooldown > 0.0:
		return
	var pool: Array = CityCrowd.BARKS.get(kind, CityCrowd.BARKS["citizen"])
	var line: String = str(pool[(seed_value + _talk_index) % pool.size()])
	_talk_index += 1
	WorldVerbs.say("%s: \"%s\"" % [person_name, line])
	WorldVerbs.train(player, "knowledge", 0.05)
	_listen()
	_cooldown = 3.0
	set_process(true)

func interact_alt(player: Node3D) -> bool:
	if alt_label().is_empty():
		return false
	match kind:
		"merchant":
			WorldVerbs.trade(player, seed_value)
			_alt_cooldown = 1.5
		"guard":
			WorldVerbs.say("%s lowers their voice: \"%s\"" % [person_name, WorldVerbs.rumour(seed_value + _talk_index)])
			WorldVerbs.train(player, "knowledge", 0.15)
			_talk_index += 1
			_alt_cooldown = 25.0
		"child":
			WorldVerbs.say("%s shrieks with laughter and bolts. You give chase and are not very fair about it." % person_name)
			WorldVerbs.train(player, "agility", 0.25)
			WorldVerbs.train(player, "compassion", 0.1)
			if walker.has("speed"):
				walker["wait"] = 0.0
			_alt_cooldown = 20.0
		"shopper":
			WorldVerbs.say("%s grumbles about prices, then shows you which stalls are fair." % person_name)
			WorldVerbs.train(player, "appraisal", 0.2)
			_alt_cooldown = 30.0
		_:
			if not PlayerData.spend_gold(RUMOUR_PRICE):
				WorldVerbs.say("%s shrugs. \"Rumours cost %d gold.\"" % [person_name, RUMOUR_PRICE])
				_alt_cooldown = 2.0
				set_process(true)
				return true
			WorldVerbs.say("%s pockets the coin: \"%s\"" % [person_name, WorldVerbs.rumour(seed_value * 3 + _talk_index)])
			WorldVerbs.train(player, "knowledge", 0.3)
			_talk_index += 1
			_alt_cooldown = 15.0
	_listen()
	set_process(true)
	return true
