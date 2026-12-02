# ExchangeSystem - Bank storage and a Grand Exchange-style market.
#
# BANK      120 slots of long-term storage on top of the 28-slot pack.
# EXCHANGE  Post buy/sell offers at your own price. Offers fill over time (also while
#           you are away) against a living price index per item. Filled offers wait in
#           a collection box. A sale contribution funds regional development.
#
# Price safety: the index is clamped so exchange prices always sit BETWEEN what NPC
# merchants pay (0.5x value) and charge (1.25x value). That makes the exchange the better
# place for both sides without opening a buy-from-NPC / sell-to-exchange gold loop.
#
# Single-player / host-authoritative only. Production remote clients are refused (they
# must go through backend endpoints that do not exist yet - see PATCH_NOTES_EXCHANGE).
extends Node

signal bank_changed
signal exchange_changed

const BANK_SLOTS: int = 120
const MAX_OFFERS: int = 8
const MAX_QTY: int = 9999
const MAX_ASK: int = 1000000
const FEE_RATE: float = 0.03
const TICK_SECONDS: float = 45.0
const MAX_CATCHUP_TICKS: int = 240
const INDEX_MIN: float = 0.62
const INDEX_MAX: float = 1.18
const HIST_LEN: int = 24
const IMPACT_PER_UNIT: float = 0.004
const MAX_BOX_ENTRIES: int = 200
const OPEN_KEY: int = KEY_F1
const TRADABLE_TYPES: Array = ["material", "weapon", "armor", "consumable", "tool"]

var _panel: Node = null
var _poll: float = 0.0
var _tradable_cache: Array[String] = []

# ---------------------------------------------------------------------------
# Availability / input
# ---------------------------------------------------------------------------
func available() -> bool:
	return not PlayerData._is_production_remote_client()

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if UIKit.event_key(event) != OPEN_KEY:
		return
	if GameManager.current_state != GameManager.GameState.PLAYING:
		return
	if is_instance_valid(_panel) and bool(_panel.get("is_open")):
		_panel.call("close_panel")
	else:
		open_panel()
	get_viewport().set_input_as_handled()

func open_panel(tab: String = "bank") -> void:
	if not available():
		EventBus.toast.emit("Bank and Exchange are unavailable on this connection.", "warning")
		return
	if not is_instance_valid(_panel):
		_panel = ExchangePanel.new()
		get_tree().root.add_child(_panel)
	_panel.call("open", tab)

func _process(delta: float) -> void:
	_poll += delta
	if _poll < 1.0:
		return
	_poll = 0.0
	if GameManager.current_state != GameManager.GameState.PLAYING or not available():
		return
	var ex: Dictionary = _ex()
	var elapsed: float = Time.get_unix_time_from_system() - float(ex["last_unix"])
	if elapsed >= TICK_SECONDS:
		run_ticks(mini(int(elapsed / TICK_SECONDS), MAX_CATCHUP_TICKS))
		ex["last_unix"] = Time.get_unix_time_from_system()

# ---------------------------------------------------------------------------
# State (lives in PlayerData.stats so it rides along with every save)
# ---------------------------------------------------------------------------
func _bank() -> Array:
	var v: Variant = PlayerData.stats.get("bank", null)
	if not (v is Array):
		v = []
		PlayerData.stats["bank"] = v
	var arr: Array = v
	while arr.size() < BANK_SLOTS:
		arr.append({})
	for i in range(arr.size()):
		if not (arr[i] is Dictionary):
			arr[i] = {}
	return arr

func _ex() -> Dictionary:
	var v: Variant = PlayerData.stats.get("exchange", null)
	if not (v is Dictionary):
		v = {}
		PlayerData.stats["exchange"] = v
	var ex: Dictionary = v
	if not ex.has("seed"):
		ex["seed"] = GameManager.world_seed
	for k in ["tick", "next_offer_id", "box_gold", "contribution_total", "treasury_spend_total"]:
		if not ex.has(k):
			ex[k] = 1 if k == "next_offer_id" else 0
	if not ex.has("last_unix"):
		ex["last_unix"] = Time.get_unix_time_from_system()
	for k in ["idx", "trend", "hist"]:
		if not (ex.get(k) is Dictionary):
			ex[k] = {}
	for k in ["offers", "box_items"]:
		if not (ex.get(k) is Array):
			ex[k] = []
	return ex

