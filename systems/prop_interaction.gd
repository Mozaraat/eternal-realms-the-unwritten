# PropInteraction - the small "E" behaviour attached to village set dressing.
# Wells, boards, carts, benches and sacks are things a person would actually use,
# so each prop carries one of these instead of standing around as scenery.
extends Node3D

@export var kind: String = "inspect"
@export var prompt: String = ""
@export var interact_range: float = 3.0
var lines: PackedStringArray = PackedStringArray()

var _cooldown: float = 0.0
var _alt_cooldown: float = 0.0
var _line_index: int = 0
var _rest_left: float = 0.0
var _rest_player: Node3D = null

const BOARD_NOTICES: Array[String] = [
	"NOTICE: Harvest hands wanted at the north field. Ask for Borin.",
	"NOTICE: The watch bars the gates at half past nine. Plan your road.",
	"NOTICE: Lost, one brown goat. Answers to Bramble. Reward: three copper.",
	"NOTICE: Mira buys ore and pelts at the market stalls.",
	"NOTICE: Keep clear of the south curtain after dark. Stones come down the ridge.",
]

func _ready() -> void:
	add_to_group("interactable")
	set_process(false)

func _process(delta: float) -> void:
	if _alt_cooldown > 0.0:
		_alt_cooldown -= delta
	if _cooldown > 0.0:
		_cooldown -= delta
	if _rest_left > 0.0:
		_update_rest(delta)
	if _cooldown <= 0.0 and _alt_cooldown <= 0.0 and _rest_left <= 0.0:
		set_process(false)

func _update_rest(delta: float) -> void:
	if _rest_player == null or not is_instance_valid(_rest_player):
		_rest_left = 0.0
		return
	var move: Variant = _rest_player.get("velocity")
	var speed: float = 0.0
	if move is Vector3:
		speed = Vector2(move.x, move.z).length()
	if speed > 0.6 or _rest_player.global_position.distance_to(global_position) > 4.2:
		_rest_left = 0.0
		return
	_heal(_rest_player, 4.5 * delta)
	_rest_left -= delta
	if _rest_left <= 0.0:
		EventBus.toast.emit("You rise from the bench, rested.", "info")

func can_interact() -> bool:
	# A prop whose first action is still recovering stays targetable while its
	# second action is ready, so odd jobs never hide behind a cooldown.
	return (_cooldown <= 0.0 or not alt_label().is_empty()) and _rest_left <= 0.0

func get_prompt() -> String:
	var base: String = _base_prompt()
	if _cooldown > 0.0:
		base = "%s (restocking)" % base
	var alt: String = alt_label()
	if alt.is_empty():
		return base
	return "%s   [Shift+E] %s" % [base, alt]

func _base_prompt() -> String:
	if not prompt.is_empty():
		return prompt
	match kind:
		"well": return "Draw Water from the Well"
		"fountain": return "Drink from the Fountain"
		"trough": return "Drink from the Trough"
		"notice_board": return "Read the Notice Board"
		"signpost": return "Read the Signpost"
		"bench": return "Rest on the Bench"
		"cart": return "Inspect the Cart"
		"cart_empty": return "Inspect the Empty Cart"
		"laundry": return "Check the Laundry"
		"woodpile": return "Take Firewood"
		"sacks": return "Search the Sacks"
		"barrel": return "Search the Barrel"
		"crate": return "Search the Crate"
		"planter": return "Inspect the Planter"
		"stall": return "Browse the Stall"
		"arch": return "Read the Carved Arch"
		"hay": return "Take a Hay Bundle"
		"scarecrow": return "Inspect the Scarecrow"
		"crop_field": return "Harvest the Field Rows"
		_: return "Look Closer"

