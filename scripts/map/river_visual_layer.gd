extends Node2D
## Neighbour-based river autotiling with flat fill and ground-facing outlines.

const OUTLINE_WIDTH := 4.0


func _ready() -> void:
	z_index = 1
	if not MapRuntime.map_loaded.is_connected(_on_map_loaded):
		MapRuntime.map_loaded.connect(_on_map_loaded)
	if not MapRuntime.map_cleared.is_connected(_on_map_cleared):
		MapRuntime.map_cleared.connect(_on_map_cleared)
	if not MapRuntime.terrain_changed.is_connected(_on_terrain_changed):
		MapRuntime.terrain_changed.connect(_on_terrain_changed)


func _on_map_loaded(_map_def: MapDefinition) -> void:
	queue_redraw()


func _on_map_cleared() -> void:
	queue_redraw()


func _on_terrain_changed(_cell: Vector2i) -> void:
	queue_redraw()


func _draw() -> void:
	if not MapRuntime.active:
		return
	var cell_size: Vector2 = GridManager.cell_size
	for cell in MapRuntime.get_river_cells():
		_draw_river_cell(cell, cell_size)


func _draw_river_cell(cell: Vector2i, cell_size: Vector2) -> void:
	var world: Vector2 = GridManager.grid_to_world(Vector3i(cell.x, cell.y, GameState.BASE))
	var top_left: Vector2 = world - cell_size * 0.5
	var rect := Rect2(top_left, cell_size)
	draw_rect(rect, MapTerrainColours.RIVER_COLOUR, true)
	var n := _is_river_neighbor(cell, Vector2i(0, -1))
	var e := _is_river_neighbor(cell, Vector2i(1, 0))
	var s := _is_river_neighbor(cell, Vector2i(0, 1))
	var w := _is_river_neighbor(cell, Vector2i(-1, 0))
	if not n:
		draw_line(top_left, top_left + Vector2(cell_size.x, 0.0), MapTerrainColours.RIVER_OUTLINE_COLOUR, OUTLINE_WIDTH, true)
	if not e:
		draw_line(top_left + Vector2(cell_size.x, 0.0), top_left + cell_size, MapTerrainColours.RIVER_OUTLINE_COLOUR, OUTLINE_WIDTH, true)
	if not s:
		draw_line(top_left + Vector2(0.0, cell_size.y), top_left + cell_size, MapTerrainColours.RIVER_OUTLINE_COLOUR, OUTLINE_WIDTH, true)
	if not w:
		draw_line(top_left, top_left + Vector2(0.0, cell_size.y), MapTerrainColours.RIVER_OUTLINE_COLOUR, OUTLINE_WIDTH, true)
	_draw_outer_corners(cell, top_left, cell_size, n, e, s, w)


func _draw_outer_corners(
	cell: Vector2i,
	top_left: Vector2,
	cell_size: Vector2,
	n: bool,
	e: bool,
	s: bool,
	w: bool,
) -> void:
	var radius: float = minf(10.0, cell_size.x * 0.18)
	var outline := MapTerrainColours.RIVER_OUTLINE_COLOUR
	if n and e and not _is_river_neighbor(cell, Vector2i(1, -1)):
		draw_arc(top_left + Vector2(cell_size.x, 0.0), radius, PI * 1.5, PI * 2.0, 8, outline, OUTLINE_WIDTH, true)
	if n and w and not _is_river_neighbor(cell, Vector2i(-1, -1)):
		draw_arc(top_left, radius, PI, PI * 1.5, 8, outline, OUTLINE_WIDTH, true)
	if s and e and not _is_river_neighbor(cell, Vector2i(1, 1)):
		draw_arc(top_left + cell_size, radius, 0.0, PI * 0.5, 8, outline, OUTLINE_WIDTH, true)
	if s and w and not _is_river_neighbor(cell, Vector2i(-1, 1)):
		draw_arc(top_left + Vector2(0.0, cell_size.y), radius, PI * 0.5, PI, 8, outline, OUTLINE_WIDTH, true)


func _is_river_neighbor(cell: Vector2i, offset: Vector2i) -> bool:
	var neighbor: Vector2i = cell + offset
	if MapRuntime.is_outside_playable_grid(neighbor):
		return false
	return MapRuntime.is_river(neighbor)
