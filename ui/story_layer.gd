# StoryLayer - cinematic, non-blocking delivery for "The Unwritten".
#
# Chapter cards are queued and shown one at a time over gameplay. They never
# pause the simulation and never take mouse focus away from the world unless a
# card is actually on screen. The Chronicle tab remains the permanent record.
extends CanvasLayer

const CARD_BG := Color(0.035, 0.042, 0.072, 0.965)
const CARD_BORDER := Color(0.78, 0.62, 0.95, 0.92)

var _root: Control
var _center: CenterContainer
var _card: PanelContainer
var _eyebrow: Label
var _title: Label
var _body: VBoxContainer
var _hint: Label
var _whisper: Label

var _queue: Array = []
var _queued_keys: Dictionary = {}
var _shown_keys: Dictionary = {}
var _showing: bool = false
var _generation: int = 0
var _current_kind: String = ""
var _current_key: String = ""
var _current_index: int = -1
var _card_tween: Tween
var _whisper_tween: Tween

func _ready() -> void:
	layer = 7
	_build()
	ChronicleSystem.chapter_unlocked.connect(_on_chapter_unlocked)
	ChronicleSystem.beat_shown.connect(_on_beat_shown)
	ChronicleSystem.finale_ready.connect(_on_finale_ready)
	ChronicleSystem.finale_resolved.connect(_on_finale_resolved)
	ChronicleSystem.story_reloaded.connect(_on_story_reloaded)
	call_deferred("_bootstrap")

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_center = CenterContainer.new()
	_center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_center)

	_card = UIKit.panel(CARD_BG, CARD_BORDER, 16, 2)
	_card.custom_minimum_size = Vector2(_card_width(), 0.0)
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.visible = false
	_center.add_child(_card)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 10)
	_card.add_child(stack)

	var banner := HBoxContainer.new()
	banner.add_theme_constant_override("separation", 8)
	stack.add_child(banner)
	var star := UIKit.label("✦", 16, Color(0.86, 0.72, 0.98))
	star.custom_minimum_size.x = 18.0
	star.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	banner.add_child(star)
	_eyebrow = UIKit.label("THE UNWRITTEN", 12, Color(0.80, 0.68, 0.98))
	banner.add_child(_eyebrow)

	_title = UIKit.label("", 25, Color(0.96, 0.92, 0.84), false, true)
	stack.add_child(_title)

	var rule := ColorRect.new()
	rule.color = Color(0.78, 0.62, 0.95, 0.50)
	rule.custom_minimum_size = Vector2(0, 1)
	stack.add_child(rule)

	_body = VBoxContainer.new()
	_body.add_theme_constant_override("separation", 7)
	stack.add_child(_body)

	_hint = UIKit.label("Click or press Space to continue", 10, Color(0.62, 0.60, 0.72))
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stack.add_child(_hint)

	# Margin whispers sit at the lower third, away from the center card.
	var whisper_anchor := MarginContainer.new()
	whisper_anchor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	whisper_anchor.add_theme_constant_override("margin_left", 60)
	whisper_anchor.add_theme_constant_override("margin_right", 60)
	whisper_anchor.add_theme_constant_override("margin_bottom", 86)
	whisper_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(whisper_anchor)
	var whisper_box := VBoxContainer.new()
	whisper_box.alignment = BoxContainer.ALIGNMENT_END
	whisper_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	whisper_anchor.add_child(whisper_box)
	_whisper = UIKit.label("", 17, Color(0.84, 0.78, 0.98), false, true)
	_whisper.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_whisper.modulate.a = 0.0
	_whisper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	whisper_box.add_child(_whisper)

func _card_width() -> float:
	return clampf(get_viewport().get_visible_rect().size.x - 140.0, 320.0, 760.0)

func _bootstrap() -> void:
	var current := ChronicleSystem.chapter_index()
	if not ChronicleSystem.opening_shown():
		if current > 0:
			# A loaded save has already lived through the prologue; do not
			# replay it just because the opening flag predates this system.
			ChronicleSystem.acknowledge_opening()
			_enqueue_chapter(current)
		else:
			_enqueue_chapter(0)
	elif current > 0:
		# Returning to a save: a single chapter recap, never the prologue again.
		_enqueue_chapter(current)
	_display_next()

# ---------------------------------------------------------------------------
# Signal intake
# ---------------------------------------------------------------------------
func _on_story_reloaded() -> void:
	# An external snapshot (online character or loaded save) replaced the story
	# state: discard anything queued for the previous state. Replay the current
	# chapter only if this session has not already finished showing it, so a
	# respawn does not retell a chapter. Track completion separately from
	# queuing: state can be replaced while a card is still waiting, and that
	# card must not be lost.
	var current := ChronicleSystem.chapter_index()
	var replay := (current > 0 or not ChronicleSystem.opening_shown()) and not _shown_keys.has("chapter:%d" % current)
	_queue.clear()
	_queued_keys.clear()
	_generation += 1
	_showing = false
	_current_kind = ""
	_current_key = ""
	_current_index = -1
	if _card_tween and _card_tween.is_valid():
		_card_tween.kill()
	if _card != null:
		_card.visible = false
		_card.modulate.a = 1.0
	if not ChronicleSystem.opening_shown() and current > 0:
		ChronicleSystem.acknowledge_opening()
	if replay:
		_enqueue_chapter(current)
	_display_next()

func _on_chapter_unlocked(index: int) -> void:
	_enqueue_chapter(index)

