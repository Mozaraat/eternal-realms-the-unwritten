# ExchangePanel - Bank (storage) and Exchange (player market) window. Opened with F1.
extends CanvasLayer
class_name ExchangePanel

const SPARK: String = "▁▂▃▄▅▆▇█"
const MAX_LIST_ROWS: int = 80

var is_open: bool = false
var tab: String = "bank"

var _root: Control
var _gold: Label
var _status: Label
var _body: Control
var _tab_bank: Button
var _tab_market: Button
var _dirty: bool = false
var _filter_text: String = ""
var _sel_id: String = ""

var _pack_box: VBoxContainer
var _bank_box: VBoxContainer
var _bank_count: Label

var _filter: LineEdit
var _list_box: VBoxContainer
var _detail_box: VBoxContainer
var _offers_box: VBoxContainer
var _qty: SpinBox
var _price: SpinBox

func _ready() -> void:
	layer = 9
	visible = false
	_build_frame()
	PlayerData.inventory_changed.connect(_mark_dirty)
	PlayerData.gold_changed.connect(func(_g: int) -> void: _mark_dirty())
	ExchangeSystem.bank_changed.connect(_mark_dirty)
	ExchangeSystem.exchange_changed.connect(_mark_dirty)

func _mark_dirty() -> void:
	_dirty = true

func _process(_d: float) -> void:
	if _dirty and is_open:
		_dirty = false
		_refresh()

# ---------------------------------------------------------------------------
# Frame
# ---------------------------------------------------------------------------
func _build_frame() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)
	var win: PanelContainer = UIKit.panel()
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -500.0
	win.offset_right = 500.0
	win.offset_top = -310.0
	win.offset_bottom = 310.0
	_root.add_child(win)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	win.add_child(vb)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	vb.add_child(head)
	var title: Label = UIKit.label("Bank & Exchange", 26, UIKit.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_tab_bank = UIKit.button("Bank", 16)
	_tab_bank.pressed.connect(func() -> void: _switch("bank"))
	head.add_child(_tab_bank)
	_tab_market = UIKit.button("Exchange", 16)
	_tab_market.pressed.connect(func() -> void: _switch("market"))
	head.add_child(_tab_market)
	_gold = UIKit.label("0 gold", 20, UIKit.GOLD)
	_gold.custom_minimum_size = Vector2(130, 0)
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	head.add_child(_gold)
	var close: Button = UIKit.button("X", 18)
	close.pressed.connect(close_panel)
	head.add_child(close)
	_body = Control.new()
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size = Vector2(960, 500)
	vb.add_child(_body)
	_status = UIKit.label("", 15, UIKit.DIM, false, true)
	vb.add_child(_status)

func open(which: String = "bank") -> void:
	if is_open:
		_switch(which)
		return
	if not UIStack.push("exchange", close_panel):
		return
	is_open = true
	visible = true
	_status.text = ""
	_switch(which)

func close_panel() -> void:
	if not is_open:
		return
	is_open = false
	visible = false
	UIStack.pop("exchange")

func _switch(which: String) -> void:
	tab = which
	for c in _body.get_children():
		c.queue_free()
	_filter = null
	if tab == "market":
		_build_market()
	else:
		_build_bank()
	_tab_bank.disabled = tab == "bank"
	_tab_market.disabled = tab == "market"
	_refresh()

func _refresh() -> void:
	_gold.text = "%d gold" % PlayerData.gold
	if tab == "market":
		_refresh_market()
	else:
		_refresh_bank()

func _say(msg: String, ok: bool = true) -> void:
	_status.text = msg
	_status.add_theme_color_override("font_color", UIKit.GOOD if ok else UIKit.BAD)

func _clear(box: Control) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()

func _scroll_column(parent: Control, title: String, min_w: int) -> Array:
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.custom_minimum_size = Vector2(min_w, 0)
	parent.add_child(col)
	var head: Label = UIKit.label(title, 18, UIKit.TEAL)
	col.add_child(head)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 4)
	sc.add_child(box)
	return [box, head]