func _fail(msg: String) -> Dictionary:
	return {"ok": false, "error": msg}

func _ok(extra: Dictionary = {}) -> Dictionary:
	var d: Dictionary = {"ok": true}
	d.merge(extra)
	return d

# ---------------------------------------------------------------------------
# BANK
# ---------------------------------------------------------------------------
func bank_slots() -> Array:
	return _bank()

func bank_used() -> int:
	var n: int = 0
	for s in _bank():
		if not (s as Dictionary).is_empty():
			n += 1
	return n

func _room_for(inst: Dictionary) -> int:
	var id: String = str(inst["id"])
	var grade: int = int(inst.get("grade", 0))
	var smax: int = ItemDB.max_stack(id)
	var room: int = 0
	for s in _bank():
		var d: Dictionary = s
		if d.is_empty():
			room += smax
		elif smax > 1 and str(d["id"]) == id and int(d.get("grade", 0)) == grade:
			room += maxi(smax - int(d["count"]), 0)
	return room

func _bank_put(inst: Dictionary, count: int) -> void:
	var bank: Array = _bank()
	var id: String = str(inst["id"])
	var grade: int = int(inst.get("grade", 0))
	var smax: int = ItemDB.max_stack(id)
	var left: int = count
	if smax > 1:
		for s in bank:
			if left <= 0:
				break
			var d: Dictionary = s
			if not d.is_empty() and str(d["id"]) == id and int(d.get("grade", 0)) == grade and int(d["count"]) < smax:
				var add: int = mini(smax - int(d["count"]), left)
				d["count"] = int(d["count"]) + add
				left -= add
	for i in range(bank.size()):
		if left <= 0:
			break
		if (bank[i] as Dictionary).is_empty():
			var put: int = mini(smax, left)
			bank[i] = ItemDB.make(id, put, grade, float(inst.get("dur", -1.0)))
			left -= put

func _take_from_slot(i: int, n: int) -> void:
	var s: Dictionary = PlayerData.slots[i]
	s["count"] = int(s["count"]) - n
	if int(s["count"]) <= 0:
		PlayerData.slots[i] = {}
	PlayerData.inventory_changed.emit()

func bank_deposit(inv_index: int, count: int = -1) -> Dictionary:
	if not available():
		return _fail("Bank is unavailable on this connection.")
	var it: Dictionary = PlayerData.item_at(inv_index)
	if it.is_empty():
		return _fail("Nothing in that slot.")
	var n: int = int(it["count"]) if count < 0 else mini(count, int(it["count"]))
	if n <= 0:
		return _fail("Nothing to deposit.")
	var inst: Dictionary = it.duplicate(true)
	if _room_for(inst) < n:
		return _fail("Your bank is full.")
	_bank_put(inst, n)
	_take_from_slot(inv_index, n)
	bank_changed.emit()
	return _ok({"moved": n})

func bank_withdraw(bank_index: int, count: int = -1) -> Dictionary:
	if not available():
		return _fail("Bank is unavailable on this connection.")
	var bank: Array = _bank()
	if bank_index < 0 or bank_index >= bank.size() or (bank[bank_index] as Dictionary).is_empty():
		return _fail("Nothing in that bank slot.")
	var s: Dictionary = bank[bank_index]
	var n: int = int(s["count"]) if count < 0 else mini(count, int(s["count"]))
	if n <= 0:
		return _fail("Nothing to withdraw.")
	var left: int = PlayerData.add_item(str(s["id"]), n, int(s.get("grade", 0)), float(s.get("dur", -1.0)), true, true)
	var moved: int = n - left
	if moved <= 0:
		return _fail("Your pack is full.")
	s["count"] = int(s["count"]) - moved
	if int(s["count"]) <= 0:
		bank[bank_index] = {}
	bank_changed.emit()
	return _ok({"moved": moved})

func bank_deposit_all_of(item_id: String) -> int:
	var total: int = 0
	for i in range(PlayerData.slots.size()):
		var it: Dictionary = PlayerData.item_at(i)
		if not it.is_empty() and str(it["id"]) == item_id:
			var r: Dictionary = bank_deposit(i)
			if bool(r["ok"]):
				total += int(r["moved"])
	return total

