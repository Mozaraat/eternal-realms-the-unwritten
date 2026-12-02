extends Control

var maze_cells: Array = []
var maze_links: Dictionary = {}
var landmarks: Array = []
var player_cell := Vector2i(6, 0)
var maze_grid := 13
var maze_start := Vector2i(6, 0)
var maze_goal := Vector2i(6, 12)
var maze_floor := 0
var _explored: Dictionary = {}
var _refresh_clock := 0.0

func _process(delta: float) -> void:
	_refresh_clock += delta
	if _refresh_clock < 0.18:
		return
	_refresh_clock = 0.0
	var dungeon := get_tree().get_first_node_in_group("dungeon")
	if dungeon:
		player_cell = dungeon._player_maze_cell()
		_explored = dungeon.get_explored_cells()
		if dungeon.has_method("get_landmark_markers"):
			maze_floor = int(dungeon.get("current_floor"))
			landmarks = dungeon.get_landmark_markers(maze_floor)
		queue_redraw()

func _known(cell: Vector2i) -> bool:
	return _explored.has("%d,%d" % [cell.x, cell.y])

func _draw() -> void:
	var cell_size := minf(size.x, size.y) / float(maxi(maze_grid, 1))
	var map_size := Vector2.ONE * cell_size * maze_grid
	var origin := (size - map_size) * 0.5
	var bounds := Rect2(origin, map_size)
	# The chart is a slate board, not a void: a faint lattice keeps the full
	# extent of the maze readable while only walked cells reveal real geometry.
	draw_rect(bounds.grow(12.0), Color(0.09, 0.075, 0.06, 0.55))
	draw_rect(bounds, Color(0.045, 0.048, 0.056, 0.97))
	var lattice := Color(0.62, 0.54, 0.36, 0.09)
	for index in range(maze_grid + 1):
		var offset := cell_size * float(index)
		draw_line(origin + Vector2(offset, 0.0), origin + Vector2(offset, map_size.y), lattice, 1.0)
		draw_line(origin + Vector2(0.0, offset), origin + Vector2(map_size.x, offset), lattice, 1.0)
	draw_rect(bounds, Color(0.72, 0.60, 0.36, 0.5), false, 2.0)
	var known_count := 0
	for value in maze_cells:
		var cell: Vector2i = value
		if not _known(cell):
			continue
		known_count += 1
		var top_left := origin + Vector2(cell) * cell_size
		var center := top_left + Vector2.ONE * cell_size * 0.5
		var color := Color(0.20, 0.23, 0.21)
		if DungeonSystem.CHAMBER_RECTS.back().has_point(cell):
			color = Color(0.34, 0.13, 0.09)
		draw_rect(Rect2(top_left + Vector2.ONE * 2.0, Vector2.ONE * (cell_size - 4.0)), color)
		for direction in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
			var next: Vector2i = cell + direction
			var edge_center := center + Vector2(direction) * cell_size * 0.5
			if _has_link(cell, next):
				if _known(next):
					draw_line(center, center + Vector2(direction) * cell_size, Color(0.63, 0.66, 0.50), 3.0)
				else:
					draw_circle(edge_center, 2.8, Color(0.90, 0.70, 0.32))
			else:
				var tangent := Vector2(-direction.y, direction.x) * (cell_size * 0.5 - 2.0)
				draw_line(edge_center - tangent, edge_center + tangent, Color(0.62, 0.53, 0.37), 2.0)
	if _known(maze_start):
		var start_mark := origin + (Vector2(maze_start) + Vector2.ONE * 0.5) * cell_size
		draw_circle(start_mark, 11.0, Color(0.33, 0.88, 0.59, 0.18))
		draw_circle(start_mark, 6.5, Color(0.33, 0.88, 0.59))
	if _known(maze_goal):
		var goal_mark := origin + (Vector2(maze_goal) + Vector2.ONE * 0.5) * cell_size
		draw_circle(goal_mark, 12.0, Color(0.98, 0.43, 0.22, 0.18))
		draw_circle(goal_mark, 7.5, Color(0.98, 0.43, 0.22))
	_draw_landmarks(origin, cell_size)
	var you := origin + (Vector2(player_cell) + Vector2.ONE * 0.5) * cell_size
	draw_circle(you, 12.0, Color(0.31, 0.72, 1.0, 0.20))
	draw_circle(you, 6.0, Color(0.31, 0.72, 1.0))
	draw_arc(you, 10.0, 0.0, TAU, 24, Color(0.80, 0.92, 1.0, 0.9), 2.0, true)
	_draw_explored_chip(origin, known_count)

func _draw_explored_chip(origin: Vector2, known_count: int) -> void:
	var font := get_theme_default_font()
	if font == null:
		return
	var percent := int(round(100.0 * float(known_count) / float(maxi(maze_cells.size(), 1))))
	var text := "EXPLORED %d%%" % percent
	var font_size := 12
	var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var chip := Rect2(origin + Vector2(8.0, 8.0), Vector2(text_size.x + 12.0, text_size.y + 6.0))
	draw_rect(chip, Color(0.03, 0.035, 0.045, 0.85))
	draw_rect(chip, Color(0.72, 0.60, 0.36, 0.35), false, 1.0)
	draw_string(font, chip.position + Vector2(6.0, font.get_ascent(font_size) + 3.0), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.86, 0.78, 0.60))

func _draw_landmarks(origin: Vector2, cell_size: float) -> void:
	# Named places surface on the survey only once their cell has been walked,
	# except the camp, which is the hub and already covered by the start marker.
	var font := get_theme_default_font()
	for value in landmarks:
		var entry: Dictionary = value
		if not bool(entry.get("known", false)):
			continue
		if str(entry.get("kind", "")) == "camp":
			continue
		var cell: Vector2i = entry["cell"]
		var color: Color = entry["color"]
		var claimed := bool(entry.get("claimed", false))
		var top_left := origin + Vector2(cell) * cell_size
		var center := top_left + Vector2.ONE * cell_size * 0.5
		var radius := maxf(cell_size * 0.2, 5.0)
		var diamond := PackedVector2Array([
			center + Vector2(0.0, -radius),
			center + Vector2(radius, 0.0),
			center + Vector2(0.0, radius),
			center + Vector2(-radius, 0.0),
		])
		var outline := PackedVector2Array(diamond)
		outline.append(diamond[0])
		if claimed:
			draw_colored_polygon(diamond, Color(color.r, color.g, color.b, 0.3))
			draw_polyline(outline, Color(color.r, color.g, color.b, 0.6), 1.2)
		else:
			draw_colored_polygon(diamond, color)
			draw_polyline(outline, Color(1.0, 0.97, 0.88, 0.85), 1.4)
		var tag := str(entry.get("tag", ""))
		if font != null and tag != "":
			var tag_size := font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
			var tag_pos := Vector2(center.x - tag_size.x * 0.5, top_left.y + cell_size - 2.0)
			draw_rect(Rect2(tag_pos + Vector2(-2.0, -9.0), Vector2(tag_size.x + 4.0, 11.0)), Color(0.02, 0.03, 0.04, 0.74))
			draw_string(font, tag_pos, tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(color.r, color.g, color.b, 0.95))

func _has_link(a: Vector2i, b: Vector2i) -> bool:
	return maze_links.has("%d,%d:%d,%d" % [a.x, a.y, b.x, b.y]) or maze_links.has("%d,%d:%d,%d" % [b.x, b.y, a.x, a.y])
