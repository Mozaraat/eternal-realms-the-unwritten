# Schools are places of instruction, not classes. A student enrols, studies a
# discipline they could not have learned alone, then develops it through use.
extends Node

const SAVE_KEY := "school_state_v1"

const SCHOOLS: Dictionary = {
	"elyndor_common": {
		"name": "Elyndor Common School",
		"teacher": "Mistress Aline",
		"location": "Elyndor plaza",
		"min_age": 5,
		"desc": "Letters, reckoning, fieldcraft and the discipline of a healthy body.",
		"skills": ["unarmed", "strength", "constitution", "exploration", "swimming", "wisdom", "knowledge", "observation", "cooking", "herbalism"],
	},
	"house_of_blade": {
		"name": "House of the Blade",
		"teacher": "Master Ren",
		"location": "Arcane Spire training yard",
		"min_age": 6,
		"entry": {"fee": 25, "recommendation": "elyndor_common", "recommendation_lessons": 2,
			"special": {"skill": "strength", "value": 6.0, "label": "Strength 6"}},
		"desc": "Footwork, weapon forms, guard work and the patience to read an opponent.",
		"skills": ["swordsmanship", "spear_mastery", "shield", "precision", "evasion", "strength", "constitution", "dual_wield"],
	},
	"arcane_academy": {
		"name": "Arcane Academy",
		"teacher": "Archmage Lira",
		"location": "Arcane Spire",
		"min_age": 7,
		"entry": {"fee": 40, "recommendation": "elyndor_common", "recommendation_lessons": 2,
			"special": {"skill": "wisdom", "value": 6.0, "label": "Wisdom 6"}},
		"desc": "Elemental theory, attunement, spiritual perception and careful enchantment.",
		"skills": ["elemental_magic", "arcane_attunement", "spiritual_sense", "enchanting", "knowledge", "ancient_lore"],
	},
	"rangers_lodge": {
		"name": "Ranger's Lodge",
		"teacher": "Old Man Thoren",
		"location": "Elyndor outskirts",
		"min_age": 6,
		"entry": {"fee": 15, "recommendation": "elyndor_common", "recommendation_lessons": 2,
			"special": {"item": "wolf_pelt", "count": 1, "label": "a wolf pelt as proof of the hunt"}},
		"desc": "Bows, tracking, quiet movement and the habits that keep a hunter alive.",
		"skills": ["archery", "tracking", "stealth", "monster_lore", "exploration", "marine_lore"],
	},
	"forge_hall": {
		"name": "Forge Hall",
		"teacher": "Gorrim the Smith",
		"location": "Elyndor smithy",
		"min_age": 6,
		"entry": {"fee": 20, "recommendation": "elyndor_common", "recommendation_lessons": 2,
			"special": {"skill": "mining", "value": 6.0, "label": "Mining 6"}},
		"desc": "Ore, heat, hammer work and the patient appraisal of made things.",
		"skills": ["smithing", "mining", "strength", "constitution", "appraisal", "bartering"],
	},
	# The Grand School keeps its own city at Highvale; the University is the
	# crown of Aurelian Reach. Both remain unknown until Goldvale is reached.
	"aurelian_grand_school": {
		"name": "Grand School of Highvale",
		"teacher": "Chancellor Vey",
		"location": "Highvale · Scholars' Hill",
		"min_age": 5,
		"hidden": true,
		"region": "Goldvale Downs",
		"entry": {"fee": 150, "recommendation": "elyndor_common", "recommendation_lessons": 4,
			"special": {"skill": "knowledge", "value": 12.0, "label": "Knowledge 12"}},
		"desc": "Highvale's Grand School is the largest in the realm: letters, numbers, law, fieldcraft, craft and the discipline of a healthy body under one roof.",
		"skills": ["unarmed", "strength", "constitution", "exploration", "swimming", "wisdom", "knowledge", "observation", "cooking", "herbalism",
			"farming", "mining", "woodcutting", "fishing", "archery", "swordsmanship", "shield", "spear_mastery", "bartering", "appraisal",
			"tracking", "stealth", "monster_lore", "precision", "evasion", "agility", "smithing", "alchemy"],
	},
	"aurelian_university": {
		"name": "Aurelian University",
		"teacher": "Rector Maelis",
		"location": "Aurelian Reach · University Quarter",
		"min_age": 12,
		"hidden": true,
		"region": "Goldvale Downs",
		"entry": {"fee": 350, "recommendation": "aurelian_grand_school", "recommendation_lessons": 3,
			"special": {"skill": "cultivation", "value": 12.0, "label": "Cultivation 12"}},
		"desc": "The realm's highest seat of learning: advanced theory, cultivation, the elemental affinities, ancient history and the deeper crafts.",
		"skills": ["cultivation", "elemental_magic", "arcane_attunement", "spiritual_sense", "enchanting", "alchemy", "ancient_lore", "archaeology",
			"wisdom", "knowledge", "observation", "appraisal", "monster_lore", "dungeon_delving", "precision", "swordsmanship", "shield", "dual_wield",
			"fire_affinity", "water_affinity", "wind_affinity", "earth_affinity", "lightning_affinity", "ice_affinity"],
	},
}

