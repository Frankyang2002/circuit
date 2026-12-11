extends Node2D
## Diagonal stripe overlay for generator-free zone cells.

const GeneratorFreeZoneStripesScript = preload("res://scripts/visual/generator_free_zone_stripes.gd")
const TerritoryVisualsScript = preload("res://scripts/map/territory_visuals.gd")
const TerrainTypeScript = preload("res://scripts/map/terrain_type.gd")


func _ready() -> void:
	z_index = 0
	if not MapRuntime.map_loaded.is_connected(_on_map_loaded):
		MapRuntime.map_loaded.connect(_on_map_loaded)
	if not MapRuntime.map_cleared.is_connected(_on_map_cleared):
		MapRuntime.map_cleared.connect(_on_map_cleared)
	if not MapRuntime.terrain_changed.is_connected(_on_terrain_changed):
		MapRuntime.terrain_changed.connect(_on_terrain_changed)
	if not MapRuntime.playfield_expanded.is_connected(_on_playfield_expanded):
		MapRuntime.playfield_expanded.connect(_on_playfield_expanded)
	if not MapRuntime.region_unlocked.is_connected(_on_playfield_expanded):
		MapRuntime.region_unlocked.connect(_on_playfield_expanded)


func _draw() -> void:
	if not MapRuntime.active or MapRuntime.map_definition == null:
		return
	var cell_size: Vector2 = GridManager.cell_size
	for cell in MapRuntime.map_definition.generator_free_zone_cells:
		if MapRuntime.get_terrain_type(cell) == TerrainTypeScript.Type.RIVER:
			continue
		var state: int = MapRuntime.get_territory_state(cell)
		var stripe_colour: Color = TerritoryVisualsScript.apply(
			MapTerrainColours.GENERATOR_FREE_STRIPE_COLOUR,
			state,
		)
		stripe_colour.a = MapTerrainColours.GENERATOR_FREE_STRIPE_COLOUR.a
		var world: Vector2 = GridManager.grid_to_world(Vector3i(cell.x, cell.y, GameState.BASE))
		var rect := Rect2(world - cell_size * 0.5, cell_size).grow(-1.0)
		GeneratorFreeZoneStripesScript.draw_in_rect(self, rect, stripe_colour)


func _on_map_loaded(_map_def: MapDefinition) -> void:
	queue_redraw()


func _on_map_cleared() -> void:
	queue_redraw()


func _on_terrain_changed(_cell: Vector2i) -> void:
	queue_redraw()


func _on_playfield_expanded(_new_playable_size: Vector2i) -> void:
	queue_redraw()
