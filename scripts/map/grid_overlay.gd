extends Node2D
## Subtle grid lines over playable bounds only.

@export var line_thickness := 1.0
@export var strong_in_debug := true


func _ready() -> void:
	z_index = 2
	if not MapRuntime.map_loaded.is_connected(_on_map_loaded):
		MapRuntime.map_loaded.connect(_on_map_loaded)
	if not MapRuntime.map_cleared.is_connected(_on_map_cleared):
		MapRuntime.map_cleared.connect(_on_map_cleared)


func _process(_delta: float) -> void:
	queue_redraw()


func _on_map_loaded(_map_def: MapDefinition) -> void:
	queue_redraw()


func _on_map_cleared() -> void:
	queue_redraw()


func _draw() -> void:
	if not MapRuntime.active:
		return
	var cam := get_viewport().get_camera_2d()
	var zoom: float = cam.zoom.x if cam != null else 1.0
	var cell_size: Vector2 = GridManager.cell_size
	var origin := MapRuntime.get_playable_origin()
	var size := MapRuntime.get_playable_size()
	var colour := MapTerrainColours.GRID_COLOUR
	if strong_in_debug and (MapRuntime.debug_terrain_visible or GameState.show_debug_ui):
		colour = Color(colour.r, colour.g, colour.b, minf(colour.a * 2.5, 0.55))
	var width: float = maxf(1.0, line_thickness / zoom)
	for x in range(origin.x, origin.x + size.x):
		for y in range(origin.y, origin.y + size.y):
			var world: Vector2 = GridManager.grid_to_world(Vector3i(x, y, GameState.BASE))
			var top_left: Vector2 = world - cell_size * 0.5
			draw_rect(Rect2(top_left, cell_size), colour, false, width)
