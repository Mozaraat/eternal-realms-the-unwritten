extends Node
# Development probe: every wall/roof/awning material builds, and houses assemble
# in every colour combination without errors.
func _ready() -> void:
	var checks := 0
	var failures := 0
	for name in ["roof_orange", "roof_slate", "roof_green", "plaster_yellow", "plaster_sage", "plaster_peach", "cloth_green", "cloth_yellow", "thatch", "roof_clay", "roof_blue", "roof_brown"]:
		var m: Material = BuildingKit.get_material(name)
		checks += 1
		if m == null:
			failures += 1
			print("PROBE_PALETTE FAIL material ", name)
	var walls := ["plaster_cream", "plaster_white", "plaster_rose", "plaster_blue", "plaster_yellow", "plaster_sage", "plaster_peach"]
	var roofs := ["roof_clay", "roof_brown", "roof_blue", "roof_orange", "roof_slate", "roof_green", "thatch"]
	var built := 0
	var variant := 1
	for w in walls:
		for r in roofs:
			var house: Node3D = BuildingKit.make_house(6.4, 5.4, 3.1, w, r, Color(1, 1, 1), variant)
			variant += 1
			checks += 1
			if house == null or house.get_child_count() == 0:
				failures += 1
				print("PROBE_PALETTE FAIL house ", w, " ", r)
			else:
				built += 1
			if house != null:
				house.free()
	print("PROBE_PALETTE built=%d combinations" % built)
	print("PROBE_PALETTE RESULT checks=%d failures=%d" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
