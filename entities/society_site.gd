# Inspectable society infrastructure placed in the shared overworld.
extends Area3D

var site_kind: String = "farm"
var settlement_id: String = "elyndor"
var region_id: String = "elyndor"
var site_title: String = "Settlement"
var interact_range: float = 4.2
var _cooldown: float = 0.0

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("society_site")
	monitoring = false

func _process(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)

func can_interact() -> bool:
	return _cooldown <= 0.0

func get_prompt() -> String:
	match site_kind:
		"farm": return "Inspect working farm"
		"workshop": return "Inspect production workshop"
		"livestock": return "Inspect livestock pen"
		"checkpoint": return "Inspect faction checkpoint"
	return "Inspect settlement site"

func interact(_player: Node3D = null) -> void:
	if not can_interact():
		return
	_cooldown = 1.5
	var report: Dictionary = WorldLifeSimulation.get_region_report(region_id)
	var economy: Dictionary = report.get("economy", {})
	var populations: Dictionary = report.get("populations", {})
	var food := float(economy.get("food", 0.0))
	var text := ""
	match site_kind:
		"farm":
			var production: Dictionary = report.get("monthly_production", {})
			text = "%s fields | Food stores %.1f | Recent regional harvest %.1f | Moisture and seasonal conditions determine output." % [site_title, food, float(production.get("food", 0.0))]
		"workshop":
			text = "%s | Tools %.1f | Ore %.1f | Timber %.1f | Production stops when essential inputs run short." % [site_title, float(economy.get("tools", 0.0)), float(economy.get("ore", 0.0)), float(economy.get("timber", 0.0))]
		"livestock":
			var herd := SocietyPresenceSystem.get_herd_count(settlement_id)
			var predators := 0.0
			for species in ["grey_wolf", "frost_lynx", "cinder_hound", "cinder_wolf"]:
				predators += float(populations.get(species, 0.0))
			text = "%s herd | %d animals | Nearby predator pressure %.0f | Food stores %.1f. Low supplies and predators threaten herd growth." % [site_title, herd, predators, food]
		"checkpoint":
			var owner := str(report.get("controlling_faction", report.get("dominant_sect", "Unclaimed")))
			var event: Dictionary = report.get("event", {})
			text = "%s | Regional authority: %s | Treasury %.1f | %s" % [site_title, owner, float(report.get("treasury", 0.0)), str(event.get("title", "Road currently quiet"))]
	EventBus.toast.emit(text, "info")
