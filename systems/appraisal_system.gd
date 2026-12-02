# Field appraisal: identify creatures, resources, structures and hidden properties.
extends Node

signal appraisal_completed(title: String, details: Array[String], quality: float)
signal item_appraised(inst: Dictionary, details: Array[String], quality: float)

const ITEM_ORIGINS: Array[String] = [
	"Elyndor smithies", "the Goldvale Downs", "the Sunken Coast", "the Hollowmere marshes",
	"the northern taiga", "Aurelian Reach", "a travelling caravan", "the old Spire workshops",
	"the rainforest interior", "a forgotten frontier camp",
]
const ITEM_MAKERS: Array[String] = [
	"a journeyman smith", "a Goldvale armourer", "a retired ranger", "a village carpenter",
	"a Spire enchanter", "an unknown hand", "a caravan armorer", "a marshland hideworker",
]

func _quality() -> float:
	var player: Node = GameManager.player
	var value: float = 0.0
	if player != null:
		var skill_system := player.get_node_or_null("SkillSystem") as SkillSystem
		if skill_system != null:
			value = skill_system.get_value("appraisal")
		elif player.get("skills") != null and player.skills.has_method("get_value"):
			value = float(player.skills.get_value("appraisal"))
	return clampf(0.25 + value / 90.0, 0.25, 1.0)

func _train_appraisal(amount: float) -> void:
	var player: Node = GameManager.player
	if player == null:
		return
	var skill_system := player.get_node_or_null("SkillSystem") as SkillSystem
	if skill_system != null:
		skill_system.train("appraisal", amount)
	elif player.get("skills") != null and player.skills.has_method("train"):
		player.skills.train("appraisal", amount)