const TEACHER_SCHOOL: Dictionary = {
	"Mistress Aline": "elyndor_common",
	"Master Ren": "house_of_blade",
	"Archmage Lira": "arcane_academy",
	"Apprentice Kael": "arcane_academy",
	"Old Man Thoren": "rangers_lodge",
	"Gorrim the Smith": "forge_hall",
	"Chancellor Vey": "aurelian_grand_school",
	"Professor Orla": "aurelian_grand_school",
	"Rector Maelis": "aurelian_university",
	"Professor Dain": "aurelian_university",
}

const ROLE_SCHOOL: Dictionary = {
	"teacher": "elyndor_common",
	"tutor": "elyndor_common",
	"swordmaster": "house_of_blade",
	"mage": "arcane_academy",
	"scholar": "arcane_academy",
	"hunter": "rangers_lodge",
	"ranger": "rangers_lodge",
	"smith": "forge_hall",
	"craftsman": "forge_hall",
}

func _ensure_state() -> Dictionary:
	var saved: Variant = PlayerData.stats.get(SAVE_KEY)
	if not saved is Dictionary:
		saved = {}
		PlayerData.stats[SAVE_KEY] = saved
	var state: Dictionary = saved
	if not state.get("lessons", {}) is Dictionary:
		state["lessons"] = {}
	return state

func reset() -> void:
	PlayerData.stats[SAVE_KEY] = {"school": "", "lessons": {}, "enrolled_at": 0.0}

func enrolled_school() -> String:
	return str(_ensure_state().get("school", ""))

func is_enrolled(school_id: String) -> bool:
	return enrolled_school() == school_id

func school_name(school_id: String) -> String:
	return str(SCHOOLS.get(school_id, {}).get("name", school_id.capitalize()))

func school_teacher(school_id: String) -> String:
	return str(SCHOOLS.get(school_id, {}).get("teacher", "a teacher"))

func school_min_age(school_id: String) -> int:
	return int(SCHOOLS.get(school_id, {}).get("min_age", 5))

func school_entry(school_id: String) -> Dictionary:
	return SCHOOLS.get(school_id, {}).get("entry", {})

func _total_lessons() -> int:
	var lessons: Dictionary = _ensure_state().get("lessons", {})
	var total := 0
	for skill_id in lessons.keys():
		total += int(lessons[skill_id])
	return total

func _special_met(special: Dictionary) -> bool:
	if special.is_empty():
		return false
	var player: Node = GameManager.player
	if special.has("skill"):
		if player == null or player.get("skills") == null:
			return false
		var skills: Variant = player.get("skills")
		return float(skills.call("get_value", str(special["skill"]))) >= float(special.get("value", 0.0))
	if special.has("item"):
		return PlayerData.count_item(str(special["item"])) >= int(special.get("count", 1))
	return false