func interact(player: Node3D) -> void:
	if _cooldown > 0.0 or _rest_left > 0.0:
		return
	match kind:
		"well":
			_heal(player, 8.0)
			_say("You haul up the bucket. The well water is cold, clean and tastes of stone.")
			_start_cooldown(25.0)
		"fountain":
			_heal(player, 6.0)
			_say("You drink from the fountain basin. Cold, sweet and endlessly refilled.")
			_start_cooldown(20.0)
		"trough":
			_heal(player, 5.0)
			_say("You scoop water from the trough. The horses watch you, unimpressed.")
			_start_cooldown(30.0)
		"notice_board":
			_read_board()
			_start_cooldown(1.0)
		"signpost":
			if lines.is_empty():
				EventBus.activity.emit("The signpost's paint has weathered past reading.", "world")
			else:
				for line in lines:
					EventBus.activity.emit(line, "world")
			_start_cooldown(1.0)
		"bench":
			_rest(player)
		"cart":
			_say("Sacks of grain, a spare axle and a folded tarp ride behind the bench.")
			_start_cooldown(1.5)
		"cart_empty":
			_say("The cart is swept clean and empty, waiting for the next haul.")
			_start_cooldown(1.5)
		"laundry":
			_say("Sun-dried linen, still warm from the midday sun. Somebody will miss it if it walks off.")
			_start_cooldown(3.0)
		"woodpile":
			_take("wood_log", 1, "You split a log free of the stack.")
			_start_cooldown(90.0)
		"sacks":
			_take("wheat", 1, "You scoop a handful of grain from the open sack.")
			_start_cooldown(150.0)
		"barrel":
			_take("hay", 1, "Under the lid: feed hay, packed tight against damp.")
			_start_cooldown(120.0)
		"crate":
			_take("wood_plank", 1, "A short cut plank sits loose on top of the load.")
			_start_cooldown(120.0)
		"hay":
			_take("hay", 1, "You pull a hay bundle from the bale.")
			_start_cooldown(120.0)
		"planter":
			if lines.is_empty():
				_say("Rosemary, lavender and marigold crowd the box, buzzing with bees.")
			else:
				for line in lines:
					_say(line)
			_start_cooldown(2.0)
		"stall":
			if lines.is_empty():
				_say("Bolts of cloth, dye pots and small iron goods. The stallkeeper watches the coin box.")
			else:
				for line in lines:
					_say(line)
			_start_cooldown(2.0)
		"arch":
			if lines.is_empty():
				_say("ELYNDOR. The letters are cut deep enough to outlast the paint.")
			else:
				for line in lines:
					_say(line)
			_start_cooldown(1.0)
		"scarecrow":
			_say("Straw, sacking and a crooked hat. He keeps the crows honest.")
			_start_cooldown(2.0)
		"crop_field":
			PlayerData.add_item("wheat", 2)
			PlayerData.add_item("wheat_seed", 1)
			PlayerData.stats["field_harvests"] = int(PlayerData.stats.get("field_harvests", 0)) + 1
			if player != null and player.get("skills") != null:
				player.skills.train("farming", 0.25)
			_say("You cut two armfuls of ripe wheat and keep a handful of seed. The rows will ripen again in a few minutes.")
			EventBus.activity.emit("Harvested the village field rows", "world")
			_start_cooldown(240.0)
		_:
			for line in lines:
				_say(line)
			if lines.is_empty():
				_say("Nothing worth taking. It is part of the village all the same.")
			_start_cooldown(1.0)

func _read_board() -> void:
	var notices: Array[String] = []
	if not lines.is_empty():
		for line in lines:
			notices.append(line)
	else:
		for i in range(2):
			notices.append(BOARD_NOTICES[(_line_index + i) % BOARD_NOTICES.size()])
		_line_index = (_line_index + 2) % BOARD_NOTICES.size()
	for line in notices:
		EventBus.activity.emit(line, "world")
	EventBus.toast.emit("You read the notice board.", "info")

func _rest(player: Node3D) -> void:
	_rest_player = player
	_rest_left = 6.0
	EventBus.toast.emit("You sit on the bench and let the square's bustle pass.", "info")
	set_process(true)

func _take(item_id: String, count: int, line: String) -> void:
	_say(line)
	PlayerData.add_item(item_id, count)

func _say(text: String) -> void:
	EventBus.toast.emit(text, "info")