func _item_row(inst: Dictionary, buttons: Array) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var txt: String = ItemDB.display_name(inst)
	if int(inst.get("count", 1)) > 1:
		txt += "  x%d" % int(inst["count"])
	var l: Label = UIKit.label(txt, 15, ItemDB.grade_color(int(inst.get("grade", 0))), false, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	for b in buttons:
		var btn: Button = UIKit.button(str(b[0]), 13)
		btn.pressed.connect(b[1])
		row.add_child(btn)
	return row

# ---------------------------------------------------------------------------
# Bank tab
# ---------------------------------------------------------------------------
func _build_bank() -> void:
	var hb := HBoxContainer.new()
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.add_theme_constant_override("separation", 14)
	_body.add_child(hb)
	var left: Array = _scroll_column(hb, "Backpack", 380)
	_pack_box = left[0]
	var right: Array = _scroll_column(hb, "Bank", 520)
	_bank_box = right[0]
	_bank_count = right[1]

func _refresh_bank() -> void:
	if _pack_box == null:
		return
	_clear(_pack_box)
	_clear(_bank_box)
	for i in range(PlayerData.slots.size()):
		var it: Dictionary = PlayerData.item_at(i)
		if it.is_empty():
			continue
		var btns: Array = []
		if int(it["count"]) > 1:
			btns.append(["Deposit 1", func() -> void: _on_result(ExchangeSystem.bank_deposit(i, 1))])
		btns.append(["Deposit all" if int(it["count"]) > 1 else "Deposit", func() -> void: _on_result(ExchangeSystem.bank_deposit(i))])
		_pack_box.add_child(_item_row(it, btns))
	if _pack_box.get_child_count() == 0:
		_pack_box.add_child(UIKit.label("Your pack is empty.", 15, UIKit.DIM))
	var bank: Array = ExchangeSystem.bank_slots()
	for j in range(bank.size()):
		var b: Dictionary = bank[j]
		if b.is_empty():
			continue
		var btns2: Array = []
		if int(b["count"]) > 1:
			btns2.append(["Take 1", func() -> void: _on_result(ExchangeSystem.bank_withdraw(j, 1))])
		btns2.append(["Take all" if int(b["count"]) > 1 else "Take", func() -> void: _on_result(ExchangeSystem.bank_withdraw(j))])
		_bank_box.add_child(_item_row(b, btns2))
	if _bank_box.get_child_count() == 0:
		_bank_box.add_child(UIKit.label("The bank is empty. Deposit items to keep them safe and free up pack space.", 15, UIKit.DIM, false, true))
	_bank_count.text = "Bank  (%d / %d slots)" % [ExchangeSystem.bank_used(), ExchangeSystem.BANK_SLOTS]

func _on_result(r: Dictionary) -> void:
	if bool(r.get("ok", false)):
		_say("Done.", true)
	else:
		_say(str(r.get("error", "Failed.")), false)

# ---------------------------------------------------------------------------
# Exchange tab
# ---------------------------------------------------------------------------
func _build_market() -> void:
	var vb := VBoxContainer.new()
	vb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vb.add_theme_constant_override("separation", 8)
	_body.add_child(vb)
	var top := HBoxContainer.new()
	top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.add_theme_constant_override("separation", 14)
	vb.add_child(top)
	# left: item list with search
	var lcol := VBoxContainer.new()
	lcol.custom_minimum_size = Vector2(380, 0)
	lcol.size_flags_vertical = Control.SIZE_EXPAND_FILL
	top.add_child(lcol)
	_filter = LineEdit.new()
	_filter.placeholder_text = "Search items..."
	_filter.text = _filter_text
	_filter.text_changed.connect(func(t: String) -> void:
		_filter_text = t
		_refresh_market_list())
	lcol.add_child(_filter)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lcol.add_child(sc)
	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 3)
	sc.add_child(_list_box)
	# right: detail + trade controls
	var rcol := VBoxContainer.new()
	rcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rcol.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rcol.add_theme_constant_override("separation", 6)
	top.add_child(rcol)
	var contribution_note: Label = UIKit.label("Exchange settlement funds regional development; the 3% sale contribution is rounded up. Gold stays in circulation.", 13, UIKit.DIM, false, true)
	vb.add_child(contribution_note)
	_detail_box = VBoxContainer.new()
	_detail_box.add_theme_constant_override("separation", 5)
	rcol.add_child(_detail_box)
	var ctl := HBoxContainer.new()
	ctl.add_theme_constant_override("separation", 8)
	rcol.add_child(ctl)
	ctl.add_child(UIKit.label("Quantity", 14, UIKit.DIM))
	_qty = SpinBox.new()
	_qty.min_value = 1
	_qty.max_value = ExchangeSystem.MAX_QTY
	_qty.value = 1
	ctl.add_child(_qty)
	ctl.add_child(UIKit.label("Price each", 14, UIKit.DIM))
	_price = SpinBox.new()
	_price.min_value = 1
	_price.max_value = ExchangeSystem.MAX_ASK
	_price.value = 1
	ctl.add_child(_price)
	var buy: Button = UIKit.button("Place BUY offer", 14, UIKit.TEAL)
	buy.pressed.connect(_place_buy)
	ctl.add_child(buy)
	# bottom: my offers
	var sep := HSeparator.new()
	vb.add_child(sep)
	var oh := HBoxContainer.new()
	vb.add_child(oh)
	oh.add_child(UIKit.label("Your offers", 16, UIKit.TEAL))
	var clear_btn: Button = UIKit.button("Clear finished", 13)
	clear_btn.pressed.connect(func() -> void:
		ExchangeSystem.clear_finished())
	oh.add_child(clear_btn)
	var collect_btn: Button = UIKit.button("Collect", 13, UIKit.GOOD)
	collect_btn.pressed.connect(func() -> void:
		var r: Dictionary = ExchangeSystem.collect_box()
		if bool(r.get("ok", false)):
			_say("Collected %d gold and %d items.%s" % [int(r["gold"]), int(r["items"]), " Some items did not fit in your pack." if int(r["left_in_box"]) > 0 else ""], true)
		else:
			_say(str(r.get("error", "Failed.")), false))
	oh.add_child(collect_btn)
	_offers_box = VBoxContainer.new()
	_offers_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_offers_box.add_theme_constant_override("separation", 3)
	var offers_scroll := ScrollContainer.new()
	offers_scroll.custom_minimum_size = Vector2(0, 130)
	offers_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	offers_scroll.add_child(_offers_box)
	vb.add_child(offers_scroll)

