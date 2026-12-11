extends Node2D
## Renders the full visual map with PLAYABLE / NEXT_EXPANSION / LOCKED terrain states.

const TerritoryVisualsScript = preload("res://scripts/map/territory_visuals.gd")
const TerrainTypeScript = preload("res://scripts/map/terrain_type.gd")

## Large pad so zoomed-out cameras never reveal the default grey clear colour.
@export var padding_cells: int = 96


func _draw() -> void:
	if not MapRuntime.active:
		return
	var cell_size: Vector2 = GridManager.cell_size
	var visual_half := MapRuntime.get_visual_half_extents()
	var visual_origin := Vector2i(-visual_half.x, -visual_half.y)
	var visual_size := Vector2i(visual_half.x * 2 + 1, visual_half.y * 2 + 1)
	var visual_world: Vector2 = GridManager.grid_to_world(
		Vector3i(visual_origin.x, visual_origin.y, GameState.BASE)
	)
	var visual_top_left: Vector2 = visual_world - cell_size * 0.5
	var visual_rect := Rect2(
		visual_top_left,
		Vector2(visual_size.x * cell_size.x, visual_size.y * cell_size.y),
	)
	var pad := Vector2(padding_cells * cell_size.x, padding_cells * cell_size.y)
	var outer := visual_rect.grow_individual(pad.x, pad.y, pad.x, pad.y)
	draw_rect(outer, MapTerrainColours.OUTSIDE_COLOUR, true)
	for x in range(visual_origin.x, visual_origin.x + visual_size.x):
		for y in range(visual_origin.y, visual_origin.y + visual_size.y):
			var cell := Vector2i(x, y)
			var terrain: int = MapRuntime.get_terrain_type(cell)
			if terrain == TerrainTypeScript.Type.OUTSIDE:
				continue
			if terrain == TerrainTypeScript.Type.RIVER:
				continue
			var state: int = MapRuntime.get_territory_state(cell)
			var colour: Color = TerritoryVisualsScript.apply(
				MapTerrainColours.PLAYABLE_GROUND_CENTRE,
				state,
			)
			var world: Vector2 = GridManager.grid_to_world(Vector3i(x, y, GameState.BASE))
			draw_rect(Rect2(world - cell_size * 0.5, cell_size), colour, true)
	if MapRuntime.uses_rectangular_playable() and MapRuntime.get_base_terrain() != TerrainTypeScript.Type.RIVER:
		var unlocked_origin := MapRuntime.get_playable_origin()
		var unlocked_size := MapRuntime.get_playable_size()
		var unlocked_world: Vector2 = GridManager.grid_to_world(
			Vector3i(unlocked_origin.x, unlocked_origin.y, GameState.BASE)
		)
		var unlocked_top_left: Vector2 = unlocked_world - cell_size * 0.5
		var unlocked_rect := Rect2(
			unlocked_top_left,
			Vector2(unlocked_size.x * cell_size.x, unlocked_size.y * cell_size.y),
		)
		draw_rect(unlocked_rect.grow(1.5), MapTerrainColours.PLAYABLE_BORDER_COLOUR, false, 2.0)
		draw_line(
			unlocked_rect.position + Vector2(1.0, 1.0),
			unlocked_rect.position + Vector2(unlocked_rect.size.x - 1.0, 1.0),
			Color(1, 1, 1, 0.03),
			1.0,
		)


func _ready() -> void:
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


func _on_map_loaded(_map_def: MapDefinition) -> void:
	queue_redraw()


func _on_map_cleared() -> void:
	queue_redraw()


func _on_terrain_changed(_cell: Vector2i) -> void:
	queue_redraw()


func _on_playfield_expanded(_new_playable_size: Vector2i) -> void:
	queue_redraw()
