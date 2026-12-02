extends SceneTree

# Temporary terrain distribution probe. Samples the shared heightfield on a
# regular grid, reports altitude/roughness statistics and writes a top-down
# height + biome map so the terrain can be reviewed without launching the game.
# Run: godot --headless --path . --script res://tools/terrain_probe.gd -- [outdir]

const EXTENT := 6500.0
const STEP := 40.0

func _init() -> void:
	var out_dir := "user://terrain_probe"
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	var t := TerrainNoise.new(42)
	var n := int(2.0 * EXTENT / STEP) + 1
	var heights := PackedFloat32Array()
	heights.resize(n * n)
	var biome_counts := {}
	var h_bins := {}
	for iz in range(n):
		for ix in range(n):
			var x := -EXTENT + float(ix) * STEP
			var z := -EXTENT + float(iz) * STEP
			var h := t.get_height(x, z)
			heights[iz * n + ix] = h
			var b := int(t.get_biome(x, z, h))
			biome_counts[b] = int(biome_counts.get(b, 0)) + 1
			var bucket := int(floor((h + 10.0) / 5.0)) * 5 - 10
			h_bins[bucket] = int(h_bins.get(bucket, 0)) + 1

	var sorted_h := Array(heights)
	sorted_h.sort()
	var total := float(n * n)
	print("TERRAIN_PROBE seed=%d extent=%.0f step=%.1f samples=%d" % [t.world_seed, EXTENT, STEP, int(total)])
	for p in [5, 25, 50, 75, 90, 95, 97, 99, 99.5]:
		print("  height p%-4s = %6.1f" % [str(p), float(sorted_h[int(total * float(p) / 100.0) - 1])])
	var above_hills := 0.0
	var above_mountain := 0.0
	var above_snow := 0.0
	var slope_sum := 0.0
	var slope_max := 0.0
	for iz in range(n - 1):
		for ix in range(n - 1):
			var h00 := heights[iz * n + ix]
			var h10 := heights[iz * n + ix + 1]
			var h01 := heights[(iz + 1) * n + ix]
			if h00 >= 27.0:
				above_hills += 1.0
			if h00 >= 48.0:
				above_mountain += 1.0
			if h00 >= 68.0:
				above_snow += 1.0
			var slope := maxf(absf(h10 - h00), absf(h01 - h00)) / STEP
			slope_sum += slope
			if slope > slope_max:
				slope_max = slope
	print("  land>=27m %.2f%%  >=48m %.2f%%  >=68m %.2f%%" % [above_hills / total * 100.0, above_mountain / total * 100.0, above_snow / total * 100.0])
	print("  mean local grade %.3f  max %.3f" % [slope_sum / total, slope_max])
	var valid := 0
	var steep := 0
	var grade_sorted: Array = []
	for iz in range(n - 1):
		for ix in range(n - 1):
			var h00 := heights[iz * n + ix]
			if h00 < 0.5:
				continue
			valid += 1
			var g := maxf(absf(heights[iz * n + ix + 1] - h00), absf(heights[(iz + 1) * n + ix] - h00)) / STEP
			grade_sorted.append(g)
			if g > 0.6:
				steep += 1
	if valid > 0:
		grade_sorted.sort()
		print("  land grade p50 %.3f  p90 %.3f  p99 %.3f  steep(>0.6) %.2f%%" % [
			float(grade_sorted[int(valid * 0.50)]),
			float(grade_sorted[int(valid * 0.90)]),
			float(grade_sorted[int(valid * 0.99)]),
			float(steep) / float(valid) * 100.0])
	print("  coastline by bearing (metres from village centre, inland water ignored):")
	for b in range(16):
		var ang := TAU * float(b) / 16.0
		var dir := Vector2(cos(ang), sin(ang))
		var last_land := 0.0
		var dist := 0.0
		while dist < 9000.0:
			dist += 100.0
			var p: Vector2 = TerrainNoise.VILLAGE_CENTER + dir * dist
			if t.get_height(p.x, p.y) <= 0.0:
				var open_water := true
				for k in range(1, 6):
					var q: Vector2 = TerrainNoise.VILLAGE_CENTER + dir * (dist + float(k) * 100.0)
					if t.get_height(q.x, q.y) > 0.0:
						open_water = false
						break
				if open_water:
					break
			last_land = dist
		print("    bearing %3d° coast %.0f m" % [int(rad_to_deg(ang)), last_land])
	var keys := biome_counts.keys()
	keys.sort()
	for k in keys:
		print("  biome %2d: %6.2f%%" % [int(k), float(biome_counts[k]) / total * 100.0])
	var bins := h_bins.keys()
	bins.sort()
	for b in bins:
		print("  h %5d..%5d m: %6.2f%%" % [int(b), int(b) + 5, float(h_bins[b]) / total * 100.0])
	var stripe_cols: Array[int] = []
	for ix in range(1, n - 1):
		var wet := 0
		var wet_left := 0
		var wet_right := 0
		for iz in range(n):
			if heights[iz * n + ix] < 0.0:
				wet += 1
			if heights[iz * n + ix - 1] < 0.0:
				wet_left += 1
			if heights[iz * n + ix + 1] < 0.0:
				wet_right += 1
		if wet > wet_left + n / 8 and wet > wet_right + n / 8:
			stripe_cols.append(ix)
	if not stripe_cols.is_empty():
		for ix in stripe_cols:
			var first_wet := -1
			var last_wet := -1
			for iz in range(n):
				if heights[iz * n + ix] < 0.0:
					if first_wet < 0:
						first_wet = iz
					last_wet = iz
			print("STRIPE x=%6.0f wet=%d z=%6.0f..%6.0f" % [-EXTENT + float(ix) * STEP, ix, -EXTENT + float(first_wet) * STEP, -EXTENT + float(last_wet) * STEP])

	# Height map: deep blue water, green lowland, brown highland, white peaks.
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	var biome_img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for iz in range(n):
		for ix in range(n):
			var h := heights[iz * n + ix]
			img.set_pixel(ix, iz, _height_color(h))
			var x := -EXTENT + float(ix) * STEP
			var z := -EXTENT + float(iz) * STEP
			biome_img.set_pixel(ix, iz, _biome_color(int(t.get_biome(x, z, h))))
	var landmarks := {
		"start": Vector2(0.0, -20.0),
		"village": Vector2(-25.0, -30.0),
		"hunting_camp": Vector2(-88.0, 24.0),
		"bridge": Vector2(48.2, 77.2),
		"braided_lake": Vector2(58.0, 88.0),
		"waterfall": Vector2(42.0, -8.0),
		"river_end": Vector2(42.0, 95.0),
		"road_waypoint": Vector2(-112.0, -82.0),
		"road_waypoint_2": Vector2(-178.0, -130.0),
		"causeway_start": Vector2(72.0, 112.0),
		"cinderwake": Vector2(220.0, 150.0),
		"spire": Vector2(-250.0, -200.0),
		"ironback_center": Vector2(132.0, -104.0),
		"watch_road": Vector2(118.0, -104.0),
		"watch_road_2": Vector2(168.0, -72.0),
		"greenveil": Vector2(-450.0, 120.0),
		"thornwild": Vector2(420.0, -60.0),
		"sunscorch": Vector2(148.0, 104.0),
		"mirefen": Vector2(-150.0, 112.0),
		"emberfall": Vector2(206.0, -8.0),
		"ironback_spine_w": Vector2(90.0, -82.0),
		"ironback_spine_1": Vector2(114.0, -94.0),
		"ironback_spine_2": Vector2(144.0, -108.0),
		"ironback_spine_3": Vector2(176.0, -128.0),
		"ironback_spine_e": Vector2(198.0, -146.0),
		"frostveil_spine_w": Vector2(-288.0, -232.0),
		"frostveil_spine_mid": Vector2(-258.0, -208.0),
		"frostveil_spine_e": Vector2(-226.0, -184.0),
		"verdant_reach": Vector2(0.0, -1250.0),
		"sentinel_range": Vector2(-500.0, -2550.0),
		"duskwall_range": Vector2(-3700.0, 300.0),
		"sunspine_rise": Vector2(2800.0, 2400.0),
		"frostfjord": Vector2(2600.0, -4400.0),
		"far_waystone_south_3": Vector2(-25.0, 3280.0),
		"far_waystone_east_5": Vector2(5645.0, -30.0),
		"far_waystone_north_5": Vector2(-25.0, -5700.0),
	}
	for key in landmarks:
		var p: Vector2 = landmarks[key]
		print("LM %-16s (%.0f,%.0f) h=%6.1f biome=%d" % [key, p.x, p.y, t.get_height(p.x, p.y), int(t.get_biome(p.x, p.y, t.get_height(p.x, p.y)))])
	var hp := ProjectSettings.globalize_path(out_dir + "/heightmap.png")
	var bp := ProjectSettings.globalize_path(out_dir + "/biomemap.png")
	print("WROTE %s err=%d" % [hp, img.save_png(hp)])
	print("WROTE %s err=%d" % [bp, biome_img.save_png(bp)])
	_write_closeup(t, "village", Vector2(-25.0, -30.0), 240.0, 1.5, out_dir)
	_write_closeup(t, "ironback", Vector2(146.0, -110.0), 400.0, 2.0, out_dir)
	_write_closeup(t, "frostveil", Vector2(-250.0, -200.0), 480.0, 2.0, out_dir)
	_write_closeup(t, "sentinel", Vector2(-500.0, -2550.0), 1200.0, 6.0, out_dir)
	quit()

