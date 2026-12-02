extends SceneTree

## Headless regression checks for the shared Mortal World geography.
## Run with: godot --headless --path . --script res://tools/test_world_geography.gd
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var failures: PackedStringArray = WorldGeography.validate_definitions()
	var terrain := TerrainNoise.new(42)
	var region_ids: Dictionary = {}
	var continent_ids: Dictionary = {}
	for region in WorldGeography.REGIONS:
		var region_id := str(region.get("id", ""))
		var region_name := str(region.get("name", ""))
		var center: Vector2 = region.get("center", Vector2.ZERO)
		if region_ids.has(region_id):
			failures.append("Duplicate region id: %s" % region_id)
		region_ids[region_id] = true
		if WorldGeography.region_id_at(center.x, center.y) != region_id:
			failures.append("Region center does not resolve to itself: %s" % region_id)
		if terrain.get_region_id(center.x, center.y) != region_id:
			failures.append("Terrain and geography disagree at region center: %s" % region_id)
		if terrain.get_region_name(center.x, center.y) != region_name:
			failures.append("Region display name mismatch: %s" % region_id)
		if WorldGeography.region_id_from_name(region_name) != region_id:
			failures.append("Legacy display-name lookup failed: %s" % region_name)
		var continent := WorldGeography.continent_at(center.x, center.y)
		var expected_continent := str(region.get("continent", ""))
		if str(continent.get("id", "")) != expected_continent:
			failures.append("Region/continent parent mismatch: %s" % region_id)
		for neighbor in region.get("neighbors", []):
			var neighbor_id := str(neighbor)
			if not region_ids.has(neighbor_id) and not _contains_region_id(neighbor_id):
				failures.append("Unknown neighbor %s on %s" % [neighbor_id, region_id])
			elif not _has_neighbor(neighbor_id, region_id):
				failures.append("Non-reciprocal adjacency %s -> %s" % [region_id, neighbor_id])
	for continent in WorldGeography.CONTINENTS:
		var continent_id := str(continent.get("id", ""))
		if continent_ids.has(continent_id):
			failures.append("Duplicate continent id: %s" % continent_id)
		continent_ids[continent_id] = true
	if WorldGeography.region_id_at(10000.0, 10000.0) != "":
		failures.append("Uncharted coordinate unexpectedly belongs to a region")
	var tiers: Dictionary = {}
	for region in WorldGeography.REGIONS:
		var region_id := str(region.get("id", ""))
		var tier := int(region.get("tier", 0))
		tiers[tier] = true
		var danger := WorldGeography.difficulty_for_region(region_id)
		if int(danger.get("tier", 0)) != tier:
			failures.append("Difficulty lookup mismatch: %s" % region_id)
	if int(WorldGeography.difficulty_for_region("elyndor").get("tier", 0)) != 1:
		failures.append("The Heartlands must remain the calm starting region")
	if int(WorldGeography.difficulty_at(0.0, -20.0).get("tier", 0)) != 1:
		failures.append("Start coordinates must resolve to the calm tier")
	if int(WorldGeography.difficulty_at(4000.0, 4000.0).get("tier", 0)) <= 1:
		failures.append("Deep frontier should be more dangerous than the start")
	var spot_tiers := {
		"elyndor": 1, "whispering_woods": 2, "frostveil": 3,
		"ironback": 4, "duskwall_marches": 5, "whitecrown_glacier": 6,
	}
	for region in WorldGeography.REGIONS:
		var region_id := str(region.get("id", ""))
		if not spot_tiers.has(region_id):
			continue
		var expected := int(spot_tiers[region_id])
		var center: Vector2 = region.get("center", Vector2.ZERO)
		var actual := int(WorldGeography.difficulty_at(center.x, center.y).get("tier", 0))
		if actual != expected:
			failures.append("Expected tier %d at %s, found %d" % [expected, region_id, actual])
	if tiers.size() < 4:
		failures.append("Expected at least four distinct danger tiers, found %d" % tiers.size())
	if failures.is_empty():
		print("WORLD_GEOGRAPHY_TESTS: PASS (%d regions, %d continents)" % [region_ids.size(), continent_ids.size()])
		quit(0)
	else:
		for failure in failures:
			push_error(failure)
		print("WORLD_GEOGRAPHY_TESTS: FAIL (%d issues)" % failures.size())
		quit(1)

func _contains_region_id(region_id: String) -> bool:
	for region in WorldGeography.REGIONS:
		if str(region.get("id", "")) == region_id:
			return true
	return false

func _has_neighbor(region_id: String, expected_neighbor: String) -> bool:
	for region in WorldGeography.REGIONS:
		if str(region.get("id", "")) == region_id:
			return expected_neighbor in region.get("neighbors", [])
	return false