func _heal(player: Node3D, amount: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var hp: Variant = player.get("health")
	if hp != null and hp.has_method("heal"):
		hp.heal(amount)

func _start_cooldown(seconds: float) -> void:
	_cooldown = seconds
	set_process(true)

# --- Second action (Shift+E) -------------------------------------------------
# The first action keeps its old behaviour. The second turns the prop into
# something a person lives off: odd jobs for coin, gathering, trading, rumours.
func _stall_seed() -> int:
	if not is_inside_tree():
		return 0
	return int(absf(global_position.x) * 7.0 + absf(global_position.z) * 13.0)

func alt_label() -> String:
	if _alt_cooldown > 0.0 or _rest_left > 0.0:
		return ""
	match kind:
		"stall": return WorldVerbs.trade_preview(_stall_seed())
		"planter": return "Pick Herbs"
		"cart": return "Search the Cart"
		"laundry": return "Fold Laundry for Coin"
		"scarecrow": return "Mend the Scarecrow (1 hay)"
		"woodpile": return "Chop Firewood for Coin"
		"sacks": return "Haul Sacks for Coin"
		"crate": return "Carry Crates for Coin"
		"well": return "Fetch Water for Coin"
		"trough": return "Water the Animals"
		"fountain": return "Toss a Coin and Wish (1 gold)"
		"notice_board": return "Take a Posted Job"
		"bench": return "Sit and Listen to the Locals"
	return ""

func interact_alt(player: Node3D) -> bool:
	if alt_label().is_empty():
		return false
	match kind:
		"stall":
			WorldVerbs.trade(player, _stall_seed())
			_alt_cooldown = 1.5
		"planter":
			PlayerData.add_item("dry_herb", 1)
			WorldVerbs.train(player, "herbalism", 0.3)
			_say("You pick a sprig of herbs from the box. The bees do not mind.")
			_alt_cooldown = 150.0
		"cart":
			if randf() < 0.7:
				var loot: String = ["wheat", "hay", "wood_plank", "stone"][randi() % 4]
				PlayerData.add_item(loot, randi_range(1, 2))
				_say("You find %s tucked behind the load." % WorldVerbs.item_name(loot))
			else:
				_say("You rummage through the cart and find nothing worth keeping.")
			WorldVerbs.train(player, "observation", 0.1)
			_alt_cooldown = 200.0
		"laundry":
			WorldVerbs.odd_job(player, "agility", 0.1, 1, 3, "You fold the dry linen into neat stacks and the owner tips you.")
			_alt_cooldown = 120.0
		"scarecrow":
			if PlayerData.remove_item("hay", 1):
				WorldVerbs.train(player, "farming", 0.3)
				PlayerData.add_gold(2)
				_say("You restuff the scarecrow with fresh hay. The farmer pays you two gold.")
				_alt_cooldown = 120.0
			else:
				_say("The scarecrow needs a bundle of hay to mend. Try the barrels and bales.")
				_alt_cooldown = 2.0
		"woodpile":
			WorldVerbs.odd_job(player, "woodcutting", 0.3, 2, 4, "You split firewood for the household.")
			_alt_cooldown = 75.0
		"sacks":
			WorldVerbs.odd_job(player, "strength", 0.3, 2, 4, "You haul grain sacks for the grocer.")
			_alt_cooldown = 75.0
		"crate":
			WorldVerbs.odd_job(player, "strength", 0.3, 2, 5, "You carry crates across the square for the market.")
			_alt_cooldown = 75.0
		"well":
			WorldVerbs.odd_job(player, "constitution", 0.2, 1, 3, "You draw buckets for a neighbour who pays you in coin.")
			_alt_cooldown = 60.0
		"trough":
			WorldVerbs.train(player, "compassion", 0.2)
			_say("You fill the trough for the animals. They crowd close, grateful.")
			_alt_cooldown = 60.0
		"fountain":
			if PlayerData.spend_gold(1):
				WorldVerbs.train(player, "spiritual_sense", 0.2)
				if randf() < 0.1:
					PlayerData.add_gold(6)
					_say("You toss a coin and make a wish. Something glints back at you - luck pays out six gold.")
				else:
					_say("You toss a coin into the fountain and make a wish.")
				_alt_cooldown = 30.0
			else:
				_say("You have no coin to spare for a wish.")
				_alt_cooldown = 2.0
		"notice_board":
			WorldVerbs.odd_job(player, "farming", 0.3, 4, 8, "You take a posted harvest job and finish it before noon.")
			_alt_cooldown = 120.0
		"bench":
			_say(WorldVerbs.rumour(randi()))
			WorldVerbs.train(player, "knowledge", 0.1)
			_alt_cooldown = 20.0
		_:
			return false
	set_process(true)
	return true

