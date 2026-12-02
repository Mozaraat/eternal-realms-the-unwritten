extends Node
# Development probe: each ranked dungeon keeps a distinct boss, and every boss it
# names is a fully defined monster.
func _ready() -> void:
	var checks := 0
	var failures := 0
	var seen := {}
	var known := {}
	for b in DungeonSystem.BOSSES:
		known[str(b["id"])] = true
	var specs: Array = RankedDungeon.catalogue(12345)
	for spec in specs:
		var boss_id := str(spec["boss"]["id"])
		checks += 1
		if not known.has(boss_id):
			failures += 1
			print("PROBE_BOSS FAIL unknown boss ", boss_id, " for ", spec["id"])
		seen[boss_id] = int(seen.get(boss_id, 0)) + 1
	checks += 1
	var worst := 0
	for k in seen.keys():
		worst = maxi(worst, int(seen[k]))
	if worst > 1:
		failures += 1
	print("PROBE_BOSS ", seen)
	print("PROBE_BOSS dungeons=%d distinct_bosses=%d most_reused=%d" % [specs.size(), seen.size(), worst])
	print("PROBE_BOSS RESULT checks=%d failures=%d" % [checks, failures])
	get_tree().quit(1 if failures > 0 else 0)