## Appraise a carried or equipped item. The first appraisal trains the skill and
## stores the findings on the item instance; a later, keener appraisal replaces
## weak notes but never charges extra time for the same answer.
func appraise_item(inst: Dictionary) -> Dictionary:
	var empty_details: Array[String] = []
	var out: Dictionary = {"ok": false, "title": "", "details": empty_details, "quality": 0.0}
	if inst.is_empty() or not ItemDB.has_item(str(inst.get("id", ""))):
		EventBus.toast.emit("There is nothing here to appraise", "info")
		return out
	var quality := _quality()
	var previous := float(inst.get("appraisal_quality", -1.0))
	if bool(inst.get("appraised", false)) and quality <= previous + 0.05:
		var known: Variant = inst.get("appraisal_details", [])
		var known_details: Array[String] = []
		if known is Array:
			for line in known:
				known_details.append(str(line))
		out["ok"] = true
		out["title"] = ItemDB.display_name(inst)
		out["details"] = known_details
		out["quality"] = previous
		EventBus.toast.emit("%s is already appraised to your satisfaction" % ItemDB.display_name(inst), "info")
		return out
	var d: Dictionary = ItemDB.def(str(inst["id"]))
	var title := ItemDB.display_name(inst)
	var details: Array[String] = []
	var kind := str(d.get("type", "material"))
	var seed_value := absi(hash(str(inst["id"]) + ":" + str(inst.get("grade", 0))))
	var origin: String = ITEM_ORIGINS[seed_value % ITEM_ORIGINS.size()]
	var maker: String = ITEM_MAKERS[int(seed_value / 7.0) % ITEM_MAKERS.size()]
	match kind:
		"weapon", "armor":
			details.append("Craft: %s work from %s" % [maker, origin])
			var max_dur := ItemDB.max_durability(inst)
			var cur := float(inst.get("dur", max_dur))
			var condition := "well kept"
			if cur <= 0.0:
				condition = "broken — it needs a forge before it will bite again"
			elif cur < max_dur * 0.35:
				condition = "badly worn"
			elif cur < max_dur * 0.7:
				condition = "serviceable, with honest wear"
			details.append("Condition: %d / %d durability — %s" % [int(cur), int(max_dur), condition])
			details.append("True worth: %d gold" % ItemDB.sell_value(inst))
			if quality >= 0.45:
				details.append("Maker's mark: %s" % maker.capitalize())
			if quality >= 0.65:
				details.append("Provenance: passed through %s" % origin)
			if quality >= 0.85:
				if kind == "weapon":
					details.append("Assessment: the balance favours a committed swing; guard high after each strike")
				else:
					details.append("Assessment: the plating covers the chest honestly, but the seams favour quick footwork")
		"consumable":
			var heal := float(d.get("heal", 0.0))
			if heal > 0.0:
				details.append("Effect: restores up to %d vitality" % int(heal))
			else:
				details.append("Effect: nourishing field fare")
			details.append("Quality: %s" % ("fresh and potent" if quality >= 0.6 else "wholesome, if plain"))
			details.append("True worth: %d gold" % ItemDB.sell_value(inst))
			if quality >= 0.75:
				details.append("Note: best kept for the road out of a settlement, when no healer is near")
		"tool":
			details.append("Tool: %s" % ItemDB.tool_requirement_label(ItemDB.tool_class_of(str(inst["id"])), ItemDB.tool_tier_of(str(inst["id"]))))
			details.append("Worth: %d gold" % ItemDB.sell_value(inst))
			if quality >= 0.55:
				details.append("Origin: %s" % origin)
		_:
			var material_class := "reagent"
			var id := str(inst["id"])
			if id.contains("ore") or id.contains("ingot") or id.contains("crystal") or id == "obsidian_shard":
				material_class = "metal or mineral"
			elif id.contains("pelt") or id.contains("hide") or id.contains("fang") or id.contains("scale") or id.contains("chitin") or id.contains("bone"):
				material_class = "beast remains"
			elif id.contains("herb") or id.contains("petal") or id.contains("berry") or id.contains("orchid") or id.contains("seed"):
				material_class = "herb or seed"
			elif id.contains("log") or id.contains("plank") or id.contains("resin") or id.contains("fiber"):
				material_class = "timber or fibre"
			details.append("Class: %s" % material_class)
			details.append("Market worth: %d gold each" % ItemDB.buy_value(id))
			if quality >= 0.55:
				details.append("Best use: %s" % _material_use(material_class))
			if quality >= 0.8:
				details.append("Grade note: %s" % ("a keen eye would set this aside for masterwork work" if ItemDB.buy_value(id) >= 30 else "sound stock, though common enough to trade freely"))
	inst["appraised"] = true
	inst["appraisal_quality"] = quality
	inst["appraisal_details"] = details
	_train_appraisal(0.16 + (0.1 if quality > 0.7 else 0.0))
	PlayerData.stats["appraisals"] = int(PlayerData.stats.get("appraisals", 0)) + 1
	out["ok"] = true
	out["title"] = title
	out["details"] = details
	out["quality"] = quality
	item_appraised.emit(inst, details, quality)
	EventBus.activity.emit("Appraised %s" % title, "discovery")
	for line in details:
		EventBus.activity.emit("  • %s" % line, "discovery")
	EventBus.toast.emit("Appraised %s — %s detail" % [title, "expert" if quality >= 0.85 else "useful" if quality >= 0.55 else "basic"], "info")
	return out

func _material_use(material_class: String) -> String:
	match material_class:
		"metal or mineral":
			return "smelting, smithing or enchanting at a forge"
		"beast remains":
			return "tanning, armourcraft and alchemy"
		"herb or seed":
			return "alchemy, poultices and kitchen gardens"
		"timber or fibre":
			return "carpentry, fletching and fuel"
		_:
			return "alchemy and trade with travelling merchants"

