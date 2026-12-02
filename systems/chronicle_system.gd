# ChronicleSystem - the player-facing Chronicle of "The Unwritten".
#
# State lives inside PlayerData.stats["chronicle"], which is already part of the
# generic save payload. That keeps old saves compatible and avoids adding a new
# save-format hook. This autoload only *reads* quest state and *writes* story
# state; the quest system remains the single source of truth for deeds.
extends Node

signal chronicle_changed
signal chapter_unlocked(index: int)
signal beat_shown(quest_id: String, beat: Dictionary)
signal seal_answered(index: int, correct: bool)
signal sect_chosen(sect_id: String)
signal finale_ready
signal finale_resolved(good_ending: bool)
signal story_reloaded

const DATA_KEY := "chronicle"

func _ready() -> void:
	add_to_group("chronicle")
	PlayerData.quests_changed.connect(_on_quests_changed)
	# A save load happens after the world scene has bootstrapped, so the story
	# layer may already be showing the prologue from the default state. Re-sync
	# and let it discard that stale card once the loaded Chronicle is in place.
	SaveSystem.load_completed.connect(_on_save_load_completed)
	call_deferred("_sync")

# ---------------------------------------------------------------------------
# State
# ---------------------------------------------------------------------------
func _defaults() -> Dictionary:
	return {
		"chapter": 0,
		"opening_shown": false,
		"seals": [false, false, false],
		"seal_answers": [-1, -1, -1],
		"seal_wrong": 0,
		"sect": "",
		"finale": "",
		"finale_ready_seen": false,
		"beats": [],
		"consequences": [],
		"extras": [],
		"spawned": [],
		"archive_cleared": false,
	}

func _data() -> Dictionary:
	if not (PlayerData.stats.get(DATA_KEY, null) is Dictionary):
		PlayerData.stats[DATA_KEY] = {}
	var data: Dictionary = PlayerData.stats[DATA_KEY]
	var defaults: Dictionary = _defaults()
	for key in defaults.keys():
		if not data.has(key):
			data[key] = defaults[key]
	return data

func _on_quests_changed() -> void:
	_sync()

func _on_save_load_completed(success: bool) -> void:
	if success:
		reload()

## Re-read state after an external snapshot (for example an online character load).
func reload() -> void:
	_sync()
	story_reloaded.emit()
	chronicle_changed.emit()

func _sync() -> void:
	var data := _data()
	var changed := false

	# 1. Record any newly completed story quests as Chronicle beats.
	var done_story_quests := 0
	for quest_id in StoryDB.QUEST_BEATS.keys():
		if PlayerData.quest_state(str(quest_id)) == "done":
			done_story_quests += 1
	# An older save may already have many completed quests. Record them all, but
	# do not fire a card barrage: the Chronicle tab is the permanent record.
	var silent_migration := int(data.beats.size()) == 0 and done_story_quests > 3
	for quest_id in StoryDB.QUEST_BEATS.keys():
		var id := str(quest_id)
		if data.beats.has(id):
			continue
		if PlayerData.quest_state(id) != "done":
			continue
		var beat: Dictionary = StoryDB.QUEST_BEATS[quest_id]
		data.beats.append(id)
		var consequence := str(beat.get("consequence", ""))
		if consequence != "" and not data.consequences.has(consequence):
			data.consequences.append(consequence)
		changed = true
		# Some beats are the finale itself and already have a dedicated card.
		if not silent_migration and not bool(beat.get("silent", false)):
			beat_shown.emit(id, beat)

	# 2. Advance the chapter ladder. Chapters never regress.
	var computed := _computed_chapter()
	var old_chapter := int(data.chapter)
	if computed > old_chapter:
		data.chapter = computed
		changed = true
		if computed - old_chapter > 2:
			# A loaded save should not replay every chapter card at once.
			chapter_unlocked.emit(computed)
		else:
			for index in range(old_chapter + 1, computed + 1):
				chapter_unlocked.emit(index)

	# 3. The prologue card is shown once, independently of the chapter ladder.
	if not bool(data.opening_shown):
		chapter_unlocked.emit(0)

	# 4. Announce the final confrontation exactly once.
	if finale_available() and not bool(data.finale_ready_seen) and str(data.finale) == "":
		data.finale_ready_seen = true
		changed = true
		finale_ready.emit()

	if changed:
		chronicle_changed.emit()

func _requirements_met(definition: Dictionary) -> bool:
	for quest_id in definition.get("requires", []):
		if PlayerData.quest_state(str(quest_id)) != "done":
			return false
	return true