# ---------------------------------------------------------------------------
# EXCHANGE: pricing
# ---------------------------------------------------------------------------
func tradable_ids() -> Array[String]:
	if _tradable_cache.is_empty():
		for id in ItemDB.ITEMS.keys():
			var d: Dictionary = ItemDB.ITEMS[id]
			if str(d.get("type", "")) in TRADABLE_TYPES and int(d.get("value", 0)) > 0:
				_tradable_cache.append(str(id))
		_tradable_cache.sort()
	return _tradable_cache

func is_tradable(item_id: String) -> bool:
	return item_id in tradable_ids()

## Value of this exact instance at index 1.0 (matches ItemDB.sell_value's shape, before the 0.5 NPC cut).
func base_value(inst: Dictionary) -> float:
	var id: String = str(inst["id"])
	var v: float = float(ItemDB.def(id).get("value", 1))
	var gm: float = ItemDB.grade_mult(int(inst.get("grade", 0)))
	if ItemDB.is_gear(id):
		v *= gm * gm
		var mx: float = ItemDB.max_durability(inst)
		if mx > 0.0:
			v *= 0.4 + 0.6 * clampf(float(inst.get("dur", mx)) / mx, 0.0, 1.0)
	else:
		v *= gm
	return v

func _anchor(id: String) -> float:
	# Stable per-item long-run mean (0.88 .. 1.08) so some goods are structurally dearer.
	var h: int = absi(hash("anchor:" + id)) % 1000
	return 0.88 + 0.20 * float(h) / 999.0

func index_of(id: String) -> float:
	var ex: Dictionary = _ex()
	var idx: Dictionary = ex["idx"]
	if not idx.has(id):
		idx[id] = _anchor(id)
	return clampf(float(idx[id]), INDEX_MIN, INDEX_MAX)

func fair_price(inst: Dictionary) -> int:
	return maxi(int(round(base_value(inst) * index_of(str(inst["id"])))), 1)

func quote(item_id: String, grade: int = 0) -> Dictionary:
	if not ItemDB.has_item(item_id):
		return {}
	var inst: Dictionary = ItemDB.make(item_id, 1, grade)
	var hist: Array = (_ex()["hist"] as Dictionary).get(item_id, [])
	var change: float = 0.0
	if hist.size() >= 2 and float(hist[0]) > 0.0:
		change = (float(hist[hist.size() - 1]) / float(hist[0]) - 1.0) * 100.0
	return {"id": item_id, "fair": fair_price(inst), "base": int(round(base_value(inst))),
		"index": index_of(item_id), "hist": hist.duplicate(), "change_pct": change,
		"npc_buys": ItemDB.sell_value(inst), "npc_sells": int(ceil(float(ItemDB.buy_value(item_id)) * 1.25))}

func _liquidity(item_id: String) -> int:
	var v: float = float(ItemDB.def(item_id).get("value", 1))
	return clampi(int(220.0 / sqrt(maxf(v, 1.0))), 1, 40)

# ---------------------------------------------------------------------------
# EXCHANGE: market simulation
# ---------------------------------------------------------------------------
func run_ticks(n: int) -> void:
	if n <= 0:
		return
	var ex: Dictionary = _ex()
	for _i in range(n):
		ex["tick"] = int(ex["tick"]) + 1
		_step_prices(ex)
		_match_offers(ex)
	exchange_changed.emit()

func _growth_region_id() -> String:
	var player: Node3D = GameManager.player
	if is_instance_valid(player):
		var region_id := WorldLifeSimulation.region_id_at(player.global_position.x, player.global_position.z)
		if not region_id.is_empty() and not WorldLifeSimulation.get_region_report(region_id).is_empty():
			return region_id
	return "elyndor"

func _step_prices(ex: Dictionary) -> void:
	var idx: Dictionary = ex["idx"]
	var trend: Dictionary = ex["trend"]
	var hist: Dictionary = ex["hist"]
	var rng := RandomNumberGenerator.new()
	for id in tradable_ids():
		rng.seed = hash("%d:%d:%s" % [int(ex["seed"]), int(ex["tick"]), id])
		var cur: float = float(idx.get(id, _anchor(id)))
		var tr: float = float(trend.get(id, 0.0)) * 0.78 + rng.randf_range(-0.011, 0.011)
		cur = clampf(cur + tr + (_anchor(id) - cur) * 0.04, INDEX_MIN, INDEX_MAX)
		idx[id] = cur
		trend[id] = tr
		var h: Array = hist.get(id, [])
		h.append(snappedf(cur, 0.001))
		while h.size() > HIST_LEN:
			h.pop_front()
		hist[id] = h