func appraise(player: CharacterBody3D) -> void:
	if player == null or not player.has_node("CameraPivot/SpringArm3D/Camera3D"):
		return
	var camera := player.get_node("CameraPivot/SpringArm3D/Camera3D") as Camera3D
	var origin := camera.global_position
	var target := origin + -camera.global_transform.basis.z * 24.0
	var query := PhysicsRayQueryParameters3D.create(origin, target)
	query.collision_mask = Constants.LAYER_WORLD | Constants.LAYER_NPC | Constants.LAYER_CREATURE
	query.exclude = [player.get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(query)
	var subject: Node3D = hit.get("collider") as Node3D
	# Ground and generic world collision can occlude an inspectable target; only
	# accept a ray hit when it is a known gameplay subject, then use proximity fallback.
	if subject != null and not (subject is ResourceNode or subject is Monster or subject is Slime or subject is Critter or subject.is_in_group("interactable") or subject.is_in_group("enemy")):
		subject = null
	if subject == null:
		subject = _nearest_subject(player, 7.0)
	if subject == null:
		EventBus.toast.emit("No subject in appraisal range", "info")
		return
	var skill_system := player.get_node_or_null("SkillSystem") as SkillSystem
	var value: float = skill_system.get_value("appraisal") if skill_system else 0.0
	var quality := clampf(0.25 + value / 90.0, 0.25, 1.0)
	var details: Array[String] = []
	var title := str(subject.name)
	if subject is Monster: title = (subject as Monster).display_name
	elif subject is Slime: title = "Slime"
	elif subject is Critter: title = (subject as Critter).kind.capitalize()
	if subject is ResourceNode:
		var resource := subject as ResourceNode
		var cfg: Dictionary = ResourceNode.CONFIGS.get(resource.kind, {})
		title = str(cfg.get("label", resource.kind.capitalize()))
		details.append("Category: harvestable resource")
		details.append("Material: %s" % str(cfg.get("item", "unknown")).replace("_", " "))
		details.append("Remaining yield: %d" % int(resource.charges))
		if quality >= 0.5: details.append("Regrowth: %s seconds" % int(cfg.get("respawn", 0)))
	elif subject is Critter:
		details.append("Classification: wild animal")
		details.append("Behaviour: %s" % ("predatory" if (subject as Critter).kind in ["wolf", "boar"] else "skittish / passive"))
	elif subject.is_in_group("enemy") or subject.is_in_group("colossal_beast"):
		title = str(subject.name)
		if subject is Monster: title = (subject as Monster).display_name
		elif subject is Slime: title = "Slime"
		details.append("Classification: %s" % ("colossal creature" if subject.is_in_group("colossal_beast") else "hostile creature"))
		if quality >= 0.4 and subject.has_node("HealthComponent"):
			var hp: HealthComponent = subject.get_node("HealthComponent")
			details.append("Vitality: %.0f / %.0f" % [hp.current_health, hp.max_health])
		if quality >= 0.65:
			details.append("Temperament: territorial / aggressive")
		if quality >= 0.85: details.append("Weakness study: observe its wind-up and attack recovery")
	else:
		details.append("Structure: %s" % subject.get_class())
		details.append("Distance: %.1f metres" % player.global_position.distance_to(subject.global_position))
	if quality >= 0.95: details.append("Expert insight: appraisal reveals uncommon traits and hidden affordances")
	if skill_system:
		skill_system.train("appraisal", 0.18 + (0.12 if quality > 0.7 else 0.0))
	PlayerData.stats["appraisals"] = int(PlayerData.stats.get("appraisals", 0)) + 1
	appraisal_completed.emit(title, details, quality)
	EventBus.activity.emit("Appraised: %s" % title, "discovery")
	for detail in details:
		EventBus.activity.emit("  • %s" % detail, "discovery")
	EventBus.toast.emit("Appraised %s — %s detail" % [title, "expert" if quality >= 0.85 else "useful" if quality >= 0.5 else "basic"], "info")

func _nearest_subject(player: Node3D, max_distance: float) -> Node3D:
	var best: Node3D = null
	var best_distance := max_distance
	for group_name in ["enemy", "interactable", "colossal_beast", "critter", "npc"]:
		for node in get_tree().get_nodes_in_group(group_name):
			if not node is Node3D: continue
			var distance: float = player.global_position.distance_to((node as Node3D).global_position)
			if distance < best_distance:
				best_distance = distance
				best = node as Node3D
	return best