func _on_beat_shown(quest_id: String, beat: Dictionary) -> void:
	var key := "beat:%s" % quest_id
	if _queued_keys.has(key):
		return
	_queued_keys[key] = true
	_queue.append({
		"kind": "beat",
		"key": key,
		"eyebrow": "THE CHRONICLE RECORDS",
		"title": str(beat.get("title", "A deed")),
		"lines": beat.get("lines", []),
		"duration": 5.5,
	})
	_display_next()

func _on_finale_ready() -> void:
	var key := "finale_ready"
	if _queued_keys.has(key):
		return
	_queued_keys[key] = true
	_queue.append({
		"kind": "finale_ready",
		"key": key,
		"eyebrow": "THE ARCHIVE",
		"title": "The hall of silver glass",
		"lines": [
			"At the end of the Archive stands a figure made entirely of absence. It has been waiting a very long time.",
			"Open your Chronicle (%s) when you are ready. The seals are open. The choice is final." % UIKit.binding_text("menu_chronicle")
		],
		"duration": 8.0,
	})
	_display_next()

func _on_finale_resolved(good_ending: bool) -> void:
	var key := "finale_resolved"
	_queued_keys[key] = true
	if good_ending:
		_queue.append({
			"kind": "ending",
			"key": key,
			"eyebrow": "THE MARGIN",
			"title": "You cannot unwrite what is held",
			"lines": [
				str(StoryDB.MARGIN.get("refusal", "")),
				str(StoryDB.MARGIN.get("good_summary", "")),
				"The Ledger-glass is quiet. The margins are holding."
			],
			"duration": 10.0,
		})
	else:
		_queue.append({
			"kind": "ending",
			"key": key,
			"eyebrow": "THE CLEAN PAGE",
			"title": "A silence with nothing in it",
			"lines": [
				str(StoryDB.MARGIN.get("bad_summary", "")),
				"Somewhere above, the living world keeps talking. You are no longer part of the conversation."
			],
			"duration": 10.0,
		})
	_display_next()

func _enqueue_chapter(index: int) -> void:
	if index < 0 or index >= StoryDB.CHAPTERS.size():
		return
	var key := "chapter:%d" % index
	if _queued_keys.has(key):
		return
	_queued_keys[key] = true
	var definition: Dictionary = StoryDB.CHAPTERS[index]
	_queue.append({
		"kind": "chapter",
		"key": key,
		"index": index,
		"eyebrow": str(definition.get("eyebrow", "CHAPTER")),
		"title": str(definition.get("title", "")),
		"lines": definition.get("lines", []),
		"duration": 8.5,
	})
	_display_next()

# ---------------------------------------------------------------------------
# Card queue
# ---------------------------------------------------------------------------
func _display_next() -> void:
	if _showing or _queue.is_empty() or _card == null:
		return
	var entry: Dictionary = _queue.pop_front()
	_showing = true
	_generation += 1
	var generation := _generation
	_current_kind = str(entry.get("kind", "chapter"))
	_current_key = str(entry.get("key", ""))
	_current_index = int(entry.get("index", -1))

	_eyebrow.text = str(entry.get("eyebrow", "THE UNWRITTEN"))
	_title.text = str(entry.get("title", ""))
	UIKit.clear(_body)
	for line in entry.get("lines", []):
		_body.add_child(UIKit.label(str(line), 14, Color(0.86, 0.88, 0.93), false, true))

	_card.custom_minimum_size = Vector2(_card_width(), 0.0)
	_card.visible = true
	_card.modulate.a = 0.0
	if _card_tween and _card_tween.is_valid():
		_card_tween.kill()
	_card_tween = create_tween()
	_card_tween.tween_property(_card, "modulate:a", 1.0, 0.45)

	var duration := float(entry.get("duration", 7.0))
	if _current_kind == "chapter" and _current_index >= 0 and _current_index < StoryDB.CHAPTERS.size():
		show_whisper(str(StoryDB.CHAPTERS[_current_index].get("whisper", "")), 3.4)
	var timer := get_tree().create_timer(duration)
	timer.timeout.connect(func() -> void:
		if _generation == generation and _showing:
			_finish_card())

func _finish_card() -> void:
	if not _showing:
		return
	_showing = false
	if _current_key != "":
		_shown_keys[_current_key] = true
	if _current_kind == "chapter" and _current_index == 0:
		ChronicleSystem.acknowledge_opening()
	if _card_tween and _card_tween.is_valid():
		_card_tween.kill()
	_card_tween = create_tween()
	_card_tween.tween_property(_card, "modulate:a", 0.0, 0.3)
	_card_tween.tween_callback(func() -> void:
		_card.visible = false
		_display_next())

func _input(event: InputEvent) -> void:
	if not _showing:
		return
	# Never steal a click or key from a modal (menu, dialogue, map, station).
	if UIStack.depth() > 0:
		return
	var dismiss := false
	if event is InputEventMouseButton and event.pressed:
		dismiss = true
	elif event is InputEventKey and event.pressed and not event.echo:
		var key := UIKit.event_key(event)
		dismiss = key in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_ESCAPE]
	if dismiss:
		get_viewport().set_input_as_handled()
		_finish_card()

# ---------------------------------------------------------------------------
# Margin whispers
# ---------------------------------------------------------------------------
func show_whisper(text: String, hold: float = 2.4) -> void:
	if text.strip_edges() == "" or _whisper == null:
		return
	_whisper.text = text
	if _whisper_tween and _whisper_tween.is_valid():
		_whisper_tween.kill()
	_whisper.modulate.a = 0.0
	_whisper_tween = create_tween()
	_whisper_tween.tween_property(_whisper, "modulate:a", 1.0, 0.5)
	_whisper_tween.tween_interval(hold)
	_whisper_tween.tween_property(_whisper, "modulate:a", 0.0, 0.8)