func _match_offers(ex: Dictionary) -> void:
	var offers: Array = ex["offers"]
	var rng := RandomNumberGenerator.new()
	for o in offers:
		var offer: Dictionary = o
		var left: int = int(offer["left"])
		if left <= 0:
			continue
		var inst: Dictionary = offer["item"]
		var id: String = str(inst["id"])
		rng.seed = hash("fill:%d:%d:%d" % [int(ex["seed"]), int(ex["tick"]), int(offer["id"])])
		var unit: int = fair_price(inst)
		var ask: int = int(offer["ask"])
		var crosses: bool = ask <= unit if str(offer["kind"]) == "sell" else ask >= unit
		if not crosses:
			continue
		var fill: int = mini(left, rng.randi_range(1, _liquidity(id)))
		var idx: Dictionary = ex["idx"]
		if str(offer["kind"]) == "sell":
			var gross: int = unit * fill
			var fee: int = int(ceil(float(gross) * FEE_RATE))
			if not WorldLifeSimulation.credit_regional_treasury(_growth_region_id(), float(fee)):
				fee = 0
			else:
				ex["contribution_total"] = int(ex.get("contribution_total", 0)) + fee
			var net: int = maxi(gross - fee, 0)
			ex["box_gold"] = int(ex["box_gold"]) + net
			offer["earned"] = int(offer.get("earned", 0)) + net
			idx[id] = clampf(index_of(id) - IMPACT_PER_UNIT * fill, INDEX_MIN, INDEX_MAX)
		else:
			var treasury := WorldLifeSimulation.get_regional_treasury_report(_growth_region_id())
			var room := maxf(10000.0 - float(treasury.get("treasury", 0.0)), 0.0)
			fill = mini(fill, int(floor(room / float(unit))))
			if fill <= 0 or not WorldLifeSimulation.credit_regional_treasury(_growth_region_id(), float(unit * fill)):
				continue
			ex["treasury_spend_total"] = int(ex.get("treasury_spend_total", 0)) + unit * fill
			ex["box_gold"] = int(ex["box_gold"]) + (ask - unit) * fill
			_box_add_item(ex, ItemDB.make(id, fill, int(inst.get("grade", 0)), float(inst.get("dur", -1.0))), fill)
			offer["spent"] = int(offer.get("spent", 0)) + unit * fill
			idx[id] = clampf(index_of(id) + IMPACT_PER_UNIT * fill, INDEX_MIN, INDEX_MAX)
		offer["left"] = left - fill
		if int(offer["left"]) <= 0:
			EventBus.activity.emit("Exchange: your %s offer for %s is complete." % [str(offer["kind"]), ItemDB.display_name(inst)], "info")

func _box_add_item(ex: Dictionary, inst: Dictionary, count: int) -> void:
	var box: Array = ex["box_items"]
	var smax: int = ItemDB.max_stack(str(inst["id"]))
	var left: int = count
	if smax > 1:
		for b in box:
			var d: Dictionary = b
			if left <= 0:
				break
			if str(d["id"]) == str(inst["id"]) and int(d.get("grade", 0)) == int(inst.get("grade", 0)):
				d["count"] = int(d["count"]) + left
				left = 0
	if left > 0:
		var copy: Dictionary = inst.duplicate(true)
		copy["count"] = left
		box.append(copy)

# ---------------------------------------------------------------------------
# EXCHANGE: player actions
# ---------------------------------------------------------------------------
func offers() -> Array:
	return _ex()["offers"]

func economy_summary() -> Dictionary:
	var ex: Dictionary = _ex()
	var treasury: Dictionary = WorldLifeSimulation.get_regional_treasury_report(_growth_region_id())
	return {
		"contributions": int(ex.get("contribution_total", 0)),
		"treasury_spending": int(ex.get("treasury_spend_total", 0)),
		"treasury": float(treasury.get("treasury", 0.0)),
		"settlement_level": int(treasury.get("settlement_level", 1)),
		"infrastructure": float(treasury.get("infrastructure", 0.15)),
		"region_id": _growth_region_id()
	}

func box_summary() -> Dictionary:
	var ex: Dictionary = _ex()
	var n: int = 0
	for b in ex["box_items"]:
		n += int((b as Dictionary).get("count", 0))
	return {"gold": int(ex["box_gold"]), "item_units": n, "entries": (ex["box_items"] as Array).size()}