func _refresh_market() -> void:
	if _list_box == null:
		return
	_refresh_market_list()
	_refresh_market_detail()
	_refresh_market_offers()

func _refresh_market_list() -> void:
	if _list_box == null:
		return
	_clear(_list_box)
	var needle: String = _filter_text.strip_edges().to_lower()
	var shown: int = 0
	for id in ExchangeSystem.tradable_ids():
		var name: String = str(ItemDB.def(id).get("name", id))
		if not needle.is_empty() and name.to_lower().find(needle) < 0:
			continue
		if shown >= MAX_LIST_ROWS:
			_list_box.add_child(UIKit.label("...refine your search to see more.", 14, UIKit.DIM))
			break
		var q: Dictionary = ExchangeSystem.quote(id)
		var b: Button = UIKit.button("%s     %dg   %+.1f%%" % [name, int(q["fair"]), float(q["change_pct"])], 14, UIKit.GOLD if id == _sel_id else UIKit.DIM)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.pressed.connect(func() -> void: _select(id))
		_list_box.add_child(b)
		shown += 1

func _select(id: String) -> void:
	_sel_id = id
	if _price != null:
		_price.value = int(ExchangeSystem.quote(id)["fair"])
	_refresh_market_list()
	_refresh_market_detail()

func _spark(hist: Array) -> String:
	if hist.size() < 2:
		return "(no price history yet)"
	var lo: float = 999.0
	var hi: float = 0.0
	for v in hist:
		lo = minf(lo, float(v))
		hi = maxf(hi, float(v))
	var out: String = ""
	for v in hist:
		var t: float = 0.5 if hi - lo < 0.0001 else (float(v) - lo) / (hi - lo)
		out += SPARK[clampi(int(round(t * float(SPARK.length() - 1))), 0, SPARK.length() - 1)]
	return out