func _write_closeup(t: TerrainNoise, label: String, center: Vector2, extent: float, step: float, out_dir: String) -> void:
	var n := int(2.0 * extent / step) + 1
	var img := Image.create(n, n, false, Image.FORMAT_RGB8)
	for iz in range(n):
		for ix in range(n):
			var x := center.x - extent + float(ix) * step
			var z := center.y - extent + float(iz) * step
			img.set_pixel(ix, iz, _height_color(t.get_height(x, z)))
	var path := ProjectSettings.globalize_path(out_dir + "/" + label + ".png")
	print("WROTE %s err=%d" % [path, img.save_png(path)])

func _height_color(h: float) -> Color:
	if h < 0.0:
		return Color(0.05, 0.14, 0.38).lerp(Color(0.10, 0.28, 0.5), clampf((h + 10.0) / 10.0, 0.0, 1.0))
	if h < 3.0:
		return Color(0.72, 0.66, 0.44)
	if h < 12.0:
		return Color(0.28, 0.45, 0.20).lerp(Color(0.42, 0.48, 0.24), (h - 3.0) / 9.0)
	if h < 27.0:
		return Color(0.42, 0.48, 0.24).lerp(Color(0.48, 0.40, 0.25), (h - 12.0) / 15.0)
	if h < 48.0:
		return Color(0.48, 0.40, 0.25).lerp(Color(0.36, 0.34, 0.32), (h - 27.0) / 21.0)
	if h < 68.0:
		return Color(0.36, 0.34, 0.32).lerp(Color(0.86, 0.88, 0.92), (h - 48.0) / 20.0)
	return Color(0.95, 0.96, 1.0)