func create_sell_offer(inv_index: int, count: int, ask: int) -> Dictionary:
	if not available():
		return _fail("The Exchange is unavailable on this connection.")
	var ex: Dictionary = _ex()
	if (ex["offers"] as Array).size() >= MAX_OFFERS:
		return _fail("You can only have %d offers at a time." % MAX_OFFERS)
	var it: Dictionary = PlayerData.item_at(inv_index)
	if it.is_empty():
		return _fail("Nothing in that slot.")
	if not is_tradable(str(it["id"])):
		return _fail("That item cannot be traded on the Exchange.")
	if count < 1 or count > int(it["count"]) or count > MAX_QTY:
		return _fail("Invalid quantity.")
	if ask < 1 or ask > MAX_ASK:
		return _fail("Invalid price.")
	var inst: Dictionary = it.duplicate(true)
	inst["count"] = 1
	_take_from_slot(inv_index, count)
	var id: int = int(ex["next_offer_id"])
	ex["next_offer_id"] = id + 1
	(ex["offers"] as Array).append({"id": id, "kind": "sell", "item": inst, "qty": count, "left": count, "ask": ask, "earned": 0, "spent": 0})
	exchange_changed.emit()
	return _ok({"offer_id": id})

func create_buy_offer(item_id: String, count: int, ask: int, grade: int = 0) -> Dictionary:
	if not available():
		return _fail("The Exchange is unavailable on this connection.")
	var ex: Dictionary = _ex()
	if (ex["offers"] as Array).size() >= MAX_OFFERS:
		return _fail("You can only have %d offers at a time." % MAX_OFFERS)
	if not is_tradable(item_id):
		return _fail("That item cannot be traded on the Exchange.")
	if count < 1 or count > MAX_QTY:
		return _fail("Invalid quantity.")
	if ask < 1 or ask > MAX_ASK:
		return _fail("Invalid price.")
	if not PlayerData.spend_gold(ask * count):
		return _fail("Not enough gold (%d needed)." % (ask * count))
	var id: int = int(ex["next_offer_id"])
	ex["next_offer_id"] = id + 1
	(ex["offers"] as Array).append({"id": id, "kind": "buy", "item": ItemDB.make(item_id, 1, grade), "qty": count, "left": count, "ask": ask, "earned": 0, "spent": 0})
	exchange_changed.emit()
	return _ok({"offer_id": id})

func cancel_offer(offer_id: int) -> Dictionary:
	var ex: Dictionary = _ex()
	var offers: Array = ex["offers"]
	for i in range(offers.size()):
		var o: Dictionary = offers[i]
		if int(o["id"]) != offer_id:
			continue
		var left: int = int(o["left"])
		if left > 0:
			if str(o["kind"]) == "sell":
				_box_add_item(ex, o["item"], left)
			else:
				ex["box_gold"] = int(ex["box_gold"]) + int(o["ask"]) * left
		offers.remove_at(i)
		exchange_changed.emit()
		return _ok()
	return _fail("No such offer.")

## Move finished/cancelled proceeds into the player's gold and pack. Items that do not fit stay in the box.
func collect_box() -> Dictionary:
	if not available():
		return _fail("The Exchange is unavailable on this connection.")
	var ex: Dictionary = _ex()
	var gold: int = int(ex["box_gold"])
	if gold > 0:
		ex["box_gold"] = 0
		PlayerData.add_gold(gold)
	var remaining: Array = []
	var items_given: int = 0
	for b in ex["box_items"]:
		var d: Dictionary = b
		var leftover: int = PlayerData.add_item(str(d["id"]), int(d["count"]), int(d.get("grade", 0)), float(d.get("dur", -1.0)), true, true)
		items_given += int(d["count"]) - leftover
		if leftover > 0:
			d["count"] = leftover
			remaining.append(d)
	ex["box_items"] = remaining
	exchange_changed.emit()
	return _ok({"gold": gold, "items": items_given, "left_in_box": remaining.size()})

## Remove completed offers that have nothing left to show (keeps the list tidy).
func clear_finished() -> int:
	var offers: Array = _ex()["offers"]
	var n: int = 0
	for i in range(offers.size() - 1, -1, -1):
		if int((offers[i] as Dictionary)["left"]) <= 0:
			offers.remove_at(i)
			n += 1
	if n > 0:
		exchange_changed.emit()
	return n