func _computed_chapter() -> int:
	var highest := 0
	for index in range(StoryDB.CHAPTERS.size()):
		var definition: Dictionary = StoryDB.CHAPTERS[index]
		if not _requirements_met(definition):
			continue
		# The good ending is the only ending that opens the epilogue. The bad
		# ending is a real ending, not a failure state to walk back from.
		if str(definition.get("id", "")) == "epilogue" and str(_data().get("finale", "")) != "held":
			continue
		highest = index
	return highest

func chapter_index() -> int:
	return clampi(int(_data().get("chapter", 0)), 0, StoryDB.CHAPTERS.size() - 1)

func current_chapter() -> Dictionary:
	return StoryDB.CHAPTERS[chapter_index()]

func chapter_definition(index: int) -> Dictionary:
	if index < 0 or index >= StoryDB.CHAPTERS.size():
		return {}
	return StoryDB.CHAPTERS[index]

func chapter_unlocked_for_player(index: int) -> bool:
	if index < 0 or index >= StoryDB.CHAPTERS.size():
		return false
	return index <= chapter_index()

func chapter_locked(index: int) -> bool:
	return not chapter_unlocked_for_player(index)

func opening_shown() -> bool:
	return bool(_data().get("opening_shown", false))

func acknowledge_opening() -> void:
	var data := _data()
	if bool(data.opening_shown):
		return
	data.opening_shown = true
	chronicle_changed.emit()

func chapter_title_line() -> String:
	var chapter: Dictionary = current_chapter()
	return "%s: %s" % [str(chapter.get("eyebrow", "CHAPTER")), str(chapter.get("title", ""))]

# ---------------------------------------------------------------------------
# Deeds, Ink and Fade
# ---------------------------------------------------------------------------
func beats() -> Array:
	return _data().get("beats", []).duplicate()

func consequences() -> Array:
	return _data().get("consequences", []).duplicate()

func extras() -> Array:
	return _data().get("extras", []).duplicate()

func ink() -> int:
	var data := _data()
	var total: int = int(data.get("beats", []).size()) + int(data.get("extras", []).size())
	for seal_open in data.get("seals", []):
		if bool(seal_open):
			total += 1
	if bool(data.get("archive_cleared", false)):
		total += 1
	return total

func max_ink() -> int:
	# Story beats, three seals, the optional hundredth-floor record, and the
	# "archive_cleared" flag that goes with it.
	return StoryDB.QUEST_BEATS.size() + 3 + 2

func fade_ratio() -> float:
	var data := _data()
	var ending := str(data.get("finale", ""))
	if ending == "held":
		return 0.08
	if ending == "unwritten":
		return 1.0
	return clampf(float(chapter_index()) / float(StoryDB.CHAPTERS.size() - 1), 0.0, 1.0)

func fade_label() -> String:
	var ratio := fade_ratio()
	if ratio >= 0.98:
		return "Unwritten"
	if ratio <= 0.1:
		return "Held"
	if ratio < 0.35:
		return "Thinning"
	if ratio < 0.7:
		return "Fading"
	return "Eaten at the edges"

func record_archive_descent() -> void:
	var data := _data()
	if bool(data.archive_cleared):
		return
	data.archive_cleared = true
	data.extras.append({
		"title": "The hundredth floor",
		"lines": ["You stood at the bottom of the hundred floors and the Archive was still below you, waiting, patient as frost."],
		"consequence": "The deepest floor was cleared, and the Archive noticed."
	})
	chronicle_changed.emit()

# ---------------------------------------------------------------------------
# Seals
# ---------------------------------------------------------------------------
func seals_unlocked() -> bool:
	return PlayerData.quest_state("q_archive_seals") in ["active", "done"] or chapter_index() >= 6

func seals_complete() -> bool:
	for opened in _data().get("seals", []):
		if not bool(opened):
			return false
	return true

func seals_opened_count() -> int:
	var count := 0
	for opened in _data().get("seals", []):
		if bool(opened):
			count += 1
	return count

func seal_opened(index: int) -> bool:
	var seals: Array = _data().get("seals", [])
	return index >= 0 and index < seals.size() and bool(seals[index])

func seal_answer(index: int) -> int:
	var answers: Array = _data().get("seal_answers", [])
	return int(answers[index]) if index >= 0 and index < answers.size() else -1