func _biome_color(b: int) -> Color:
	match b:
		TerrainNoise.Biome.OCEAN: return Color(0.1, 0.25, 0.5)
		TerrainNoise.Biome.BEACH: return Color(0.78, 0.72, 0.5)
		TerrainNoise.Biome.PLAINS: return Color(0.45, 0.62, 0.28)
		TerrainNoise.Biome.FOREST: return Color(0.16, 0.35, 0.14)
		TerrainNoise.Biome.HILLS: return Color(0.5, 0.48, 0.3)
		TerrainNoise.Biome.MOUNTAIN: return Color(0.4, 0.38, 0.38)
		TerrainNoise.Biome.SNOW: return Color(0.95, 0.96, 1.0)
		TerrainNoise.Biome.SWAMP: return Color(0.25, 0.34, 0.25)
		TerrainNoise.Biome.DESERT: return Color(0.8, 0.7, 0.4)
		TerrainNoise.Biome.AUTUMN_WOOD: return Color(0.6, 0.38, 0.16)
		TerrainNoise.Biome.VOLCANIC: return Color(0.22, 0.18, 0.17)
		TerrainNoise.Biome.RAINFOREST: return Color(0.08, 0.3, 0.14)
		TerrainNoise.Biome.JUNGLE: return Color(0.06, 0.24, 0.10)
		TerrainNoise.Biome.TAIGA: return Color(0.2, 0.34, 0.28)
		TerrainNoise.Biome.TUNDRA: return Color(0.55, 0.55, 0.45)
		TerrainNoise.Biome.SAVANNA: return Color(0.68, 0.6, 0.3)
		TerrainNoise.Biome.MEDITERRANEAN: return Color(0.5, 0.5, 0.26)
	return Color.MAGENTA