## Describes every accepted route, in the order the enrolment code tries them.
func entry_summary(school_id: String) -> String:
	var entry: Dictionary = school_entry(school_id)
	if entry.is_empty():
		return "Open to all"
	var parts: Array[String] = []
	var fee: int = int(entry.get("fee", 0))
	if fee > 0:
		parts.append("%dg fee" % fee)
	var feeder := str(entry.get("recommendation", ""))
	if feeder != "":
		parts.append("a recommendation (%d lessons at %s)" % [int(entry.get("recommendation_lessons", 2)), school_name(feeder)])
	var special: Dictionary = entry.get("special", {})
	if not special.is_empty():
		parts.append(str(special.get("label", "a special case")))
	if parts.size() <= 1:
		return parts[0] if not parts.is_empty() else "Open to all"
	var head := PackedStringArray()
	for i in range(parts.size() - 1):
		head.append(parts[i])
	return ", ".join(head) + " or " + parts[parts.size() - 1]

## Returns the route the player would be admitted by (recommendation first, then
## demonstrated merit, then paid tuition), or ok=false with the unmet entry terms.
func entry_status(school_id: String) -> Dictionary:
	var entry: Dictionary = school_entry(school_id)
	if entry.is_empty():
		return {"ok": true, "route": "open", "fee": 0, "summary": "Open to all"}
	var fee: int = int(entry.get("fee", 0))
	var feeder := str(entry.get("recommendation", ""))
	var recommendation_ready := feeder != "" and enrolled_school() == feeder \
		and _total_lessons() >= int(entry.get("recommendation_lessons", 2))
	var special: Dictionary = entry.get("special", {})
	var special_ready: bool = not special.is_empty() and _special_met(special)
	var can_pay: bool = fee <= 0 or PlayerData.gold >= fee
	var route := ""
	if fee <= 0:
		route = "open"
	elif recommendation_ready:
		route = "recommendation"
	elif special_ready:
		route = "special"
	elif can_pay:
		route = "fee"
	return {
		"ok": route != "",
		"route": route,
		"fee": fee,
		"summary": entry_summary(school_id),
		"recommendation_ready": recommendation_ready,
		"special_ready": special_ready,
		"can_pay": can_pay,
		"reason": "" if route != "" else "Enrolment needs %s." % entry_summary(school_id),
	}

func school_for_teacher(npc_name: String, role: String = "") -> String:
	if TEACHER_SCHOOL.has(npc_name):
		return str(TEACHER_SCHOOL[npc_name])
	return str(ROLE_SCHOOL.get(role, ""))

## A hidden school is unknown until its region has been reached. Enrolment also
## reveals it, so a student never loses access to the place they study.
func is_school_discovered(school_id: String) -> bool:
	var school: Dictionary = SCHOOLS.get(school_id, {})
	if not bool(school.get("hidden", false)):
		return true
	if is_enrolled(school_id):
		return true
	var region := str(school.get("region", ""))
	return region != "" and PlayerData.zones.has(region)

func visible_school_ids() -> Array[String]:
	var out: Array[String] = []
	for school_id in SCHOOLS.keys():
		if is_school_discovered(str(school_id)):
			out.append(str(school_id))
	return out

func school_teaching(skill_id: String) -> String:
	for school_id in SCHOOLS.keys():
		var taught: Array = SCHOOLS[school_id].get("skills", [])
		if skill_id in taught:
			return str(school_id)
	return ""