func answer_seal(index: int, answer_index: int) -> bool:
	var data := _data()
	if not seals_unlocked():
		return false
	if index < 0 or index >= StoryDB.SEALS.size():
		return false
	if seal_opened(index):
		return false
	var seal: Dictionary = StoryDB.SEALS[index]
	var answers: Array = seal.get("answers", [])
	if answer_index < 0 or answer_index >= answers.size():
		return false
	var seal_id := str(seal.get("id", "seal_%d" % (index + 1)))
	var stored: Array = data.seal_answers
	stored[index] = answer_index
	if answer_index == int(seal.get("truth", -1)):
		var opened: Array = data.seals
		opened[index] = true
		PlayerData.notify("seal", seal_id, 1)
		# In an online production session the backend owns quest progress, so
		# mirror the UI answer into the same objective stream as kills/talks.
		MMORPGNetwork.request_story_event("seal", seal_id)
		seal_answered.emit(index, true)
		data.seal_wrong = 0
	else:
		data.seal_wrong = int(data.seal_wrong) + 1
		seal_answered.emit(index, false)
	chronicle_changed.emit()
	_sync()
	return true

func seal_whisper(index: int) -> String:
	if index < 0 or index >= StoryDB.SEALS.size():
		return ""
	return str(StoryDB.SEALS[index].get("truth_line", ""))

# ---------------------------------------------------------------------------
# Sect invitations
# ---------------------------------------------------------------------------
func invitations_open() -> bool:
	return PlayerData.quest_state("q_two_invitations") == "done"

func sect_choice() -> String:
	return str(_data().get("sect", ""))

func can_choose_sect() -> bool:
	return invitations_open() and sect_choice() == ""

func sect_definition(sect_id: String) -> Dictionary:
	return StoryDB.SECTS.get(sect_id, {})

func choose_sect(sect_id: String) -> bool:
	if not can_choose_sect():
		return false
	if not StoryDB.SECTS.has(sect_id):
		return false
	var data := _data()
	data.sect = sect_id
	var definition: Dictionary = StoryDB.SECTS[sect_id]
	var consequence := str(definition.get("consequence", ""))
	if consequence != "" and not data.consequences.has(consequence):
		data.consequences.append(consequence)
	sect_chosen.emit(sect_id)
	chronicle_changed.emit()
	_sync()
	return true

# ---------------------------------------------------------------------------
# Final confrontation
# ---------------------------------------------------------------------------
func finale_available() -> bool:
	if str(_data().get("finale", "")) != "":
		return false
	if not seals_complete():
		return false
	return PlayerData.quest_state("q_margin") == "active"

func ending() -> String:
	return str(_data().get("finale", ""))

func outcome_value(key: String) -> String:
	match key:
		"sect":
			return sect_choice()
		"finale":
			return ending()
		"seals":
			return "open" if seals_complete() else "closed"
		"chapter":
			return str(chapter_index())
	return ""

func resolve_finale(refuse_margin: bool) -> bool:
	if not finale_available():
		return false
	var data := _data()
	data.finale = "held" if refuse_margin else "unwritten"
	if refuse_margin:
		PlayerData.grant_title(str(StoryDB.MARGIN.get("good_title", "Unwritten")))
		var consequence := str(StoryDB.MARGIN.get("good_summary", ""))
		if consequence != "" and not data.consequences.has(consequence):
			data.consequences.append(consequence)
	else:
		PlayerData.grant_title(str(StoryDB.MARGIN.get("bad_title", "The Clean Page")))
		var bad_consequence := str(StoryDB.MARGIN.get("bad_summary", ""))
		if bad_consequence != "" and not data.consequences.has(bad_consequence):
			data.consequences.append(bad_consequence)
	# The quest itself is resolved here so the UI choice is authoritative.
	PlayerData.notify("margin", "confront", 1)
	MMORPGNetwork.request_story_event("margin", "confront")
	# Queue the ending card before completing the quest: completion can unlock
	# the epilogue chapter, and the ending should be read first.
	finale_resolved.emit(refuse_margin)
	PlayerData.complete_quest("q_margin")
	chronicle_changed.emit()
	_sync()
	return true

# ---------------------------------------------------------------------------
# Epilogue actors
# ---------------------------------------------------------------------------
func needs_epilogue_actors() -> bool:
	return ending() == "held"

func story_actor_spawned(actor_name: String) -> bool:
	return _data().get("spawned", []).has(actor_name)

func mark_story_actor_spawned(actor_name: String) -> void:
	var data := _data()
	if data.spawned.has(actor_name):
		return
	data.spawned.append(actor_name)
	chronicle_changed.emit()

# ---------------------------------------------------------------------------
# Convenience for UI
# ---------------------------------------------------------------------------
func status_line() -> String:
	if finale_available():
		return "The Archive hall is open. The Margin is waiting."
	if ending() == "unwritten":
		return "The clean page. Nothing is being written, and nothing is being lost."
	if seals_unlocked() and not seals_complete():
		return "Answer the Archive seals (%d/3)." % seals_opened_count()
	if can_choose_sect():
		return "Two invitations wait. Choose a sect in the Chronicle, or choose neither."
	return str(current_chapter().get("summary", ""))
