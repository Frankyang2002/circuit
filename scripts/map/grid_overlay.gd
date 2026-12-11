extends Node2D
## Grid lines on land cells only. Water never receives an active grid.

const GameSettingsScript = preload("res://scripts/settings/game_settings.gd")
const TerrainTypeScript = preload("res://scripts/map/terrain_type.gd")

@export var line_thickness := 1.0
@export var strong_in_debug := true

var _drawn_zoom: float = -1.0


func _ready() -> void:
	z_index = 2
	set_process(false)
	add_to_group("settings_visual_listeners")
	if not MapRuntime.map_loaded.is_connected(_on_map_loaded):
		MapRuntime.map_loaded.connect(_on_map_loaded)
	if not MapRuntime.map_cleared.is_connected(_on_map_cleared):
		MapRuntime.map_cleared.connect(_on_map_cleared)
	if not MapRuntime.playfield_expanded.is_connected(_on_playfield_expanded):
		MapRuntime.playfield_expanded.connect(_on_playfield_expanded)
	if not MapRuntime.region_unlocked.is_connected(_on_playfield_expanded):
		MapRuntime.region_unlocked.connect(_on_playfield_expanded)
	var viewport := get_viewport()
	if viewport != null and not viewport.size_changed.is_connected(_on_viewport_resized):
		viewport.size_changed.connect(_on_viewport_resized)


func on_game_settings_changed(_settings) -> void:
	queue_redraw()


func _on_map_loaded(_map_def: MapDefinition) -> void:
	_begin_zoom_tracking()
	queue_redraw()


func _on_map_cleared() -> void:
	queue_redraw()


func _on_playfield_expanded(_new_playable_size: Vector2i) -> void:
	_begin_zoom_tracking()
	queue_redraw()


func _on_viewport_resized() -> void:
	_begin_zoom_tracking()
	queue_redraw()


func _begin_zoom_tracking() -> void:
	_drawn_zoom = -1.0
	set_process(true)


func _process(_delta: float) -> void:
	var cam := get_viewport().get_camera_2d()
	var zoom: float = cam.zoom.x if cam != null else 1.0
	if _drawn_zoom < 0.0 or not is_equal_approx(zoom, _drawn_zoom):
		queue_redraw()
		return
	set_process(false)


func _draw() -> void:
	var cam := get_viewport().get_camera_2d()
	var zoom: float = cam.zoom.x if cam != null else 1.0
	_drawn_zoom = zoom
	if not MapRuntime.active:
		return
	var cell_size: Vector2 = GridManager.cell_size
	var settings = GameSettingsScript.get_settings()
	var colour: Color = settings.get_grid_line_colour(MapTerrainColours.GRID_COLOUR)
	if strong_in_debug and (MapRuntime.debug_terrain_visible or GameState.show_debug_ui):
		colour = Color(colour.r, colour.g, colour.b, minf(colour.a * 2.5, 0.55))
	var width: float = maxf(1.0, line_thickness / zoom)
	var next_colour := Color(colour.r, colour.g, colour.b, colour.a * 0.55)
	var locked_colour := Color(colour.r, colour.g, colour.b, colour.a * 0.28)
	var show_locked_grid: bool = true
	var visual_half := MapRuntime.get_visual_half_extents()
	for x in range(-visual_half.x, visual_half.x + 1):
		for y in range(-visual_half.y, visual_half.y + 1):
			var cell := Vector2i(x, y)
			if MapRuntime.get_terrain_type(cell) != TerrainTypeScript.Type.GROUND:
				continue
			if MapRuntime.is_cell_playable(cell):
				_draw_cell_grid(cell, cell_size, colour, width)
			elif MapRuntime.is_cell_next_expansion(cell) and MapRuntime.is_cell_in_maximum_map(cell):
				_draw_cell_grid(cell, cell_size, next_colour, width)
			elif show_locked_grid:
				_draw_cell_grid(cell, cell_size, locked_colour, width)


func _draw_cell_grid(cell: Vector2i, cell_size: Vector2, colour: Color, width: float) -> void:
	var world: Vector2 = GridManager.grid_to_world(Vector3i(cell.x, cell.y, GameState.BASE))
	var top_left: Vector2 = world - cell_size * 0.5
	draw_rect(Rect2(top_left, cell_size), colour, false, width)