func enroll(school_id: String) -> bool:
	if not SCHOOLS.has(school_id):
		return false
	var player: Node = GameManager.player
	if player == null:
		return false
	var age: float = float(player.get("current_age"))
	if age < float(school_min_age(school_id)):
		EventBus.toast.emit("%s accepts students from age %d." % [school_name(school_id), school_min_age(school_id)], "info")
		return false
	var state: Dictionary = _ensure_state()
	if str(state.get("school", "")) == school_id:
		EventBus.toast.emit("You are already enrolled at %s." % school_name(school_id), "info")
		return false
	var entry: Dictionary = entry_status(school_id)
	if not bool(entry.get("ok", false)):
		EventBus.toast.emit(str(entry.get("reason", "The school will not admit you yet.")), "warning")
		return false
	var route: String = str(entry.get("route", "open"))
	if route == "fee":
		var fee: int = int(entry.get("fee", 0))
		if not PlayerData.spend_gold(fee):
			EventBus.toast.emit("You need %dg for tuition at %s." % [fee, school_name(school_id)], "warning")
			return false
	state["school"] = school_id
	state["enrolled_at"] = GameManager.get_game_time_years()
	match route:
		"fee":
			EventBus.toast.emit("Paid %dg tuition — enrolled at %s" % [int(entry.get("fee", 0)), school_name(school_id)], "levelup")
		"recommendation":
			EventBus.toast.emit("Accepted on recommendation — enrolled at %s" % school_name(school_id), "levelup")
		"special":
			EventBus.toast.emit("Accepted on merit — enrolled at %s" % school_name(school_id), "levelup")
		_:
			EventBus.toast.emit("Enrolled at %s" % school_name(school_id), "levelup")
	EventBus.activity.emit("Enrolled at %s under %s" % [school_name(school_id), school_teacher(school_id)], "world")
	return true

func learnable_skills(school_id: String) -> Array[String]:
	var out: Array[String] = []
	if not SCHOOLS.has(school_id):
		return out
	var player: Node = GameManager.player
	if player == null or player.get("skills") == null:
		return out
	var skills = player.get("skills")
	var age: float = float(player.get("current_age"))
	for skill_value in SCHOOLS[school_id].get("skills", []):
		var skill_id: String = str(skill_value)
		if not SkillSystem.SKILLS.has(skill_id) or skills.is_skill_discovered(skill_id):
			continue
		if age < float(maxi(school_min_age(school_id), skills.min_age_for(skill_id))):
			continue
		out.append(skill_id)
	return out

func can_learn(school_id: String, skill_id: String) -> Dictionary:
	if not SCHOOLS.has(school_id):
		return {"ok": false, "reason": "Unknown school."}
	if not SCHOOLS[school_id].get("skills", []).has(skill_id):
		return {"ok": false, "reason": "This school does not teach that discipline."}
	var player: Node = GameManager.player
	if player == null or player.get("skills") == null:
		return {"ok": false, "reason": "No student present."}
	if enrolled_school() != school_id:
		return {"ok": false, "reason": "Enrol at %s first." % school_name(school_id)}
	var skills = player.get("skills")
	var age: float = float(player.get("current_age"))
	var min_age: int = maxi(school_min_age(school_id), skills.min_age_for(skill_id))
	if age < float(min_age):
		return {"ok": false, "reason": "%s opens at age %d." % [str(SkillSystem.SKILLS.get(skill_id, {}).get("name", skill_id)), min_age]}
	if skills.is_skill_discovered(skill_id):
		return {"ok": false, "reason": "You already know this discipline."}
	return {"ok": true, "reason": ""}

func learn(school_id: String, skill_id: String) -> bool:
	var check: Dictionary = can_learn(school_id, skill_id)
	if not bool(check.get("ok", false)):
		EventBus.toast.emit(str(check.get("reason", "The lesson cannot begin.")), "info")
		return false
	var player: Node = GameManager.player
	var skills = player.get("skills")
	var skill_name: String = str(SkillSystem.SKILLS[skill_id].get("name", skill_id))
	if not skills.discover_skill(skill_id, "studied at %s" % school_name(school_id)):
		return false
	skills.train(skill_id, 2.5, true)
	var state: Dictionary = _ensure_state()
	var lessons: Dictionary = state.get("lessons", {})
	lessons[skill_id] = int(lessons.get(skill_id, 0)) + 1
	state["lessons"] = lessons
	EventBus.toast.emit("Learned %s at %s" % [skill_name, school_name(school_id)], "levelup")
	EventBus.activity.emit("Studied %s under %s at %s" % [skill_name, school_teacher(school_id), school_name(school_id)], "skill")
	return true

func lesson_count(skill_id: String) -> int:
	var lessons: Dictionary = _ensure_state().get("lessons", {})
	return int(lessons.get(skill_id, 0))