func _refresh_market_detail() -> void:
	if _detail_box == null:
		return
	_clear(_detail_box)
	if _sel_id.is_empty():
		_detail_box.add_child(UIKit.label("Select an item to see its price, or sell something from your pack below.", 15, UIKit.DIM, false, true))
	else:
		var q: Dictionary = ExchangeSystem.quote(_sel_id)
		_detail_box.add_child(UIKit.label(str(ItemDB.def(_sel_id).get("name", _sel_id)), 22, UIKit.GOLD_BRIGHT, false, true))
		_detail_box.add_child(UIKit.label("Market price: %dg each    (merchants buy %dg / sell %dg)" % [int(q["fair"]), int(q["npc_buys"]), int(q["npc_sells"])], 15, UIKit.TEXT, false, true))
		_detail_box.add_child(UIKit.label("Trend  %s   %+.1f%%" % [_spark(q["hist"]), float(q["change_pct"])], 15, UIKit.TEAL, false, true))
	_detail_box.add_child(UIKit.label("Sell from your pack  (fee %d%% on sales)" % int(round(ExchangeSystem.FEE_RATE * 100.0)), 14, UIKit.DIM))
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 150)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_detail_box.add_child(sc)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(box)
	for i in range(PlayerData.slots.size()):
		var it: Dictionary = PlayerData.item_at(i)
		if it.is_empty() or not ExchangeSystem.is_tradable(str(it["id"])):
			continue
		if not _sel_id.is_empty() and str(it["id"]) != _sel_id:
			continue
		box.add_child(_item_row(it, [["Sell offer", func() -> void: _place_sell(i)]]))
	if box.get_child_count() == 0:
		box.add_child(UIKit.label("Nothing sellable here in your pack." if not _sel_id.is_empty() else "No tradable items in your pack.", 14, UIKit.DIM))

func _refresh_market_offers() -> void:
	if _offers_box == null:
		return
	_clear(_offers_box)
	var offers: Array = ExchangeSystem.offers()
	for o in offers:
		var offer: Dictionary = o
		var inst: Dictionary = offer["item"]
		var done: int = int(offer["qty"]) - int(offer["left"])
		var amount: int = int(offer["earned"]) if str(offer["kind"]) == "sell" else int(offer["spent"])
		var txt: String = "%s  %s   %d/%d filled  @ %dg   (%s %dg)" % [str(offer["kind"]).to_upper(), ItemDB.display_name(inst), done, int(offer["qty"]), int(offer["ask"]), "earned" if str(offer["kind"]) == "sell" else "spent", amount]
		var row := HBoxContainer.new()
		var l: Label = UIKit.label(txt, 14, UIKit.GOOD if int(offer["left"]) <= 0 else UIKit.TEXT, false, true)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		if int(offer["left"]) > 0:
			var oid: int = int(offer["id"])
			var cb: Button = UIKit.button("Cancel", 13, UIKit.BAD)
			cb.pressed.connect(func() -> void: _on_result(ExchangeSystem.cancel_offer(oid)))
			row.add_child(cb)
		_offers_box.add_child(row)
	var bs: Dictionary = ExchangeSystem.box_summary()
	_offers_box.add_child(UIKit.label("Collection box:  %dg and %d items waiting  (press Collect)" % [int(bs["gold"]), int(bs["item_units"])], 14, UIKit.GOLD, false, true))
	var economy: Dictionary = ExchangeSystem.economy_summary()
	_offers_box.add_child(UIKit.label("Regional treasury: %.0fg  |  Exchange contributions: %dg  |  Market treasury flow: %dg" % [float(economy.get("treasury", 0.0)), int(economy.get("contributions", 0)), int(economy.get("treasury_spending", 0))], 12, UIKit.TEAL, false, true))
	_offers_box.add_child(UIKit.label("Settlement level %d  |  Infrastructure %d%%  |  Gold remains useful through trade, contracts and collection" % [int(economy.get("settlement_level", 1)), int(round(float(economy.get("infrastructure", 0.15)) * 100.0))], 12, UIKit.DIM, false, true))

func _place_buy() -> void:
	if _sel_id.is_empty():
		_say("Pick an item from the list first.", false)
		return
	_on_result(ExchangeSystem.create_buy_offer(_sel_id, int(_qty.value), int(_price.value)))

func _place_sell(slot: int) -> void:
	var it: Dictionary = PlayerData.item_at(slot)
	if it.is_empty():
		return
	var qty: int = mini(int(_qty.value), int(it["count"]))
	var ask: int = int(_price.value)
	if _sel_id != str(it["id"]):
		ask = ExchangeSystem.fair_price(it)
	_on_result(ExchangeSystem.create_sell_offer(slot, qty, ask))
