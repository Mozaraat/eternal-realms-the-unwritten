# WorldVerbs - the "do something" half of interaction.
#
# Props and townsfolk used to answer an interact press with a line of text. These
# helpers give them real actions with real consequences: earning coin from odd
# jobs, buying from and selling to stalls, and hearing rumours. Every action
# trains a skill, pays or costs something, and reports what happened.
extends RefCounted
class_name WorldVerbs

const SELLABLE: Array[String] = ["wheat", "egg", "milk", "wool", "hay", "flour", "cheese", "bread", "dry_herb", "wild_berries", "wood_log", "wood_plank"]
const STALL_STOCK: Array[String] = ["bread", "cheese", "milk", "wild_berries", "egg", "flour"]
const BUY_MARKUP := 1.5
const SELL_RATE := 0.5
const SELL_BATCH := 5

const RUMOURS: Array[String] = [
	"They say Ember Gallery glows red at night - the old Ash Duke still holds his court down there.",
	"A cold wind comes off Frostveil Hoard. Folk who go in wear two cloaks and come out with one.",
	"The Grand School at Highvale takes anyone who can pay and pass the entrance test.",
	"Mind the Sunscorch Cistern. The water went away, but whatever drank it did not.",
	"A trader swears the Arcane Spire hums louder when the moon is full.",
	"Fungus-folk in Mosslight Grotto will trade, if you bring them light and do not stare.",
	"The road south to Elyndor is safe by day. After dark, keep your hand on your sword.",
	"Smiths pay well for iron from the Ironback Delve, if you can haul it out.",
	"If you are quiet at the Singing Cavern, the crystals answer back.",
	"Guild hall posts new work every dawn. The good jobs go first.",
]

const FIRST_NAMES: Array[String] = [
	"Anya", "Bertil", "Corra", "Davin", "Elsbet", "Fenn", "Gilda", "Harl", "Ismay", "Joren",
	"Kessa", "Lorn", "Maren", "Nils", "Orla", "Perrin", "Quill", "Rowan", "Sela", "Tamsin",
	"Ulric", "Vesna", "Wick", "Yara", "Zeb",
]

static func skills_of(player: Node) -> Object:
	if player == null or not is_instance_valid(player):
		return null
	return player.get("skills")

static func train(player: Node, skill_id: String, amount: float) -> void:
	var skills: Object = skills_of(player)
	if skills != null and skills.has_method("train"):
		skills.train(skill_id, amount)

static func say(text: String) -> void:
	EventBus.toast.emit(text, "info")

static func log_world(text: String) -> void:
	EventBus.activity.emit(text, "world")

## A short paid job: coin and skill progress for a bit of honest work.
static func odd_job(player: Node, skill_id: String, xp: float, gold_low: int, gold_high: int, line: String) -> int:
	var pay: int = randi_range(gold_low, gold_high)
	PlayerData.add_gold(pay)
	train(player, skill_id, xp)
	say("%s (+%d gold)" % [line, pay])
	log_world("Odd job done: +%d gold" % pay)
	PlayerData.stats["odd_jobs"] = int(PlayerData.stats.get("odd_jobs", 0)) + 1
	return pay

static func item_value(item_id: String) -> int:
	var def: Dictionary = ItemDB.ITEMS.get(item_id, {})
	return maxi(1, int(def.get("value", 3)))

static func item_name(item_id: String) -> String:
	var def: Dictionary = ItemDB.ITEMS.get(item_id, {})
	return str(def.get("name", item_id.replace("_", " ").capitalize()))

static func stall_item(seed_value: int) -> String:
	return STALL_STOCK[absi(seed_value) % STALL_STOCK.size()]

## What pressing the trade key at a stall would do right now.
static func trade_preview(seed_value: int) -> String:
	for item_id in SELLABLE:
		if PlayerData.count_item(item_id) > 0:
			return "Sell %s" % item_name(item_id)
	var buy_id: String = stall_item(seed_value)
	return "Buy %s (%dg)" % [item_name(buy_id), buy_price(buy_id)]

static func buy_price(item_id: String) -> int:
	return maxi(1, int(ceil(float(item_value(item_id)) * BUY_MARKUP)))

## Sells the first sellable stack the player carries, or buys the stall's
## featured item when there is nothing to sell. Returns a description.
static func trade(player: Node, seed_value: int) -> String:
	for item_id in SELLABLE:
		var have: int = PlayerData.count_item(item_id)
		if have <= 0:
			continue
		var count: int = mini(have, SELL_BATCH)
		var each: int = maxi(1, int(floor(float(item_value(item_id)) * SELL_RATE)))
		if PlayerData.remove_item(item_id, count):
			var total: int = each * count
			PlayerData.add_gold(total)
			train(player, "appraisal", 0.12)
			var msg := "You sell %d %s for %d gold." % [count, item_name(item_id), total]
			say(msg)
			log_world(msg)
			return msg
	var buy_id: String = stall_item(seed_value)
	var price: int = buy_price(buy_id)
	if not PlayerData.spend_gold(price):
		var poor := "%s costs %d gold. You cannot afford it." % [item_name(buy_id), price]
		say(poor)
		return poor
	PlayerData.add_item(buy_id, 1)
	train(player, "appraisal", 0.05)
	var bought := "You buy %s for %d gold." % [item_name(buy_id), price]
	say(bought)
	log_world(bought)
	return bought

static func rumour(rng_seed: int) -> String:
	return RUMOURS[absi(rng_seed) % RUMOURS.size()]

static func person_name(index: int) -> String:
	return FIRST_NAMES[absi(index) % FIRST_NAMES.size()]
