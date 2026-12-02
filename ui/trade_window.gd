# Player-to-player exchange window: invitation banner + split live offer view.
extends CanvasLayer

var _invite_banner: PanelContainer
var _invite_label: Label
var _panel: PanelContainer
var _partner_title: Label
var _status_label: Label
var _own_items_box: VBoxContainer
var _partner_items_box: VBoxContainer
var _gold_spin: SpinBox
var _partner_gold_label: Label
var _own_confirm_badge: Label
var _partner_confirm_badge: Label
var _confirm_button: Button

var _pending_invite_id: String = ""
var _active_trade_id: String = ""
var _selected_instance_ids: Array[String] = []
var _open := false
var _lock_owned := false

func _ready() -> void:
	layer = 28
	_build_ui()
	MMORPGNetwork.trade_invitation_received.connect(_on_trade_invitation_received)
	MMORPGNetwork.trade_session_updated.connect(_on_trade_session_updated)
	MMORPGNetwork.trade_status_changed.connect(_on_trade_status_changed)
	MMORPGNetwork.trade_closed.connect(_on_trade_closed)
	PlayerData.inventory_changed.connect(_refresh_own_inventory)

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Non-blocking invitation prompt so an incoming trade never freezes movement.
	_invite_banner = UIKit.panel(Color(0.08, 0.09, 0.10, 0.94), UIKit.GOLD, 10, 1)
	_invite_banner.anchor_left = 0.5
	_invite_banner.anchor_right = 0.5
	_invite_banner.anchor_top = 0.0
	_invite_banner.offset_left = -210.0
	_invite_banner.offset_right = 210.0
	_invite_banner.offset_top = 68.0
	_invite_banner.offset_bottom = 148.0
	_invite_banner.visible = false
	root.add_child(_invite_banner)

	var invite_col := VBoxContainer.new()
	invite_col.add_theme_constant_override("separation", 6)
	_invite_banner.add_child(invite_col)
	_invite_label = UIKit.label("Trade invitation", 13, UIKit.GOLD_BRIGHT, true, true)
	invite_col.add_child(_invite_label)
	var invite_btns := HBoxContainer.new()
	invite_btns.add_theme_constant_override("separation", 8)
	invite_col.add_child(invite_btns)
	var accept_btn := UIKit.button("Accept Trade", 13, UIKit.GOOD)
	accept_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	accept_btn.pressed.connect(_accept_invite)
	invite_btns.add_child(accept_btn)
	var decline_btn := UIKit.button("Decline", 13, UIKit.BAD)
	decline_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	decline_btn.pressed.connect(_decline_invite)
	invite_btns.add_child(decline_btn)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)

	_panel = UIKit.panel(Color(0.06, 0.07, 0.08, 0.96), UIKit.GOLD, 16, 1)
	_panel.custom_minimum_size = Vector2(760, 480)
	_panel.visible = false
	center.add_child(_panel)

	var main_col := VBoxContainer.new()
	main_col.add_theme_constant_override("separation", 10)
	_panel.add_child(main_col)

	var header := HBoxContainer.new()
	main_col.add_child(header)
	var title := UIKit.label("PLAYER EXCHANGE", 18, UIKit.GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var close_btn := UIKit.button("Cancel Trade", 13, UIKit.BAD)
	close_btn.pressed.connect(_cancel_trade)
	header.add_child(close_btn)

	var columns := HBoxContainer.new()
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	columns.add_theme_constant_override("separation", 16)
	main_col.add_child(columns)

	# --- Left column: Local Player Offer ---
	var left_col := VBoxContainer.new()
	left_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_col.add_theme_constant_override("separation", 6)
	columns.add_child(left_col)

	var left_head := HBoxContainer.new()
	left_col.add_child(left_head)
	var own_title := UIKit.label("YOUR OFFER", 14, UIKit.TEAL)
	own_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_head.add_child(own_title)
	_own_confirm_badge = UIKit.label("EDITING", 12, UIKit.DIM)
	left_head.add_child(_own_confirm_badge)

	var own_scroll := ScrollContainer.new()
	own_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	own_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_col.add_child(own_scroll)
	_own_items_box = VBoxContainer.new()
	_own_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_own_items_box.add_theme_constant_override("separation", 4)
	own_scroll.add_child(_own_items_box)

	var gold_row := HBoxContainer.new()
	gold_row.add_theme_constant_override("separation", 8)
	left_col.add_child(gold_row)
	gold_row.add_child(UIKit.label("Gold Offered:", 13, UIKit.GOLD_BRIGHT))
	_gold_spin = SpinBox.new()
	_gold_spin.min_value = 0
	_gold_spin.max_value = 1000000000
	_gold_spin.step = 1
	_gold_spin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gold_row.add_child(_gold_spin)

	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	left_col.add_child(action_row)
	var update_btn := UIKit.button("Update Offer", 13)
	update_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	update_btn.pressed.connect(func() -> void: _submit_offer(false))
	action_row.add_child(update_btn)
	_confirm_button = UIKit.button("Lock & Confirm", 13, UIKit.GOOD)
	_confirm_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_button.pressed.connect(func() -> void: _submit_offer(true))
	action_row.add_child(_confirm_button)

	# --- Right column: Partner Offer ---
	var right_col := VBoxContainer.new()
	right_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_col.add_theme_constant_override("separation", 6)
	columns.add_child(right_col)

	var right_head := HBoxContainer.new()
	right_col.add_child(right_head)
	_partner_title = UIKit.label("PARTNER OFFER", 14, UIKit.GOLD_BRIGHT)
	_partner_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_head.add_child(_partner_title)
	_partner_confirm_badge = UIKit.label("PENDING", 12, UIKit.DIM)
	right_head.add_child(_partner_confirm_badge)

	var partner_scroll := ScrollContainer.new()
	partner_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	partner_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_col.add_child(partner_scroll)
	_partner_items_box = VBoxContainer.new()
	_partner_items_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_partner_items_box.add_theme_constant_override("separation", 4)
	partner_scroll.add_child(_partner_items_box)

	_partner_gold_label = UIKit.label("Gold Offered: 0", 14, UIKit.GOLD_BRIGHT)
	right_col.add_child(_partner_gold_label)

	_status_label = UIKit.label("Select items and gold, then Lock & Confirm.", 12, UIKit.DIM, true, true)
	main_col.add_child(_status_label)

func _on_trade_invitation_received(trade_id: String, initiator_name: String) -> void:
	_pending_invite_id = trade_id
	_invite_label.text = "%s wants to trade with you." % initiator_name
	_invite_banner.visible = true

func _accept_invite() -> void:
	if _pending_invite_id.is_empty():
		return
	var trade_id := _pending_invite_id
	_invite_banner.visible = false
	_pending_invite_id = ""
	MMORPGNetwork.request_accept_trade(trade_id)

func _decline_invite() -> void:
	var trade_id := _pending_invite_id
	_invite_banner.visible = false
	_pending_invite_id = ""
	if not trade_id.is_empty():
		MMORPGNetwork.request_cancel_trade(trade_id, "Trade invitation declined.")

func _open_window(trade_id: String) -> void:
	_active_trade_id = trade_id
	if not _open:
		if not UIStack.push("trade_window", _cancel_trade):
			return
		_open = true
		_lock_owned = true
	_panel.visible = true
	_selected_instance_ids.clear()
	_gold_spin.value = 0
	_gold_spin.max_value = maxi(PlayerData.gold, 0)
	_own_confirm_badge.text = "EDITING"
	_own_confirm_badge.add_theme_color_override("font_color", UIKit.DIM)
	_refresh_own_inventory()

func _close_window() -> void:
	_open = false
	_panel.visible = false
	_active_trade_id = ""
	_selected_instance_ids.clear()
	if _lock_owned:
		UIStack.pop("trade_window")
		_lock_owned = false

func _cancel_trade() -> void:
	var tid := _active_trade_id
	_close_window()
	if not tid.is_empty():
		MMORPGNetwork.request_cancel_trade(tid, "Trade cancelled.")

func _refresh_own_inventory() -> void:
	if not is_instance_valid(_own_items_box):
		return
	for child in _own_items_box.get_children():
		child.queue_free()
	var any_found := false
	for slot_index in range(PlayerData.slots.size()):
		var item: Dictionary = PlayerData.item_at(slot_index)
		if item.is_empty():
			continue
		var iid := str(PlayerData.authoritative_item_instance_ids.get(slot_index, ""))
		if iid.is_empty():
			continue
		any_found = true
		var check := CheckBox.new()
		check.text = "%s ×%d" % [ItemDB.display_name(item), int(item.get("count", 1))]
		check.button_pressed = _selected_instance_ids.has(iid)
		check.toggled.connect(func(pressed: bool) -> void:
			if pressed:
				if not _selected_instance_ids.has(iid) and _selected_instance_ids.size() < 28:
					_selected_instance_ids.append(iid)
			else:
				_selected_instance_ids.erase(iid)
			_own_confirm_badge.text = "MODIFIED"
			_own_confirm_badge.add_theme_color_override("font_color", UIKit.GOLD_BRIGHT))
		_own_items_box.add_child(check)
	if not any_found:
		_own_items_box.add_child(UIKit.label("No server-verified tradeable items in bag.", 12, UIKit.DIM, true, true))

func _submit_offer(confirmed: bool) -> void:
	if _active_trade_id.is_empty():
		return
	var gold_offer := clampi(int(_gold_spin.value), 0, maxi(PlayerData.gold, 0))
	_gold_spin.value = gold_offer
	MMORPGNetwork.request_submit_trade_offer(_active_trade_id, _selected_instance_ids.duplicate(), gold_offer, confirmed)
	_own_confirm_badge.text = "CONFIRMED" if confirmed else "OFFER SENT"
	_own_confirm_badge.add_theme_color_override("font_color", UIKit.GOOD if confirmed else UIKit.GOLD_BRIGHT)

func _on_trade_session_updated(trade_id: String, summary: Dictionary) -> void:
	if not _open or _active_trade_id != trade_id:
		_open_window(trade_id)
	var my_peer := multiplayer.get_unique_id() if multiplayer.has_multiplayer_peer() else 1
	var initiator_peer := int(summary.get("initiator_peer", 0))
	var am_initiator := my_peer == initiator_peer
	var mine: Dictionary = summary.get("initiator" if am_initiator else "target", {})
	var theirs: Dictionary = summary.get("target" if am_initiator else "initiator", {})
	var partner_name := str(summary.get("target_name" if am_initiator else "initiator_name", "Partner"))
	_partner_title.text = "%s'S OFFER" % partner_name.to_upper()
	_own_confirm_badge.text = "CONFIRMED" if bool(mine.get("confirmed", false)) else "PENDING"
	_own_confirm_badge.add_theme_color_override("font_color", UIKit.GOOD if bool(mine.get("confirmed", false)) else UIKit.DIM)
	_partner_confirm_badge.text = "CONFIRMED" if bool(theirs.get("confirmed", false)) else "PENDING"
	_partner_confirm_badge.add_theme_color_override("font_color", UIKit.GOOD if bool(theirs.get("confirmed", false)) else UIKit.DIM)
	_partner_gold_label.text = "Gold Offered: %d" % int(theirs.get("gold", 0))
	for child in _partner_items_box.get_children():
		child.queue_free()
	var their_items: Variant = theirs.get("items", [])
	if their_items is Array and not (their_items as Array).is_empty():
		for entry_v in their_items:
			if entry_v is Dictionary:
				var entry: Dictionary = entry_v
				_partner_items_box.add_child(UIKit.label("• %s ×%d" % [str(entry.get("name", "Item")), int(entry.get("count", 1))], 13))
	else:
		_partner_items_box.add_child(UIKit.label("No items offered yet.", 12, UIKit.DIM))

func _on_trade_status_changed(trade_id: String, message: String, success: bool) -> void:
	if _active_trade_id == trade_id or _active_trade_id.is_empty():
		_status_label.text = message
		_status_label.add_theme_color_override("font_color", UIKit.GOOD if success else UIKit.BAD)

func _on_trade_closed(trade_id: String, reason: String, _completed: bool) -> void:
	if _pending_invite_id == trade_id:
		_invite_banner.visible = false
		_pending_invite_id = ""
	if _active_trade_id == trade_id:
		_status_label.text = reason
		_close_window()
