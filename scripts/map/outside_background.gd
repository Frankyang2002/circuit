extends Node2D
## Renders dark-grey fill outside the playable rectangle.

@export var padding_cells: int = 8


func _draw() -> void:
	if not MapRuntime.active:
		return
	var cell_size: Vector2 = GridManager.cell_size
	var origin := MapRuntime.get_playable_origin()
	var size := MapRuntime.get_playable_size()
	var world_pos: Vector2 = GridManager.grid_to_world(
		Vector3i(origin.x, origin.y, GameState.BASE)
	)
	var top_left: Vector2 = world_pos - cell_size * 0.5
	var playable_rect := Rect2(top_left, Vector2(size.x * cell_size.x, size.y * cell_size.y))
	var pad := Vector2(padding_cells * cell_size.x, padding_cells * cell_size.y)
	var outer := playable_rect.grow_individual(pad.x, pad.y, pad.x, pad.y)
	draw_rect(outer, MapTerrainColours.OUTSIDE_COLOUR, true)
	draw_rect(playable_rect, MapTerrainColours.PLAYABLE_GROUND_COLOUR, true)


func _ready() -> void:
	if not MapRuntime.map_loaded.is_connected(_on_map_loaded):
		MapRuntime.map_loaded.connect(_on_map_loaded)
	if not MapRuntime.map_cleared.is_connected(_on_map_cleared):
		MapRuntime.map_cleared.connect(_on_map_cleared)
	if not MapRuntime.terrain_changed.is_connected(_on_terrain_changed):
		MapRuntime.terrain_changed.connect(_on_terrain_changed)
	if not MapRuntime.playfield_expanded.is_connected(_on_playfield_expanded):
		MapRuntime.playfield_expanded.connect(_on_playfield_expanded)


func _on_map_loaded(_map_def: MapDefinition) -> void:
	queue_redraw()


func _on_map_cleared() -> void:
	queue_redraw()


func _on_terrain_changed(_cell: Vector2i) -> void:
	queue_redraw()


func _on_playfield_expanded(_new_playable_size: Vector2i) -> void:
	queue_redraw()
