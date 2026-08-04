extends Node2D
## Debug overlays for playable bounds, rivers, zones, and outside cells.


func _ready() -> void:
	z_index = 50
	visible = false
	if not MapRuntime.map_loaded.is_connected(_on_map_loaded):
		MapRuntime.map_loaded.connect(_on_map_loaded)
	if not MapRuntime.map_cleared.is_connected(_on_map_cleared):
		MapRuntime.map_cleared.connect(_on_map_cleared)
	if not MapRuntime.terrain_changed.is_connected(_on_terrain_changed):
		MapRuntime.terrain_changed.connect(_on_terrain_changed)


func _process(_delta: float) -> void:
	visible = MapRuntime.debug_terrain_visible or GameState.show_debug_ui
	if visible:
		queue_redraw()


func _on_map_loaded(_map_def: MapDefinition) -> void:
	queue_redraw()


func _on_map_cleared() -> void:
	queue_redraw()


func _on_terrain_changed(_cell: Vector2i) -> void:
	queue_redraw()


func _draw() -> void:
	if not MapRuntime.active or not visible:
		return
	var cell_size: Vector2 = GridManager.cell_size
	var origin := MapRuntime.get_playable_origin()
	var size := MapRuntime.get_playable_size()
	var world_pos: Vector2 = GridManager.grid_to_world(
		Vector3i(origin.x, origin.y, GameState.BASE)
	)
	var top_left: Vector2 = world_pos - cell_size * 0.5
	var playable_rect := Rect2(top_left, Vector2(size.x * cell_size.x, size.y * cell_size.y))
	draw_rect(playable_rect, MapTerrainColours.DEBUG_PLAYABLE_BORDER, false, 3.0)
	for cell in MapRuntime.get_river_cells():
		var world: Vector2 = GridManager.grid_to_world(Vector3i(cell.x, cell.y, GameState.BASE))
		draw_rect(Rect2(world - cell_size * 0.5, cell_size), MapTerrainColours.DEBUG_RIVER_FILL, true)
	for zone_id in MapRuntime.get_active_zone_ids():
		for cell in MapRuntime.get_zone_cells(zone_id):
			if MapRuntime.is_river(cell):
				continue
			var world: Vector2 = GridManager.grid_to_world(Vector3i(cell.x, cell.y, GameState.BASE))
			draw_rect(Rect2(world - cell_size * 0.5, cell_size), MapTerrainColours.DEBUG_ZONE_FILL, true)
