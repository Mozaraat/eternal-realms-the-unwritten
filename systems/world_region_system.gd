# Discovers authored geographic regions as the player physically explores them.
# All region identity and boundaries come from WorldGeography.
extends Node
class_name WorldRegionSystem

var _scan_elapsed: float = 0.0
var _last_region_id: String = ""

func _ready() -> void:
	add_to_group("world_region_system")
	set_process(true)

func _process(delta: float) -> void:
	_scan_elapsed += delta
	if _scan_elapsed < 0.65:
		return
	_scan_elapsed = 0.0
	var player: Node3D = GameManager.player
	if player == null or not is_instance_valid(player):
		return
	PlayerData.mark_explored(player.global_position.x, player.global_position.z)
	var region: Dictionary = WorldGeography.region_at(player.global_position.x, player.global_position.z)
	var region_id := str(region.get("id", ""))
	if region_id == _last_region_id:
		return
	_last_region_id = region_id
	if region_id.is_empty():
		return
	var region_name := str(region.get("name", region_id))

	# The simulation accepts stable IDs as well as legacy display names.
	WorldLifeSimulation.on_region_entered(region_id)
	if WorldDeploymentGuard.is_production_session() and MMORPGNetwork.is_online() and MMORPGNetwork.is_authority():
		MMORPGNetwork.record_local_quest_event("visit", region_name)

	# PlayerData continues to store the established display name for old-save compatibility.
	if PlayerData.discover_zone(region_name):
		if ElyndorRegionLife and ElyndorRegionLife.has_method("on_region_discovered"):
			ElyndorRegionLife.on_region_discovered(region_name)
		var danger: Dictionary = WorldGeography.difficulty_for_region(region_id)
		EventBus.toast.emit("Discovered: %s - %s danger (%s)" % [
			region_name, str(danger.get("name", "Calm")), str(danger.get("level_text", "Lv 1-6"))], "levelup")
		if region_id == "dreadwood":
			EventBus.toast.emit("The canopy closes overhead. Dreadwood belongs to the apex beasts; the seams under it are rich, but nothing here is prey.", "warning")
			EventBus.activity.emit("Entered Dreadwood - apex territory", "warning")
		EventBus.activity.emit("Entered %s (%s, %s)" % [
			region_name, str(danger.get("name", "Calm")), str(danger.get("level_text", "Lv 1-6"))], "exploration")
		var skill_system: Node = player.get_node_or_null("SkillSystem")
		if skill_system and skill_system.has_method("train"):
			skill_system.train("exploration", 1.25)
			skill_system.train("knowledge", 0.35, true)
